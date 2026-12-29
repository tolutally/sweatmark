import 'dart:math' as math;

import '../data/exercise_catalog.dart';
import 'exercise_model.dart';
import 'health_activity.dart';
import 'monthly_stats.dart';
import 'monthly_wrap.dart';
import 'workout_model.dart';

/// The parts of the body the wrap's figure can fill.
enum BodyPart {
  arms('Arms'),
  legs('Legs'),
  back('Back'),
  chest('Chest'),
  shoulders('Shoulders'),
  core('Core');

  final String label;
  const BodyPart(this.label);

  /// The part a logged muscle group belongs to, or null when unknown.
  static BodyPart? of(String muscle) => switch (muscle.trim().toLowerCase()) {
        'biceps' || 'triceps' || 'forearms' || 'arms' || 'upper arms' => arms,
        'lower arms' => arms,
        'quadriceps' || 'quads' || 'hamstrings' || 'calves' || 'glutes' => legs,
        'legs' || 'upper legs' || 'lower legs' || 'hips' => legs,
        'adductors' || 'abductors' => legs,
        'back' || 'upper back' || 'lower back' || 'lats' || 'traps' => back,
        'chest' || 'pecs' || 'serratus' => chest,
        'shoulders' || 'delts' || 'neck' => shoulders,
        'core' || 'abs' || 'obliques' || 'waist' => core,
        _ => null,
      };
}

/// An exercise and how many working sets it got.
typedef YearExercise = ({String name, int sets, String? media});

/// A lift that got heavier: what it started the year at and its best since.
typedef YearJump = ({String name, double fromKg, double toKg, String? media});

/// One workout: how long it took, when, and what it trained most (up to two).
typedef YearSession = ({int seconds, DateTime day, List<BodyPart> parts});

/// Something everyone can picture, and how many of it were lifted.
enum LiftedThing {
  /// An empty Boeing 747-400. Published figures run from about 179,000 to
  /// 187,000 kg; the heaviest keeps "more than" true.
  jet(187000, 'jumbo jet', 'jumbo jets'),

  /// An empty city bus.
  bus(13000, 'city bus', 'city buses'),
  car(1500, 'car', 'cars');

  final double kg;
  final String one, many;
  const LiftedThing(this.kg, this.one, this.many);
}

/// A finished year's highlights for its wrap. Anything that wasn't recorded
/// is null or empty, so the film leaves that page out and never shows zero.
class YearlyWrap {
  final int year;

  /// The day they started, when it was partway through the year; the wrap
  /// then covers the time since, not a year with empty months.
  final DateTime? started;
  final int workouts;

  /// Workouts in each month, January first.
  final List<int> months;

  /// Null when no workout has a recorded time.
  final int? totalSeconds;

  /// The average over workouts with a recorded time.
  final int? averageSeconds;

  /// The longest and shortest workouts, over those with a believable time.
  /// Null when there are too few to compare.
  final ({YearSession longest, YearSession shortest})? sessions;

  /// Workouts started in each hour of the day, and on each weekday (Monday
  /// first), by the phone's clock.
  final List<int> hours;
  final List<int> weekdays;

  /// Of the workouts in each hour, those started in its first half.
  final List<int> firstHalves;

  /// The working sets done on each day from [firstDay] to December 31st.
  final List<int> dailySets;

  /// Whether each calendar week of the year (52 or 53, Monday first) had a
  /// workout, from the week they started when that was partway through.
  final List<bool> trainedWeeks;

  /// Most days in a row without a workout, between two workouts.
  final int longestBreak;

  /// Working sets for each part trained, most first.
  final List<({BodyPart part, int sets})> parts;

  /// The most-trained exercises, at most four.
  final List<YearExercise> exercises;

  /// The lifts that went up most, at most three.
  final List<YearJump> jumps;

  /// Whether every lift in [jumps] was already being trained in January.
  final bool jumpsFromJanuary;

  /// Null when no set has a known weight unit.
  final double? volumeKg;
  final int sets;
  final int reps;

  /// Time and distance logged in cardio sets. Distance is null when none had
  /// a known unit.
  final int cardioSeconds;
  final double? cardioKm;

  /// The cardio exercise with the most logged time (then sets).
  final ({String name, String? media})? topCardio;

  /// From Apple Health; null without it.
  final int? steps;
  final double? stepsPerDay;
  final double? walkedKm;

  /// Logged cardio in minutes a week, averaged over the whole year, with
  /// running counted double as the guideline does for hard exercise.
  final double weeklyCardioMinutes;

  /// Days a week with strength sets, averaged over the whole year.
  final double weeklyStrengthDays;

  const YearlyWrap({
    required this.year,
    this.started,
    required this.workouts,
    required this.months,
    this.totalSeconds,
    this.averageSeconds,
    this.sessions,
    this.hours = const [],
    this.weekdays = const [],
    this.firstHalves = const [],
    this.dailySets = const [],
    this.trainedWeeks = const [],
    this.longestBreak = 0,
    this.parts = const [],
    this.exercises = const [],
    this.jumps = const [],
    this.jumpsFromJanuary = false,
    this.volumeKg,
    this.sets = 0,
    this.reps = 0,
    this.cardioSeconds = 0,
    this.cardioKm,
    this.topCardio,
    this.steps,
    this.stepsPerDay,
    this.walkedKm,
    this.weeklyCardioMinutes = 0,
    this.weeklyStrengthDays = 0,
  });

  factory YearlyWrap.from({
    required int year,
    required Iterable<WorkoutLog> history,
    required DateTime now,
    Map<String, Exercise> catalog = const {},
    Map<String, int> durations = const {},
    HealthSummary? health,
  }) {
    final stats = MonthlyStats.calculate(history, DateTime(year),
        catalog: catalog, now: now, year: true, durations: durations);
    final started = startedIn(year, history, now);
    final (weeks, longestBreak) = _weeks(year, history, now);

    final parts = <BodyPart, int>{};
    for (final entry in stats.muscleSets.entries) {
      final part = BodyPart.of(entry.key);
      if (part != null) parts[part] = (parts[part] ?? 0) + entry.value;
    }
    final (jumps, january) = _jumps(stats, catalog);
    final hours = List.filled(24, 0), weekdays = List.filled(7, 0);
    final firstHalves = List.filled(24, 0);
    final daily = <DateTime, int>{};
    for (final workout in stats.loggedWorkouts) {
      final at = workout.timestamp.toLocal();
      hours[at.hour]++;
      weekdays[at.weekday - 1]++;
      if (at.minute < 30) firstHalves[at.hour]++;
      final sets = workout.exercises
          .fold(0, (n, e) => n + e.sets.where((s) => s.isWorkingSet).length);
      daily.update(_date(at), (n) => n + sets, ifAbsent: () => sets);
    }
    final (topCardio, effort, strengthDays) = _cardio(stats, catalog);
    // Only the days there were to train on: since they started, up to today.
    final from = _date(started ?? DateTime(year));
    final end = _date(now).add(const Duration(days: 1));
    final newYear = DateTime.utc(year + 1);
    final days =
        (end.isBefore(newYear) ? end : newYear).difference(from).inDays;

    return YearlyWrap(
      year: year,
      started: started,
      workouts: stats.workouts,
      months: List.unmodifiable(stats.monthlyWorkouts),
      totalSeconds: stats.timedWorkouts == 0 ? null : stats.totalSeconds,
      averageSeconds: stats.averageSeconds,
      sessions: _sessions(stats, catalog, durations),
      hours: hours,
      weekdays: weekdays,
      firstHalves: firstHalves,
      dailySets: [
        for (var day = from;
            day.isBefore(newYear);
            day = day.add(const Duration(days: 1)))
          daily[day] ?? 0
      ],
      trainedWeeks: started == null
          ? weeks
          : weeks.skipWhile((trained) => !trained).toList(),
      longestBreak: longestBreak,
      parts: [
        for (final e in parts.entries) (part: e.key, sets: e.value),
      ]..sort((a, b) => b.sets != a.sets
          ? b.sets.compareTo(a.sets)
          : a.part.index.compareTo(b.part.index)),
      exercises: _exercises(stats, catalog),
      jumps: jumps,
      jumpsFromJanuary: january,
      volumeKg: stats.weightedSets == 0 ? null : stats.volumeKg,
      sets: stats.strengthSets,
      reps: stats.reps,
      cardioSeconds: stats.cardioSeconds,
      cardioKm: stats.distanceSets == 0 ? null : stats.distanceKm,
      topCardio: topCardio,
      steps: health?.steps,
      stepsPerDay: health?.perDay(health.steps, days),
      walkedKm: health?.distanceKm,
      // A few good weeks aren't a habit to compare with anyone's.
      weeklyCardioMinutes: days < 56 ? 0 : effort / 60 / (days / 7),
      weeklyStrengthDays: days < 56 ? 0 : strengthDays / (days / 7),
    );
  }

  /// A year's wrap takes the place of December's, so it opens and is featured
  /// on the same days as any month's.
  static bool isReady(int year, DateTime now) =>
      !now.isBefore(DateTime(year, DateTime.december, MonthlyWrap.opensOn));

  /// The year whose wrap is featured now, or null. Older wraps stay available
  /// from their year in Stats.
  static int? featuredYear(DateTime now) {
    final month = MonthlyWrap.featuredWindow(now);
    return month != null && MonthlyWrap.isYears(month) ? month.year : null;
  }

  static bool _counts(WorkoutLog w, DateTime now) =>
      !w.isTestData &&
      !w.timestamp.isAfter(now) &&
      w.exercises.any((e) => e.sets.any((s) => s.isWorkingSet));

  /// The day of someone's first workout ever, when that was partway through
  /// [year]: in February or later. Null when they trained before that.
  static DateTime? startedIn(
      int year, Iterable<WorkoutLog> history, DateTime now) {
    DateTime? first;
    for (final w in history) {
      if (!_counts(w, now)) continue;
      if (first == null || w.timestamp.isBefore(first)) first = w.timestamp;
    }
    final day = first?.toLocal();
    return day != null && day.year == year && day.month > DateTime.january
        ? DateTime(day.year, day.month, day.day)
        : null;
  }

  bool get isEmpty => workouts == 0;

  /// The first month covered (0 is January).
  int get firstMonth => (started?.month ?? 1) - 1;

  /// The first day covered.
  DateTime get firstDay => started ?? DateTime(year);

  /// How many months it covers.
  int get monthCount => 12 - firstMonth;

  /// The fullest month (0 is January); the first of them on a tie.
  int get fullestMonth => months.indexOf(months.reduce(math.max));

  /// The one month that beat all the others, or null on a tie.
  int? get biggestMonth {
    final most = months[fullestMonth];
    return months.where((n) => n == most).length == 1 ? fullestMonth : null;
  }

  /// How full a month's Drip is. Bent so quieter months look clearly emptier
  /// than the biggest one.
  double monthLevel(int month) {
    final most = months[fullestMonth];
    return most == 0
        ? 0
        : math.pow(months[month] / most, 1.6).toDouble().clamp(0.0, 1.0);
  }

  int get weeks => trainedWeeks.length;

  /// The most weeks in a row with a workout: the first week and how many.
  ({int from, int weeks}) get bestRun {
    var best = (from: 0, weeks: 0), run = 0;
    for (final (i, trained) in trainedWeeks.indexed) {
      run = trained ? run + 1 : 0;
      if (run > best.weeks) best = (from: i - run + 1, weeks: run);
    }
    return best;
  }

  /// Workouts in an average week, or null when that is under two or there are
  /// too few weeks to call it a habit.
  int? get workoutsPerWeek {
    if (weeks < 8) return null;
    final average = (workouts / weeks).round();
    return average < 2 ? null : average;
  }

  int get weekStreak => bestRun.weeks;
  bool get everyWeek => weeks > 0 && weekStreak == weeks;

  /// Times they missed a week or more and came back. Weeks before the first
  /// workout and after the last one aren't breaks they returned from.
  int get breaks {
    final first = trainedWeeks.indexOf(true);
    final last = trainedWeeks.lastIndexOf(true);
    var found = 0;
    for (var i = first + 1; first >= 0 && i <= last; i++) {
      if (trainedWeeks[i] && !trainedWeeks[i - 1]) found++;
    }
    return found;
  }

  /// Whether they trained in the year's last week, so no break was left open.
  bool get endedTraining => trainedWeeks.isNotEmpty && trainedWeeks.last;

  /// Fewest weeks in a row worth a page.
  static const streakWeeks = 4;

  /// Someone gets the streak page when nothing interrupted it, and otherwise
  /// the year's whole road, with its breaks and returns.
  bool get showsStreak => breaks == 0 && weekStreak >= streakWeeks;
  bool get showsRoad => breaks > 0 && weekStreak > 1;

  /// Shorter years say little about habits, and a long trip needs some hours.
  static const _habitWorkouts = 8;
  bool get showsGymTime =>
      (totalSeconds ?? 0) >= 8 * 3600 && averageSeconds != null;

  /// The hour most workouts started in, when one clearly wins: more than any
  /// other and at least a fifth of them all.
  int? get powerHour {
    final hour = _winner(hours);
    return hour != null && hours[hour] * 5 >= workouts ? hour : null;
  }

  /// Which half of [powerHour] nearly all its workouts started in: 0 for the
  /// first, 1 for the second, null when it was mixed.
  int? get powerHalf {
    final hour = powerHour;
    if (hour == null || firstHalves.length != 24) return null;
    final first = firstHalves[hour] / hours[hour];
    return first >= .8
        ? 0
        : first <= .2
            ? 1
            : null;
  }

  /// The favourite weekday (0 is Monday), or null on a tie.
  int? get powerDay => _winner(weekdays);

  int? _winner(List<int> counts) {
    if (workouts < _habitWorkouts || counts.isEmpty) return null;
    final most = counts.reduce(math.max);
    return counts.where((n) => n == most).length == 1
        ? counts.indexOf(most)
        : null;
  }

  /// Distance logged in cardio sets, or walked and run in Apple Health when
  /// none was logged. Null with neither.
  double? get movedKm {
    final km = cardioKm ?? walkedKm;
    return km == null || km < 1 ? null : km;
  }

  bool get showsCardio =>
      cardioSeconds >= 600 || movedKm != null || (stepsPerDay ?? 0) >= 1;

  /// The share of US adults, in percent, who miss an activity goal this year
  /// met; null when it met none. SweatMark's own members are never compared.
  ///
  /// From the CDC's National Health Interview Survey: 22.5% met both the
  /// aerobic and the strength guideline in 2022, and 47.2% the aerobic one in
  /// 2024. Both rounded down.
  int? get aheadOf => weeklyCardioMinutes < 150
      ? null
      : weeklyStrengthDays >= 2
          ? 77
          : 52;

  /// The biggest familiar thing they lifted at least one of.
  ({LiftedThing thing, int count})? get lifted {
    final kg = volumeKg ?? 0;
    for (final thing in LiftedThing.values) {
      if (kg > thing.kg) return (thing: thing, count: kg ~/ thing.kg);
    }
    return null;
  }

  /// Weeks belong to the year their Thursday is in, as on most calendars, so
  /// a year has 52 or 53 and none is counted twice. A week that started in
  /// the last days of December counts as trained if any of its days was.
  ///
  /// Also gives the most days off between two workouts in those weeks.
  static (List<bool>, int) _weeks(
      int year, Iterable<WorkoutLog> history, DateTime now) {
    // Days are kept in UTC so clock changes can't shorten one.
    final days = {
      for (final w in history)
        if (_counts(w, now)) _date(w.timestamp.toLocal())
    }.toList()
      ..sort();
    final trained = {for (final day in days) _monday(day)};
    // January 4th is always in the first week.
    final first = _monday(DateTime.utc(year, 1, 4));
    final weeks = <bool>[];
    var week = first;
    while (week.add(const Duration(days: 3)).year == year) {
      final next = week.add(const Duration(days: 7));
      final done = trained.contains(week);
      // The year's last week may still be running on January 1st.
      if (done || !next.isAfter(_date(now))) weeks.add(done);
      week = next;
    }
    var off = 0;
    DateTime? last;
    for (final day in days) {
      if (day.isBefore(first) || !day.isBefore(week)) continue;
      if (last != null) off = math.max(off, day.difference(last).inDays - 1);
      last = day;
    }
    return (weeks, off);
  }

  static DateTime _date(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day);

  static DateTime _monday(DateTime day) =>
      day.subtract(Duration(days: day.weekday - 1));

  /// Times outside this are a timer left running or stopped at once.
  static const _believable = (min: 5 * 60, max: 5 * 3600);

  static ({YearSession longest, YearSession shortest})? _sessions(
      MonthlyStats stats,
      Map<String, Exercise> catalog,
      Map<String, int> durations) {
    final timed = <(int, WorkoutLog)>[];
    for (final workout in stats.loggedWorkouts) {
      final watch = durations[workout.id] ?? 0;
      final seconds = watch > 0 ? watch : workout.durationSeconds;
      if (seconds >= _believable.min && seconds <= _believable.max) {
        timed.add((seconds, workout));
      }
    }
    if (timed.length < 5) return null;
    timed.sort((a, b) => a.$1.compareTo(b.$1));
    // Much the same length every time isn't a story.
    if (timed.last.$1 * 2 < timed.first.$1 * 3) return null;
    YearSession session((int, WorkoutLog) entry) {
      final (seconds, workout) = entry;
      final parts = <BodyPart, int>{};
      for (final exercise in workout.exercises) {
        final known = MonthlyStats.definitionOf(exercise, catalog);
        if (MonthlyStats.isCardio(exercise, known)) continue;
        final part = BodyPart.of(MonthlyStats.normalizeMuscle(
            exercise.muscleGroup ?? known?.muscleGroup ?? ''));
        final sets = exercise.sets.where((s) => s.isWorkingSet).length;
        if (part != null && sets > 0) parts[part] = (parts[part] ?? 0) + sets;
      }
      final sorted = parts.keys.toList()
        ..sort((a, b) => parts[b] != parts[a]
            ? parts[b]!.compareTo(parts[a]!)
            : a.index.compareTo(b.index));
      return (
        seconds: seconds,
        day: workout.timestamp.toLocal(),
        parts: sorted.take(2).toList()
      );
    }

    return (longest: session(timed.last), shortest: session(timed.first));
  }

  /// Running and jumping rope are hard exercise wherever they are done; the
  /// rest could be easy, so they count once.
  static final _hard =
      RegExp(r'^(?!.*\bbike\b).*\b(run|running|jog|jogging|jump rope)\b');

  /// The favourite cardio, its seconds with hard exercise doubled, and the
  /// number of days with strength sets.
  static (({String name, String? media})?, int, int) _cardio(
      MonthlyStats stats, Map<String, Exercise> catalog) {
    final found =
        <String, ({String name, String? media, int seconds, int sets})>{};
    final strength = <DateTime>{};
    var effort = 0;
    for (final workout in stats.loggedWorkouts) {
      for (final exercise in workout.exercises) {
        final sets = exercise.sets.where((s) => s.isWorkingSet).toList();
        if (sets.isEmpty) continue;
        final known = MonthlyStats.definitionOf(exercise, catalog);
        if (!MonthlyStats.isCardio(exercise, known)) {
          strength.add(_date(workout.timestamp.toLocal()));
          continue;
        }
        final seconds = sets.fold(
            0, (sum, set) => sum + math.max(0, set.durationSeconds ?? 0));
        effort += seconds *
            (_hard.hasMatch(exercise.displayName.toLowerCase()) ? 2 : 1);
        final before = found[exercise.exerciseId];
        found[exercise.exerciseId] = (
          name: before?.name ?? exercise.displayName,
          media: before?.media ?? known?.gifUrl ?? exercise.gifUrl,
          seconds: (before?.seconds ?? 0) + seconds,
          sets: (before?.sets ?? 0) + sets.length,
        );
      }
    }
    final sorted = found.values.toList()
      ..sort((a, b) => b.seconds != a.seconds
          ? b.seconds.compareTo(a.seconds)
          : b.sets != a.sets
              ? b.sets.compareTo(a.sets)
              : a.name.compareTo(b.name));
    return (
      sorted.isEmpty
          ? null
          : (name: sorted.first.name, media: sorted.first.media),
      effort,
      strength.length
    );
  }

  static List<YearExercise> _exercises(
      MonthlyStats stats, Map<String, Exercise> catalog) {
    final found = <String, YearExercise>{};
    // Newest first, so the latest name and picture win.
    for (final workout in stats.loggedWorkouts) {
      for (final exercise in workout.exercises) {
        final known = catalog[exercise.exerciseId];
        if (MonthlyStats.isCardio(exercise, known)) continue;
        final count = exercise.sets.where((s) => s.isWorkingSet).length;
        if (count == 0) continue;
        final id = ExerciseCatalog.canonicalId(exercise.exerciseId,
            name: exercise.exerciseName);
        final before = found[id];
        found[id] = (
          name: before?.name ?? exercise.displayName,
          sets: (before?.sets ?? 0) + count,
          media: before?.media ?? known?.gifUrl ?? exercise.gifUrl,
        );
      }
    }
    final sorted = found.values.toList()
      ..sort((a, b) => b.sets != a.sets
          ? b.sets.compareTo(a.sets)
          : a.name.compareTo(b.name));
    return sorted.take(4).toList();
  }

  /// The first few sessions set where a lift started, so one light day in
  /// January doesn't make a jump look bigger than it was.
  static const _startSessions = 3;

  /// Smaller changes are as likely a different plate as real progress.
  static const _smallestJump = 2.5;

  static (List<YearJump>, bool) _jumps(
      MonthlyStats stats, Map<String, Exercise> catalog) {
    final lifts = <String,
        ({String name, String? media, DateTime first, List<double> best})>{};
    for (final workout in stats.loggedWorkouts.reversed) {
      final heaviest = <String, (double, WorkoutExerciseLog)>{};
      for (final exercise in workout.exercises) {
        // Less help is progress on assisted machines, not more weight.
        if (MonthlyStats.isCardio(exercise, catalog[exercise.exerciseId]) ||
            '${exercise.displayName} ${exercise.equipment}'
                .toLowerCase()
                .contains('assist')) {
          continue;
        }
        final id = ExerciseCatalog.canonicalId(exercise.exerciseId,
            name: exercise.exerciseName);
        // One-sided weights are never compared with two-sided ones.
        final key = '$id/${exercise.eachSide}';
        for (final set in exercise.sets.where((s) => s.isWorkingSet)) {
          final side = exercise.recordSide(set);
          final kg = side.kg;
          if (kg == null || !kg.isFinite || kg <= 0 || side.reps <= 0) {
            continue;
          }
          if (kg > (heaviest[key]?.$1 ?? 0)) heaviest[key] = (kg, exercise);
        }
      }
      for (final MapEntry(:key, value: (kg, exercise)) in heaviest.entries) {
        final before = lifts[key];
        lifts[key] = (
          name: exercise.displayName,
          media: catalog[exercise.exerciseId]?.gifUrl ??
              exercise.gifUrl ??
              before?.media,
          first: before?.first ?? workout.timestamp.toLocal(),
          best: [...?before?.best, kg],
        );
      }
    }
    final jumps = <(YearJump, DateTime)>[];
    for (final lift in lifts.values) {
      if (lift.best.length <= _startSessions) continue;
      final from = lift.best.take(_startSessions).reduce(math.max);
      final to = lift.best.skip(_startSessions).reduce(math.max);
      if (to - from < _smallestJump - .001) continue;
      jumps.add((
        (name: lift.name, fromKg: from, toKg: to, media: lift.media),
        lift.first
      ));
    }
    jumps.sort((a, b) {
      final gain = (b.$1.toKg - b.$1.fromKg).compareTo(a.$1.toKg - a.$1.fromKg);
      return gain != 0 ? gain : a.$1.name.compareTo(b.$1.name);
    });
    final top = jumps.take(3).toList();
    return (
      [for (final (jump, _) in top) jump],
      top.isNotEmpty && top.every((j) => j.$2.month == DateTime.january)
    );
  }
}
