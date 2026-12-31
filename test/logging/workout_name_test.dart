import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/services/account_storage.dart';
import 'package:sweatmark/services/storage_service.dart';
import 'package:sweatmark/services/sync_service.dart';
import 'package:sweatmark/state/workout_notifier.dart';
import 'cardio_session_test.dart' show OfflineCloud;
import 'each_side_test.dart' show done, lift, workout;
import 'package:sweatmark/models/workout_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(WorkoutNotifier, StorageService)> setup(String tag,
      {int saved = 0}) async {
    final dir = await Directory.systemTemp.createTemp(tag);
    final storage = StorageService(
        account: AccountStorage('test', documentsDirectory: () async => dir));
    for (var i = 0; i < saved; i++) {
      await storage.saveWorkout(workout(DateTime(2026, 11, 1 + i), [
        WorkoutExerciseLog(
            exerciseId: 'bench',
            exerciseName: 'Bench Press',
            sets: [done(60, 8)])
      ]));
    }
    final n = WorkoutNotifier(SyncService(OfflineCloud(), storage),
        storageService: storage)
      ..remind = (_) async {};
    await n.ready;
    return (n, storage);
  }

  test('an unnamed workout is numbered after the saved ones', () async {
    final (n, _) = await setup('name-', saved: 23);
    n.startWorkout();
    expect(n.workoutName, 'Workout 24');
    expect(n.hasCustomName, isFalse);
    n.updateWorkoutName('  Leg day ');
    expect(n.workoutName, 'Leg day');
    expect(n.hasCustomName, isTrue);
    n.resetWorkout();
    n.dispose();
  });

  test('a routine name counts as chosen', () async {
    final (n, _) = await setup('name-');
    n.startWorkout(workoutName: 'Push A');
    expect(n.workoutName, 'Push A');
    expect(n.hasCustomName, isTrue);
    n.resetWorkout();
    n.dispose();
  });

  test('a saved draft keeps whether it was named', () async {
    final (n, storage) = await setup('name-', saved: 2);
    n.startWorkout();
    n.addExercise(lift('db-row', 'Dumbbell One Arm Row', 'Dumbbell'));
    await n.saveDraftWorkout();
    n.dispose();

    final again = WorkoutNotifier(SyncService(OfflineCloud(), storage),
        storageService: storage)
      ..remind = (_) async {};
    await again.resumeOrStart();
    expect(again.hasCustomName, isFalse);
    expect(again.workoutName, 'Workout 3');
    again.resetWorkout();
    again.dispose();
  });

  test('an old draft still called "My Workout 1" gets a number', () async {
    final (n, storage) = await setup('name-', saved: 4);
    n.dispose();
    await storage.saveDraftWorkout({
      'workoutName': 'My Workout 1',
      'timestamp': DateTime(2026, 12, 1).toIso8601String(),
      'exercises': <Object>[],
    });
    final again = WorkoutNotifier(SyncService(OfflineCloud(), storage),
        storageService: storage)
      ..remind = (_) async {};
    await again.resumeOrStart();
    expect(again.workoutName, 'Workout 5');
    expect(again.hasCustomName, isFalse);
    again.resetWorkout();
    again.dispose();
  });
}
