import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/monthly_stats.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/models/workout_result.dart';

WorkoutSet _set(double kg, int reps, {bool warmup = false}) => WorkoutSet(
    weight: kg,
    weightUnit: 'kg',
    reps: reps,
    isCompleted: true,
    isWarmup: warmup);

WorkoutLog _workout(List<WorkoutExerciseLog> exercises) => WorkoutLog(
    workoutName: 'Push',
    timestamp: DateTime(2026, 12, 15, 7),
    durationSeconds: 1800,
    exercises: exercises);

final _bench = WorkoutExerciseLog(
    exerciseId: 'bench',
    exerciseName: 'Bench press',
    muscleGroup: 'chest',
    sets: [
      _set(40, 10, warmup: true),
      _set(60, 8, warmup: true),
      _set(80, 5),
      _set(80, 5),
      _set(80, 5),
    ]);

void main() {
  test('a warm-up is not a working set', () {
    expect(_set(40, 10, warmup: true).isWorkingSet, isFalse);
    expect(_set(80, 5).isWorkingSet, isTrue);
    expect(WorkoutSet(reps: 5).isWorkingSet, isFalse);
  });

  test('workout result counts only working sets and their volume', () {
    final result = WorkoutResultData.fromWorkout(
        workout: _workout([_bench]),
        history: const [],
        records: const [],
        weightUnit: 'kg',
        distanceUnit: 'km',
        weeklyGoals: const {});
    expect(result.completedSets, 3);
    expect(result.volumeLabel, '1,200 kg');
    expect(result.exercises.single.sets, 3);
  });

  test('an exercise with only warm-ups is not reported', () {
    final result = WorkoutResultData.fromWorkout(
        workout: _workout([
          _bench,
          WorkoutExerciseLog(
              exerciseId: 'row',
              exerciseName: 'Row',
              sets: [_set(30, 10, warmup: true)]),
        ]),
        history: const [],
        records: const [],
        weightUnit: 'kg',
        distanceUnit: 'km',
        weeklyGoals: const {});
    expect(result.completedSets, 3);
    expect(result.exercises.map((e) => e.exerciseId), ['bench']);
  });

  test('monthly stats count only working sets', () {
    final stats = MonthlyStats.calculate([
      _workout([_bench])
    ], DateTime(2026, 12), now: DateTime(2026, 12, 16));
    expect(stats.strengthSets, 3);
    expect(stats.volumeKg, 1200);
  });
}
