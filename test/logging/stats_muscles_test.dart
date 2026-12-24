import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/data/exercise_catalog.dart';
import 'package:sweatmark/models/monthly_stats.dart';
import 'package:sweatmark/models/workout_model.dart';

WorkoutExerciseLog _log(String name, {String? muscle, String? type}) =>
    WorkoutExerciseLog(
        exerciseId: 'old_$name',
        exerciseName: name,
        muscleGroup: muscle,
        exerciseType: type,
        sets: [WorkoutSet(reps: 8, durationSeconds: 60, isCompleted: true)]);

MonthlyStats _stats(List<WorkoutExerciseLog> exercises) =>
    MonthlyStats.calculate([
      WorkoutLog(
          workoutName: 'Routine',
          timestamp: DateTime(2026, 12, 22, 7),
          durationSeconds: 600,
          exercises: exercises)
    ], DateTime(2026, 12), now: DateTime(2026, 12, 23));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ExerciseCatalog.load(bundle: rootBundle));

  // No catalog is passed: Browse was never opened.
  for (final saved in [null, '', 'General']) {
    test('stats know the muscle when "$saved" was saved', () {
      final stats = _stats([
        _log('Cable Bar Lat Pulldown', muscle: saved),
        _log('Dumbbell Lateral Raise', muscle: saved),
      ]);
      expect(stats.muscleSets, {'Back': 1, 'Shoulders': 1});
      expect(stats.strengthSets, 2);
    });
  }

  test('cardio saved without its type still counts as cardio', () {
    final stats = _stats([_log('Incline Treadmill Walk', muscle: '')]);
    expect(stats.cardioSessions, 1);
    expect(stats.cardioSeconds, 60);
    expect(stats.strengthSets, 0);
    expect(stats.muscleSets, isEmpty);
  });

  test('saved details win, and unknown exercises stay unspecified', () {
    expect(_stats([_log('Dumbbell Lateral Raise', muscle: 'chest')]).muscleSets,
        {'Chest': 1});
    expect(_stats([_log('My secret move', muscle: '')]).muscleSets,
        {'Unspecified': 1});
    expect(
        _stats([
          _log('Incline Treadmill Walk', muscle: 'legs', type: 'bodyweightReps')
        ]).cardioSessions,
        0);
  });
}
