import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_goals.dart';
import '../screens/drip_plan_screen.dart';
import '../screens/goal_setup_screen.dart';
import '../services/apple_health_service.dart';
import '../services/goal_setup.dart';
import '../services/notification_service.dart';
import '../state/auth_notifier.dart';
import '../state/settings_notifier.dart';
import '../state/workout_notifier.dart';
import 'welcome_back.dart';

final bool _notificationsAvailable =
    !Platform.environment.containsKey('FLUTTER_TEST');

/// Drip's plan after setup; off in widget tests of the setup flow.
bool dripPlansAvailable = !Platform.environment.containsKey('FLUTTER_TEST');

/// Saved workouts that count for goal setup.
int setupWorkoutCount(WorkoutNotifier workouts) => workouts.workoutHistory
    .where((w) =>
        !w.isTestData &&
        w.exercises.any((e) => e.sets.any((s) => s.isWorkingSet)))
    .length;

/// "Fill from Apple Health" for the body step, or null where there's no
/// Health on this device.
BodyMetricsReader? healthBodyReader(BuildContext context) {
  final health = AppleHealthService.instance;
  if (!health.isAvailable) return null;
  final uid = context.read<AuthNotifier?>()?.user?.uid;
  return () async {
    final m = await health.readBodyMetrics(uid);
    if (m == null) return null;
    return (
      weightKg: m.bodyWeightKg,
      heightCm: m.heightCm,
      birthYear: m.birthYear,
      sex: BodySex.named(m.sex),
    );
  };
}

/// Drip's starter plan, once per account, after they've told Drip how they
/// train, wherever they answered it (first setup, a new question, the Home
/// card or a reminder).
Future<void> offerDripPlan(BuildContext context) async {
  if (!context.mounted || !dripPlansAvailable) return;
  final goals = context.read<SettingsNotifier>().userSettings.goals;
  if (goals.level == null && goals.place == null) return;
  final uid = context.read<AuthNotifier?>()?.user?.uid ?? 'local';
  final prefs = await SharedPreferences.getInstance();
  final key = 'drip_plan_offered_$uid';
  if (prefs.getBool(key) == true || !context.mounted) return;
  await prefs.setBool(key, true);
  if (!context.mounted || context.read<WorkoutNotifier>().isWorkoutActive) {
    return;
  }
  await showDripPlan(context);
}

/// Opens a goal step as a sheet. From the Home card or a reminder, the other
/// open steps follow it, so Skip or Next moves straight on; from Settings
/// it's just that one step, to edit.
Future<void> openSetupStep(BuildContext context, SetupStep step,
    {bool fromReminder = true}) async {
  var steps = [step];
  if (fromReminder) {
    final open = GoalSetup.open(
        context.read<SettingsNotifier>().userSettings.goals,
        workouts: setupWorkoutCount(context.read<WorkoutNotifier>()),
        now: DateTime.now());
    steps = [step, ...open.where((s) => s != step)];
  }
  await showGoalSetup(context,
      steps: steps,
      fromReminder: fromReminder,
      healthReader: healthBodyReader(context));
  if (fromReminder && context.mounted) await offerDripPlan(context);
}

/// Runs goal setup in the background of the signed-in app: shows the first
/// two steps once after sign-up, marks later steps due as workouts come in,
/// keeps Drip's reminders scheduled, and opens a step when one is tapped.
class GoalSetupHost extends StatefulWidget {
  final Widget child;
  const GoalSetupHost({super.key, required this.child});

  @override
  State<GoalSetupHost> createState() => _GoalSetupHostState();
}

class _GoalSetupHostState extends State<GoalSetupHost>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _taps;
  SettingsNotifier? _settings;
  WorkoutNotifier? _workouts;
  bool _ready = false;
  bool _welcomed = false;

  /// The app was just opened or came back: Drip may say hello, once.
  bool _arrived = true;
  String? _planned;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final settings = _settings = context.read<SettingsNotifier>();
      final workouts = _workouts = context.read<WorkoutNotifier>();
      if (_notificationsAvailable) {
        final service = NotificationService();
        _taps = service.taps.listen(_open);
        service.launchPayload().then(_open).catchError((_) {});
      }
      settings.addListener(_queue);
      workouts.addListener(_queue);
      try {
        await workouts.ready;
      } catch (_) {}
      if (!mounted) return;
      _ready = true;
      _sync();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _taps?.cancel();
    _settings?.removeListener(_queue);
    _workouts?.removeListener(_queue);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _arrived = true;
    _queue();
  }

  void _open(String? payload) {
    final step = SetupReminder.stepOf(payload);
    if (step == null || !mounted) return;
    final goals = context.read<SettingsNotifier>().userSettings.goals;
    if (goals.step(step).status.finished) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    openSetupStep(context, step);
  }

  void _queue() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _sync);
  }

  Future<void> _sync() async {
    final settings = _settings, workouts = _workouts;
    if (!mounted || !_ready || settings == null || workouts == null) return;
    if (!settings.userSettingsLoaded || !workouts.historyLoaded) return;
    final now = DateTime.now();
    final count = setupWorkoutCount(workouts);
    final goals = settings.userSettings.goals;

    // First sign-in: the first two steps, full screen, once.
    if (!_welcomed && GoalSetup.showWelcome(goals, workouts: count)) {
      _welcomed = true;
      _arrived = false;
      await settings
          .setGoals(GoalSetup.stamp(goals, workouts: count, now: now));
      if (!mounted || workouts.isWorkoutActive) return;
      await showGoalSetup(context,
          steps: GoalSetup.welcomeSteps, welcome: true);
      await _offerPlan();
      return;
    }

    // Signed up before goal setup: Drip asks once. Stamping first marks
    // setup as started, so this never comes back.
    if (!_welcomed && GoalSetup.showCatchUp(goals, workouts: count)) {
      _welcomed = true;
      _arrived = false;
      await settings
          .setGoals(GoalSetup.stamp(goals, workouts: count, now: now));
      // Let Home settle first.
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted || workouts.isWorkoutActive) return;
      if (await showSetupCatchUp(context) && mounted) {
        final open = GoalSetup.open(settings.userSettings.goals,
            workouts: count, now: DateTime.now());
        if (open.isNotEmpty) await openSetupStep(context, open.first);
        await _offerPlan();
      }
      return;
    }

    // Already set up before a question was added: Drip asks the new one
    // once. Stamping first marks it asked, so it only comes back through
    // the Home card and reminders.
    // Waits while a workout is running, so the one ask isn't lost.
    final added = GoalSetup.newQuestions(goals);
    if (!_welcomed && added.isNotEmpty && !workouts.isWorkoutActive) {
      _welcomed = true;
      _arrived = false;
      // Let Home settle first.
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted || workouts.isWorkoutActive) {
        _welcomed = false;
        return;
      }
      await settings
          .setGoals(GoalSetup.stamp(goals, workouts: count, now: now));
      if (!mounted) return;
      await showGoalSetup(context,
          steps: added,
          fromReminder: true,
          healthReader: healthBodyReader(context));
      await _offerPlan();
      return;
    }

    // A new question waiting for the workout to end: don't stamp it yet,
    // or it would count as asked.
    if (added.isNotEmpty && workouts.isWorkoutActive) return;

    // Not on top of the first setup, which is a welcome of its own.
    if (_arrived) {
      _arrived = false;
      unawaited(welcomeBack(context));
    }

    final stamped = GoalSetup.stamp(goals, workouts: count, now: now);
    if (!identical(stamped, goals)) {
      await settings.setGoals(stamped);
      return; // The change comes back through the listener.
    }

    if (!_notificationsAvailable) return;
    final plan = GoalSetup.plan(goals, now: now);
    final key = plan.map((r) => '${r.id}@${r.at}').join(',');
    if (key == _planned) return;
    _planned = key;
    try {
      await NotificationService().scheduleSetupReminders(plan);
    } catch (error) {
      debugPrint('Could not schedule setup reminders: $error');
    }
  }

  Future<void> _offerPlan() => offerDripPlan(context);

  @override
  Widget build(BuildContext context) => widget.child;
}
