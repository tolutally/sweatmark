import '../ai/ai_workers.dart';
import '../models/coach_data.dart';
import '../models/user_goals.dart';
import '../models/workout_model.dart';
import 'coach_signals.dart';
import 'exercise_shortlist.dart';

class DripPlanExercise {
  final String id;
  final String pattern;
  final int sets;
  final int repsLow;
  final int repsHigh;
  final int restSeconds;
  final bool minutes;
  final bool lastSetPlus;

  /// Drip's one-line reason, when the AI picked it.
  final String? why;
  final List<String> alternatives;

  const DripPlanExercise(
      {required this.id,
      required this.pattern,
      required this.sets,
      required this.repsLow,
      required this.repsHigh,
      required this.restSeconds,
      this.minutes = false,
      this.lastSetPlus = false,
      this.why,
      this.alternatives = const []});

  /// "3 x 8-12", "2 x 5+", "20-30 min".
  String get target {
    if (minutes) return '$repsLow-$repsHigh min';
    final reps = repsLow == repsHigh ? '$repsLow' : '$repsLow-$repsHigh';
    return '$sets x $reps${lastSetPlus ? '+' : ''}';
  }

  DripPlanExercise swappedTo(String other) => DripPlanExercise(
      id: other,
      pattern: pattern,
      sets: sets,
      repsLow: repsLow,
      repsHigh: repsHigh,
      restSeconds: restSeconds,
      minutes: minutes,
      lastSetPlus: lastSetPlus,
      alternatives: [id, ...alternatives.where((a) => a != other)]);
}

class DripPlanWorkout {
  final String name;
  final List<DripPlanExercise> exercises;
  const DripPlanWorkout(this.name, this.exercises);
}

/// A weekly plan from Drip, ready to show and save as routines.
class DripPlan {
  final String skeletonId;
  final String name;
  final String reply;
  final int days;
  final String? cardioNote;
  final List<DripPlanWorkout> workouts;

  /// Picked by AI (false: filled by code because AI wasn't available).
  final bool byAi;

  const DripPlan(
      {required this.skeletonId,
      required this.name,
      required this.reply,
      required this.days,
      required this.cardioNote,
      required this.workouts,
      required this.byAi});

  Set<String> get exerciseIds => {
        for (final w in workouts)
          for (final e in w.exercises) e.id
      };

  static DripPlan? fromJson(Map<String, dynamic> json) {
    final workouts = json['workouts'];
    if (workouts is! List || workouts.isEmpty) return null;
    int n(Object? v, int fallback) => v is num ? v.toInt() : fallback;
    return DripPlan(
      skeletonId: '${json['skeletonId']}',
      name: '${json['planName'] ?? 'Your plan'}',
      reply: '${json['reply'] ?? 'Here’s a simple plan for you.'}',
      days: n(json['days'], workouts.length),
      cardioNote: json['cardioNote'] as String?,
      byAi: json['source'] == 'ai',
      workouts: [
        for (final w in workouts.whereType<Map>())
          DripPlanWorkout('${w['name']}', [
            for (final e in (w['exercises'] as List? ?? []).whereType<Map>())
              DripPlanExercise(
                id: '${e['id']}',
                pattern: '${e['pattern']}',
                sets: n(e['sets'], 2),
                repsLow: n(e['repsLow'], 8),
                repsHigh: n(e['repsHigh'], 12),
                restSeconds: n(e['rest'], 90),
                minutes: e['minutes'] == true,
                lastSetPlus: e['lastSetPlus'] == true,
                why: e['why'] as String?,
                alternatives: [
                  for (final a in e['alternatives'] as List? ?? []) '$a'
                ],
              )
          ])
      ],
    );
  }
}

typedef PlanAi = Future<Map<String, dynamic>> Function(
    {required String skeletonId,
    required List<String> goals,
    required String level,
    required String place,
    required int weeklyWorkouts,
    required Map<String, List<String>> shortlist,
    List<String> avoid,
    String? name});

/// Picks a plan skeleton, builds the shortlist from history and recovery,
/// asks Drip to fill it, and fills it by code when AI isn't there.
class DripPlanner {
  final CoachData coach;
  final ExerciseShortlist shortlist;
  final PlanAi? ai;

  DripPlanner(this.coach, Map<String, String> equipmentById, {this.ai})
      : shortlist = ExerciseShortlist(coach, equipmentById);

  /// One plan. [avoidSkeletons] and [avoidExercises] come from plans they
  /// passed on, so "Show me another" gives something different.
  Future<DripPlan> plan({
    required UserGoals goals,
    required int weeklyWorkouts,
    required List<WorkoutLog> history,
    required DateTime now,
    String? name,
    Set<String> avoidSkeletons = const {},
    Set<String> avoidExercises = const {},
    ExercisePreferences preferences = const ExercisePreferences(),
  }) async {
    var options = shortlist.skeletonsFor(goals,
        weeklyWorkouts: weeklyWorkouts, avoid: avoidSkeletons);
    if (options.isEmpty) {
      options = shortlist.skeletonsFor(
          goals.copyWith(place: TrainingPlace.none),
          weeklyWorkouts: weeklyWorkouts);
    }
    final skeleton = options.first;
    final place = skeleton.places.contains(goals.place ?? TrainingPlace.gym)
        ? goals.place ?? TrainingPlace.gym
        : TrainingPlace.none;
    final readiness = CoachSignals.readinessFrom(history, now: now);
    final patterns = {
      for (final w in skeleton.workouts)
        for (final s in w.slots) s.pattern
    };
    final picks = shortlist.build(
        patterns: patterns,
        level: goals.level,
        place: place,
        readiness: readiness,
        preferences: preferences,
        avoid: avoidExercises,
        perPattern: 5);
    final ask = ai;
    if (ask != null) {
      try {
        final json = await ask(
          skeletonId: skeleton.id,
          goals: [
            for (final g in [goals.mainGoal, goals.secondGoal])
              if (g != null) g.name
          ],
          level: (goals.level ?? TrainingLevel.beginner).name,
          place: place.name,
          weeklyWorkouts: weeklyWorkouts,
          shortlist: {
            for (final e in picks.entries)
              e.key: [for (final p in e.value) p.id]
          },
          avoid: avoidExercises.toList(),
          name: name,
        );
        final plan = DripPlan.fromJson(json);
        if (plan != null &&
            plan.workouts.every((w) => w.exercises.isNotEmpty)) {
          return plan;
        }
      } on AiUnavailable {
        // Code fills it below.
      }
    }
    final filled = shortlist.fill(skeleton,
        level: goals.level,
        place: place,
        readiness: readiness,
        preferences: preferences,
        avoid: avoidExercises);
    final first = name?.trim().split(RegExp(r'\s+')).first;
    return DripPlan(
      skeletonId: skeleton.id,
      name: skeleton.name,
      reply: first == null || first.isEmpty
          ? 'Here’s a simple plan to start with.'
          : 'Here’s a simple plan to start with, $first.',
      days: skeleton.days,
      cardioNote: skeleton.cardioNote,
      byAi: false,
      workouts: [
        for (final (i, w) in filled.indexed)
          DripPlanWorkout(w.name, [
            for (final e in w.exercises)
              DripPlanExercise(
                id: e.id,
                pattern: e.pattern,
                sets: e.sets,
                repsLow: e.repsLow,
                repsHigh: e.repsHigh,
                restSeconds: e.restSeconds,
                minutes: e.minutes,
                lastSetPlus: skeleton.workouts[i].slots
                    .any((s) => s.pattern == e.pattern && s.lastSetPlus),
                alternatives: e.alternatives,
              )
          ])
      ],
    );
  }
}
