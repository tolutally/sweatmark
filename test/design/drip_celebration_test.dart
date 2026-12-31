import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/weekly_progress.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/services/pr_service.dart';
import 'package:sweatmark/services/gym_buddy.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/drip_celebration.dart';
import 'package:sweatmark/widgets/personal_records.dart';

const _moment = CelebrationMoment(
    title: 'New PR!',
    subject: 'Hip Adduction Machine (Inner Thigh)',
    result: '225 lb × 5',
    detail: 'Before: 215 lb × 5');

PersonalRecord _record({PersonalRecord? previous, double kg = 100}) =>
    PersonalRecord(
        exerciseId: 'bench',
        exerciseName: 'Bench Press',
        workoutId: 'w',
        kind: 'weight',
        setIndex: 0,
        reps: 5,
        weightKg: kg,
        timestamp: DateTime(2026, 12, 23),
        previous: previous);

WorkoutLog _workout(DateTime at) => WorkoutLog(
        workoutName: 'Push',
        durationSeconds: 60,
        timestamp: at,
        exercises: [
          WorkoutExerciseLog(
              exerciseId: 'bench',
              sets: [WorkoutSet(weight: 60, reps: 5, isCompleted: true)])
        ]);

Future<void> _open(WidgetTester tester,
    {ThemeData? theme,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool reduced = false,
    bool screenReader = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      theme: theme ?? lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduced,
              accessibleNavigation: screenReader),
          child: child!),
      home: Builder(
          builder: (context) => Scaffold(
              body: TextButton(
                  onPressed: () =>
                      showDripCelebration(context, _moment, haptics: false),
                  child: const Text('Go'))))));
  await tester.tap(find.text('Go'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
    testWidgets('plays and leaves by itself in $name mode', (tester) async {
      await _open(tester, theme: theme);
      expect(find.text('New PR!'), findsOneWidget);
      expect(find.text('225 lb × 5'), findsOneWidget);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      }
      expect(find.byType(DripCelebration), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(DripCelebration), findsNothing);
      expect(find.text('Go'), findsOneWidget);
    });
  }

  testWidgets('a tap closes it at once, and only it', (tester) async {
    await _open(tester);
    await tester.tapAt(const Offset(200, 700));
    await tester.tapAt(const Offset(200, 700));
    await tester.pumpAndSettle();
    expect(find.byType(DripCelebration), findsNothing);
    expect(find.text('Go'), findsOneWidget);
  });

  testWidgets('never closes a screen opened on top of it', (tester) async {
    await _open(tester);
    final context = tester.element(find.byType(DripCelebration));
    showDialog<void>(
        context: context, builder: (_) => const Dialog(child: Text('Top')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Top'), findsOneWidget);
    expect(find.byType(DripCelebration), findsNothing);
  });

  for (final (name, reduced, reader) in [
    ('reduced motion', true, false),
    ('a screen reader', false, true)
  ]) {
    testWidgets('$name gets a still scene that waits', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, reduced: reduced, screenReader: reader);
      await tester.pump(const Duration(seconds: 20));
      expect(find.byType(DripCelebration), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      expect(
          tester.widget<Image>(find.byType(Image)).image,
          isA<AssetImage>().having((a) => a.assetName, 'picture',
              'assets/drip/${GymBuddy.today().name}_flex_big_still.webp'));
      expect(find.bySemanticsLabel(RegExp('New PR!.*225 lb')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('celebration-close')));
      await tester.pumpAndSettle();
      expect(find.byType(DripCelebration), findsNothing);
      semantics.dispose();
    });
  }

  testWidgets('fits a small phone with large text', (tester) async {
    await _open(tester, size: const Size(320, 568), textScale: 2);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Before: 215 lb × 5')).bottom,
        lessThanOrEqualTo(568));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  test('says what was beaten', () {
    final one = recordMoment([_record(previous: _record(kg: 90))], 'kg');
    expect(one.subject, 'Bench Press');
    expect(one.result, '100 kg × 5');
    expect(one.detail, 'Before: 90 kg × 5');
    expect(recordMoment([_record(), _record()], 'kg').detail, 'and 1 more');
  });

  test('the weekly goal counts once, on the workout that completes it', () {
    final wednesday = DateTime(2026, 12, 23, 18);
    final week = [
      for (var day = 21; day <= 23; day++) _workout(DateTime(2026, 12, day, 9))
    ];
    final goals = {weekKey(wednesday): 2};
    bool reached(int count) =>
        WeeklyProgress.justReached(week.take(count).toList(), goals, wednesday);
    expect(reached(1), isFalse);
    expect(reached(2), isTrue);
    expect(reached(3), isFalse);
    expect(WeeklyProgress.justReached(week.take(1).toList(), {}, wednesday),
        isFalse,
        reason: 'No goal was chosen.');
  });
}
