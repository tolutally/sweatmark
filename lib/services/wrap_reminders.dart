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

/// When to remind people a wrap is ready, until they open it. It is featured
/// for ten days; these five are enough without nagging.
class WrapReminders {
  /// The month after the wrap's own (0 or 1), the day, and the local time.
  static const times = [
    (month: 0, day: MonthlyWrap.opensOn, hour: 10, minute: 0),
    (month: 0, day: MonthlyWrap.opensOn, hour: 18, minute: 30),
    (month: 1, day: 1, hour: 10, minute: 0),
    (month: 1, day: 4, hour: 18, minute: 30),
    (month: 1, day: MonthlyWrap.featuredUntil, hour: 18, minute: 30),
  ];

  /// Notification IDs used for wrap reminders: two blocks that alternate by
  /// month, so this month's and next month's never collide.
  static const firstId = 1100;
  static final allIds = [
    for (var i = 0; i < 20; i++) firstId + i,
  ];

  /// IDs of every reminder for [month]'s wrap.
  static List<int> idsFor(DateTime month) => [
        for (var i = 0; i < times.length; i++)
          firstId + (month.month % 2) * 10 + i
      ];

  /// Reminders still to come after [now]: for last month's wrap and,
  /// scheduled ahead so they arrive even if the app isn't opened, this
  /// month's. Only for wraps with workouts that haven't been opened.
  /// December's are for the whole year's wrap, so [trained] is asked about
  /// the year then.
  static List<WrapReminder> plan(
      {required DateTime now,
      required bool Function(DateTime month) trained,
      required bool Function(DateTime month) opened}) {
    final reminders = <WrapReminder>[];
    for (final month in [
      DateTime(now.year, now.month - 1),
      DateTime(now.year, now.month),
    ]) {
      if (!trained(month) || opened(month)) continue;
      final year = MonthlyWrap.isYears(month);
      final name = year ? '${month.year}' : DateFormat('MMMM').format(month);
      final ids = idsFor(month);
      for (final (i, time) in times.indexed) {
        final at = DateTime(month.year, month.month + time.month, time.day,
            time.hour, time.minute);
        if (!at.isAfter(now)) continue;
        final (title, body) = switch (i) {
          0 => (
              'Your $name wrap is ready 🎬',
              year
                  ? 'Your whole year with Drip, in one film.'
                  : 'See your workouts, PRs and go-to lift in motion.'
            ),
          1 => (
              'Your $name, as a short film 🎬',
              'Watch it, then share the video or the image.'
            ),
          2 => (
              'That’s $name, done 🎬',
              year
                  ? 'Your wrap now covers the whole year.'
                  : 'Your wrap now covers the whole month.'
            ),
          3 => (
              'Seen your $name wrap yet? 🎬',
              'Drip has been waiting to show you.'
            ),
          _ => (
              'Last chance: your $name wrap 🎬',
              'It leaves Home tonight. Watch your '
                  '${year ? 'year' : 'month'} and share it.'
            ),
        };
        reminders.add(WrapReminder(
            id: ids[i], at: at, month: month, title: title, body: body));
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
