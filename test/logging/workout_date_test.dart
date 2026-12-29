import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/exercise_model.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/services/account_storage.dart';
import 'package:sweatmark/services/apple_health_service.dart';
import 'package:sweatmark/services/storage_service.dart';
import 'package:sweatmark/services/sync_service.dart';
import 'package:sweatmark/state/workout_notifier.dart';

import 'cardio_session_test.dart' show OfflineCloud;
import 'each_side_test.dart' show done;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final opened = DateTime(2026, 12, 26, 9);
  final back = DateTime(2026, 12, 29, 10);
  final press = Exercise(
      id: 'press', name: 'Press', muscleGroup: 'Chest', equipment: 'Barbell');
  late DateTime now;
  late StorageService storage;

  Future<WorkoutNotifier> open() async {
    final n = WorkoutNotifier(SyncService(OfflineCloud(), storage),
        storageService: storage)
      ..remind = ((_) async {})
      ..remindToEnd = ((_) async {})
      ..clock = () => now;
    await n.ready;
    return n;
  }

  setUp(() async {
    now = opened;
    final dir = await Directory.systemTemp.createTemp('workout-date-');
    storage = StorageService(
        account: AccountStorage('test', documentsDirectory: () async => dir));
  });

  Future<WorkoutLog> finish(WorkoutNotifier n) async {
    await n.finishWorkoutWithData(n.currentWorkout!, 2400, '', null);
    final saved = (await storage.getWorkouts()).single;
    expect(await storage.hasDraftWorkout(), isFalse);
    n.dispose();
    return saved;
  }

  Map<String, dynamic> draft(
          {required bool ticked, Map<String, dynamic> more = const {}}) =>
      {
        'workoutName': 'Push',
        'nameCustomized': true,
        'timestamp': opened.toIso8601String(),
        if (ticked) 'startTime': opened.toIso8601String(),
        if (ticked) 'lastActivity': opened.toIso8601String(),
        'exercises': [
          WorkoutExerciseLog(exerciseId: 'press', exerciseName: 'Press', sets: [
            done(60, 8).copyWith(isCompleted: ticked),
            done(60, 8).copyWith(isCompleted: false),
          ]).toJson()
        ],
        ...more,
      };

  test('opened one day, trained another: dated by the first set', () async {
    var n = await open();
    n.startWorkout();
    n.addExercise(press);
    await n.saveDraftWorkout();
    n.dispose();

    now = back;
    n = await open();
    await n.resumeOrStart();
    n.toggleSetCompletion('press', 0);
    now = now.add(const Duration(minutes: 40));
    n.toggleSetCompletion('press', 1);
    expect((await finish(n)).timestamp, back);
  });

  for (final ticked in [false, true]) {
    test('a draft from an older version picked up later, ticked: $ticked',
        () async {
      await storage.saveDraftWorkout(draft(ticked: ticked));
      now = back;
      final n = await open();
      await n.resumeOrStart();
      n.toggleSetCompletion('press', 1);
      expect((await finish(n)).timestamp, back);
    });
  }

  test('editing notes first does not hide the days away', () async {
    await storage.saveDraftWorkout(draft(ticked: true));
    now = back;
    final n = await open();
    await n.resumeOrStart();
    n.updateWorkoutNotes('back again');
    n.toggleSetCompletion('press', 1);
    expect((await finish(n)).timestamp, back);
  });

  test('only finishing a forgotten workout keeps the day it was trained',
      () async {
    await storage.saveDraftWorkout(draft(ticked: true));
    now = back;
    final n = await open();
    await n.resumeOrStart();
    n.updateWorkoutNotes('forgot to finish');
    n.toggleSetCompletion('press', 0); // unticking is not training
    expect((await finish(n)).timestamp, opened);
  });

  test('training past midnight stays on the day it started', () async {
    now = DateTime(2026, 12, 26, 23, 30);
    final start = now;
    final n = await open();
    n.startWorkout();
    n.addExercise(press);
    n.toggleSetCompletion('press', 0);
    now = DateTime(2026, 12, 27, 0, 45);
    n.toggleSetCompletion('press', 1);
    expect((await finish(n)).timestamp, start);
  });

  test('a second go later the same day keeps the first start', () async {
    final n = await open();
    n.startWorkout();
    n.addExercise(press);
    n.toggleSetCompletion('press', 0);
    now = opened.add(const Duration(hours: 9));
    n.toggleSetCompletion('press', 1);
    expect((await finish(n)).timestamp, opened);
  });

  test('cardio is dated by when its stopwatch started', () async {
    now = DateTime(2026, 12, 25, 20);
    final n = await open();
    n.startWorkout();
    n.addExercise(Exercise(
        id: 'run',
        name: 'Run',
        muscleGroup: 'Cardio',
        equipment: 'None',
        exerciseType: ExerciseType.cardio));
    now = opened;
    n.startCardio('run');
    now = back;
    n.stopCardio('run');
    n.updateCardio('run', (set) => set.durationSeconds = 1800);
    expect((await finish(n)).timestamp, opened);
  });

  test('finishing copies the saved workout to Apple Health once', () async {
    final copies = <(String?, WorkoutLog)>[];
    final n = await open();
    n.copyToHealth = (uid, workout) async => copies.add((uid, workout));
    n.startWorkout();
    n.addExercise(press);
    now = back;
    n.toggleSetCompletion('press', 0);
    expect(copies, isEmpty);
    await n.finishWorkoutWithData(n.currentWorkout!, 2400, '', 'test');
    expect(copies.single.$1, 'test');
    final copy = copies.single.$2;
    expect((copy.timestamp, copy.durationSeconds), (back, 2400));
    expect(copy.id, (await storage.getWorkouts()).single.id);
    n.dispose();
  });

  test('a Health copy never ends in the future', () {
    final workout = WorkoutLog(
        workoutName: 'Push',
        timestamp: back,
        durationSeconds: 3600,
        exercises: []);
    final later = back.add(const Duration(hours: 2));
    expect(AppleHealthService.workoutTimes(workout, later),
        (start: back, end: back.add(const Duration(hours: 1))));
    final soon = back.add(const Duration(minutes: 5));
    expect(AppleHealthService.workoutTimes(workout, soon),
        (start: soon.subtract(const Duration(hours: 1)), end: soon));
  });

  group('changing the date of a saved workout', () {
    Future<WorkoutNotifier> withSaved(List<DateTime> times) async {
      for (final at in times) {
        await storage.saveWorkout(WorkoutLog(
            workoutName: 'Push',
            timestamp: at,
            durationSeconds: 2400,
            notes: 'good',
            exercises: [
              WorkoutExerciseLog(
                  exerciseId: 'press',
                  exerciseName: 'Press',
                  sets: [done(60, 8)])
            ]));
      }
      now = back;
      return open();
    }

    test('moves it, keeps everything else and removes the old copy', () async {
      final other = DateTime(2026, 12, 27, 9);
      final n = await withSaved([opened, other]);
      final old = n.workoutHistory.last;
      final to = DateTime(2026, 12, 29, 9);
      final moved = await n.updateWorkoutDate(old, to);
      expect(moved.timestamp, to);
      expect(n.workoutHistory.map((w) => w.timestamp), [to, other]);
      final stored = await storage.getWorkouts();
      expect(stored.map((w) => w.timestamp), [to, other]);
      expect(
          (stored.first.notes, stored.first.durationSeconds), ('good', 2400));
      expect(stored.first.exercises.single.sets.single.weight, 60);

      final pending = await storage.pendingWorkouts();
      expect(pending[old.id]['delete'], isTrue);
      expect(pending[moved.id]['delete'], isFalse);
      final order = pending.keys.toList();
      expect(order.indexOf(moved.id), lessThan(order.indexOf(old.id)));

      // A cloud copy fetched before the change does not bring it back.
      await storage.mergeCloudWorkouts([old]);
      expect(await storage.getWorkouts(), hasLength(2));

      // And it can go back to where it was.
      await n.updateWorkoutDate(moved, opened);
      expect((await storage.getWorkouts()).map((w) => w.timestamp),
          [other, opened]);
      n.dispose();
    });

    test('never lands in the future or on top of another workout', () async {
      final other = DateTime(2026, 12, 27, 9);
      final n = await withSaved([opened, other]);
      final moved = await n.updateWorkoutDate(n.workoutHistory.last, other);
      expect(moved.timestamp, other.subtract(const Duration(milliseconds: 1)));
      expect(await storage.getWorkouts(), hasLength(2));
      final late =
          await n.updateWorkoutDate(moved, back.add(const Duration(hours: 5)));
      expect(late.timestamp, back);
      expect(await storage.getWorkouts(), hasLength(2));
      n.dispose();
    });
  });
}
