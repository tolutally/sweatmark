import 'dart:math' as math;

import '../models/workout_model.dart';
import 'recovery_service.dart';

/// Muscle groups Drip talks about, built from the library's muscle names.
enum BodyArea {
  chest('Chest'),
  back('Back'),
  shoulders('Shoulders'),
  legs('Legs'),
  arms('Arms'),
  core('Core');

  final String label;
  const BodyArea(this.label);

  /// Areas a recurring gap is worth mentioning for.
  static const nudgeable = [chest, back, shoulders, legs];

  static BodyArea? of(String? muscle) {
    final m = (muscle ?? '').toLowerCase();
    if (m.isEmpty || m.contains('cardio') || m == 'general') return null;
    if (m.contains('chest') || m.contains('pec')) return chest;
    if (m.contains('back') ||
        m.contains('lat') ||
        m.contains('trap') ||
        m.contains('rhomb')) {
      return back;
    }
    if (m.contains('shoulder') || m.contains('delt')) return shoulders;
    if (m.contains('quad') ||
        m.contains('hamstring') ||
        m.contains('glute') ||
        m.contains('calf') ||
        m.contains('calves') ||
        m.contains('adductor') ||
        m.contains('abductor') ||
        m.contains('leg')) {
      return legs;
    }
    if (m.contains('bicep') || m.contains('tricep') || m.contains('forearm')) {
      return arms;
    }
    if (m.contains('abs') || m.contains('core') || m.contains('serratus')) {
      return core;
    }
    return null;
  }
}

/// Why Drip offers to suggest a workout today.
enum AskReason {
  /// A session they'd usually have done by now didn't happen.
  missed,

  /// Four or more days without training.
  away,
}

/// Something that keeps happening, worth saying in words.
class Nudge {
  final String key;
  final String text;
  const Nudge(this.key, this.text);
}

/// "You usually do legs on Tuesdays."
class Habit {
  final int weekday;
  final BodyArea area;
  const Habit(this.weekday, this.area);
}

/// What Drip has noticed in someone's training: when to ask, what's
/// rested, what keeps getting skipped. Pure, so it's easy to test; no AI.
class CoachSignals {
  final List<WorkoutLog> history;
  final int weeklyGoal;
  final DateTime now;

  /// Readiness 0-100 per library muscle name (from recovery).
  final Map<String, double> readiness;

  CoachSignals(
      {required List<WorkoutLog> history,
      required this.weeklyGoal,
      required this.now,
      this.readiness = const {}})
      : history = ([
          for (final w in history)
            if (!w.isTestData && !w.timestamp.isAfter(now)) w
        ]..sort((a, b) => b.timestamp.compareTo(a.timestamp)));

  static const awayDays = 4;
  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  DateTime get _today => _day(now);
  WorkoutLog? get last => history.firstOrNull;

  bool get trainedToday =>
      last != null && _day(last!.timestamp.toLocal()) == _today;

  int? get daysSinceLast => last == null
      ? null
      : _today.difference(_day(last!.timestamp.toLocal())).inDays;

  /// Days between workouts, from their recent rhythm, or the weekly goal
  /// when there's too little history.
  double get usualGap {
    final days = [for (final w in history.take(9)) _day(w.timestamp.toLocal())]
        .toSet()
        .toList();
    final fromGoal = 7 / math.max(1, weeklyGoal);
    if (days.length < 4) return fromGoal;
    final gaps = [
      for (var i = 0; i + 1 < days.length; i++)
        days[i].difference(days[i + 1]).inDays.toDouble()
    ]..sort();
    final median = gaps[gaps.length ~/ 2];
    // Lean on the goal too, so one odd week doesn't swing it.
    return (median + fromGoal) / 2;
  }

  /// Whether Drip should offer a workout on Home today, and why. Never on a
  /// day they trained, never twice a day, and "Not today" holds until the
  /// next missed session.
  AskReason? ask({DateTime? lastAsked, DateTime? lastNotToday}) {
    final since = daysSinceLast;
    if (since == null || trainedToday) return null;
    if (lastAsked != null && _day(lastAsked.toLocal()) == _today) return null;
    final gap = usualGap;
    if (lastNotToday != null) {
      final quiet = _today.difference(_day(lastNotToday.toLocal())).inDays;
      if (quiet < math.max(2, gap.ceil())) return null;
    }
    if (since >= awayDays) return AskReason.away;
    if (since >= math.max(2, gap.round() + 1)) return AskReason.missed;
    return null;
  }

  /// Working sets per body area over the last [days] days.
  Map<BodyArea, int> setsByArea({int days = 7}) {
    final from = _today.subtract(Duration(days: days - 1));
    final out = {for (final a in BodyArea.values) a: 0};
    for (final w in history) {
      if (_day(w.timestamp.toLocal()).isBefore(from)) break;
      for (final e in w.exercises) {
        final area = BodyArea.of(e.muscleGroup);
        if (area == null) continue;
        out[area] = out[area]! + e.sets.where((s) => s.isWorkingSet).length;
      }
    }
    return out;
  }

  /// Days since each area last had a working set (null: never).
  Map<BodyArea, int?> daysSinceArea() {
    final out = <BodyArea, int?>{for (final a in BodyArea.values) a: null};
    for (final w in history) {
      final d = _today.difference(_day(w.timestamp.toLocal())).inDays;
      for (final e in w.exercises) {
        final area = BodyArea.of(e.muscleGroup);
        if (area == null || out[area] != null) continue;
        if (e.sets.any((s) => s.isWorkingSet)) out[area] = d;
      }
    }
    return out;
  }

  /// Readiness 0-100 per library muscle name, worked out from the last
  /// week of workouts with the recovery rates the app uses: each hard set
  /// adds tiredness that fades by the hour, faster for small muscles.
  static Map<String, double> readinessFrom(List<WorkoutLog> history,
      {required DateTime now}) {
    final fatigue = <String, double>{};
    final from = now.subtract(const Duration(days: 7));
    for (final w in history) {
      if (w.isTestData ||
          w.timestamp.isBefore(from) ||
          w.timestamp.isAfter(now)) {
        continue;
      }
      final hours = now.difference(w.timestamp).inMinutes / 60;
      for (final e in w.exercises) {
        final muscle = e.muscleGroup;
        if (muscle == null ||
            RecoveryService.excludedMuscleGroups.contains(muscle)) {
          continue;
        }
        final sets = e.sets.where((s) => s.isWorkingSet).length;
        if (sets == 0) continue;
        for (final m in muscle.split('/').map((m) => m.trim())) {
          final k = RecoveryService.getMuscleRecoveryRate(m);
          final added = sets * 14.0 * math.exp(-k * hours);
          fatigue[m] = math.min(100, (fatigue[m] ?? 0) + added);
        }
      }
    }
    return {for (final e in fatigue.entries) e.key: 100 - e.value};
  }

  /// Readiness per body area: the most tired muscle in it decides.
  Map<BodyArea, double> areaReadiness() {
    final out = <BodyArea, double>{};
    for (final e in readiness.entries) {
      final area = BodyArea.of(e.key);
      if (area == null) continue;
      out[area] = math.min(out[area] ?? 100, e.value);
    }
    return out;
  }

  /// Monday of the week [t] is in.
  static DateTime _weekStart(DateTime t) =>
      _day(t).subtract(Duration(days: t.weekday - 1));

  /// Patterns that keep happening: an area skipped two full weeks running,
  /// or the weekly goal missed two weeks running. One-off misses are never
  /// named. Needs three weeks of history first.
  List<Nudge> recurring() {
    if (history.isEmpty) return const [];
    final thisWeek = _weekStart(now);
    final first = _weekStart(history.last.timestamp.toLocal());
    if (thisWeek.difference(first).inDays < 21) return const [];
    final weeks = [
      for (var i = 1; i <= 2; i++) thisWeek.subtract(Duration(days: 7 * i))
    ];
    List<WorkoutLog> inWeek(DateTime start) => [
          for (final w in history)
            if (!_day(w.timestamp.toLocal()).isBefore(start) &&
                _day(w.timestamp.toLocal())
                    .isBefore(start.add(const Duration(days: 7))))
              w
        ];
    final nudges = <Nudge>[];
    final perWeek = weeks.map(inWeek).toList();
    if (perWeek.every((w) => w.length < weeklyGoal) &&
        perWeek.any((w) => w.isNotEmpty)) {
      nudges.add(Nudge('weekly',
          'You’ve come up short of $weeklyGoal a week two weeks running. Want a shorter one today to get back on track?'));
    }
    for (final area in BodyArea.nudgeable) {
      final skipped = perWeek.every((ws) => !ws.any((w) => w.exercises.any(
          (e) =>
              BodyArea.of(e.muscleGroup) == area &&
              e.sets.any((s) => s.isWorkingSet))));
      final trainedBefore = history.any(
          (w) => w.exercises.any((e) => BodyArea.of(e.muscleGroup) == area));
      if (skipped && trainedBefore && perWeek.any((w) => w.isNotEmpty)) {
        nudges.add(Nudge('area:${area.name}',
            '${area.label} haven’t had a turn in two weeks. Want today to be ${area.label.toLowerCase()} day?'));
      }
    }
    return nudges;
  }

  /// A weekday habit for today: at least three workouts on this weekday in
  /// the last six weeks, most of them training the same area.
  Habit? habitToday() {
    final from = _today.subtract(const Duration(days: 42));
    final sameDay = [
      for (final w in history)
        if (!_day(w.timestamp.toLocal()).isBefore(from) &&
            w.timestamp.toLocal().weekday == now.weekday &&
            _day(w.timestamp.toLocal()) != _today)
          w
    ];
    if (sameDay.length < 3) return null;
    final counts = <BodyArea, int>{};
    for (final w in sameDay) {
      final areas = {
        for (final e in w.exercises)
          if (BodyArea.of(e.muscleGroup) case final a?) a
      };
      for (final a in areas) {
        counts[a] = (counts[a] ?? 0) + 1;
      }
    }
    final top = counts.entries
        .where((e) => BodyArea.nudgeable.contains(e.key))
        .fold<MapEntry<BodyArea, int>?>(
            null, (best, e) => best == null || e.value > best.value ? e : best);
    if (top == null || top.value * 3 < sameDay.length * 2) return null;
    return Habit(now.weekday, top.key);
  }

  /// The last [days] days as short lines for the AI: date, name, and each
  /// exercise's id, working sets and best set.
  List<Map<String, Object?>> recentSummary({int days = 14}) {
    final from = _today.subtract(Duration(days: days));
    return [
      for (final w in history)
        if (!_day(w.timestamp.toLocal()).isBefore(from))
          {
            'daysAgo': _today.difference(_day(w.timestamp.toLocal())).inDays,
            'name': w.workoutName,
            'exercises': [
              for (final e in w.exercises)
                if (e.sets.any((s) => s.isWorkingSet))
                  {
                    'id': e.exerciseId,
                    'muscle': e.muscleGroup,
                    'sets': e.sets.where((s) => s.isWorkingSet).length,
                    if (_best(e) case final b?) 'best': b,
                  }
            ],
          }
    ];
  }

  static String? _best(WorkoutExerciseLog e) {
    WorkoutSet? top;
    for (final s in e.sets.where((s) => s.isWorkingSet)) {
      final kg = s.weightKg ?? 0, reps = s.reps ?? 0;
      final topKg = top?.weightKg ?? 0, topReps = top?.reps ?? 0;
      if (top == null || kg > topKg || (kg == topKg && reps > topReps)) {
        top = s;
      }
    }
    if (top == null) return null;
    if (top.durationSeconds != null && top.reps == null) {
      return '${top.durationSeconds}s';
    }
    final kg = top.weightKg;
    return kg == null || kg == 0
        ? '${top.reps ?? 0} reps'
        : '${kg.toStringAsFixed(kg % 1 == 0 ? 0 : 1)} kg x ${top.reps ?? 0}';
  }
}
