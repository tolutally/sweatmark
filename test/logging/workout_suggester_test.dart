import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sweatmark/ai/ai_workers.dart';
import 'package:sweatmark/models/coach_data.dart';
import 'package:sweatmark/models/user_goals.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/services/coach_signals.dart';
import 'package:sweatmark/services/workout_suggester.dart';

final now = DateTime(2026, 12, 30, 9);

WorkoutLog log(int daysAgo, List<String> muscles) => WorkoutLog(
      workoutName: muscles.join('+'),
      timestamp: DateTime(now.year, now.month, now.day - daysAgo, 7),
      durationSeconds: 3000,
      exercises: [
        for (final m in muscles)
          WorkoutExerciseLog(exerciseId: 'x-$m', muscleGroup: m, sets: [
            for (var i = 0; i < 3; i++)
              WorkoutSet(
                  weight: 40, weightUnit: 'kg', reps: 10, isCompleted: true)
          ]),
      ],
    );

Map<String, String> equipment() {
  final out = <String, String>{};
  for (final f in [
    'assets/exercises/catalog_v1.json',
    'assets/exercises/sweatmark_staples.json'
  ]) {
    for (final e in (jsonDecode(File(f).readAsStringSync()) as Map)['exercises']
        as List) {
      out['${e['id']}'] = '${e['equipment'] ?? ''}';
    }
  }
  return out;
}

void main() {
  late WorkoutSuggester suggester;
  setUpAll(() {
    final coach = CoachData.parse(
        File('assets/coach/patterns.json').readAsStringSync(),
        File('assets/coach/skeletons.json').readAsStringSync());
    suggester = WorkoutSuggester(coach, equipment(),
        ai: (_) async => throw const AiUnavailable('down'));
  });

  const goals = UserGoals(
      mainGoal: MainGoal.buildMuscle,
      level: TrainingLevel.some,
      place: TrainingPlace.gym);

  test('without AI, legs come up when they are rested and due', () async {
    final signals = signalsFor([
      log(1, ['Chest', 'Triceps']),
      log(3, ['Lats', 'Biceps']),
      log(6, ['Quadriceps'])
    ], weeklyGoal: 3, now: now);
    final s = await suggester.suggest(
        goals: goals,
        signals: signals,
        vibe: const VibeCheck(minutes: 40),
        name: 'Toni M');
    expect(s.byAi, isFalse);
    expect(s.name, 'Legs day');
    expect(s.reply, 'Legs haven’t had a turn in 6 days, Toni.');
    expect(s.reasons, contains('Legs rested 6 days'));
    expect(s.exercises.length, inInclusiveRange(3, 6));
    expect(s.minutes, lessThanOrEqualTo(50));
    expect(s.exercises.map((e) => e.id).toSet().length, s.exercises.length);
  });

  test('time and energy decide the size; sore areas are left out', () async {
    final signals = signalsFor([
      log(6, ['Quadriceps'])
    ], weeklyGoal: 3, now: now);
    final short = await suggester.suggest(
        goals: goals,
        signals: signals,
        vibe: const VibeCheck(
            minutes: 20, energy: Energy.low, sore: {BodyArea.legs}));
    expect(short.name, isNot('Legs day'));
    expect(short.exercises.length, 3);
    expect(short.exercises.every((e) => e.sets == 2), isTrue);
    expect(short.reasons, contains('Low energy: lighter sets'));
    final long = await suggester.suggest(
        goals: goals, signals: signals, vibe: const VibeCheck(minutes: 60));
    expect(long.exercises.length, greaterThan(short.exercises.length));
  });

  test('the habit question can aim the day', () async {
    final signals = signalsFor([
      log(2, ['Chest'])
    ], weeklyGoal: 3, now: now);
    final s = await suggester.suggest(
        goals: goals,
        signals: signals,
        vibe: const VibeCheck(focus: BodyArea.back));
    expect(s.name, 'Back day');
  });

  test('an AI answer is used as it comes', () async {
    final coach = CoachData.parse(
        File('assets/coach/patterns.json').readAsStringSync(),
        File('assets/coach/skeletons.json').readAsStringSync());
    late Map<String, dynamic> sent;
    final ai = WorkoutSuggester(coach, equipment(), ai: (input) async {
      sent = input;
      final squat = (input['shortlist'] as Map)['squat'] as List;
      return {
        'name': 'Fresh legs',
        'reply': 'Legs are rested.',
        'reasons': ['Legs rested 6 days'],
        'minutes': 30,
        'source': 'ai',
        'exercises': [
          for (final id in squat.take(2))
            {
              'id': id,
              'sets': 3,
              'repsLow': 8,
              'repsHigh': 12,
              'rest': 90,
              'why': 'Due'
            }
        ],
      };
    });
    final s = await ai.suggest(
        goals: goals,
        signals: signalsFor([
          log(6, ['Quadriceps'])
        ], weeklyGoal: 3, now: now),
        vibe: const VibeCheck(sore: {BodyArea.chest}),
        pattern: 'Legs keep getting skipped');
    expect(s.byAi, isTrue);
    expect(s.name, 'Fresh legs');
    expect(sent['sore'], ['chest']);
    expect(sent['pattern'], 'Legs keep getting skipped');
    expect((sent['readiness'] as Map)['legs'], isA<int>());
    expect((sent['recent'] as List).first['muscles'], ['Quadriceps']);
  });

  test('Drip remembers swaps, "Not today", nudges and the weekly count',
      () async {
    SharedPreferences.setMockInitialValues({});
    var m = const CoachMemory();
    m = m.swapped('a', 'b').swapped('a', 'c').counted(now).counted(now);
    m = m.copyWith(lastNotToday: now, nudged: {'area:legs': now});
    await m.save('u1');
    final back = await CoachMemory.load('u1');
    expect(back.scores, {'a': -2, 'b': 1, 'c': 1});
    expect(back.suggestionsThisWeek(now), 2);
    expect(back.lastNotToday, now);
    expect(
        back.canNudge('area:legs', now.add(const Duration(days: 3))), isFalse);
    expect(
        back.canNudge('area:legs', now.add(const Duration(days: 7))), isTrue);
    expect(Entitlements.canSuggest(back.counted(now), now), isTrue,
        reason: 'everyone is unlimited in the beta');
    expect((await CoachMemory.load('someone-else')).scores, isEmpty);
  });

  test('a long gap reads as "a while", not a count of days', () async {
    final s = await suggester.suggest(
        goals: goals,
        signals: signalsFor([
          log(1, ['Chest']),
          log(40, ['Quadriceps'])
        ], weeklyGoal: 3, now: now),
        vibe: const VibeCheck());
    expect(s.reply, 'Legs haven’t had a turn in a while.');
    expect(s.reasons, contains('Legs due'));
  });
}
