import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

/// Calls SweatMark's AI workers through the `runAiWorker` Cloud Function.
///
/// Each worker is one job (exercise search today; program building and
/// others later). The Claude API key stays on the server; the app only sends
/// the worker's input. AI is always an extra: callers get [AiUnavailable]
/// when it can't answer and keep working without it.
class AiWorkers {
  AiWorkers(
      {Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)?
          call})
      : _call = call;

  static final instance = AiWorkers();

  final Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)?
      _call;
  final Map<String, ExerciseSearchSuggestions> _searches = {};

  Future<Map<String, dynamic>> _run(
      String worker, Map<String, dynamic> input) async {
    final call = _call;
    if (call != null) return call(worker, input);
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-east1')
          .httpsCallable('runAiWorker',
              options:
                  HttpsCallableOptions(timeout: const Duration(seconds: 40)));
      final response =
          await callable.call<dynamic>({'worker': worker, 'input': input});
      final data = Map<String, dynamic>.from(response.data as Map);
      return Map<String, dynamic>.from(data['result'] as Map? ?? const {});
    } on FirebaseFunctionsException catch (error) {
      throw AiUnavailable(switch (error.code) {
        'resource-exhausted' =>
          'You’ve used today’s AI searches. Try again tomorrow.',
        'unauthenticated' => 'Sign in to use AI search.',
        _ => 'AI search isn’t available right now.',
      });
    } catch (error) {
      debugPrint('AI worker $worker failed: $error');
      throw const AiUnavailable('AI search isn’t available right now.');
    }
  }

  /// Exercises from the library that match what the person meant, with a
  /// short reason each, or a custom exercise to create when none fit.
  /// Repeated searches in this session are answered from memory.
  Future<ExerciseSearchSuggestions> searchExercises(String query,
      {String? muscle, String? equipment}) async {
    final key =
        [query.trim().toLowerCase(), muscle ?? '', equipment ?? ''].join('|');
    final cached = _searches[key];
    if (cached != null) return cached;
    final result =
        ExerciseSearchSuggestions.fromJson(await _run('exerciseSearch', {
      'query': query.trim(),
      if (muscle != null) 'muscle': muscle,
      if (equipment != null) 'equipment': equipment,
    }));
    _searches[key] = result;
    return result;
  }

  /// Exercises to superset with [exercise]: [sameMuscle] works the same
  /// muscle group, otherwise opposite muscles so one rests while the other
  /// works. [exclude] are library IDs already in the workout.
  Future<ExerciseSearchSuggestions> supersetPartners(String exercise,
      {String? muscle,
      String? equipment,
      required bool sameMuscle,
      List<String> exclude = const []}) async {
    final key = [
      'superset',
      exercise.trim().toLowerCase(),
      sameMuscle,
      ...exclude
    ].join('|');
    final cached = _searches[key];
    if (cached != null) return cached;
    final result =
        ExerciseSearchSuggestions.fromJson(await _run('supersetPartner', {
      'exercise': exercise.trim(),
      if (muscle != null && muscle.trim().isNotEmpty) 'muscle': muscle.trim(),
      if (equipment != null && equipment.trim().isNotEmpty)
        'equipment': equipment.trim(),
      'mode': sameMuscle ? 'same' : 'alternate',
      'exclude': exclude.take(40).toList(),
    }));
    _searches[key] = result;
    return result;
  }

  static const _dripUnavailable =
      'Drip can’t read that right now. Tap one instead?';

  /// Reads what the person typed in one goal-setup [step] (`mainGoal`,
  /// `weeklyWorkouts`, `bodyMetrics` or `activity`) and returns that step's
  /// fields, each possibly null, plus `reply`: a short line from Drip.
  /// Weights come back in kg and heights in cm. Show the values for the
  /// person to confirm before saving. Throws [AiUnavailable] on any failure,
  /// so the caller can fall back to its chips.
  Future<Map<String, dynamic>> parseGoal(
      {required String step,
      required String text,
      required String weightUnit,
      required String distanceUnit,
      String? name}) async {
    final now = DateTime.now();
    final today = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final trimmed = text.trim();
    final firstName = name?.trim().split(RegExp(r'\s+')).first ?? '';
    try {
      return await _run('goalCoach', {
        'step': step,
        'text': trimmed.length > 300 ? trimmed.substring(0, 300) : trimmed,
        'weightUnit': weightUnit,
        'distanceUnit': distanceUnit,
        'today': today,
        if (firstName.isNotEmpty)
          'name':
              firstName.length > 40 ? firstName.substring(0, 40) : firstName,
      });
    } catch (error) {
      debugPrint('Goal coach failed: $error');
      throw const AiUnavailable(_dripUnavailable);
    }
  }

  /// Drip fills the plan skeleton [skeletonId] from [shortlist] (pattern →
  /// exercise ids, best first). The server checks every pick against the
  /// training rules and fills the plan itself if the AI can't.
  Future<Map<String, dynamic>> buildPlan(
      {required String skeletonId,
      required List<String> goals,
      required String level,
      required String place,
      required int weeklyWorkouts,
      required Map<String, List<String>> shortlist,
      List<String> avoid = const [],
      String? name}) async {
    final firstName = name?.trim().split(RegExp(r'\s+')).first ?? '';
    try {
      return await _run('planBuilder', {
        'skeletonId': skeletonId,
        'goals': goals.take(2).toList(),
        'level': level,
        'place': place,
        'weeklyWorkouts': weeklyWorkouts.clamp(1, 14),
        'shortlist': shortlist,
        if (avoid.isNotEmpty) 'avoid': avoid.take(60).toList(),
        if (firstName.isNotEmpty)
          'name':
              firstName.length > 40 ? firstName.substring(0, 40) : firstName,
      });
    } catch (error) {
      debugPrint('Plan builder failed: $error');
      throw const AiUnavailable(_dripUnavailable);
    }
  }

  /// One workout for today from Drip, or null when Drip couldn't make one
  /// that passes the training rules (the app then builds one itself).
  Future<Map<String, dynamic>?> suggestWorkout(
      Map<String, dynamic> input) async {
    try {
      final result = await _run('workoutSuggester', input);
      return result.isEmpty ? null : result;
    } catch (error) {
      debugPrint('Workout suggester failed: $error');
      throw const AiUnavailable(_dripUnavailable);
    }
  }
}

/// AI couldn't answer; [message] is safe to show.
class AiUnavailable implements Exception {
  final String message;
  const AiUnavailable(this.message);
  @override
  String toString() => message;
}

class AiExerciseMatch {
  final String id;
  final String reason;
  const AiExerciseMatch(this.id, this.reason);
}

class AiCustomExercise {
  final String name;
  final String muscleGroup;
  final String equipment;
  const AiCustomExercise(this.name, this.muscleGroup, this.equipment);
}

class ExerciseSearchSuggestions {
  final List<AiExerciseMatch> matches;
  final AiCustomExercise? customExercise;
  const ExerciseSearchSuggestions(this.matches, this.customExercise);

  factory ExerciseSearchSuggestions.fromJson(Map<String, dynamic> json) {
    final matches = [
      for (final item in (json['matches'] as List? ?? const []))
        if (item is Map && item['id'] is String)
          AiExerciseMatch(item['id'] as String, '${item['reason'] ?? ''}'),
    ];
    final custom = json['customExercise'];
    return ExerciseSearchSuggestions(
        matches,
        custom is Map && custom['name'] is String
            ? AiCustomExercise(
                custom['name'] as String,
                '${custom['muscleGroup'] ?? ''}',
                '${custom['equipment'] ?? ''}')
            : null);
  }
}
