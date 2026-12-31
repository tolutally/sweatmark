import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/monthly_stats.dart';
import '../models/monthly_wrap.dart';
import '../services/notification_service.dart';
import '../services/wrap_reminders.dart';
import '../state/auth_notifier.dart';
import '../state/navigation/tab_navigation_notifier.dart';
import '../state/workout_notifier.dart';

/// Whether real notifications are available (not under `flutter test`).
final bool _notificationsAvailable =
    !Platform.environment.containsKey('FLUTTER_TEST');

/// The account wrap reminders are kept for.
String _account(BuildContext context) =>
    context.read<AuthNotifier?>()?.user?.uid ?? 'local';

/// Records that [month]'s wrap was watched, so its reminders stop. The
/// year's wrap goes by its December.
void markWrapWatched(BuildContext context, DateTime month) {
  final account = _account(context);
  unawaited(() async {
    try {
      await WrapReminders.markOpened(account, month);
      if (_notificationsAvailable) {
        await NotificationService().cancelWrapReminders(month);
      }
    } catch (error) {
      debugPrint('Could not update wrap reminders: $error');
    }
  }());
}

/// Keeps "your wrap is ready" reminders in step with the workout history,
/// and opens a wrap when one of them is tapped, even one that launched the
/// app.
class WrapLauncher extends StatefulWidget {
  final Widget child;
  const WrapLauncher({super.key, required this.child});

  @override
  State<WrapLauncher> createState() => _WrapLauncherState();
}

class _WrapLauncherState extends State<WrapLauncher> {
  StreamSubscription<String>? _taps;
  WorkoutNotifier? _workouts;
  Timer? _debounce;
  String? _planned;

  @override
  void initState() {
    super.initState();
    if (!_notificationsAvailable) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final service = NotificationService();
      _taps = service.taps.listen(_open);
      service.launchPayload().then(_open).catchError((_) {});
      final workouts = _workouts = context.read<WorkoutNotifier>();
      workouts.addListener(_queueSync);
      workouts.ready.then((_) => _sync()).catchError((_) {});
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _taps?.cancel();
    _workouts?.removeListener(_queueSync);
    super.dispose();
  }

  void _open(String? payload) {
    final month = WrapReminder.monthOf(payload);
    if (month == null || !mounted) return;
    // Close anything on top (e.g. the workout screen) to show Stats.
    Navigator.of(context).popUntil((route) => route.isFirst);
    context.read<TabNavigationNotifier>().openWrap(month);
  }

  void _queueSync() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), _sync);
  }

  Future<void> _sync() async {
    final workouts = _workouts;
    if (!mounted || workouts == null) return;
    final account = _account(context);
    final history = workouts.workoutHistory;
    final now = DateTime.now();
    final months = [
      DateTime(now.year, now.month - 1),
      DateTime(now.year, now.month),
    ];
    final opened = {
      for (final m in months) m: await WrapReminders.isOpened(account, m),
    };
    final plan = WrapReminders.plan(
      now: now,
      trained: (month) =>
          MonthlyStats.calculate(history, month,
                  now: now, year: MonthlyWrap.isYears(month))
              .workouts >
          0,
      opened: (month) => opened[month] ?? false,
    );
    // Only reschedule when something changed.
    final key = plan.map((r) => '${r.id}@${r.at}').join(',');
    if (key == _planned) return;
    _planned = key;
    try {
      await NotificationService().scheduleWrapReminders(plan);
    } catch (error) {
      debugPrint('Could not schedule wrap reminders: $error');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
