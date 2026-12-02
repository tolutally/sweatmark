import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/screens/active_workout_screen.dart';
import 'package:sweatmark/widgets/keyboard_done_bar.dart';
import 'package:sweatmark/state/settings_notifier.dart';
import 'package:sweatmark/state/workout_notifier.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/personal_records.dart';
import 'design_preview_test.dart' show DesignWorkouts, DesignSettings;

const _longExerciseName =
    'Alternating Incline Dumbbell Bench Press with Neutral Grip';

class _NarrowWorkouts extends DesignWorkouts {
  bool collapsed;
  _NarrowWorkouts(
      {this.collapsed = false,
      bool longName = false,
      bool eachSide = false,
      bool emptyReps = false})
      : super(active: true) {
    if (emptyReps) {
      for (final set in workout.exercises.single.sets) {
        set.reps = null;
        set.isCompleted = false;
      }
    }
    if (eachSide) {
      workout.exercises.single.eachSide = true;
      workout.exercises.single.sets.first
        ..weightRight = 15
        ..repsRight = 7;
    }
    if (longName) {
      final exercise = workout.exercises.single;
      workout.exercises[0] = WorkoutExerciseLog(
        exerciseId: exercise.exerciseId,
        exerciseName: _longExerciseName,
        muscleGroup: exercise.muscleGroup,
        equipment: exercise.equipment,
        exerciseType: exercise.exerciseType,
        sets: exercise.sets,
      );
    }
  }
  @override
  bool isExerciseCollapsed(String id) => collapsed;
  @override
  void toggleExerciseCollapsed(String id) {
    collapsed = !collapsed;
    notifyListeners();
  }

  int completions = 0;
  @override
  void toggleSetCompletion(String exerciseId, int setIndex) {
    completions++;
    notifyListeners();
  }
}

/// A dead hang: a hold logged by time.
class _HoldWorkouts extends _NarrowWorkouts {
  final times = <int?>[];
  _HoldWorkouts() {
    final exercise = workout.exercises.single;
    workout.exercises[0] = WorkoutExerciseLog(
      exerciseId: 'sm:dead-hang',
      exerciseName: 'Dead Hang',
      muscleGroup: 'Forearms',
      equipment: 'Body weight',
      exerciseType: 'timedHold',
      sets: [
        for (final _ in exercise.sets) WorkoutSet(),
      ],
    );
  }

  @override
  void updateSet(String exerciseId, int setIndex,
      {double? weight,
      String? weightUnit,
      bool clearWeight = false,
      bool clearReps = false,
      bool clearDuration = false,
      int? reps,
      int? durationSeconds,
      double? distance,
      String? distanceUnit,
      double? speed,
      double? incline,
      int? resistance}) {
    times.add(clearDuration ? null : durationSeconds);
    final set = workout.exercises.single.sets[setIndex];
    set.durationSeconds = clearDuration ? null : durationSeconds;
    notifyListeners();
  }
}

class _RestSettings extends DesignSettings {
  bool resting = true;
  bool paused = false;
  int seconds = 90;
  @override
  bool get isResting => resting;
  @override
  bool get isPaused => paused;
  @override
  int get currentRestSeconds => seconds;
  @override
  String formatRestTime(int value) =>
      '${value ~/ 60}:${(value % 60).toString().padLeft(2, '0')}';
  @override
  void adjustRestTime(int delta) {
    seconds += delta;
    notifyListeners();
  }

  @override
  void pauseRestTimer() {
    paused = true;
    notifyListeners();
  }

  @override
  void resumeRestTimer() {
    paused = false;
    notifyListeners();
  }

  @override
  void stopRestTimer() {
    resting = false;
    notifyListeners();
  }
}

class _CountingRest extends DesignSettings {
  int starts = 0;
  @override
  void startRestTimer({int? customDuration}) => starts++;
}

Future<void> _pumpWorkout(WidgetTester tester,
    {required bool dark,
    _NarrowWorkouts? workouts,
    DesignSettings? settings}) async {
  tester.view.physicalSize = const Size(320, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<WorkoutNotifier>(
          create: (_) => workouts ?? _NarrowWorkouts()),
      ChangeNotifierProvider<SettingsNotifier>(
          create: (_) => settings ?? DesignSettings()),
    ],
    child: MaterialApp(
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: KeyboardDoneBar(child: child!)),
      home: const ActiveWorkoutScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  setUpAll(() async {
    await Firebase.initializeApp();
    final fonts = FontLoader('General Sans');
    for (final style in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      fonts.addFont(
          rootBundle.load('assets/fonts/general_sans/GeneralSans-$style.otf'));
    }
    await fonts.load();
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    testWidgets('active logging fits 320px at 1.5 text scale in $mode',
        (tester) async {
      await _pumpWorkout(tester, dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Finish & save'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(6));
      for (final check in tester.widgetList<IconButton>(find.byWidgetPredicate(
          (w) =>
              w is IconButton &&
              (w.tooltip == 'Complete set' ||
                  w.tooltip == 'Mark set incomplete')))) {
        expect(check.onPressed, isNotNull);
      }
    });

    testWidgets('logging remains usable above the keyboard in $mode',
        (tester) async {
      await _pumpWorkout(tester, dark: dark);
      await tester.tap(find.byType(TextField).first);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getBottomRight(find.byType(TextField).first).dy,
          lessThanOrEqualTo(460));
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets(
        'the keyboard closes with Done, a completed set or a scroll in $mode',
        (tester) async {
      await _pumpWorkout(tester, dark: dark);
      Future<void> openKeyboard() async {
        await tester.tap(find.byType(TextField).first);
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
      }

      addTearDown(tester.view.resetViewInsets);
      await openKeyboard();
      final done = find.byKey(const ValueKey('keyboard-done'));
      expect(done, findsOneWidget, reason: 'number pads have no return key');
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);

      await openKeyboard();
      await tester.tap(find
          .byWidgetPredicate((w) =>
              w is IconButton &&
              (w.tooltip == 'Complete set' ||
                  w.tooltip == 'Mark set incomplete'))
          .first);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);

      await openKeyboard();
      await tester.drag(find.byType(ListView).first, const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rest starts after every set, the last one too, in $mode',
        (tester) async {
      final settings = _CountingRest();
      await _pumpWorkout(tester, dark: dark, settings: settings);
      final complete = find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Complete set');
      final last = complete.last;
      await tester.scrollUntilVisible(last, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(settings.starts, 1, reason: 'the last set gets a rest too');
      await tester.tap(complete.first);
      await tester.pumpAndSettle();
      expect(settings.starts, 2);
    });

    testWidgets('two-sided exercises offer no each side in $mode',
        (tester) async {
      await _pumpWorkout(tester, dark: dark);
      expect(find.text('Each side'), findsNothing);
      expect(find.text('Whole set'), findsNothing);
    });

    testWidgets(
        'each side has left and right weight and reps at 320px in $mode',
        (tester) async {
      final workouts = _NarrowWorkouts(eachSide: true);
      await _pumpWorkout(tester, dark: dark, workouts: workouts);
      expect(tester.takeException(), isNull);
      expect(find.text('Each side'), findsOneWidget);
      final sets = workouts.workout.exercises.single.sets.length;
      expect(find.text('L'), findsNWidgets(sets));
      expect(find.text('R'), findsNWidgets(sets));
      expect(find.byKey(const ValueKey('right-weight')), findsNWidgets(sets));
      expect(find.byKey(const ValueKey('right-reps')), findsNWidgets(sets));
      // Set 1's right side was logged differently.
      final first = tester
          .widget<TextField>(find.byKey(const ValueKey('right-weight')).first);
      expect(first.controller!.text, '15.0');
    });

    testWidgets('a set without reps opens reps instead of completing in $mode',
        (tester) async {
      final workouts = _NarrowWorkouts(emptyReps: true);
      final settings = _CountingRest();
      await _pumpWorkout(tester,
          dark: dark, workouts: workouts, settings: settings);
      expect(find.text('10'), findsNothing,
          reason: 'empty boxes must not look like logged reps');
      await tester.tap(find
          .byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Complete set')
          .first);
      await tester.pumpAndSettle();
      expect(workouts.completions, 0);
      expect(settings.starts, 0);
      expect(tester.testTextInput.isVisible, isTrue,
          reason: 'the reps box opens');
    });

    testWidgets('a dead hang logs its time, typed or timed, in $mode',
        (tester) async {
      final workouts = _HoldWorkouts();
      final settings = _CountingRest();
      await _pumpWorkout(tester,
          dark: dark, workouts: workouts, settings: settings);
      expect(find.byKey(const ValueKey('hold-timer')), findsWidgets,
          reason: 'each hold has a timer');
      // No time yet: completing opens the time instead of saving nothing.
      await tester.tap(find
          .byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Complete set')
          .first);
      await tester.pumpAndSettle();
      expect(workouts.completions, 0);
      expect(tester.testTextInput.isVisible, isTrue);
      // "45" on the number pad is 45 seconds.
      await tester.enterText(
          find.byKey(const ValueKey('hold-time-field')).first, '45');
      expect(workouts.times.last, 45);
      expect(workouts.workout.exercises.single.sets.first.durationSeconds, 45);
      expect(tester.takeException(), isNull);
    });

    testWidgets('one tap anywhere in a set cell opens it in $mode',
        (tester) async {
      await _pumpWorkout(tester, dark: dark);
      final field = find.byType(TextField).first;
      // Beside the digits, not on them.
      await tester.tapAt(tester.getCenter(field) + const Offset(30, 0));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      final controller = tester.widget<TextField>(field).controller!;
      expect(controller.selection.start, 0);
      expect(controller.selection.end, controller.text.length,
          reason: 'typing replaces the value');
    });

    testWidgets('Add Exercise sits after the exercises in $mode',
        (tester) async {
      await _pumpWorkout(tester, dark: dark);
      final add = find.text('Add Exercise');
      await tester.scrollUntilVisible(add, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      final lastField = find.byType(TextField).last;
      expect(tester.getTopLeft(add).dy,
          greaterThan(tester.getTopLeft(lastField).dy),
          reason: 'below the last set, not above the first exercise');
      expect(tester.takeException(), isNull);
    });

    testWidgets('collapsed long exercise retains its PR badge in $mode',
        (tester) async {
      final workouts = _NarrowWorkouts(collapsed: true, longName: true);
      await _pumpWorkout(tester, dark: dark, workouts: workouts);
      expect(tester.takeException(), isNull);
      expect(find.text(_longExerciseName), findsOneWidget);
      expect(find.byType(BestRecordBadge), findsOneWidget);
      expect(find.text('🏆 Best: 60 kg × 8'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byTooltip('Show sets'));
      await tester.pumpAndSettle();
      expect(workouts.collapsed, isFalse);
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsNWidgets(6));
      expect(find.text('🏆 Best: 60 kg × 8'), findsOneWidget);
    });

    testWidgets('rest controls fit and work on a narrow phone in $mode',
        (tester) async {
      final settings = _RestSettings();
      await _pumpWorkout(tester,
          dark: dark,
          settings: settings,
          workouts: _NarrowWorkouts(collapsed: true));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('+15'));
      await tester.pumpAndSettle();
      expect(settings.seconds, 105);
      await tester.tap(find.byTooltip('Pause rest timer'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      await tester.tap(find.byTooltip('Resume rest timer'));
      await tester.pumpAndSettle();
      expect(settings.paused, isFalse);
      await tester.tap(find.byTooltip('Stop rest timer'));
      await tester.pumpAndSettle();
      expect(find.text('Rest timer'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
