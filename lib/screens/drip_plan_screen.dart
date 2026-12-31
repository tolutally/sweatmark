import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai/ai_workers.dart';
import '../data/exercise_catalog.dart';
import '../models/coach_data.dart';
import '../models/template_model.dart';
import '../models/weekly_progress.dart';
import '../services/drip_planner.dart';
import '../state/auth_notifier.dart';
import '../state/settings_notifier.dart';
import '../state/template_notifier.dart';
import '../state/workout_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/drip.dart';

/// What they did with Drip's plan.
enum PlanChoice { used, makeOwn }

/// The folder Drip's routines are saved in.
const dripPlanCollection = 'Drip’s plan';

/// Shows Drip's starter plan full screen. Null when they closed it.
Future<PlanChoice?> showDripPlan(BuildContext context,
    {Future<DripPlanner> Function()? planner}) {
  return Navigator.of(context).push<PlanChoice>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => DripPlanScreen(planner: planner)));
}

Future<DripPlanner> _defaultPlanner() async {
  final coach = await CoachData.load();
  final exercises = await ExerciseCatalog.load();
  return DripPlanner(coach, {for (final e in exercises) e.id: e.equipment},
      ai: AiWorkers.instance.buildPlan);
}

/// Saves each plan workout as a routine in the "Drip's plan" folder. True
/// when every routine saved.
Future<bool> savePlanAsRoutines(TemplateNotifier templates, DripPlan plan,
    {String Function(String id)? nameOf}) async {
  final name = nameOf ?? (id) => ExerciseCatalog.find(id)?.name ?? id;
  var folder = templates.collections
      .where((c) => c.name == dripPlanCollection)
      .firstOrNull;
  folder ??= await templates.createCollection(
      name: dripPlanCollection,
      description: 'Routines Drip planned for you',
      icon: TemplateIcon.star);
  var ok = true;
  for (final w in plan.workouts) {
    final saved = await templates.createTemplate(
      name: w.name,
      description: plan.name,
      icon: TemplateIcon.dumbbell,
      collectionId: folder?.id,
      exercises: [
        for (final e in w.exercises)
          TemplateExercise(
            id: e.id,
            name: name(e.id),
            targetSets: e.minutes ? 1 : e.sets,
            targetReps: e.minutes ? null : e.repsLow,
            restSeconds: e.restSeconds,
            notes: [
              if (e.minutes) '${e.repsLow}-${e.repsHigh} minutes',
              if (!e.minutes) '${e.target} reps',
              if (e.lastSetPlus) 'last set: as many as you can',
              if (e.why != null) e.why!,
            ].join(' · '),
          )
      ],
    );
    ok = ok && saved != null;
  }
  return ok;
}

class DripPlanScreen extends StatefulWidget {
  final Future<DripPlanner> Function()? planner;
  const DripPlanScreen({super.key, this.planner});

  @override
  State<DripPlanScreen> createState() => _DripPlanScreenState();
}

class _DripPlanScreenState extends State<DripPlanScreen> {
  DripPlanner? _planner;
  DripPlan? _plan;
  bool _loading = true;
  bool _saving = false;
  final _seenSkeletons = <String>{};
  final _seenExercises = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final planner = _planner ??= await (widget.planner ?? _defaultPlanner)();
    if (!mounted) return;
    final settings = context.read<SettingsNotifier>().userSettings;
    final goals = settings.goals;
    final history = context.read<WorkoutNotifier>().workoutHistory;
    final now = DateTime.now();
    final name = context.read<AuthNotifier?>()?.user?.displayName;
    final plan = await planner.plan(
      goals: goals,
      weeklyWorkouts: goalForWeek(settings.weeklyGoals, now),
      history: history,
      now: now,
      name: name,
      avoidSkeletons: _seenSkeletons,
      avoidExercises: _seenExercises,
    );
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _loading = false;
    });
  }

  void _another() {
    final plan = _plan;
    if (plan == null) return;
    _seenSkeletons.add(plan.skeletonId);
    _seenExercises.addAll(plan.exerciseIds);
    _load();
  }

  void _swap(int workout, int index) {
    final plan = _plan!;
    final e = plan.workouts[workout].exercises[index];
    if (e.alternatives.isEmpty) return;
    final exercises = [...plan.workouts[workout].exercises];
    exercises[index] = e.swappedTo(e.alternatives.first);
    final workouts = [...plan.workouts];
    workouts[workout] = DripPlanWorkout(plan.workouts[workout].name, exercises);
    setState(() => _plan = DripPlan(
        skeletonId: plan.skeletonId,
        name: plan.name,
        reply: plan.reply,
        days: plan.days,
        cardioNote: plan.cardioNote,
        workouts: workouts,
        byAi: plan.byAi));
  }

  Future<void> _use() async {
    final plan = _plan;
    if (plan == null || _saving) return;
    setState(() => _saving = true);
    final ok = await savePlanAsRoutines(context.read<TemplateNotifier>(), plan);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Couldn’t save every routine. Try again?')));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'Saved ${plan.workouts.length} routines to My routines on Home.')));
    Navigator.of(context).pop(PlanChoice.used);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final plan = _plan;
    return Scaffold(
      backgroundColor: dark ? colors.surface : AppColors.referenceLavenderPanel,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
            key: const ValueKey('plan-close'),
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop()),
      ),
      body: SafeArea(
        top: false,
        child: _loading || plan == null
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Drip(mood: DripMood.thinking, size: 96),
                const SizedBox(height: 16),
                Text('Putting your plan together…',
                    style: TextStyle(
                        fontSize: 16, color: colors.onSurfaceVariant)),
              ]))
            : Column(children: [
                Expanded(child: _planList(context, plan)),
                _actions(context),
              ]),
      ),
    );
  }

  Widget _planList(BuildContext context, DripPlan plan) {
    final colors = Theme.of(context).colorScheme;
    final goals = context.read<SettingsNotifier>().userSettings.goals;
    final chips = [
      if (goals.mainGoal != null) goals.mainGoal!.label,
      '${plan.days} days a week',
      if (goals.level != null) goals.level!.label,
      if (goals.place != null) goals.place!.label,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Drip(mood: DripMood.happy, size: 64),
          const SizedBox(width: 12),
          Expanded(child: DripBubble(plan.reply)),
        ]),
        const SizedBox(height: 20),
        Text(plan.name,
            key: const ValueKey('plan-name'),
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in chips)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                  color: AppColors.paleLavender,
                  borderRadius: BorderRadius.circular(20)),
              child: Text(c,
                  style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.ink,
                      fontWeight: FontWeight.w500)),
            ),
        ]),
        const SizedBox(height: 6),
        Text(
            plan.byAi
                ? 'Picked by Drip from your goals, level, kit and recent training.'
                : 'Built from Drip’s training rules for your goals, level and kit.',
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant)),
        for (final (wi, w) in plan.workouts.indexed) ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(w.name,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant)),
          ),
          _group(context, [
            for (final (i, e) in w.exercises.indexed)
              _exerciseRow(context, e, () => _swap(wi, i),
                  key: ValueKey('plan-row-$wi-$i')),
          ]),
        ],
        if (plan.cardioNote != null) ...[
          const SizedBox(height: 14),
          Row(children: [
            const Icon(Icons.directions_walk_rounded,
                size: 18, color: AppColors.lavender),
            const SizedBox(width: 8),
            Expanded(
                child: Text(plan.cardioNote!,
                    style: TextStyle(
                        fontSize: 13, color: colors.onSurfaceVariant))),
          ]),
        ],
        const SizedBox(height: 10),
        Text('Tap ⇄ to swap an exercise.',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
      ],
    );
  }

  Widget _group(BuildContext context, List<Widget> rows) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
          color: dark ? const Color(0xFF211D2B) : Colors.white,
          borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0)
            Divider(
                height: 1,
                indent: 60,
                color: Theme.of(context).dividerColor.withValues(alpha: .4)),
          r,
        ]
      ]),
    );
  }

  Widget _exerciseRow(
      BuildContext context, DripPlanExercise e, VoidCallback swap,
      {Key? key}) {
    final colors = Theme.of(context).colorScheme;
    final name = ExerciseCatalog.find(e.id)?.name ?? e.id;
    return Padding(
      key: key,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
              color: AppColors.paleLavender, shape: BoxShape.circle),
          child: Icon(
              e.minutes
                  ? Icons.directions_run_rounded
                  : Icons.fitness_center_rounded,
              size: 18,
              color: AppColors.ink),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text([e.target, if (e.why != null) e.why!].join(' · '),
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant)),
          ]),
        ),
        if (e.alternatives.isNotEmpty)
          IconButton(
              tooltip: 'Swap',
              icon: const Icon(Icons.swap_horiz_rounded, size: 20),
              color: colors.onSurfaceVariant,
              onPressed: swap),
      ]),
    );
  }

  Widget _actions(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const ValueKey('plan-use'),
            onPressed: _saving ? null : _use,
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.lavender,
                foregroundColor: AppColors.ink,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: const StadiumBorder()),
            child: Text(_saving ? 'Saving…' : 'Use this plan',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextButton(
                key: const ValueKey('plan-another'),
                onPressed: _saving ? null : _another,
                child: const Text('Show me another',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          ),
          Expanded(
            child: TextButton(
                key: const ValueKey('plan-own'),
                onPressed: _saving
                    ? null
                    : () => Navigator.of(context).pop(PlanChoice.makeOwn),
                child: Text('I’ll make my own',
                    style: TextStyle(
                        fontSize: 15, color: colors.onSurfaceVariant))),
          ),
        ]),
      ]),
    );
  }
}
