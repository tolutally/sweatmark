import 'dart:math' as math;

import 'exercise_model.dart';
import 'health_activity.dart';
import 'monthly_stats.dart';
import '../services/pr_service.dart';

/// A month's highlights for the shareable wrap, built from what Stats
/// already shows. Anything not recorded is null or empty so the card can
/// leave it out instead of showing zero.
class MonthlyWrap {
  /// First day of the month.
  final DateTime month;

  /// The month is still going and its wrap isn't open yet.
  final bool soFar;
  final int workouts;
  final int activeDays;

  /// Most days trained in a row this month.
  final int longestStreak;

  /// Null when no workout has a recorded time.
  final int? totalSeconds;
  final int strengthSets;

  /// Null when no set has a known weight unit.
  final double? volumeKg;

  /// Workouts with completed cardio, and the time and distance logged in
  /// those sets. Distance is null when none had a known unit.
  final int cardioSessions;
  final int cardioSeconds;
  final double? cardioKm;

  /// Most-trained muscle groups, by completed sets, at most three.
  final List<String> topMuscles;

  /// The exercise with the most completed non-cardio sets, and its
  /// demonstration when it has one.
  final ({String name, int sets, String? media})? topExercise;

  /// The cardio exercise with the most logged time (then sets).
  final ({String name, String? media})? topCardio;

  /// New personal records this month, newest first.
  final List<PersonalRecord> records;

  /// Workouts compared with the previous month (to the same day while
  /// [soFar]). Null when there's nothing to compare against.
  final int? workoutChange;

  /// Training time and weight lifted compared with the previous month, as a
  /// share: .25 is a quarter more, -.25 a quarter less. Null unless both
  /// months were recorded in full, so a missing time never reads as a drop.
  final double? timeChange;
  final double? volumeChange;

  /// Apple Health movement for the month, when Health is on and has data.
  final HealthSummary? health;

  /// Days covered, for Health daily averages.
  final int days;

  /// Whether each day of the month (1st first) had a workout, up to [days].
  final List<bool> trainedDays;

  const MonthlyWrap({
    required this.month,
    required this.soFar,
    required this.workouts,
    required this.activeDays,
    required this.longestStreak,
    required this.totalSeconds,
    required this.strengthSets,
    required this.volumeKg,
    this.cardioSessions = 0,
    this.cardioSeconds = 0,
    this.cardioKm,
    required this.topMuscles,
    required this.topExercise,
    this.topCardio,
    required this.records,
    required this.workoutChange,
    this.timeChange,
    this.volumeChange,
    required this.health,
    required this.days,
    this.trainedDays = const [],
  });

  factory MonthlyWrap.from({
    required DateTime month,
    required MonthlyStats stats,
    required MonthlyStats previous,
    required Iterable<PersonalRecord> records,
    required DateTime now,
    Map<String, Exercise> catalog = const {},
    HealthSummary? health,
  }) {
    final running = month.year == now.year && month.month == now.month;
    final soFar = running && now.day < opensOn;
    final days = running ? now.day : stats.dailyWorkouts.length;

    var longest = 0;
    var run = 0;
    for (final count in stats.dailyWorkouts.take(days)) {
      run = count > 0 ? run + 1 : 0;
      if (run > longest) longest = run;
    }

    final muscles = stats.muscleSets.entries
        .where((e) => e.key != 'Unspecified' && e.value > 0)
        .toList()
      ..sort((a, b) => b.value != a.value
          ? b.value.compareTo(a.value)
          : a.key.compareTo(b.key));

    final sets = <String, ({String name, int sets, String? media})>{};
    final cardio =
        <String, ({String name, int seconds, int sets, String? media})>{};
    for (final workout in stats.loggedWorkouts) {
      for (final exercise in workout.exercises) {
        if (MonthlyStats.isCardio(exercise, catalog[exercise.exerciseId])) {
          final done = exercise.sets.where((s) => s.isWorkingSet);
          if (done.isEmpty) continue;
          final id = exercise.exerciseId;
          final before = cardio[id];
          cardio[id] = (
            name: exercise.exerciseName ?? catalog[id]?.name ?? 'Cardio',
            seconds: done.fold(before?.seconds ?? 0,
                (sum, s) => sum + math.max(0, s.durationSeconds ?? 0)),
            sets: (before?.sets ?? 0) + done.length,
            media: catalog[id]?.gifUrl ?? exercise.gifUrl ?? before?.media,
          );
          continue;
        }
        final count = exercise.sets.where((s) => s.isWorkingSet).length;
        if (count == 0) continue;
        final id = exercise.exerciseId;
        sets[id] = (
          name: exercise.exerciseName ?? catalog[id]?.name ?? 'Exercise',
          sets: (sets[id]?.sets ?? 0) + count,
          media: catalog[id]?.gifUrl ?? exercise.gifUrl ?? sets[id]?.media,
        );
      }
    }
    final top = sets.values.toList()
      ..sort((a, b) => b.sets != a.sets
          ? b.sets.compareTo(a.sets)
          : a.name.compareTo(b.name));

    final moves = cardio.values.toList()
      ..sort((a, b) => b.seconds != a.seconds
          ? b.seconds.compareTo(a.seconds)
          : b.sets != a.sets
              ? b.sets.compareTo(a.sets)
              : a.name.compareTo(b.name));

    // With days still to go, being behind a whole month says nothing yet.
    final unfinished = running && !soFar;
    double? share(num now, num before, bool known) =>
        known && before > 0 && !(unfinished && now < before)
            ? (now - before) / before
            : null;
    bool timed(MonthlyStats s) =>
        s.workouts > 0 && s.timedWorkouts == s.workouts;
    bool weighed(MonthlyStats s) =>
        s.weightedSets > 0 && s.unknownWeightSets == 0;

    final monthRecords = records
        .where((r) =>
            !r.isBaseline &&
            r.timestamp.toLocal().year == month.year &&
            r.timestamp.toLocal().month == month.month)
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    return MonthlyWrap(
      month: DateTime(month.year, month.month),
      soFar: soFar,
      workouts: stats.workouts,
      activeDays: stats.activeDays,
      longestStreak: longest,
      totalSeconds: stats.timedWorkouts == 0 ? null : stats.totalSeconds,
      strengthSets: stats.strengthSets,
      volumeKg: stats.weightedSets == 0 ? null : stats.volumeKg,
      cardioSessions: stats.cardioSessions,
      cardioSeconds: stats.cardioSeconds,
      cardioKm: stats.distanceSets == 0 ? null : stats.distanceKm,
      topMuscles: [for (final e in muscles.take(3)) e.key],
      topExercise: top.isEmpty ? null : top.first,
      topCardio: moves.isEmpty
          ? null
          : (name: moves.first.name, media: moves.first.media),
      records: monthRecords,
      workoutChange: previous.workouts == 0 ||
              (unfinished && stats.workouts < previous.workouts)
          ? null
          : stats.workouts - previous.workouts,
      timeChange: share(stats.totalSeconds, previous.totalSeconds,
          timed(stats) && timed(previous)),
      volumeChange: share(stats.volumeKg, previous.volumeKg,
          weighed(stats) && weighed(previous)),
      health: health == null || health.isEmpty ? null : health,
      days: days,
      trainedDays: [for (final n in stats.dailyWorkouts.take(days)) n > 0],
    );
  }

  /// How a finished month signs off on its card, as in "October, filled up".
  /// All true of any month, busy or quiet, and none that slang turns sour
  /// ("bottled it", "tanked"). Seven, so they shift from year to year.
  static const signOffs = [
    'drop by drop',
    'topped up',
    'well earned',
    'sweat and all',
    'filled up',
    'in full flow',
    'to the brim',
  ];

  /// The same month always gets the same words, so a video made again matches.
  String get signOff =>
      signOffs[(month.year * 12 + month.month) % signOffs.length];

  /// The month before this one, such as "September".
  String get previousMonthName =>
      _monthName(month: DateTime(month.year, month.month - 1));

  /// Whether there's anything to wrap up.
  bool get isEmpty => workouts == 0;

  /// A wrap opens on this day of its month, and stays featured up to and
  /// including [featuredUntil] of the next. Until the month is over it keeps
  /// counting new workouts.
  static const opensOn = 28;
  static const featuredUntil = 6;

  /// The month whose wrap is featured now, December included; null in between.
  static DateTime? featuredWindow(DateTime now) => now.day >= opensOn
      ? DateTime(now.year, now.month)
      : now.day <= featuredUntil
          ? DateTime(now.year, now.month - 1)
          : null;

  /// December has no wrap of its own: the whole year's takes its place.
  static bool isYears(DateTime month) => month.month == DateTime.december;

  static bool isReady(DateTime month, DateTime now) =>
      !isYears(month) &&
      !now.isBefore(DateTime(month.year, month.month, opensOn));

  /// The monthly wrap to feature now. Past wraps stay available from their
  /// month in Stats.
  static DateTime? featuredMonth(DateTime now) {
    final month = featuredWindow(now);
    return month == null || isYears(month) ? null : month;
  }

  /// Recommended weekly cardio, in minutes (WHO guideline for adults).
  static const weeklyCardioMinutes = 150;

  /// A daily step target for the steps ring.
  static const dailySteps = 10000;

  /// Share of the month's days so far with a workout.
  double get activeShare => days == 0 ? 0 : activeDays / days;

  /// Logged cardio against [weeklyCardioMinutes], over the days covered.
  double get cardioShare {
    final goal = weeklyCardioMinutes * days / 7;
    return goal <= 0 ? 0 : cardioSeconds / 60 / goal;
  }

  /// Distance logged in cardio sets, or walked and run in Apple Health when
  /// none was logged. Null with neither.
  double? get movedKm {
    final km = cardioKm ?? health?.distanceKm;
    return km == null || km <= 0 ? null : km;
  }

  /// Whether there's cardio time, distance or steps to show.
  bool get hasMovement =>
      cardioSeconds >= 60 || movedKm != null || stepsPerDay != null;

  /// Average daily steps from Apple Health, or null without step data.
  double? get stepsPerDay => health?.perDay(health?.steps, days);

  /// A short, upbeat headline and a line of detail, chosen from the
  /// month's best result. Never invents anything that wasn't logged.
  ({String title, String detail}) get cheer {
    final month = _monthName(month: this.month);
    final change = workoutChange;
    if (records.length > 1) {
      return (
        title: 'New PRs unlocked.',
        detail:
            '${records.length} personal records in $month. You’re getting stronger.'
      );
    }
    if (change != null && change > 0) {
      return (
        title: 'Leveling up.',
        detail:
            '$change more ${change == 1 ? 'workout' : 'workouts'} than last month. Keep climbing.'
      );
    }
    if (records.length == 1) {
      return (
        title: 'New PR unlocked.',
        detail: 'You beat a personal best in $month. Stronger than last time.'
      );
    }
    if (longestStreak >= 3) {
      return (
        title: '$longestStreak days straight.',
        detail: 'That’s what consistency looks like.'
      );
    }
    if (activeDays >= 12) {
      return (
        title: 'You kept showing up.',
        detail: '$activeDays active days in $month. That’s the habit.'
      );
    }
    if ((stepsPerDay ?? 0) >= dailySteps) {
      return (
        title: 'On the move.',
        detail: 'Over ${_thousands(dailySteps)} steps a day on average.'
      );
    }
    if (soFar) {
      return (
        title: '$month is just getting started.',
        detail: 'Every session counts. Keep it rolling.'
      );
    }
    return (
      title: workouts == 1 ? 'You showed up.' : 'Work put in.',
      detail: 'Every rep counts. Next month, go again.'
    );
  }

  static String _thousands(int value) => value >= 1000
      ? '${value ~/ 1000},${(value % 1000).toString().padLeft(3, '0')}'
      : '$value';

  static String _monthName({required DateTime month}) => const [
        'January', 'February', 'March', 'April', 'May', 'June', 'July', //
        'August', 'September', 'October', 'November', 'December'
      ][month.month - 1];
}
