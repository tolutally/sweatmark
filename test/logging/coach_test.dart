import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/coach_data.dart';
import 'package:sweatmark/models/user_goals.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/services/coach_signals.dart';
import 'package:sweatmark/services/exercise_shortlist.dart';

// Wednesday.
final now = DateTime(2026, 12, 30, 9);

WorkoutLog log(int daysAgo, List<String> muscles, {int sets = 3}) => WorkoutLog(
      workoutName: muscles.join('+'),
      timestamp: DateTime(now.year, now.month, now.day - daysAgo, 7),
      durationSeconds: 3000,
      exercises: [
        for (final m in muscles)
          WorkoutExerciseLog(exerciseId: 'x-$m', muscleGroup: m, sets: [
            for (var i = 0; i < sets; i++)
              WorkoutSet(
                  weight: 50, weightUnit: 'kg', reps: 8, isCompleted: true)
          ]),
      ],
    );

CoachData coach() => CoachData.parse(
    File('assets/coach/patterns.json').readAsStringSync(),
    File('assets/coach/skeletons.json').readAsStringSync());

Map<String, String> equipment() {
  final out = <String, String>{};
  for (final f in [
    'assets/exercises/catalog_v1.json',
    'assets/exercises/sweatmark_staples.json'
  ]) {
    final data = jsonDecode(File(f).readAsStringSync()) as Map;
    for (final e in data['exercises'] as List) {
      out['${e['id']}'] = '${e['equipment'] ?? ''}';
    }
  }
  return out;
}

void main() {
  group('when Drip asks', () {
    test('never on a training day, never twice a day', () {
      final s = CoachSignals(history: [
        log(0, ['Chest']),
        log(5, ['Legs'])
      ], weeklyGoal: 3, now: now);
      expect(s.ask(), isNull);
      final away = CoachSignals(history: [
        log(5, ['Chest'])
      ], weeklyGoal: 3, now: now);
      expect(away.ask(), AskReason.away);
      expect(
          away.ask(lastAsked: now.subtract(const Duration(hours: 2))), isNull);
    });

    test('a missed session counts from their usual rhythm', () {
      // Every other day, last one three days ago.
      final rhythm = [
        for (final d in [3, 5, 7, 9, 11]) log(d, ['Chest'])
      ];
      final s = CoachSignals(history: rhythm, weeklyGoal: 3, now: now);
      expect(s.usualGap, closeTo(2.17, 0.1));
      expect(s.ask(), AskReason.missed);
      // Yesterday: not missed yet.
      final fresh = CoachSignals(history: [
        log(1, ['Chest']),
        ...rhythm.skip(1)
      ], weeklyGoal: 3, now: now);
      expect(fresh.ask(), isNull);
    });

    test('"Not today" holds until the next missed session', () {
      final s = CoachSignals(history: [
        log(6, ['Back'])
      ], weeklyGoal: 3, now: now);
      expect(
          s.ask(lastNotToday: now.subtract(const Duration(days: 1))), isNull);
      expect(s.ask(lastNotToday: now.subtract(const Duration(days: 4))),
          AskReason.away);
    });

    test('no history, no ask', () {
      expect(CoachSignals(history: const [], weeklyGoal: 3, now: now).ask(),
          isNull);
    });
  });

  group('patterns', () {
    test('only recurring gaps become nudges, after three weeks', () {
      // Upper body only for the last two full weeks; legs before that.
      final history = [
        for (final d in [2, 4, 9, 11, 13, 16, 18, 20])
          log(d, ['Chest', 'Lats']),
        log(23, ['Quadriceps']),
        log(26, ['Quadriceps']),
      ];
      final nudges =
          CoachSignals(history: history, weeklyGoal: 3, now: now).recurring();
      expect(nudges.map((n) => n.key), contains('area:legs'));
      expect(nudges.map((n) => n.key), isNot(contains('area:chest')));
      expect(nudges.firstWhere((n) => n.key == 'area:legs').text,
          contains('Legs haven’t had a turn in two weeks'));

      // A single skipped week is never named.
      final once = [
        ...history,
        log(14, ['Quadriceps']),
      ];
      expect(
          CoachSignals(history: once, weeklyGoal: 3, now: now)
              .recurring()
              .map((n) => n.key),
          isNot(contains('area:legs')));

      // Too new to judge.
      expect(
          CoachSignals(
                  history: history.take(3).toList(), weeklyGoal: 3, now: now)
              .recurring(),
          isEmpty);
    });

    test('missing the weekly goal two weeks running is named', () {
      final history = [
        log(9, ['Chest']),
        log(16, ['Back']),
        log(23, ['Legs']),
        log(25, ['Chest']),
        log(27, ['Back']),
      ];
      final keys = CoachSignals(history: history, weeklyGoal: 3, now: now)
          .recurring()
          .map((n) => n.key);
      expect(keys, contains('weekly'));
    });

    test('weekday habits need three of the last six same weekdays', () {
      final wednesdays =
          [7, 14, 21].map((d) => log(d, ['Quadriceps', 'Glutes']));
      final habit = CoachSignals(history: [
        ...wednesdays,
        log(3, ['Chest'])
      ], weeklyGoal: 3, now: now)
          .habitToday();
      expect(habit?.area, BodyArea.legs);
      expect(
          CoachSignals(
                  history: wednesdays.take(2).toList(), weeklyGoal: 3, now: now)
              .habitToday(),
          isNull);
    });

    test('sets, days since and readiness per area; summary for the AI', () {
      final s = CoachSignals(
          history: [
            log(1, ['Chest', 'Triceps']),
            log(3, ['Lats'])
          ],
          weeklyGoal: 3,
          now: now,
          readiness: const {'Chest': 55, 'Triceps': 70, 'Lats': 90});
      expect(s.setsByArea()[BodyArea.chest], 3);
      expect(s.daysSinceArea()[BodyArea.back], 3);
      expect(s.daysSinceArea()[BodyArea.legs], isNull);
      expect(s.areaReadiness()[BodyArea.chest], 55);
      final summary = s.recentSummary();
      expect(summary.first['daysAgo'], 1);
      expect((summary.first['exercises'] as List).first,
          {'id': 'x-Chest', 'muscle': 'Chest', 'sets': 3, 'best': '50 kg x 8'});
    });

    test('warm-ups and test workouts do not count', () {
      final warm = WorkoutLog(
          workoutName: 'w',
          timestamp: DateTime(2026, 12, 29, 18),
          durationSeconds: 60,
          exercises: [
            WorkoutExerciseLog(
                exerciseId: 'a',
                muscleGroup: 'Chest',
                sets: [WorkoutSet(reps: 8, isCompleted: true, isWarmup: true)])
          ]);
      final s = CoachSignals(history: [warm], weeklyGoal: 3, now: now);
      expect(s.setsByArea()[BodyArea.chest], 0);
    });
  });

  group('shortlist', () {
    late CoachData data;
    late ExerciseShortlist list;
    setUpAll(() {
      data = coach();
      list = ExerciseShortlist(data, equipment());
    });

    test('equipment is a hard filter and level caps the options', () {
      final none = list.build(
          patterns: ['squat', 'horizontalPush'],
          level: TrainingLevel.beginner,
          place: TrainingPlace.none);
      for (final p in none.values.expand((x) => x)) {
        expect(equipment()[p.id], 'Body weight', reason: p.id);
      }
      expect(none['horizontalPush']!.map((p) => p.id),
          isNot(contains('gg:pectorals/chest-dip')));
      final pro = list.build(
          patterns: ['horizontalPush'],
          level: TrainingLevel.experienced,
          place: TrainingPlace.none);
      expect(pro['horizontalPush']!.map((p) => p.id),
          contains('gg:pectorals/chest-dip'));
    });

    test('with kit, the big lifts are loaded; push-ups stay as swaps', () {
      final gym = list.build(
          patterns: ['horizontalPush', 'horizontalPull'],
          level: TrainingLevel.some,
          place: TrainingPlace.gym);
      expect(
          equipment()[gym['horizontalPush']!.first.id], isNot('Body weight'));
      expect(gym['horizontalPush']!.map((p) => p.id),
          contains('gg:pectorals/incline-push-up'));
      final home = list.build(
          patterns: ['horizontalPush'],
          level: TrainingLevel.beginner,
          place: TrainingPlace.homeSome);
      expect(equipment()[home['horizontalPush']!.first.id], 'Dumbbell');
    });

    test('tired or sore muscles drop down but stay available', () {
      final fresh = list.build(
          patterns: ['squat', 'horizontalPull'],
          level: TrainingLevel.some,
          place: TrainingPlace.gym);
      final sore = list.build(
          patterns: ['squat', 'horizontalPull'],
          level: TrainingLevel.some,
          place: TrainingPlace.gym,
          sore: {'Quadriceps'});
      expect(sore['squat'], isNotEmpty);
      expect(sore['squat']!.first.tired, isTrue);
      expect(sore['squat']!.first.score, lessThan(fresh['squat']!.first.score));
      expect(sore['horizontalPull']!.first.tired, isFalse);
    });

    test('swaps, skips and "never" change the order', () {
      final base = list.build(
          patterns: ['squat'],
          level: TrainingLevel.beginner,
          place: TrainingPlace.gym);
      final top = base['squat']!.first.id;
      final after = list.build(
          patterns: ['squat'],
          level: TrainingLevel.beginner,
          place: TrainingPlace.gym,
          preferences: ExercisePreferences(score: {top: -3}));
      expect(after['squat']!.first.id, isNot(top));
      final never = list.build(
          patterns: ['squat'],
          level: TrainingLevel.beginner,
          place: TrainingPlace.gym,
          preferences: ExercisePreferences(never: {top}));
      expect(never['squat']!.map((p) => p.id), isNot(contains(top)));
    });
  });

  group('skeletons', () {
    late ExerciseShortlist list;
    setUpAll(() => list = ExerciseShortlist(coach(), equipment()));

    test('picks by goal, level, place and days a week', () {
      String best(UserGoals g, int days) =>
          list.skeletonsFor(g, weeklyWorkouts: days).first.id;
      expect(
          best(
              const UserGoals(
                  mainGoal: MainGoal.getStronger,
                  level: TrainingLevel.beginner,
                  place: TrainingPlace.gym),
              3),
          'strength3Gym');
      expect(
          best(
              const UserGoals(
                  mainGoal: MainGoal.buildMuscle,
                  level: TrainingLevel.beginner,
                  place: TrainingPlace.none),
              3),
          'bodyweight3');
      expect(
          best(
              const UserGoals(
                  mainGoal: MainGoal.buildMuscle,
                  level: TrainingLevel.some,
                  place: TrainingPlace.gym),
              4),
          'upperLower4Muscle');
      expect(
          best(
              const UserGoals(
                  mainGoal: MainGoal.buildMuscle,
                  level: TrainingLevel.experienced,
                  place: TrainingPlace.gym),
              6),
          'pushPullLegs');
      expect(best(const UserGoals(mainGoal: MainGoal.loseFat), 2), 'fullBody2');
      // Nothing answered yet still gives a sensible start.
      expect(
          list.skeletonsFor(const UserGoals(), weeklyWorkouts: 3), isNotEmpty);
    });

    test('"Show me another" moves to the next one', () {
      const g = UserGoals(
          mainGoal: MainGoal.buildMuscle,
          level: TrainingLevel.beginner,
          place: TrainingPlace.gym);
      final first = list.skeletonsFor(g, weeklyWorkouts: 3).first.id;
      final next =
          list.skeletonsFor(g, weeklyWorkouts: 3, avoid: {first}).first.id;
      expect(next, isNot(first));
    });

    test('a code-filled plan has every slot, no repeats, and swaps', () {
      for (final place in TrainingPlace.values) {
        const goals = UserGoals(mainGoal: MainGoal.buildMuscle);
        final skeleton = list
            .skeletonsFor(goals.copyWith(place: place), weeklyWorkouts: 3)
            .first;
        final plan =
            list.fill(skeleton, level: TrainingLevel.beginner, place: place);
        expect(plan.length, skeleton.workouts.length);
        for (final (i, w) in plan.indexed) {
          expect(w.exercises.length, skeleton.workouts[i].slots.length,
              reason: '${skeleton.id} ${w.name} at $place');
          final ids = w.exercises.map((e) => e.id).toList();
          expect(ids.toSet().length, ids.length);
          for (final e in w.exercises) {
            expect(e.sets, lessThanOrEqualTo(2), reason: 'beginners do 2');
          }
        }
      }
    });
  });
}
