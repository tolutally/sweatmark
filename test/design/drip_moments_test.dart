import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sweatmark/models/user_settings.dart';
import 'package:sweatmark/models/weekly_progress.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/screens/active_workout_screen.dart';
import 'package:sweatmark/screens/workout_history_screen.dart';
import 'package:sweatmark/screens/workout_summary_screen.dart';
import 'package:sweatmark/state/auth_notifier.dart';
import 'package:sweatmark/state/navigation/tab_navigation_notifier.dart';
import 'package:sweatmark/state/settings_notifier.dart';
import 'package:sweatmark/state/workout_notifier.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/drip_celebration.dart';
import 'package:sweatmark/widgets/drip_empty.dart';
import 'package:sweatmark/widgets/drip_sheet.dart';
import 'package:sweatmark/widgets/welcome_back.dart';

import '../logging/home_test.dart' show Settings, Workouts;

class _User implements User {
  @override
  String get uid => 'u';
  @override
  String get displayName => 'Toni Smith';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends ChangeNotifier implements AuthNotifier {
  @override
  User get user => _User();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Goal extends Settings {
  @override
  bool get hapticFeedbackEnabled => false;
  @override
  UserSettings get userSettings =>
      UserSettings(weeklyGoals: {weekKey(DateTime(2026, 1, 5)): 3});
}

class _History extends Workouts {
  _History(this.saved, {this.active = false});
  final List<WorkoutLog> saved;
  final bool active;
  @override
  List<WorkoutLog> get workoutHistory => saved;
  @override
  bool get isWorkoutActive => active;
}

/// A workout whose clock stopped by itself.
class _Paused extends _History {
  _Paused(this.pause) : super(const [], active: true);
  DateTime? pause;
  int resumed = 0;
  @override
  WorkoutLog get currentWorkout => WorkoutLog(
      workoutName: 'Push day',
      timestamp: _now,
      durationSeconds: 0,
      exercises: []);
  @override
  String get workoutName => 'Push day';
  @override
  bool get isTimerPaused => pause != null;
  @override
  DateTime? get pausedAt => pause;
  @override
  int get elapsedSeconds => 48 * 60;
  @override
  void stopAllCardio() {}
  @override
  void resumeTimer() {
    resumed++;
    pause = null;
    notifyListeners();
  }

  void pauseAgain(DateTime at) {
    pause = at;
    notifyListeners();
  }
}

class _Loading extends _History {
  _Loading(super.saved);
  @override
  bool get historyLoaded => false;
}

class _Resting extends _Goal {
  @override
  bool get isResting => false;
}

WorkoutLog _workout(DateTime at, {String name = 'Push day'}) => WorkoutLog(
        workoutName: name,
        timestamp: at,
        durationSeconds: 2880,
        exercises: [
          WorkoutExerciseLog(
              exerciseId: 'bench',
              exerciseName: 'Bench Press',
              exerciseType: 'weightedStrength',
              sets: [
                for (var i = 0; i < 3; i++)
                  WorkoutSet(
                      weight: 60, weightUnit: 'kg', reps: 5, isCompleted: true)
              ])
        ]);

// A Thursday evening.
final _now = DateTime(2026, 12, 17, 18);

Future<void> _pump(WidgetTester tester, Widget home, List<WorkoutLog> history,
    {ThemeData? theme,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool reader = false,
    bool reduced = false,
    bool active = false,
    WorkoutNotifier? workouts,
    int tab = 0}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<WorkoutNotifier>(
            create: (_) => workouts ?? _History(history, active: active)),
        ChangeNotifierProvider<SettingsNotifier>(create: (_) => _Resting()),
        ChangeNotifierProvider<AuthNotifier>(create: (_) => _Auth()),
        ChangeNotifierProvider(
            create: (_) => TabNavigationNotifier()..goTo(tab)),
      ],
      child: MaterialApp(
          theme: theme ?? lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                  accessibleNavigation: reader,
                  disableAnimations: reduced),
              child: child!),
          home: home)));
}

/// Opens the app on a plain page and lets Drip decide.
Future<void> _arrive(WidgetTester tester, DateTime at) async {
  welcomeBack(tester.element(find.text('Home')), at: at);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(milliseconds: 500));
}

/// Whether a big Drip is doing [reaction].
bool _shows(String reaction) => find
    .byType(Image)
    .evaluate()
    .map((e) => (e.widget as Image).image)
    .whereType<AssetImage>()
    .any((i) => i.assetName.contains('_${reaction}_big'));

const _home = Scaffold(body: Text('Home'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  setUpAll(Firebase.initializeApp);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final yesterday = [_workout(DateTime(2026, 12, 16, 9))];
  final longAgo = [_workout(DateTime(2026, 12, 5, 9))];

  testWidgets('says hello over half the screen, once a day', (tester) async {
    await _pump(tester, _home, yesterday);
    await _arrive(tester, _now);
    expect(find.byType(DripSheet), findsOneWidget);
    expect(find.textContaining('Toni'), findsOneWidget);
    expect(_shows('welcome'), isTrue);
    expect(find.text('Last time: Push day, yesterday'), findsOneWidget);
    expect(find.text('1 of 3 this week'), findsOneWidget);
    expect(find.text('Start workout'), findsOneWidget);
    expect(tester.getSize(find.byType(DripSheet)).height,
        inInclusiveRange(300, 520));

    await tester.pump(DripSheet.stay);
    await tester.pumpAndSettle();
    expect(find.byType(DripSheet), findsNothing, reason: 'leaves by itself');

    await _arrive(tester, _now.add(const Duration(hours: 2)));
    expect(find.byType(DripSheet), findsNothing);
    await _arrive(tester, _now.add(const Duration(days: 1)));
    expect(find.byType(DripSheet), findsOneWidget);
    await tester.pump(DripSheet.stay);
    await tester.pumpAndSettle();
  });

  testWidgets('fills the screen once after a break, then half', (tester) async {
    await _pump(tester, _home, longAgo);
    await _arrive(tester, _now);
    expect(find.byType(DripCelebration), findsOneWidget);
    expect(_shows('frown'), isTrue);
    expect(find.textContaining('12 days ago'), findsOneWidget);
    expect(find.text('Ready when you are'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.byType(DripCelebration), findsNothing);

    await _arrive(tester, _now.add(const Duration(days: 1)));
    expect(find.byType(DripCelebration), findsNothing);
    expect(find.byType(DripSheet), findsOneWidget);
    await tester.pump(DripSheet.stay);
    await tester.pumpAndSettle();
  });

  for (final (name, history, active, tab) in [
    ('someone new', <WorkoutLog>[], false, 0),
    ('after training today', [_workout(DateTime(2026, 12, 17, 7))], false, 0),
    ('during a workout', yesterday, true, 0),
    ('away from Home', yesterday, false, 3),
  ]) {
    testWidgets('stays away: $name', (tester) async {
      await _pump(tester, _home, history, active: active, tab: tab);
      await _arrive(tester, _now);
      expect(find.byType(DripSheet), findsNothing);
      expect(find.byType(DripCelebration), findsNothing);
    });
  }

  testWidgets('never opens over another screen', (tester) async {
    await _pump(tester, _home, yesterday);
    showDialog<void>(
        context: tester.element(find.text('Home')),
        builder: (_) => const Dialog(child: Text('Setup')));
    await tester.pump();
    await _arrive(tester, _now);
    expect(find.byType(DripSheet), findsNothing);
  });

  testWidgets('waits for a screen reader or a touch', (tester) async {
    await _pump(tester, _home, yesterday, reader: true);
    await _arrive(tester, _now);
    await tester.pump(const Duration(seconds: 30));
    expect(find.byType(DripSheet), findsOneWidget);
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();
    expect(find.byType(DripSheet), findsNothing);
    await tester.pumpWidget(const SizedBox());

    SharedPreferences.setMockInitialValues({});
    await _pump(tester, _home, yesterday);
    await _arrive(tester, _now);
    await tester.tap(find.text('1 of 3 this week'));
    await tester.pump(const Duration(seconds: 30));
    expect(find.byType(DripSheet), findsOneWidget);
  });

  testWidgets('a finished workout gets Drip, an opened one does not',
      (tester) async {
    final done = _workout(DateTime(2026, 12, 17, 17));
    await _pump(
        tester,
        WorkoutSummaryScreen(completedWorkout: done, justFinished: true),
        [...yesterday, done]);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    final sheet = find.byType(DripSheet);
    expect(find.text('Strong finish, Toni!'), findsOneWidget);
    expect(_shows('pump'), isTrue);
    expect(find.descendant(of: sheet, matching: find.text('48 min · 3 sets')),
        findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Your 2nd workout')),
        findsOneWidget);
    await tester.tap(find.text('See my workout'));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.byType(WorkoutSummaryScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pump(tester, WorkoutSummaryScreen(completedWorkout: done), [done]);
    await tester.pump(const Duration(seconds: 2));
    expect(sheet, findsNothing);
  });

  testWidgets('the weekly goal wins over the everyday well done',
      (tester) async {
    final done = _workout(DateTime(2026, 12, 17, 17));
    await _pump(
        tester,
        WorkoutSummaryScreen(
            completedWorkout: done,
            justFinished: true,
            celebrateWeeklyGoal: true),
        [...yesterday, done]);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(DripCelebration), findsOneWidget);
    expect(find.text('Weekly goal done!'), findsOneWidget);
    expect(find.byType(DripSheet), findsNothing);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  test('milestones are the 1st, 10th, 50th and every 100th', () {
    expect([
      for (var i = 0; i <= 320; i++)
        if (isMilestone(i)) i
    ], [
      1,
      10,
      50,
      100,
      200,
      300
    ]);
  });

  List<WorkoutLog> many(int count) => [
        for (var i = 0; i < count; i++)
          _workout(DateTime(2026, 12, 17, 17).subtract(Duration(days: i)))
      ];

  for (final (count, title) in [
    (1, 'First workout done!'),
    (10, '10 workouts!')
  ]) {
    testWidgets('workout $count fills the screen, with the goal in it',
        (tester) async {
      final history = many(count);
      await _pump(
          tester,
          WorkoutSummaryScreen(
              completedWorkout: history.first,
              justFinished: true,
              celebrateWeeklyGoal: count == 10),
          history);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final film = find.byType(DripCelebration);
      expect(film, findsOneWidget);
      Finder inFilm(String text) =>
          find.descendant(of: film, matching: find.text(text));
      expect(inFilm(title), findsOneWidget);
      expect(inFilm('48 min · 3 sets'), findsOneWidget);
      expect(inFilm('Weekly goal done too!'),
          count == 10 ? findsOneWidget : findsNothing);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(film, findsNothing);
      expect(find.byType(DripSheet), findsNothing, reason: 'one moment only');
    });
  }

  testWidgets('no milestone when opened later, or before history is loaded',
      (tester) async {
    final history = many(10);
    await _pump(
        tester, WorkoutSummaryScreen(completedWorkout: history.first), history);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(DripCelebration), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await _pump(
        tester,
        WorkoutSummaryScreen(
            completedWorkout: history.first, justFinished: true),
        const [],
        workouts: _Loading([history.first]));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(DripCelebration), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('asks once per pause, waits, and keeps going', (tester) async {
    final workouts = _Paused(DateTime(2026, 12, 17, 17, 10));
    await _pump(tester, const ActiveWorkoutScreen(), const [],
        workouts: workouts);
    final sheet = find.byType(DripSheet);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 1));
    expect(sheet, findsOneWidget);
    expect(find.text('Still training, Toni?'), findsOneWidget);
    expect(_shows('frown'), isTrue);
    expect(find.text('48 min so far'), findsOneWidget);
    await tester.pump(const Duration(minutes: 5));
    expect(sheet, findsOneWidget, reason: 'waits for an answer');

    // Dismissed: still paused, and not asked again about this pause.
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(workouts.resumed, 0);
    expect(find.text('Timer paused'), findsOneWidget);
    workouts.pauseAgain(workouts.pause!);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(sheet, findsNothing);

    workouts.pauseAgain(DateTime(2026, 12, 17, 18, 30));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(workouts.resumed, 1);
    expect(sheet, findsNothing);
  });

  testWidgets('finish from the question goes through the usual checks',
      (tester) async {
    final workouts = _Paused(DateTime(2026, 12, 17, 19));
    await _pump(tester, const ActiveWorkoutScreen(), const [],
        workouts: workouts);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Finish workout'));
    await tester.pumpAndSettle();
    expect(
        find.text('Complete at least one set before saving.'), findsOneWidget);
    expect(workouts.resumed, 0);
  });

  testWidgets('History has Drip only while it is empty', (tester) async {
    await _pump(tester, const WorkoutHistoryScreen(), const [],
        size: const Size(320, 568), textScale: 2, reduced: true);
    expect(find.byType(DripEmpty), findsOneWidget);
    expect(find.text('Nothing here yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, const WorkoutHistoryScreen(), yesterday);
    expect(find.byType(DripEmpty), findsNothing);
  });

  for (final theme in [lightTheme, darkTheme]) {
    testWidgets('fits a small phone with large text, ${theme.brightness.name}',
        (tester) async {
      await _pump(tester, _home, yesterday,
          theme: theme,
          size: const Size(320, 568),
          textScale: 2,
          reduced: true);
      await _arrive(tester, _now);
      expect(find.byType(DripSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Start workout'));
      await tester.pump();
      expect(tester.getRect(find.text('Start workout')).bottom,
          lessThanOrEqualTo(568));
    });
  }
}
