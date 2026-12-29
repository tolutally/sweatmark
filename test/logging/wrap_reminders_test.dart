import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sweatmark/screens/home_screen.dart';
import 'package:sweatmark/screens/stats_screen.dart';
import 'package:sweatmark/services/wrap_reminders.dart';
import 'package:sweatmark/state/navigation/tab_navigation_notifier.dart';
import 'package:sweatmark/state/settings_notifier.dart';
import 'package:sweatmark/state/template_notifier.dart';
import 'package:sweatmark/state/workout_notifier.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/wrap_film.dart';
import 'home_test.dart' show Settings, Templates;
import 'monthly_wrap_test.dart' show History, lift;

void main() {
  final october = DateTime(2026, 10);
  final november = DateTime(2026, 11);

  List<WrapReminder> plan(DateTime now,
          {Set<DateTime> trained = const {},
          Set<DateTime> opened = const {}}) =>
      WrapReminders.plan(
          now: now, trained: trained.contains, opened: opened.contains);

  test('reminders go out from the 28th to the 6th, five at most', () {
    final reminders = plan(DateTime(2026, 10, 28, 8), trained: {october});
    expect(reminders.map((r) => r.at), [
      DateTime(2026, 10, 28, 10),
      DateTime(2026, 10, 28, 18, 30),
      DateTime(2026, 11, 1, 10),
      DateTime(2026, 11, 4, 18, 30),
      DateTime(2026, 11, 6, 18, 30),
    ]);
    expect(reminders.first.title, 'Your October wrap is ready 🎬');
    expect(reminders.last.title, 'Last chance: your October wrap 🎬');
    expect(reminders.map((r) => r.id).toSet(), hasLength(5),
        reason: 'each has its own ID');
    expect(reminders.first.payload, 'wrap:2026-10');
    expect(WrapReminder.monthOf('wrap:2026-10'), october);
    expect(WrapReminder.monthOf('template-1'), isNull);
  });

  test('only the ones still to come, and none once it has been watched', () {
    final now = DateTime(2026, 11, 2, 12);
    final later = plan(now, trained: {october});
    expect(later.map((r) => r.at),
        [DateTime(2026, 11, 4, 18, 30), DateTime(2026, 11, 6, 18, 30)]);
    expect(plan(now, trained: {october}, opened: {october}), isEmpty);
    expect(plan(now), isEmpty, reason: 'no workouts in October, no wrap');
  });

  test('this month\'s reminders are set ahead, so they arrive unopened', () {
    final reminders = plan(DateTime(2026, 11, 20), trained: {november});
    expect(reminders, hasLength(5));
    expect(reminders.first.at, DateTime(2026, 11, 28, 10));
    // October's and November's never share an ID.
    final both = plan(DateTime(2026, 11, 1, 8), trained: {october, november});
    expect(both, hasLength(8));
    expect(both.map((r) => r.id).toSet(), hasLength(8));
    expect(WrapReminders.allIds, containsAll(both.map((r) => r.id)));
  });

  test('December\'s reminders are for the year, and open it', () {
    final december = DateTime(2026, 12);
    final reminders = plan(DateTime(2026, 12, 20), trained: {december});
    expect(reminders.first.at, DateTime(2026, 12, 28, 10));
    expect(reminders.first.title, 'Your 2026 wrap is ready 🎬');
    expect(reminders.last.at, DateTime(2027, 1, 6, 18, 30));
    expect(reminders.last.body, contains('Watch your year'));
    final navigation = TabNavigationNotifier()
      ..openWrap(WrapReminder.monthOf(reminders.first.payload)!);
    expect(navigation.pendingWrap, isNull);
    expect(navigation.takePendingYear(), 2026);
  });

  test('a watched wrap is remembered per account and month', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await WrapReminders.isOpened('a', october), isFalse);
    await WrapReminders.markOpened('a', october);
    expect(await WrapReminders.isOpened('a', october), isTrue);
    expect(await WrapReminders.isOpened('b', october), isFalse);
    expect(await WrapReminders.isOpened('a', november), isFalse);
  });

  Future<TabNavigationNotifier> pumpHome(
      WidgetTester tester, DateTime now, History workouts) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final navigation = TabNavigationNotifier();
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<WorkoutNotifier>.value(value: workouts),
      ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
      ChangeNotifierProvider<TemplateNotifier>(create: (_) => Templates()),
      ChangeNotifierProvider.value(value: navigation),
    ], child: MaterialApp(home: HomeScreen(clock: () => now))));
    await tester.pump();
    return navigation;
  }

  testWidgets('Home leads with the month\'s wrap from the 28th to the 6th',
      (tester) async {
    final workouts = History([lift('Push', DateTime(2026, 10, 10, 7))]);
    final navigation =
        await pumpHome(tester, DateTime(2026, 11, 6, 20), workouts);
    expect(find.text('Your October wrap is ready'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-wrap-card')));
    await tester.pump();
    expect(navigation.currentIndex, TabNavigationNotifier.stats);
    expect(navigation.takePendingWrap(), october);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no card outside those days, or without workouts that month',
      (tester) async {
    await pumpHome(tester, DateTime(2026, 10, 28, 8),
        History([lift('Push', DateTime(2026, 10, 10, 7))]));
    expect(find.byKey(const ValueKey('home-wrap-card')), findsOneWidget);
    await pumpHome(tester, DateTime(2026, 10, 27, 8),
        History([lift('Push', DateTime(2026, 10, 10, 7))]));
    expect(find.byKey(const ValueKey('home-wrap-card')), findsNothing);
    await pumpHome(tester, DateTime(2026, 11, 7, 8),
        History([lift('Push', DateTime(2026, 10, 10, 7))]));
    expect(find.byKey(const ValueKey('home-wrap-card')), findsNothing);
    await pumpHome(tester, DateTime(2026, 11, 2, 8),
        History([lift('Push', DateTime(2026, 9, 10, 7))]));
    expect(find.byKey(const ValueKey('home-wrap-card')), findsNothing);
  });

  testWidgets('a wrap asked for from a notification opens on Stats',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final navigation = TabNavigationNotifier()..openWrap(october);
    await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<WorkoutNotifier>(
              create: (_) =>
                  History([lift('Push', DateTime(2026, 10, 10, 7))])),
          ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
          ChangeNotifierProvider.value(value: navigation),
        ],
        child: MaterialApp(
            theme: lightTheme,
            home: StatsScreen(
                healthAvailable: false,
                clock: () => DateTime(2026, 11, 2, 10)))));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(WrapFilm), findsOneWidget);
    expect(navigation.pendingWrap, isNull, reason: 'opens once');
    expect(await WrapReminders.isOpened('local', october), isTrue,
        reason: 'watching it stops the reminders');
  });
}
