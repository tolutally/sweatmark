import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai/ai_workers.dart';
import '../data/exercise_catalog.dart';
import '../models/coach_data.dart';
import '../models/weekly_progress.dart';
import '../screens/active_workout_screen.dart';
import '../services/coach_signals.dart';
import '../services/workout_suggester.dart';
import '../state/auth_notifier.dart';
import '../state/settings_notifier.dart';
import '../state/workout_notifier.dart';
import '../theme/app_theme.dart';
import 'drip.dart';

Future<WorkoutSuggester> _defaultSuggester() async {
  final coach = await CoachData.load();
  final exercises = await ExerciseCatalog.load();
  return WorkoutSuggester(coach, {for (final e in exercises) e.id: e.equipment},
      ai: AiWorkers.instance.suggestWorkout);
}

/// Drip's vibe check, then a workout for today. [pattern] is a recurring
/// thing Drip noticed; [habit] adds the "Legs today?" question.
Future<void> showWorkoutSuggestion(BuildContext context,
    {Nudge? pattern,
    Habit? habit,
    Future<WorkoutSuggester> Function()? suggester}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor:
        dark ? const Color(0xFF211D2B) : AppColors.referenceLavenderPanel,
    builder: (_) => WorkoutSuggestionSheet(
        pattern: pattern, habit: habit, suggester: suggester),
  );
}

class WorkoutSuggestionSheet extends StatefulWidget {
  final Nudge? pattern;
  final Habit? habit;
  final Future<WorkoutSuggester> Function()? suggester;
  const WorkoutSuggestionSheet(
      {super.key, this.pattern, this.habit, this.suggester});

  @override
  State<WorkoutSuggestionSheet> createState() => _WorkoutSuggestionSheetState();
}

class _WorkoutSuggestionSheetState extends State<WorkoutSuggestionSheet> {
  Energy _energy = Energy.ok;
  int _minutes = 40;
  final _sore = <BodyArea>{};
  bool? _habitYes;
  bool _loading = false;
  Suggestion? _suggestion;
  CoachMemory _memory = const CoachMemory();

  String get _uid => context.read<AuthNotifier?>()?.user?.uid ?? 'local';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final memory = await CoachMemory.load(_uid);
      if (mounted) setState(() => _memory = memory);
    });
  }

  Future<void> _suggest() async {
    setState(() => _loading = true);
    final suggester = await (widget.suggester ?? _defaultSuggester)();
    if (!mounted) return;
    final settings = context.read<SettingsNotifier>().userSettings;
    final now = DateTime.now();
    final signals = signalsFor(context.read<WorkoutNotifier>().workoutHistory,
        weeklyGoal: goalForWeek(settings.weeklyGoals, now), now: now);
    final suggestion = await suggester.suggest(
      goals: settings.goals,
      signals: signals,
      vibe: VibeCheck(
          energy: _energy,
          minutes: _minutes,
          sore: _sore,
          focus: _habitYes == true ? widget.habit?.area : null),
      memory: _memory,
      pattern: widget.pattern?.text,
      name: context.read<AuthNotifier?>()?.user?.displayName,
    );
    _memory = _memory.counted(now);
    await _memory.save(_uid);
    if (!mounted) return;
    setState(() {
      _suggestion = suggestion;
      _loading = false;
    });
  }

  void _swap(int i) {
    final s = _suggestion!;
    final e = s.exercises[i];
    if (e.alternatives.isEmpty) return;
    final list = [...s.exercises]..[i] = e.swappedTo(e.alternatives.first);
    _memory = _memory.swapped(e.id, e.alternatives.first);
    _memory.save(_uid);
    setState(() => _suggestion = s.withExercises(list));
  }

  Future<void> _start() async {
    final s = _suggestion!;
    final workouts = context.read<WorkoutNotifier>();
    final navigator = Navigator.of(context);
    if (await workouts.resumeOrStart(workoutName: s.name)) {
      for (final e in s.exercises) {
        final def = ExerciseCatalog.find(e.id);
        workouts.addExerciseFromTemplate(
            name: def?.name ?? e.id,
            exerciseId: e.id,
            exerciseDefinition: def,
            targetSets: e.sets,
            targetReps: e.repsLow);
      }
    }
    navigator.pop();
    navigator
        .push(MaterialPageRoute(builder: (_) => const ActiveWorkoutScreen()));
  }

  Future<void> _notToday() async {
    _memory = _memory.copyWith(lastNotToday: DateTime.now());
    await _memory.save(_uid);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = _suggestion;
    return SafeArea(
      // Scrolls when a long plan (or larger text) is taller than the
      // screen, so Start and Not today are always reachable.
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: _loading
                ? _thinking(context)
                : s == null
                    ? _vibe(context)
                    : _result(context, s),
          ),
        ),
      ),
    );
  }

  Widget _thinking(BuildContext context) => SizedBox(
        height: 260,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Drip(mood: DripMood.thinking, size: 88),
            const SizedBox(height: 14),
            Text('Checking your week and what’s rested…',
                style: TextStyle(
                    fontSize: 15,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      );

  Widget _chip(String label, bool selected, VoidCallback onTap, {Key? key}) =>
      Padding(
        padding: const EdgeInsets.only(right: 8, bottom: 8),
        child: ChoiceChip(
          key: key,
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          onSelected: (_) => onTap(),
          selectedColor: AppColors.lavender,
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF2B2638)
              : Colors.white,
          labelStyle: TextStyle(
              color: selected
                  ? AppColors.ink
                  : Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w600),
          shape:
              const StadiumBorder(side: BorderSide(color: Colors.transparent)),
        ),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(text,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );

  Widget _vibe(BuildContext context) {
    final canSuggest = Entitlements.canSuggest(_memory, DateTime.now());
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(children: [
          Drip(mood: DripMood.hello, size: 56),
          SizedBox(width: 12),
          Expanded(
              child: DripBubble('Quick vibe check, then I’ll plan today.')),
        ]),
        _label('Energy'),
        Wrap(children: [
          for (final e in Energy.values)
            _chip('${e.emoji} ${e.label}', _energy == e,
                () => setState(() => _energy = e),
                key: ValueKey('vibe-energy-${e.name}')),
        ]),
        _label('Time'),
        Wrap(children: [
          for (final m in const [20, 40, 60])
            _chip(m == 60 ? '60+ min' : '$m min', _minutes == m,
                () => setState(() => _minutes = m),
                key: ValueKey('vibe-time-$m')),
        ]),
        _label('Anything sore?'),
        Wrap(children: [
          // Not sore is the default, and says so.
          _chip('Nothing', _sore.isEmpty, () => setState(_sore.clear),
              key: const ValueKey('vibe-sore-none')),
          for (final a in const [
            BodyArea.legs,
            BodyArea.chest,
            BodyArea.back,
            BodyArea.shoulders,
            BodyArea.arms
          ])
            _chip(
                a.label,
                _sore.contains(a),
                () => setState(
                    () => _sore.contains(a) ? _sore.remove(a) : _sore.add(a)),
                key: ValueKey('vibe-sore-${a.name}')),
        ]),
        if (widget.habit case final habit?) ...[
          _label(
              'You often train ${habit.area.label.toLowerCase()} today. Again?'),
          Wrap(children: [
            _chip('Yes', _habitYes == true,
                () => setState(() => _habitYes = true),
                key: const ValueKey('vibe-habit-yes')),
            _chip('Something else', _habitYes == false,
                () => setState(() => _habitYes = false),
                key: const ValueKey('vibe-habit-no')),
          ]),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const ValueKey('vibe-go'),
            onPressed: canSuggest ? _suggest : null,
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.lavender,
                foregroundColor: AppColors.ink,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: const StadiumBorder()),
            child: Text(
                canSuggest
                    ? 'Suggest my workout'
                    : 'No suggestions left this week',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }

  Widget _result(BuildContext context, Suggestion s) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Drip(mood: DripMood.happy, size: 56),
          const SizedBox(width: 12),
          Expanded(child: DripBubble(s.reply)),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: Text(s.name,
                key: const ValueKey('suggest-name'),
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          ),
          Text('~${s.minutes} min',
              style: TextStyle(fontSize: 14, color: colors.onSurfaceVariant)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final r in s.reasons)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                  color: AppColors.paleLavender,
                  borderRadius: BorderRadius.circular(20)),
              child: Text(r,
                  style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.ink,
                      fontWeight: FontWeight.w500)),
            ),
        ]),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
              color: dark ? const Color(0xFF2B2638) : Colors.white,
              borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            for (var i = 0; i < s.exercises.length; i++) ...[
              if (i > 0)
                Divider(
                    height: 1,
                    indent: 16,
                    color:
                        Theme.of(context).dividerColor.withValues(alpha: .4)),
              Builder(builder: (_) {
                final e = s.exercises[i];
                return Padding(
                  key: ValueKey('suggest-row-$i'),
                  padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ExerciseCatalog.find(e.id)?.name ?? e.id,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(
                                [e.target, if (e.why != null) e.why!]
                                    .join(' · '),
                                style: TextStyle(
                                    fontSize: 13,
                                    color: colors.onSurfaceVariant)),
                          ]),
                    ),
                    if (e.alternatives.isNotEmpty)
                      IconButton(
                          tooltip: 'Swap',
                          icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                          color: colors.onSurfaceVariant,
                          onPressed: () => _swap(i)),
                  ]),
                );
              }),
            ],
          ]),
        ),
        const SizedBox(height: 6),
        Text(
            s.byAi
                ? 'Drip planned this from your goals, history, today’s vibe and recovery.'
                : 'Built from Drip’s rules with your history, vibe and recovery.',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const ValueKey('suggest-start'),
            onPressed: _start,
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.lavender,
                foregroundColor: AppColors.ink,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: const StadiumBorder()),
            child: const Text('Start',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ),
        Center(
          child: TextButton(
              key: const ValueKey('suggest-not-today'),
              onPressed: _notToday,
              child: Text('Not today',
                  style:
                      TextStyle(fontSize: 15, color: colors.onSurfaceVariant))),
        ),
      ],
    );
  }
}
