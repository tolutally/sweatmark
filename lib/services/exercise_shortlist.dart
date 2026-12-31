import 'dart:math' as math;

import '../models/coach_data.dart';
import '../models/user_goals.dart';

/// One exercise Drip may use, with why it ranked where it did.
class ShortlistPick {
  final String id;
  final String pattern;
  final double score;

  /// Readiness of the most tired muscle it trains (0-100), if known.
  final double? readiness;

  /// Below 60% readiness or sore: only as a lighter, optional pick.
  final bool tired;

  const ShortlistPick(
      {required this.id,
      required this.pattern,
      required this.score,
      this.readiness,
      this.tired = false});

  Map<String, Object?> toJson() => {
        'id': id,
        'pattern': pattern,
        if (readiness != null) 'readiness': readiness!.round(),
        if (tired) 'tired': true,
      };
}

/// What someone has told Drip through swaps and skips.
class ExercisePreferences {
  /// Positive: picked or kept; negative: swapped away or skipped.
  final Map<String, int> score;

  /// "Never show this".
  final Set<String> never;
  const ExercisePreferences({this.score = const {}, this.never = const {}});
}

/// Builds the short list of exercises the AI may choose from, and picks the
/// plan skeleton. Pure: no AI, no I/O. Fitbod-style: equipment is a hard
/// filter, recovery is a soft preference.
class ExerciseShortlist {
  final CoachData coach;

  /// Exercise id → equipment name, from the library.
  final Map<String, String> equipmentById;

  const ExerciseShortlist(this.coach, this.equipmentById);

  static int levelNumber(TrainingLevel? level) => switch (level) {
        TrainingLevel.experienced => 3,
        TrainingLevel.some => 2,
        _ => 1,
      };

  /// Up to [perPattern] options for each of [patterns], best first.
  ///
  /// [readiness] is 0-100 per library muscle name; [sore] muscle names
  /// count as tired today whatever recovery says.
  Map<String, List<ShortlistPick>> build({
    required Iterable<String> patterns,
    required TrainingLevel? level,
    required TrainingPlace? place,
    Map<String, double> readiness = const {},
    Set<String> sore = const {},
    ExercisePreferences preferences = const ExercisePreferences(),
    Set<String> avoid = const {},
    int perPattern = 4,
  }) {
    final allowed = coach.places[place ?? TrainingPlace.gym] ?? const {};
    final maxLevel = levelNumber(level);
    final out = <String, List<ShortlistPick>>{};
    for (final name in patterns) {
      final pattern = coach.patterns[name];
      if (pattern == null) continue;
      final ready = _patternReadiness(pattern, readiness, sore);
      final tired = ready != null && ready < 60;
      final picks = <ShortlistPick>[];
      for (final (i, (id, minLevel)) in pattern.options.indexed) {
        final equipment = equipmentById[id];
        if (equipment == null || !allowed.contains(equipment)) continue;
        if (minLevel > maxLevel || preferences.never.contains(id)) continue;
        var score = 10.0 - i * 0.6;
        // With kit to hand, the big lifts should be loaded: push-ups and
        // the like stay as swaps.
        if (pattern.main &&
            equipment == 'Body weight' &&
            (place ?? TrainingPlace.gym) != TrainingPlace.none) {
          score -= 3;
        }
        // Experienced people get the harder versions nearer the top.
        score += (minLevel - 1) * (maxLevel - 1) * 0.8;
        score += (preferences.score[id] ?? 0).clamp(-3, 3) * 1.5;
        if (avoid.contains(id)) score -= 4;
        if (ready != null) score -= ready < 60 ? 6 : (ready < 80 ? 2 : 0);
        picks.add(ShortlistPick(
            id: id,
            pattern: name,
            score: score,
            readiness: ready,
            tired: tired));
      }
      picks.sort((a, b) => b.score.compareTo(a.score));
      out[name] = picks.take(perPattern).toList();
    }
    return out;
  }

  /// The most tired muscle a pattern trains: 30 when named sore.
  static double? _patternReadiness(
      CoachPattern p, Map<String, double> readiness, Set<String> sore) {
    double? low;
    bool matches(String a, String b) {
      final x = a.toLowerCase(), y = b.toLowerCase();
      return x == y || x.contains(y) || y.contains(x);
    }

    for (final m in p.muscles) {
      for (final s in sore) {
        if (matches(m, s)) low = math.min(low ?? 100, 30);
      }
      for (final e in readiness.entries) {
        if (matches(m, e.key)) low = math.min(low ?? 100, e.value);
      }
    }
    return low;
  }

  /// Skeletons that fit, best first. Place must match; goal, level and days
  /// a week decide the order. [avoid] skeleton ids drop to the back, for
  /// "Show me another".
  List<PlanSkeleton> skeletonsFor(UserGoals goals,
      {required int weeklyWorkouts, Set<String> avoid = const {}}) {
    final place = goals.place ?? TrainingPlace.gym;
    final level = goals.level ?? TrainingLevel.beginner;
    double score(PlanSkeleton s) {
      var v = 0.0;
      if (goals.mainGoal != null && s.goals.contains(goals.mainGoal)) v += 6;
      if (goals.secondGoal != null && s.goals.contains(goals.secondGoal)) {
        v += 2;
      }
      if (goals.mainGoal == null && s.goals.contains(MainGoal.stayActive)) {
        v += 2;
      }
      if (s.levels.contains(level)) v += 4;
      // Days: fewer than the skeleton needs is worse than more.
      final want = weeklyWorkouts.clamp(1, 7);
      if (want < s.minDays) v -= (s.minDays - want) * 3;
      v -= (s.days - want).abs() * 1.2;
      if (avoid.contains(s.id)) v -= 100;
      return v;
    }

    final fits = [
      for (final s in coach.skeletons)
        if (s.places.contains(place)) s
    ]..sort((a, b) => score(b).compareTo(score(a)));
    return fits;
  }

  /// A plan filled by code alone: the fallback when the AI can't answer,
  /// and a fair answer by itself. Each slot takes its best shortlist pick
  /// not already used in that workout.
  List<FilledWorkout> fill(PlanSkeleton skeleton,
      {required TrainingLevel? level,
      required TrainingPlace? place,
      Map<String, double> readiness = const {},
      ExercisePreferences preferences = const ExercisePreferences(),
      Set<String> avoid = const {}}) {
    final patterns = {
      for (final w in skeleton.workouts)
        for (final s in w.slots) s.pattern
    };
    final shortlist = build(
        patterns: patterns,
        level: level,
        place: place,
        readiness: readiness,
        preferences: preferences,
        avoid: avoid,
        perPattern: 6);
    final beginner =
        (level ?? TrainingLevel.beginner) == TrainingLevel.beginner;
    final usedInPlan = <String>{};
    return [
      for (final w in skeleton.workouts)
        () {
          final used = <String>{};
          final items = <FilledExercise>[];
          for (final slot in w.slots) {
            final options = shortlist[slot.pattern] ?? const [];
            final pick = options
                    .where((o) => !used.contains(o.id))
                    .where((o) => !usedInPlan.contains(o.id))
                    .firstOrNull ??
                options.where((o) => !used.contains(o.id)).firstOrNull;
            if (pick == null) continue;
            used.add(pick.id);
            usedInPlan.add(pick.id);
            items.add(FilledExercise(
              id: pick.id,
              pattern: slot.pattern,
              sets: beginner ? math.min(slot.sets, 2) : slot.sets,
              repsLow: slot.repsLow,
              repsHigh: slot.repsHigh,
              restSeconds: slot.restSeconds,
              minutes: slot.minutes,
              alternatives: [
                for (final o in options)
                  if (o.id != pick.id) o.id
              ].take(2).toList(),
            ));
          }
          return FilledWorkout(w.name, items);
        }()
    ];
  }
}

class FilledExercise {
  final String id;
  final String pattern;
  final int sets;
  final int repsLow;
  final int repsHigh;
  final int restSeconds;
  final bool minutes;

  /// Up to two one-tap swaps.
  final List<String> alternatives;

  const FilledExercise(
      {required this.id,
      required this.pattern,
      required this.sets,
      required this.repsLow,
      required this.repsHigh,
      required this.restSeconds,
      this.minutes = false,
      this.alternatives = const []});
}

class FilledWorkout {
  final String name;
  final List<FilledExercise> exercises;
  const FilledWorkout(this.name, this.exercises);
}
