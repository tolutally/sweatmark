import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sweatmark/ai/ai_workers.dart';
import 'package:sweatmark/models/user_goals.dart';
import 'package:sweatmark/models/user_settings.dart';
import 'package:sweatmark/screens/goal_setup_screen.dart';
import 'package:sweatmark/state/settings_notifier.dart';
import 'package:sweatmark/theme/app_theme.dart';

const _capture = bool.fromEnvironment('CAPTURE_DESIGN');

class _Settings extends ChangeNotifier implements SettingsNotifier {
  UserSettings value = const UserSettings();
  int? weekly;
  bool? weeklyFromThisWeek;

  @override
  UserSettings get userSettings => value;
  @override
  bool get userSettingsLoaded => true;
  @override
  Future<void> setGoals(UserGoals goals) async {
    value = value.copyWith(goals: goals);
    notifyListeners();
  }

  @override
  Future<void> setWeeklyGoal(int goal,
      {DateTime? now, bool fromThisWeek = false}) async {
    weekly = goal;
    weeklyFromThisWeek = fromThisWeek;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _fonts(WidgetTester tester) => tester.runAsync(() async {
      final font = FontLoader('General Sans');
      for (final style in ['Regular', 'Medium', 'Semibold', 'Bold']) {
        font.addFont(rootBundle
            .load('assets/fonts/general_sans/GeneralSans-$style.otf'));
      }
      await font.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

final _shot = GlobalKey();

Future<void> _pump(WidgetTester tester, _Settings settings, GoalSetupFlow flow,
    {Size size = const Size(390, 844), ThemeData? theme}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<SettingsNotifier>.value(
    value: settings,
    child: MaterialApp(
      theme: theme ?? lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => RepaintBoundary(key: _shot, child: flow))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, String name) async {
  if (!_capture) return;
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pump();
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
  for (final (name, theme, fill, label) in [
    ('light', lightTheme, AppColors.lavender, AppColors.ink),
    ('dark', darkTheme, AppColors.lavender, AppColors.ink),
  ]) {
    testWidgets('the Next button stands out in $name mode', (tester) async {
      if (_capture) await _fonts(tester);
      await _pump(
          tester,
          _Settings(),
          const GoalSetupFlow(
              steps: [SetupStep.mainGoal, SetupStep.weeklyWorkouts],
              welcome: true),
          theme: theme);
      await tester.tap(find.byKey(const ValueKey('goal-buildMuscle')));
      await tester.pumpAndSettle();
      final save = find.byKey(const ValueKey('setup-save'));
      final material = tester.widget<Material>(
          find.descendant(of: save, matching: find.byType(Material)).first);
      expect(material.color, fill);
      expect(
          DefaultTextStyle.of(tester.element(
                  find.descendant(of: save, matching: find.byType(Text))))
              .style
              .color,
          label);
      await _save(tester, 'goal_setup_button_$name');
    });
  }

  testWidgets('welcome: pick a goal, then workouts a week, all with taps',
      (tester) async {
    if (_capture) await _fonts(tester);
    final settings = _Settings();
    await _pump(
        tester,
        settings,
        const GoalSetupFlow(
            steps: [SetupStep.mainGoal, SetupStep.weeklyWorkouts],
            welcome: true));
    expect(find.text("Hey! I'm Drip. What are we training for?"), findsWidgets);
    await _save(tester, 'goal_setup_welcome');

    await tester.tap(find.byKey(const ValueKey('goal-buildMuscle')));
    await tester.pumpAndSettle();
    expect(find.text('Gains it is. Love it.'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('setup-save')));
    await tester.pumpAndSettle();

    expect(settings.value.goals.mainGoal, MainGoal.buildMuscle);
    expect(
        settings.value.goals.step(SetupStep.mainGoal).status, StepStatus.done);
    expect(find.byKey(const ValueKey('weekly-4')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('weekly-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-save')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(settings.weekly, 4);
    expect(settings.weeklyFromThisWeek, isTrue);
    expect(settings.value.goals.step(SetupStep.weeklyWorkouts).status,
        StepStatus.done);
    expect(find.text('open'), findsOneWidget); // closed
  });

  testWidgets('typed words are read by AI and shown before saving',
      (tester) async {
    final settings = _Settings();
    String? asked;
    await _pump(
      tester,
      settings,
      GoalSetupFlow(
        steps: const [SetupStep.mainGoal],
        parser: (step, text,
            {required weightUnit, required distanceUnit, name}) async {
          asked = '$step|$text|$weightUnit';
          return {
            'goal': 'loseFat',
            'targetWeightChangeKg': -4.5,
            'targetDate': '2027-06-01',
            'reply': 'Wedding prep. Let’s do this.',
          };
        },
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('setup-text')),
        'drop 10 lb before my wedding in June');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('setup-send')));
    await tester.pumpAndSettle();

    expect(asked, 'SetupStep.mainGoal|drop 10 lb before my wedding in June|lb');
    expect(find.text('Wedding prep. Let’s do this.'), findsWidgets);
    expect(find.text('⬇️ lose 10 lb'), findsOneWidget);
    expect(find.text('📅 by Jun 2027'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-save')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    final goals = settings.value.goals;
    expect(goals.mainGoal, MainGoal.loseFat);
    expect(goals.targetWeightChangeKg, -4.5);
    expect(goals.targetDate, DateTime(2027, 6, 1));
  });

  testWidgets('a typed value that is not a chip shows as its own chip',
      (tester) async {
    final settings = _Settings();
    await _pump(
      tester,
      settings,
      GoalSetupFlow(
        steps: const [SetupStep.activity],
        parser: (step, text,
                {required weightUnit, required distanceUnit, name}) async =>
            {
          'dailySteps': 9000,
          'weeklyCardioMinutes': 120,
          'reply': 'Nine thousand a day it is.',
        },
      ),
    );
    await tester.enterText(
        find.byKey(const ValueKey('setup-text')), 'about 9k a day');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('setup-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('steps-9000')), findsOneWidget);
    expect(find.text('9k'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-save')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(settings.value.goals.dailySteps, 9000);
  });

  testWidgets('when AI is down, Drip says so and the chips still work',
      (tester) async {
    final settings = _Settings();
    await _pump(
      tester,
      settings,
      GoalSetupFlow(
        steps: const [SetupStep.activity],
        parser: (step, text,
                {required weightUnit, required distanceUnit, name}) =>
            Future.error(
                const AiUnavailable('Drip can’t read that right now.')),
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('setup-text')), '10k');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('setup-send')));
    await tester.pumpAndSettle();
    expect(find.text('Drip can’t read that right now.'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('steps-10000')));
    await tester.tap(find.byKey(const ValueKey('cardio-150')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-save')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(settings.value.goals.dailySteps, 10000);
    expect(settings.value.goals.weeklyCardioMinutes, 150);
  });

  testWidgets('body numbers in the person\'s units; skip and dismiss',
      (tester) async {
    if (_capture) await _fonts(tester);
    final settings = _Settings();
    await _pump(
        tester,
        settings,
        GoalSetupFlow(
          steps: const [SetupStep.bodyMetrics],
          fromReminder: true,
          healthReader: () async => (
            weightKg: 81.6466,
            heightCm: 177.8,
            birthYear: 1993,
            sex: BodySex.male
          ),
        ));
    await tester.tap(find.byKey(const ValueKey('setup-health')));
    await tester.pumpAndSettle();
    expect(find.text('Found them. Look right?'), findsWidgets);
    expect(find.widgetWithText(TextField, '180'), findsOneWidget); // lb
    expect(find.widgetWithText(TextField, '5'), findsOneWidget); // ft
    expect(find.widgetWithText(TextField, '10'), findsOneWidget); // in
    await _save(tester, 'goal_setup_body');
    await tester.tap(find.byKey(const ValueKey('setup-save')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    final goals = settings.value.goals;
    expect(goals.bodyWeightKg, closeTo(81.6, 0.1));
    expect(goals.heightCm, closeTo(177.8, 0.1));
    expect(goals.birthYear, 1993);
    expect(goals.sex, BodySex.male);

    // Skip keeps it on the list; "Don't ask again" stops it.
    await _pump(tester, settings,
        const GoalSetupFlow(steps: [SetupStep.activity], fromReminder: true));
    expect(find.text('Skip for now'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-skip')));
    await tester.pumpAndSettle();
    expect(settings.value.goals.step(SetupStep.activity).status,
        StepStatus.skipped);
  });

  testWidgets('Skip moves on to the next step; dismiss says where to find it',
      (tester) async {
    if (_capture) await _fonts(tester);
    final settings = _Settings();
    await _pump(
        tester,
        settings,
        const GoalSetupFlow(
            steps: [SetupStep.bodyMetrics, SetupStep.activity],
            fromReminder: true));
    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-skip')));
    await tester.pumpAndSettle();
    expect(settings.value.goals.step(SetupStep.bodyMetrics).status,
        StepStatus.skipped);
    expect(find.byKey(const ValueKey('steps-10000')), findsOneWidget);
    expect(find.text('Skip for now'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('setup-dismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('setup-dismissed-note')), findsOneWidget);
    expect(find.text('Okay, I won’t ask again'), findsOneWidget);
    expect(find.textContaining('Settings → Your goals', findRichText: true),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-dismissed-ok')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('setup-dismissed-note')), findsNothing);
    expect(settings.value.goals.step(SetupStep.activity).status,
        StepStatus.dismissed);
    expect(find.text('open'), findsOneWidget); // closed
  });

  testWidgets('catch-up popup: Drip asks, Later and Let\'s do it answer',
      (tester) async {
    final answers = <bool>[];
    await tester.pumpWidget(MaterialApp(
      theme: lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
              onPressed: () async =>
                  answers.add(await showSetupCatchUp(context)),
              child: const Text('ask')),
        ),
      ),
    ));
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    expect(find.text('Hold up!'), findsOneWidget);
    expect(find.textContaining('haven’t set your goals'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-catch-up-later')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-catch-up-yes')));
    await tester.pumpAndSettle();
    expect(answers, [false, true]);
  });
}
