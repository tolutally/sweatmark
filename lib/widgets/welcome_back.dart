import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/home_greeting.dart';
import '../models/weekly_progress.dart';
import '../models/workout_model.dart';
import '../screens/active_workout_screen.dart';
import '../state/auth_notifier.dart';
import '../state/navigation/tab_navigation_notifier.dart';
import '../state/settings_notifier.dart';
import '../state/workout_notifier.dart';
import 'drip.dart';
import 'drip_celebration.dart';
import 'drip_sheet.dart';

enum WelcomeKind { none, half, full }

/// Half a screen on the first visit of a day; the whole screen once when
/// someone returns after a break. Nothing for someone new, or who already
/// trained today.
WelcomeKind welcomeKind({
  required DateTime now,
  required List<WorkoutLog> history,
  required HomeGreeting greeting,
  String? greetedDay,
  String? greetedBreak,
}) {
  if (history.isEmpty || greetedDay == dayKey(now)) return WelcomeKind.none;
  if (_daysSince(history.first, now) <= 0) return WelcomeKind.none;
  return greeting.comeback && greetedBreak != history.first.id
      ? WelcomeKind.full
      : WelcomeKind.half;
}

String dayKey(DateTime day) => '${day.year}-${day.month}-${day.day}';

int _daysSince(WorkoutLog workout, DateTime now) {
  final at = workout.timestamp.toLocal();
  // UTC days are all 24 hours long, so a clock change can't lose one.
  return DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(at.year, at.month, at.day))
      .inDays;
}

/// What Drip says: Home's own greeting, with where the week stands.
CelebrationMoment welcomeMoment({
  required WelcomeKind kind,
  required DateTime now,
  required List<WorkoutLog> history,
  required HomeGreeting greeting,
  required WeeklyProgress progress,
  required bool hasGoal,
  String? name,
}) {
  final days = _daysSince(history.first, now);
  final when = days == 1 ? 'yesterday' : '$days days ago';
  final count = progress.count;
  return CelebrationMoment(
    // Arms folded after a break, in fun: the words stay kind.
    mood: kind == WelcomeKind.full ? DripMood.stern : DripMood.hello,
    title: greeting.text(name),
    subject: kind == WelcomeKind.full
        ? 'Your last workout was $when. Any workout counts today.'
        : 'Last time: ${history.first.workoutName}, $when',
    // A zero is no welcome after a break.
    result: count == 0 && (kind == WelcomeKind.full || !hasGoal)
        ? 'Ready when you are'
        : hasGoal
            ? '$count of ${progress.goal} this week'
            : '$count ${count == 1 ? 'workout' : 'workouts'} this week',
  );
}

/// Drip welcomes someone back when the app opens on Home with nothing else
/// going on. Remembered per account, so it happens once a day.
Future<void> welcomeBack(BuildContext context, {DateTime? at}) async {
  final account = context.read<AuthNotifier?>()?.user?.uid ?? 'local';
  final dayStore = 'drip_welcome_day_$account';
  final breakStore = 'drip_welcome_break_$account';
  final SharedPreferences prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } catch (_) {
    return;
  }
  // Let Home settle, and a tapped reminder open its own screen first.
  await Future<void>.delayed(const Duration(milliseconds: 900));
  if (!context.mounted) return;
  final workouts = context.read<WorkoutNotifier>();
  final settings = context.read<SettingsNotifier>();
  final navigation = context.read<TabNavigationNotifier?>();
  if (workouts.isWorkoutActive ||
      (navigation?.currentIndex ?? 0) != 0 ||
      !(ModalRoute.of(context)?.isCurrent ?? true)) {
    return;
  }

  final now = at ?? DateTime.now();
  final history = countedWorkouts(workouts.workoutHistory, now);
  final goals = settings.userSettings.weeklyGoals;
  final progress = WeeklyProgress.calculate(history, goals, now);
  final greeting = HomeGreeting.pick(
      now: now,
      history: history,
      progress: progress,
      recordTimes: workouts.personalRecords
          .where((r) => !r.isBaseline)
          .map((r) => r.timestamp.toLocal()));
  final kind = welcomeKind(
      now: now,
      history: history,
      greeting: greeting,
      greetedDay: prefs.getString(dayStore),
      greetedBreak: prefs.getString(breakStore));
  if (kind == WelcomeKind.none) return;
  prefs.setString(dayStore, dayKey(now));
  final moment = welcomeMoment(
      kind: kind,
      now: now,
      history: history,
      greeting: greeting,
      progress: progress,
      hasGoal: goals.isNotEmpty,
      name: HomeGreeting.firstName(
          context.read<AuthNotifier?>()?.user?.displayName));

  if (kind == WelcomeKind.full) {
    prefs.setString(breakStore, history.first.id);
    await showDripCelebration(context, moment,
        haptics: settings.hapticFeedbackEnabled);
    return;
  }
  final start = await showDripSheet(context, moment,
      action: 'Start workout', haptics: false);
  if (start != true || !context.mounted) return;
  await workouts.resumeOrStart();
  if (!context.mounted) return;
  await Navigator.push(context,
      MaterialPageRoute<void>(builder: (_) => const ActiveWorkoutScreen()));
}
