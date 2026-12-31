import 'package:sweatmark/services/pr_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sweatmark/screens/home_screen.dart';
import 'package:sweatmark/screens/routine_detail_screen.dart';
import 'package:sweatmark/screens/exercise_info_screen.dart';
import 'package:sweatmark/models/exercise_model.dart';
import 'package:sweatmark/state/workout_notifier.dart';
import 'package:sweatmark/state/settings_notifier.dart';
import 'package:sweatmark/state/template_notifier.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/models/user_settings.dart';
import 'package:sweatmark/models/template_model.dart';

class Workouts extends ChangeNotifier implements WorkoutNotifier {
  int starts = 0;
  @override
  void startWorkout({String? workoutName}) {
    starts++;
  }

  @override
  List<WorkoutLog> get workoutHistory => [];
  @override
  bool get historyLoaded => true;
  @override
  List<PersonalRecord> get personalRecords => PRService.records(workoutHistory);
  @override
  bool get isWorkoutActive => false;
  @override
  bool get isTimerPaused => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Settings extends ChangeNotifier implements SettingsNotifier {
  @override
  String get weightSuffix => 'kg';
  @override
  String get distanceSuffix => 'km';
  @override
  bool get userSettingsLoaded => true;
  @override
  UserSettings get userSettings => const UserSettings();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Templates extends ChangeNotifier implements TemplateNotifier {
  @override
  List<WorkoutTemplate> get templates => saved;
  final List<WorkoutTemplate> saved;
  Templates([this.saved = const []]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _History extends Workouts {
  final List<WorkoutLog> logs;
  _History(this.logs);
  @override
  List<WorkoutLog> get workoutHistory => logs;
}

WorkoutLog _trained(DateTime at, String muscle, double kg, int reps) =>
    WorkoutLog(
      workoutName: 'w',
      timestamp: at,
      durationSeconds: 1800,
      exercises: [
        WorkoutExerciseLog(
            exerciseId: 'lift-$muscle',
            muscleGroup: muscle,
            sets: [
              WorkoutSet(
                  weight: kg, weightUnit: 'kg', reps: reps, isCompleted: true)
            ]),
      ],
    );

void main() {
  testWidgets('the month card shows weight lifted and top muscles',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2026, 12, 20, 12);
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<WorkoutNotifier>(
          create: (_) => _History([
                _trained(DateTime(2026, 12, 3, 8), 'Chest', 100, 10),
                _trained(DateTime(2026, 12, 10, 8), 'Quads', 60, 5),
                _trained(DateTime(2026, 11, 28, 8), 'Back', 500, 10),
              ])),
      ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
      ChangeNotifierProvider<TemplateNotifier>(create: (_) => Templates()),
    ], child: MaterialApp(home: HomeScreen(clock: () => now))));
    await tester.pump();
    expect(find.byKey(const ValueKey('home-volume-card')), findsOneWidget);
    // 100×10 + 60×5 = 1,300 kg, shown in lb (the default); last month's
    // back day doesn't count.
    expect(find.textContaining('2,866', findRichText: true), findsOneWidget);
    expect(find.textContaining('lb', findRichText: true), findsWidgets);
    expect(
        find.byKey(const ValueKey('home-volume-muscle-Chest')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-volume-muscle-Quadriceps')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('home-volume-muscle-Back')), findsNothing);
    expect(find.text('achieved'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the gauge shows which body areas were trained this week',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2026, 12, 31, 12); // Thursday; week from Mon 28th.
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<WorkoutNotifier>(
          create: (_) => _History([
                _trained(DateTime(2026, 12, 28, 8), 'Chest', 60, 8),
                _trained(DateTime(2026, 12, 29, 8), 'Quads', 80, 8),
                _trained(DateTime(2026, 12, 30, 8), 'Lats', 50, 8),
                _trained(DateTime(2026, 12, 24, 8), 'Shoulders', 20, 8),
              ])),
      ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
      ChangeNotifierProvider<TemplateNotifier>(create: (_) => Templates()),
    ], child: MaterialApp(home: HomeScreen(clock: () => now))));
    await tester.pump();
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('home-coverage-count')))
            .data,
        '3/6');
    // Last week's shoulder day doesn't count for this week.
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('home-coverage-left')))
            .data,
        'Shoulders, Arms, Core left');
    expect(find.text('weekly goal'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('home-coverage')));
    // Home has looping art, so step the sheet in rather than settle.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('This week’s muscles'), findsOneWidget);
    expect(find.text('Not yet'), findsNWidgets(3));
    expect(find.text('1 set'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('home prioritizes logging and two simple weekly numbers',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<WorkoutNotifier>(create: (_) => Workouts()),
      ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
      ChangeNotifierProvider<TemplateNotifier>(create: (_) => Templates()),
    ], child: const MaterialApp(home: HomeScreen())));
    expect(find.text('Start workout'), findsOneWidget);
    expect(find.text('streak'), findsOneWidget);
    expect(find.text('0/1'), findsOneWidget);
    expect(find.text('My routines'), findsOneWidget);
    expect(find.text('Recovery'), findsNothing);
    expect(find.text('Streak Broken'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('New routine'));
    await tester.pumpAndSettle();
    expect(find.text('Routine name'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save routine'))
            .onPressed,
        isNull);
    await tester.enterText(find.byType(TextField), 'Upper body');
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save routine'))
            .onPressed,
        isNull);
  });
  testWidgets('home fits a narrow phone in dark mode', (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<WorkoutNotifier>(create: (_) => Workouts()),
      ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
      ChangeNotifierProvider<TemplateNotifier>(create: (_) => Templates()),
    ], child: MaterialApp(theme: ThemeData.dark(), home: const HomeScreen())));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('My routines'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
  testWidgets('routine tap opens preview without starting a workout',
      (tester) async {
    final workouts = Workouts();
    final routine = WorkoutTemplate(
        id: 'r',
        userId: 'u',
        name: 'Upper body',
        exercises: [TemplateExercise(id: 'press', name: 'Bench press')]);
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<WorkoutNotifier>.value(value: workouts),
      ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
      ChangeNotifierProvider<TemplateNotifier>(
          create: (_) => Templates([routine])),
    ], child: const MaterialApp(home: HomeScreen())));
    await tester.scrollUntilVisible(find.text('Upper body'), 200,
        scrollable: find.byType(Scrollable).first);
    // The name sits at the bottom of a tall collection card.
    await tester.ensureVisible(find.text('Upper body'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upper body'));
    await tester.pumpAndSettle();
    expect(find.byType(RoutineDetailScreen), findsOneWidget);
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('Start workout'), findsOneWidget);
    expect(workouts.starts, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('exercise info opens how-to with chart and history tabs',
      (tester) async {
    await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<WorkoutNotifier>(create: (_) => Workouts()),
          ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
        ],
        child: MaterialApp(
            home: Scaffold(
                body: ExerciseInfoScreen(
                    exercise: Exercise(
                        id: 'press',
                        name: 'Bench press',
                        muscleGroup: 'Chest',
                        equipment: 'Barbell',
                        icon: '',
                        instructions: 'First step.\nSecond step.'))))));
    expect(find.text('First step.'), findsOneWidget);
    expect(find.text('Second step.'), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'No completed sets yet. Log this exercise to start tracking your progress.'),
        findsOneWidget);
    await tester.tap(find.text('Chart'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Complete two sessions with recorded weights and units to see your chart.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
