import 'dart:convert';

import 'package:flutter/services.dart';

import 'user_goals.dart';

/// One movement pattern (squat, row, …) and the exercises that can fill it.
class CoachPattern {
  final String name;
  final String label;

  /// One of the six big movements every plan is built around.
  final bool main;

  /// A small helper-muscle exercise: at most two per workout.
  final bool accessory;
  final List<String> muscles;

  /// (exercise id, lowest level it suits: 1 new, 2 some, 3 experienced),
  /// easiest or most common first.
  final List<(String, int)> options;

  const CoachPattern(
      {required this.name,
      required this.label,
      required this.main,
      required this.accessory,
      required this.muscles,
      required this.options});
}

class SkeletonSlot {
  final String pattern;
  final int sets;
  final int repsLow;
  final int repsHigh;
  final int restSeconds;
  final bool lastSetPlus;

  /// reps are minutes (cardio).
  final bool minutes;

  const SkeletonSlot(
      {required this.pattern,
      required this.sets,
      required this.repsLow,
      required this.repsHigh,
      required this.restSeconds,
      this.lastSetPlus = false,
      this.minutes = false});
}

class SkeletonWorkout {
  final String name;
  final List<SkeletonSlot> slots;
  const SkeletonWorkout(this.name, this.slots);
}

/// A proven plan shape Drip fills with exercises.
class PlanSkeleton {
  final String id;
  final String name;
  final Set<MainGoal> goals;
  final Set<TrainingLevel> levels;
  final Set<TrainingPlace> places;
  final int days;
  final int minDays;
  final bool rotate;
  final String? cardioNote;
  final List<SkeletonWorkout> workouts;

  const PlanSkeleton(
      {required this.id,
      required this.name,
      required this.goals,
      required this.levels,
      required this.places,
      required this.days,
      required this.minDays,
      required this.rotate,
      required this.cardioNote,
      required this.workouts});
}

/// assets/coach: movement patterns and plan skeletons, the same JSON the
/// AI workers use.
class CoachData {
  final Map<String, CoachPattern> patterns;

  /// Equipment names (as in the exercise library) allowed in each place.
  final Map<TrainingPlace, Set<String>> places;
  final List<PlanSkeleton> skeletons;

  const CoachData(
      {required this.patterns, required this.places, required this.skeletons});

  static CoachData? _cached;

  static Future<CoachData> load([AssetBundle? bundle]) async {
    if (_cached != null && bundle == null) return _cached!;
    final b = bundle ?? rootBundle;
    final data = parse(await b.loadString('assets/coach/patterns.json'),
        await b.loadString('assets/coach/skeletons.json'));
    if (bundle == null) _cached = data;
    return data;
  }

  static CoachData parse(String patternsJson, String skeletonsJson) {
    final p = jsonDecode(patternsJson) as Map<String, dynamic>;
    final s = jsonDecode(skeletonsJson) as Map<String, dynamic>;
    final patterns = <String, CoachPattern>{
      for (final e in (p['patterns'] as Map<String, dynamic>).entries)
        e.key: CoachPattern(
          name: e.key,
          label: e.value['label'] as String,
          main: e.value['main'] == true,
          accessory: e.value['accessory'] == true,
          muscles: [for (final m in e.value['muscles'] as List) '$m'],
          options: [
            for (final o in e.value['options'] as List)
              ('${o[0]}', (o[1] as num).toInt())
          ],
        )
    };
    final places = <TrainingPlace, Set<String>>{
      for (final e in (p['places'] as Map<String, dynamic>).entries)
        if (TrainingPlace.named(e.key) case final place?)
          place: {for (final x in e.value as List) '$x'}
    };
    final skeletons = [
      for (final k in s['skeletons'] as List)
        PlanSkeleton(
          id: k['id'] as String,
          name: k['name'] as String,
          goals: {
            for (final g in k['goals'] as List)
              if (MainGoal.named(g) case final goal?) goal
          },
          levels: {
            for (final l in k['levels'] as List)
              if (TrainingLevel.named(l) case final level?) level
          },
          places: {
            for (final x in k['places'] as List)
              if (TrainingPlace.named(x) case final place?) place
          },
          days: (k['days'] as num).toInt(),
          minDays: ((k['minDays'] ?? k['days']) as num).toInt(),
          rotate: k['rotate'] == true,
          cardioNote: k['cardioNote'] as String?,
          workouts: [
            for (final w in k['workouts'] as List)
              SkeletonWorkout(w['name'] as String, [
                for (final slot in w['slots'] as List)
                  SkeletonSlot(
                    pattern: slot['pattern'] as String,
                    sets: (slot['sets'] as num).toInt(),
                    repsLow: (slot['reps'][0] as num).toInt(),
                    repsHigh: (slot['reps'][1] as num).toInt(),
                    restSeconds: (slot['rest'] as num).toInt(),
                    lastSetPlus: slot['lastSetPlus'] == true,
                    minutes: slot['minutes'] == true,
                  )
              ])
          ],
        )
    ];
    return CoachData(patterns: patterns, places: places, skeletons: skeletons);
  }
}
