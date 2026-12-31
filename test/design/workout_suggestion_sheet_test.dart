import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sweatmark/data/exercise_catalog.dart';
import 'package:sweatmark/models/coach_data.dart';
import 'package:sweatmark/models/user_goals.dart';
import 'package:sweatmark/models/user_settings.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/services/coach_signals.dart';
import 'package:sweatmark/services/workout_suggester.dart';
import 'package:sweatmark/state/settings_notifier.dart';
import 'package:sweatmark/state/workout_notifier.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/workout_suggestion_sheet.dart';

const _capture = bool.fromEnvironment('CAPTURE_DESIGN');

class _Settings extends ChangeNotifier implements SettingsNotifier {
  @override
  final UserSettings userSettings = const UserSettings(
      goals: UserGoals(
          mainGoal: MainGoal.buildMuscle,
          level: TrainingLevel.some,
          place: TrainingPlace.gym));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Workouts extends ChangeNotifier implements WorkoutNotifier {
  @override
  final List<WorkoutLog> workoutHistory = [
    WorkoutLog(
        workoutName: 'Push',
        timestamp: DateTime.now().subtract(const Duration(days: 5)),
        durationSeconds: 3000,
        exercises: [
          WorkoutExerciseLog(exerciseId: 'a', muscleGroup: 'Chest', sets: [
            WorkoutSet(weight: 40, weightUnit: 'kg', reps: 8, isCompleted: true)
          ]),
          WorkoutExerciseLog(exerciseId: 'b', muscleGroup: 'Quadriceps', sets: [
            WorkoutSet(weight: 40, weightUnit: 'kg', reps: 8, isCompleted: true)
          ]),
        ]),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _shot = GlobalKey();

Future<void> _save(WidgetTester tester, String name) async {
  if (!_capture) return;
  await tester.runAsync(() async {
    final boundary =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('${Directory.systemTemp.path}/$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('vibe check, then a workout with reasons; swap teaches Drip',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final equipment = <String, String>{};
    await tester.runAsync(() async {
      for (final e in await ExerciseCatalog.load()) {
        equipment[e.id] = e.equipment;
      }
      if (_capture) {
        final font = FontLoader('General Sans');
        for (final style in ['Regular', 'Medium', 'Semibold', 'Bold']) {
          font.addFont(rootBundle
              .load('assets/fonts/general_sans/GeneralSans-$style.otf'));
        }
        await font.load();
        await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
            .load();
      }
    });
    final coach = CoachData.parse(
        File('assets/coach/patterns.json').readAsStringSync(),
        File('assets/coach/skeletons.json').readAsStringSync());
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsNotifier>.value(value: _Settings()),
        ChangeNotifierProvider<WorkoutNotifier>.value(value: _Workouts()),
      ],
      child: MaterialApp(
        theme: lightTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: Scaffold(
          backgroundColor: AppColors.referenceLavenderPanel,
          body: RepaintBoundary(
            key: _shot,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Material(
                color: AppColors.referenceLavenderPanel,
                child: WorkoutSuggestionSheet(
                    habit: const Habit(3, BodyArea.legs),
                    suggester: () async => WorkoutSuggester(coach, equipment)),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vibe-energy-low')));
    await tester.tap(find.byKey(const ValueKey('vibe-time-20')));
    ChoiceChip chip(String key) =>
        tester.widget<ChoiceChip>(find.byKey(ValueKey(key)));
    expect(chip('vibe-sore-none').selected, isTrue,
        reason: 'not sore by default');
    await tester.tap(find.byKey(const ValueKey('vibe-sore-legs')));
    await tester.pump();
    expect(chip('vibe-sore-none').selected, isFalse);
    await tester.tap(find.byKey(const ValueKey('vibe-sore-none')));
    await tester.pump();
    expect(chip('vibe-sore-legs').selected, isFalse, reason: 'Nothing clears');
    await tester.tap(find.byKey(const ValueKey('vibe-sore-chest')));
    await tester.tap(find.byKey(const ValueKey('vibe-habit-yes')));
    await tester.pumpAndSettle();
    await _save(tester, 'drip_vibe_check');

    await tester.tap(find.byKey(const ValueKey('vibe-go')));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Legs day'), findsOneWidget);
    expect(find.text('Low energy: lighter sets'), findsOneWidget);
    expect(find.text('20 minutes'), findsOneWidget);
    await _save(tester, 'drip_suggestion');

    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('suggest-row-0')),
        matching: find.byTooltip('Swap')));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final memory = jsonDecode(prefs.getString('drip_coach_local')!) as Map;
    expect((memory['scores'] as Map).values, containsAll([-1, 1]));
    expect((memory['weekly'] as Map).values.single, 1);
  });

  testWidgets('a long plan on a small phone scrolls instead of overflowing',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 568) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final equipment = <String, String>{};
    await tester.runAsync(() async {
      for (final e in await ExerciseCatalog.load()) {
        equipment[e.id] = e.equipment;
      }
    });
    final coach = CoachData.parse(
        File('assets/coach/patterns.json').readAsStringSync(),
        File('assets/coach/skeletons.json').readAsStringSync());
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsNotifier>.value(value: _Settings()),
        ChangeNotifierProvider<WorkoutNotifier>.value(value: _Workouts()),
      ],
      child: MaterialApp(
        theme: lightTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.3)),
            child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showWorkoutSuggestion(context,
                    suggester: () async => WorkoutSuggester(coach, equipment)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('vibe-go')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vibe-go')));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('suggest-name')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('suggest-not-today')));
    await tester.pumpAndSettle();
    expect(
        tester.getRect(find.byKey(const ValueKey('suggest-not-today'))).bottom,
        lessThanOrEqualTo(568));
  });
}
