import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/monthly_wrap.dart';

/// One "your wrap is ready" notification.
class WrapReminder {
  final int id;
  final DateTime at;

  /// The month the wrap covers.
  final DateTime month;
  final String title;
  final String body;
  const WrapReminder(
      {required this.id,
      required this.at,
      required this.month,
      required this.title,
      required this.body});

  /// Opens this month's wrap when the notification is tapped.
  String get payload => payloadFor(month);

  static String payloadFor(DateTime month) =>
      'wrap:${DateFormat('yyyy-MM').format(month)}';

  /// The month in a wrap payload, or null for any other notification.
  static DateTime? monthOf(String? payload) {
    final match = RegExp(r'^wrap:(\d{4})-(\d{2})$').firstMatch(payload ?? '');
    if (match == null) return null;
    return DateTime(int.parse(match[1]!), int.parse(match[2]!));
  }
}

/// When to remind people their monthly wrap is ready: the 1st to the 4th of
/// the next month, morning and evening, until they open it.
class WrapReminders {
  /// Local times of day the reminders go out.
  static const times = [(10, 0), (18, 30)];

  /// Notification IDs used for wrap reminders: two blocks that alternate by
  /// month, so this month's and next month's never collide.
  static const firstId = 1100;
  static final allIds = [
    for (var i = 0; i < 20; i++) firstId + i,
  ];

  static int idFor(DateTime month, int day, int slot) =>
      firstId + (month.month % 2) * 10 + (day - 1) * times.length + slot;

  /// IDs of every reminder for [month]'s wrap.
  static List<int> idsFor(DateTime month) => [
        for (var day = 1; day <= MonthlyWrap.featuredDays; day++)
          for (var slot = 0; slot < times.length; slot++)
            idFor(month, day, slot)
      ];

  /// Reminders still to come after [now]: for last month's wrap (if it has
  /// workouts and hasn't been opened) and, scheduled ahead so they arrive
  /// even if the app isn't opened, for this month's (if it has workouts so
  /// far).
  static List<WrapReminder> plan(
      {required DateTime now,
      required bool Function(DateTime month) trained,
      required bool Function(DateTime month) opened}) {
    final reminders = <WrapReminder>[];
    for (final shown in [
      DateTime(now.year, now.month),
      DateTime(now.year, now.month + 1),
    ]) {
      final month = DateTime(shown.year, shown.month - 1);
      if (!trained(month) || opened(month)) continue;
      final name = DateFormat('MMMM').format(month);
      for (var day = 1; day <= MonthlyWrap.featuredDays; day++) {
        for (final (slot, (hour, minute)) in times.indexed) {
          final at = DateTime(shown.year, shown.month, day, hour, minute);
          if (!at.isAfter(now)) continue;
          final last = day == MonthlyWrap.featuredDays && slot == 1;
          reminders.add(WrapReminder(
            id: idFor(month, day, slot),
            at: at,
            month: month,
            title: last
                ? 'Last chance: your $name wrap 🎬'
                : slot == 0
                    ? 'Your $name wrap is ready 🎬'
                    : 'Your $name, as a short film 🎬',
            body: last
                ? 'It leaves Home tonight. Watch your month and share it.'
                : slot == 0
                    ? 'See your workouts, PRs and go-to lift in motion.'
                    : 'Watch it, then share the video or the image.',
          ));
        }
      }
    }
    return reminders;
  }

  static String _key(String account, DateTime month) =>
      'wrapOpened:$account:${DateFormat('yyyy-MM').format(month)}';

  /// Remembers that [month]'s wrap was opened, so its reminders stop.
  static Future<void> markOpened(String account, DateTime month) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(account, month), true);
  }

  static Future<bool> isOpened(String account, DateTime month) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(account, month)) ?? false;
  }
}
