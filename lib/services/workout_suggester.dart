import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../ai/ai_workers.dart';
import '../models/coach_data.dart';
import '../models/user_goals.dart';
import '../models/workout_model.dart';
import 'coach_signals.dart';
import 'exercise_shortlist.dart';

enum Energy {
  low('Low', '😮‍💨'),
  ok('Okay', '🙂'),
  high('Great', '⚡');

  final String label;
  final String emoji;
  const Energy(this.label, this.emoji);
}

/// The quick questions before a suggestion.
class VibeCheck {
  final Energy energy;
  final int minutes;
  final Set<BodyArea> sore;

  /// From the occasional pattern question ("Legs today?"): an area to aim
  /// for, or null.
  final BodyArea? focus;
  const VibeCheck(
      {this.energy = Energy.ok,
      this.minutes = 40,
      this.sore = const {},
      this.focus});
}

class SuggestedExercise {
  final String id;
  final int sets;
  final int repsLow;
  final int repsHigh;
  final int restSeconds;
  final String? why;
  final List<String> alternatives;
  const SuggestedExercise(
      {required this.id,
      required this.sets,
      required this.repsLow,
      required this.repsHigh,
      required this.restSeconds,
      this.why,
      this.alternatives = const []});

  String get target =>
      '$sets x ${repsLow == repsHigh ? '$repsLow' : '$repsLow-$repsHigh'}';

  SuggestedExercise swappedTo(String other) => SuggestedExercise(
      id: other,
      sets: sets,
      repsLow: repsLow,
      repsHigh: repsHigh,
      restSeconds: restSeconds,
      alternatives: [id, ...alternatives.where((a) => a != other)]);
}

/// One workout for today, with the reasons from their own data.
class Suggestion {
  final String name;
  final String reply;
  final List<String> reasons;
  final int minutes;
  final List<SuggestedExercise> exercises;
  final bool byAi;
  const Suggestion(
      {required this.name,
      required this.reply,
      required this.reasons,
      required this.minutes,
      required this.exercises,
      required this.byAi});

  Suggestion withExercises(List<SuggestedExercise> list) => Suggestion(
      name: name,
      reply: reply,
      reasons: reasons,
      minutes: minutes,
      exercises: list,
      byAi: byAi);

  static Suggestion? fromJson(Map<String, dynamic>? json) {
    final list = json?['exercises'];
    if (json == null || list is! List || list.length < 2) return null;
    int n(Object? v, int f) => v is num ? v.toInt() : f;
    return Suggestion(
      name: '${json['name'] ?? 'Today’s workout'}',
      reply: '${json['reply'] ?? 'Here’s one for today.'}',
      reasons: [for (final r in json['reasons'] as List? ?? []) '$r'],
      minutes: n(json['minutes'], 40),
      byAi: json['source'] == 'ai',
      exercises: [
        for (final e in list.whereType<Map>())
          SuggestedExercise(
            id: '${e['id']}',
            sets: n(e['sets'], 2),
            repsLow: n(e['repsLow'], 8),
            repsHigh: n(e['repsHigh'], 12),
            restSeconds: n(e['rest'], 90),
            why: e['why'] as String?,
            alternatives: [
              for (final a in e['alternatives'] as List? ?? []) '$a'
            ],
          )
      ],
    );
  }
}

/// What Drip remembers between visits, on this device: when it last asked,
/// "Not today", swaps and skips, and how many suggestions this week.
class CoachMemory {
  final DateTime? lastAsked;
  final DateTime? lastNotToday;
  final Map<String, int> scores;
  final Set<String> never;

  /// Monday (yyyy-mm-dd) → suggestions that week.
  final Map<String, int> weekly;

  /// Nudge key → when it was last said.
  final Map<String, DateTime> nudged;

  const CoachMemory(
      {this.lastAsked,
      this.lastNotToday,
      this.scores = const {},
      this.never = const {},
      this.weekly = const {},
      this.nudged = const {}});

  ExercisePreferences get preferences =>
      ExercisePreferences(score: scores, never: never);

  static String weekOf(DateTime t) {
    final d = DateTime(t.year, t.month, t.day - (t.weekday - 1));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  int suggestionsThisWeek(DateTime now) => weekly[weekOf(now)] ?? 0;

  /// A nudge is said at most once a week.
  bool canNudge(String key, DateTime now) {
    final last = nudged[key];
    return last == null || now.difference(last).inDays >= 7;
  }

  CoachMemory copyWith(
          {DateTime? lastAsked,
          DateTime? lastNotToday,
          Map<String, int>? scores,
          Set<String>? never,
          Map<String, int>? weekly,
          Map<String, DateTime>? nudged}) =>
      CoachMemory(
          lastAsked: lastAsked ?? this.lastAsked,
          lastNotToday: lastNotToday ?? this.lastNotToday,
          scores: scores ?? this.scores,
          never: never ?? this.never,
          weekly: weekly ?? this.weekly,
          nudged: nudged ?? this.nudged);

  /// They swapped [from] for [to]: Drip shows [from] less and [to] more.
  CoachMemory swapped(String from, String to) => copyWith(scores: {
        ...scores,
        from: ((scores[from] ?? 0) - 1).clamp(-5, 5),
        to: ((scores[to] ?? 0) + 1).clamp(-5, 5),
      });

  CoachMemory counted(DateTime now) {
    final key = weekOf(now);
    // Keep the last few weeks only.
    final kept = {
      for (final e in weekly.entries)
        if (e.key.compareTo(weekOf(now.subtract(const Duration(days: 28)))) >=
            0)
          e.key: e.value
    };
    return copyWith(weekly: {...kept, key: (kept[key] ?? 0) + 1});
  }

  Map<String, Object?> toJson() => {
        if (lastAsked != null) 'lastAsked': lastAsked!.toIso8601String(),
        if (lastNotToday != null)
          'lastNotToday': lastNotToday!.toIso8601String(),
        'scores': scores,
        'never': never.toList(),
        'weekly': weekly,
        'nudged': {
          for (final e in nudged.entries) e.key: e.value.toIso8601String()
        },
      };

  static CoachMemory fromJson(Map<String, dynamic> j) => CoachMemory(
        lastAsked: DateTime.tryParse('${j['lastAsked']}'),
        lastNotToday: DateTime.tryParse('${j['lastNotToday']}'),
        scores: {
          for (final e in (j['scores'] as Map? ?? {}).entries)
            '${e.key}': (e.value as num).toInt()
        },
        never: {for (final x in j['never'] as List? ?? []) '$x'},
        weekly: {
          for (final e in (j['weekly'] as Map? ?? {}).entries)
            '${e.key}': (e.value as num).toInt()
        },
        nudged: {
          for (final e in (j['nudged'] as Map? ?? {}).entries)
            if (DateTime.tryParse('${e.value}') case final t?) '${e.key}': t
        },
      );

  static String _key(String uid) => 'drip_coach_$uid';

  static Future<CoachMemory> load(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(uid));
    if (raw == null) return const CoachMemory();
    try {
      return fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const CoachMemory();
    }
  }

  Future<void> save(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(uid), jsonEncode(toJson()));
  }
}

typedef SuggestAi = Future<Map<String, dynamic>?> Function(
    Map<String, dynamic> input);

/// Builds today's workout: the app gathers the signals and the shortlist,
/// Drip picks; when AI can't, code picks by the same rules.
class WorkoutSuggester {
  final CoachData coach;
  final ExerciseShortlist shortlist;
  final SuggestAi? ai;

  WorkoutSuggester(this.coach, Map<String, String> equipmentById, {this.ai})
      : shortlist = ExerciseShortlist(coach, equipmentById);

  static const patterns = [
    'squat', 'hinge', 'lunge', 'horizontalPush', 'verticalPush', //
    'horizontalPull', 'verticalPull', 'core', 'biceps', 'triceps',
    'lateralDelts', 'rearDelts', 'legCurl', 'calves', 'conditioning',
  ];

  /// Patterns for a day aimed at [area], big ones first.
  static const byArea = {
    BodyArea.legs: ['squat', 'hinge', 'lunge', 'legCurl', 'calves', 'core'],
    BodyArea.chest: [
      'horizontalPush',
      'verticalPush',
      'triceps',
      'lateralDelts',
      'core'
    ],
    BodyArea.back: [
      'horizontalPull',
      'verticalPull',
      'biceps',
      'rearDelts',
      'core'
    ],
    BodyArea.shoulders: [
      'verticalPush',
      'lateralDelts',
      'rearDelts',
      'triceps',
      'core'
    ],
    BodyArea.arms: [
      'horizontalPush',
      'horizontalPull',
      'biceps',
      'triceps',
      'core'
    ],
    BodyArea.core: ['core', 'hinge', 'lunge', 'horizontalPull', 'conditioning'],
  };
  static const fullBody = [
    'squat',
    'horizontalPush',
    'horizontalPull',
    'hinge',
    'lunge',
    'core'
  ];

  /// Sore areas count as tired whatever recovery says.
  static Set<String> _soreMuscles(Set<BodyArea> sore) => {
        for (final a in sore)
          ...switch (a) {
            BodyArea.legs => ['Quadriceps', 'Hamstrings', 'Glutes', 'Calves'],
            BodyArea.chest => ['Chest'],
            BodyArea.back => ['Upper back', 'Lats', 'Lower back'],
            BodyArea.shoulders => ['Shoulders'],
            BodyArea.arms => ['Biceps', 'Triceps'],
            BodyArea.core => ['Abs'],
          }
      };

  Future<Suggestion> suggest({
    required UserGoals goals,
    required CoachSignals signals,
    required VibeCheck vibe,
    CoachMemory memory = const CoachMemory(),
    String? pattern,
    String? name,
  }) async {
    final place = goals.place ?? TrainingPlace.gym;
    final picks = shortlist.build(
        patterns: patterns,
        level: goals.level,
        place: place,
        readiness: signals.readiness,
        sore: _soreMuscles(vibe.sore),
        preferences: memory.preferences,
        perPattern: 4);
    final areaReady = signals.areaReadiness();
    final since = signals.daysSinceArea();
    final ask = ai;
    if (ask != null) {
      try {
        final json = await ask({
          'goals': [
            for (final g in [goals.mainGoal, goals.secondGoal])
              if (g != null) g.name
          ],
          'level': (goals.level ?? TrainingLevel.beginner).name,
          'place': place.name,
          'energy': vibe.energy.name,
          'minutes': vibe.minutes,
          'sore': [for (final a in vibe.sore) a.name],
          'readiness': {
            for (final e in areaReady.entries) e.key.name: e.value.round()
          },
          'daysSince': {for (final e in since.entries) e.key.name: e.value},
          'recent': [
            for (final r in signals.recentSummary(days: 10).take(8))
              {
                'daysAgo': r['daysAgo'],
                'name': r['name'],
                'muscles': {
                  for (final e in r['exercises'] as List) (e as Map)['muscle']
                }.whereType<String>().toList(),
              }
          ],
          if (pattern != null) 'pattern': pattern,
          if (vibe.focus != null) 'focus': vibe.focus!.label,
          'shortlist': {
            for (final e in picks.entries)
              e.key: [for (final p in e.value) p.id]
          },
          'avoid': [
            for (final e in memory.scores.entries)
              if (e.value <= -2) e.key
          ],
          if (name != null && name.trim().isNotEmpty) 'name': name,
        });
        final s = Suggestion.fromJson(json);
        if (s != null) return s;
      } on AiUnavailable {
        // Code picks below.
      }
    }
    return byRules(
        goals: goals, signals: signals, vibe: vibe, picks: picks, name: name);
  }

  /// The area most due today: rested, not sore, longest since trained.
  static BodyArea? dueArea(CoachSignals signals, VibeCheck vibe) {
    if (vibe.focus != null && !vibe.sore.contains(vibe.focus)) {
      return vibe.focus;
    }
    final ready = signals.areaReadiness();
    final since = signals.daysSinceArea();
    BodyArea? best;
    var bestDays = -1;
    for (final a in [
      BodyArea.legs,
      BodyArea.back,
      BodyArea.chest,
      BodyArea.shoulders
    ]) {
      if (vibe.sore.contains(a) || (ready[a] ?? 100) < 60) continue;
      // Never logged: no history to judge by, so not "most overdue".
      final d = since[a];
      if (d == null) continue;
      if (d > bestDays) {
        best = a;
        bestDays = d;
      }
    }
    // Everything fresh or nothing logged: a full-body day.
    if (best == null || bestDays < 2) return null;
    return best;
  }

  /// A workout by code alone: due area (or full body), time and energy
  /// decide how many exercises and sets.
  Suggestion byRules(
      {required UserGoals goals,
      required CoachSignals signals,
      required VibeCheck vibe,
      required Map<String, List<ShortlistPick>> picks,
      String? name}) {
    final area = dueArea(signals, vibe);
    final order = area == null ? fullBody : byArea[area]!;
    final beginner =
        (goals.level ?? TrainingLevel.beginner) == TrainingLevel.beginner;
    var sets = beginner ? 2 : 3;
    if (vibe.energy == Energy.low) sets = math.max(2, sets - 1);
    // About 2.5 minutes a set after a 5-minute warm-up.
    final budget = ((vibe.minutes - 5) / 2.5).floor();
    final count = (budget / sets).floor().clamp(3, 6);
    final strength =
        goals.mainGoal == MainGoal.getStronger && vibe.energy != Energy.low;
    final exercises = <SuggestedExercise>[];
    var accessories = 0;
    for (final p in order) {
      if (exercises.length == count) break;
      final options = picks[p] ?? const [];
      final pick =
          options.where((o) => !o.tired).firstOrNull ?? options.firstOrNull;
      if (pick == null) continue;
      final accessory = coach.patterns[p]?.accessory ?? false;
      if (accessory && accessories == 2) continue;
      if (accessory) accessories++;
      final small = accessory || p == 'core';
      exercises.add(SuggestedExercise(
        id: pick.id,
        sets: pick.tired ? math.min(sets, 2) : sets,
        repsLow: strength && !small ? 4 : (small ? 10 : 8),
        repsHigh: strength && !small ? 6 : (small ? 15 : 12),
        restSeconds: strength && !small ? 150 : (small ? 60 : 90),
        alternatives: [
          for (final o in options)
            if (o.id != pick.id) o.id
        ].take(2).toList(),
      ));
    }
    final since = signals.daysSinceArea();
    final days = area == null ? null : since[area];
    final first = name?.trim().split(RegExp(r'\s+')).first;
    final hi = first == null || first.isEmpty ? '' : ', $first';
    // Past two weeks the exact count reads oddly ("328 days").
    final long = days != null && days > 14;
    final reply = area == null
        ? 'A full-body session to keep everything moving$hi.'
        : days == null
            ? '${area.label} are fresh today$hi. Let’s use them.'
            : long
                ? '${area.label} haven’t had a turn in a while$hi.'
                : '${area.label} haven’t had a turn in $days days$hi.';
    final total = 5 + exercises.fold<double>(0, (n, e) => n + e.sets * 2.5);
    return Suggestion(
      name: area == null ? 'Full body' : '${area.label} day',
      reply: reply,
      reasons: [
        if (area != null && days != null)
          long ? '${area.label} due' : '${area.label} rested $days days',
        '${vibe.minutes} minutes',
        if (vibe.energy == Energy.low) 'Low energy: lighter sets',
        if (vibe.sore.isNotEmpty)
          'Easy on ${vibe.sore.map((a) => a.label.toLowerCase()).join(', ')}',
      ].take(3).toList(),
      minutes: total.round(),
      exercises: exercises,
      byAi: false,
    );
  }
}

/// Free accounts get a few suggestions a week once paid plans arrive.
/// Everyone has full access during the beta.
abstract final class Entitlements {
  static const beta = true;
  static const freeSuggestionsPerWeek = 3;
  static const freePlans = 1;

  static bool get unlimited => beta;

  static bool canSuggest(CoachMemory memory, DateTime now) =>
      unlimited || memory.suggestionsThisWeek(now) < freeSuggestionsPerWeek;
}

/// Turns a workout log list into the signals, with readiness filled in.
CoachSignals signalsFor(List<WorkoutLog> history,
        {required int weeklyGoal, required DateTime now}) =>
    CoachSignals(
        history: history,
        weeklyGoal: weeklyGoal,
        now: now,
        readiness: CoachSignals.readinessFrom(history, now: now));
