import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/exercise_model.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/models/workout_result.dart';
import 'package:sweatmark/screens/workout_share_screen.dart';
import 'package:sweatmark/theme/app_theme.dart';

WorkoutSet _lift(double kg, int reps) =>
    WorkoutSet(weight: kg, weightUnit: 'kg', reps: reps, isCompleted: true);

WorkoutExerciseLog _cardio(String id, String name,
        {int seconds = 0, double? km, int? bpm}) =>
    WorkoutExerciseLog(
        exerciseId: id,
        exerciseName: name,
        exerciseType: 'cardio',
        muscleGroup: 'cardio',
        averageHeartRate: bpm,
        sets: [
          WorkoutSet(
              durationSeconds: seconds,
              distance: km,
              distanceUnit: km == null ? null : 'km',
              isCompleted: true)
        ]);

WorkoutResultData _result(List<WorkoutExerciseLog> exercises) =>
    WorkoutResultData.fromWorkout(
      workout: WorkoutLog(
          workoutName: 'Push and run',
          timestamp: DateTime(2026, 12, 15, 7),
          durationSeconds: 3900,
          exercises: exercises),
      history: const [],
      records: const [],
      weightUnit: 'kg',
      distanceUnit: 'km',
      weeklyGoals: const {},
      catalog: {
        'bench': Exercise(
            id: 'bench',
            name: 'Barbell Bench Press',
            muscleGroup: 'chest',
            equipment: 'barbell',
            secondaryMuscles: ['triceps', 'shoulders']),
      },
    );

final _mixed = [
  WorkoutExerciseLog(
      exerciseId: 'bench',
      exerciseName: 'Barbell Bench Press',
      muscleGroup: 'chest',
      exerciseType: 'weightedStrength',
      sets: [_lift(80, 8), _lift(80, 7)]),
  WorkoutExerciseLog(
      exerciseId: 'ohp',
      exerciseName: 'Overhead Press',
      muscleGroup: 'shoulders',
      exerciseType: 'weightedStrength',
      sets: [_lift(40, 10)]),
  _cardio('treadmill', 'Treadmill Run', seconds: 1260, km: 3.4, bpm: 152),
  _cardio('rower', 'Rowing Machine', seconds: 600, km: 2, bpm: 140),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('General Sans');
    for (final style in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      fonts.addFont(
          rootBundle.load('assets/fonts/general_sans/GeneralSans-$style.otf'));
    }
    await fonts.load();
    final material = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await material.load();
  });

  test('cardio is added up across exercises', () {
    final cardio = _result(_mixed).cardio!;
    expect(cardio.activities, ['Treadmill Run', 'Rowing Machine']);
    expect(cardio.timeLabel, '31 min');
    expect(cardio.distanceLabel, '5.4 km');
    expect(cardio.averageHeartRate, 146);
    expect(_result(_mixed.take(2).toList()).cardio, isNull);
  });

  for (final (name, exercises) in [
    ('mixed', _mixed),
    ('cardio-only', _mixed.skip(2).toList()),
  ]) {
    testWidgets('share card shows the $name cardio block and muscle labels',
        (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
          theme: lightTheme,
          debugShowCheckedModeBanner: false,
          home: Scaffold(
              body: Center(
                  child: RepaintBoundary(
                      key: key,
                      child: WorkoutShareCard(
                          data: _result(exercises), displayName: null))))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Cardio'), findsOneWidget);
      expect(find.text('31 min'), findsOneWidget);
      expect(find.text('Primary muscles worked'),
          name == 'mixed' ? findsOneWidget : findsNothing);
      expect(find.text('Secondary muscles worked'),
          name == 'mixed' ? findsOneWidget : findsNothing);
      if (const bool.fromEnvironment('CAPTURE_DESIGN')) {
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 3);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('${Directory.systemTemp.path}/share-$name.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    });
  }
}
