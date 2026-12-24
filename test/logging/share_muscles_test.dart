import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/data/exercise_catalog.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/models/workout_result.dart';

/// A tester's workout whose share card had no muscles: started from a
/// routine, so no muscle was saved, and the exercise browser was never
/// opened, so its list was empty.
WorkoutLog _workout({String? muscle, bool ids = true}) => WorkoutLog(
        workoutName: 'I’m just a Girl',
        timestamp: DateTime(2026, 12, 22, 7),
        durationSeconds: 5760,
        exercises: [
          for (final (i, name) in const [
            'Cable Bar Lat Pulldown',
            'Cable Seated Row',
            'Dumbbell Lateral Raise',
          ].indexed)
            WorkoutExerciseLog(
                exerciseId: ids
                    ? ExerciseCatalog.find('', name: name)?.id ?? 'x$i'
                    : 'custom_$i',
                exerciseName: name,
                muscleGroup: muscle,
                sets: [
                  for (var set = 0; set < 3; set++)
                    WorkoutSet(
                        weight: 40,
                        weightUnit: 'kg',
                        reps: 8,
                        isCompleted: true)
                ]),
          WorkoutExerciseLog(
              exerciseId: 'walk',
              exerciseName: 'Incline Treadmill Walk',
              exerciseType: 'cardio',
              averageHeartRate: 158,
              sets: [WorkoutSet(durationSeconds: 1200, isCompleted: true)]),
        ]);

WorkoutResultData _result(WorkoutLog workout) => WorkoutResultData.fromWorkout(
    workout: workout,
    history: const [],
    records: const [],
    weightUnit: 'lb',
    distanceUnit: 'mi',
    weeklyGoals: const {});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ExerciseCatalog.load(bundle: rootBundle));

  for (final muscle in [null, '', 'General']) {
    test('muscles come from the full catalog when "$muscle" was saved', () {
      final data = _result(_workout(muscle: muscle));
      expect(data.primaryMuscles, containsAll(['Back', 'Shoulders']));
      expect(data.secondaryMuscles, isNotEmpty);
      expect(data.primaryMuscles, isNot(contains('Cardio')));
    });
  }

  test('an exercise under an unknown id is found by its name', () {
    expect(_result(_workout(ids: false)).primaryMuscles,
        containsAll(['Back', 'Shoulders']));
  });

  test('a saved muscle still wins', () {
    expect(_result(_workout(muscle: 'chest')).primaryMuscles, ['Chest']);
  });

  test('an exercise nobody knows shows no made-up muscle', () {
    expect(ExerciseCatalog.find('custom_1', name: 'My secret move'), isNull);
    expect(ExerciseCatalog.find('custom_1'), isNull);
  });
}
