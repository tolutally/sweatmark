import 'weekly_progress.dart';
import 'workout_model.dart';

/// The workouts that count for the greeting: real ones with a finished set,
/// newest first.
List<WorkoutLog> countedWorkouts(List<WorkoutLog> workouts, DateTime now) =>
    workouts
        .where((w) =>
            !w.isTestData &&
            !w.timestamp.isAfter(now) &&
            w.exercises.any(
                (e) => e.sets.any((s) => s.isCompleted && !s.isSuperSetRest)))
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

/// The greeting at the top of Home, with the person's name woven in. It
/// follows what they've done (trained today, a new PR, a streak, a break)
/// and otherwise the time of day. The wording changes by day, never on
/// every rebuild.
class HomeGreeting {
  /// Text before and after the name, when there is a name.
  final String before;
  final String after;

  /// The whole line when there is no name.
  final String noName;

  /// They are back after a break of some days.
  final bool comeback;

  const HomeGreeting(this.before, this.after, this.noName,
      {this.comeback = false});

  /// [line] uses `{name}` where the name goes.
  factory HomeGreeting._of(String line, String noName,
      {bool comeback = false}) {
    final at = line.indexOf('{name}');
    return HomeGreeting(
        line.substring(0, at), line.substring(at + '{name}'.length), noName,
        comeback: comeback);
  }

  String text(String? name) =>
      name == null || name.isEmpty ? noName : '$before$name$after';

  /// The first word of a display name: "Toni Smith" → "Toni".
  static String? firstName(String? displayName) {
    final name = displayName?.trim() ?? '';
    if (name.isEmpty) return null;
    return name.split(RegExp(r'\s+')).first;
  }

  /// [history] is the completed workouts, newest first; [recordTimes] the
  /// times of new personal records.
  static HomeGreeting pick({
    required DateTime now,
    required List<WorkoutLog> history,
    required WeeklyProgress progress,
    Iterable<DateTime> recordTimes = const [],
    bool historyKnown = true,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final dayOfYear = today.difference(DateTime(now.year)).inDays;
    HomeGreeting one(List<(String, String)> lines, {bool comeback = false}) {
      final (line, noName) = lines[dayOfYear % lines.length];
      return HomeGreeting._of(line, noName, comeback: comeback);
    }

    final last = history.isEmpty ? null : history.first.timestamp.toLocal();
    final trainedToday = last != null && !last.isBefore(today);
    final goalMet = progress.count >= progress.goal;
    final weeks = progress.streak;
    final recentRecord = recordTimes.any(
        (t) => !t.isAfter(now) && now.difference(t) < const Duration(days: 2));

    if (trainedToday && goalMet) {
      return one([
        ('Goal smashed, {name}.', 'Goal smashed this week.'),
        ('Week complete. Proud of you, {name}.', 'Week complete. Nicely done.'),
      ]);
    }
    if (trainedToday) {
      return one([
        ('Nice work today, {name}.', 'Nice work today.'),
        ('That\'s one in the bag, {name}.', 'That\'s one in the bag.'),
      ]);
    }
    if (recentRecord) {
      return one([
        ('{name}, that PR still looks good.', 'That PR still looks good.'),
        ('New PR energy, {name}.', 'New PR energy.'),
      ]);
    }
    if (goalMet) {
      return one([
        ('Goal done, {name}. Bonus round?', 'Goal done. Bonus round?'),
      ]);
    }
    if (weeks >= 2) {
      return one([
        ('$weeks weeks strong, {name}.', '$weeks weeks strong.'),
        ('{name}, that\'s $weeks weeks in a row.', '$weeks weeks in a row.'),
      ]);
    }
    // While history is loading, don't welcome a regular as new.
    if (last == null && historyKnown) {
      return one([
        ('Welcome, {name}. Let\'s start.', 'Welcome. Let\'s start.'),
        ('Let\'s get you moving, {name}.', 'Let\'s get you moving.'),
      ]);
    }
    if (last != null &&
        today.difference(DateTime(last.year, last.month, last.day)).inDays >=
            5) {
      return one([
        ('Missed you, {name}.', 'Missed you.'),
        ('Ready for a comeback, {name}?', 'Ready for a comeback?'),
      ], comeback: true);
    }
    if (now.weekday == DateTime.monday && now.hour >= 5 && now.hour < 17) {
      return one([
        ('Fresh week, {name}.', 'Fresh week, fresh start.'),
      ]);
    }
    final hour = now.hour;
    if (hour < 5) {
      return one([
        ('Up late, {name}?', 'Up late?'),
        ('Night owl mode, {name}?', 'Night owl mode?'),
      ]);
    }
    if (hour < 7) {
      return one([
        ('Up early, {name}?', 'Up early?'),
        ('Rise and grind, {name}.', 'Rise and grind.'),
      ]);
    }
    if (hour < 12) {
      return one([
        ('Good morning, {name}.', 'Good morning.'),
        ('Morning, {name}. Ready?', 'Morning. Ready to train?'),
      ]);
    }
    if (hour < 17) {
      return one([
        ('Good afternoon, {name}.', 'Good afternoon.'),
        ('Midday lift, {name}?', 'Midday lift?'),
      ]);
    }
    if (hour < 22) {
      return one([
        ('Good evening, {name}.', 'Good evening.'),
        ('Evening session, {name}?', 'Evening session?'),
      ]);
    }
    return one([
      ('Late one, {name}?', 'Late one?'),
      ('Night owl, {name}?', 'Night owl?'),
    ]);
  }
}
