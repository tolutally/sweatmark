import 'package:flutter/foundation.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import '../services/apple_health_service.dart';
import '../theme/app_theme.dart';
import '../models/home_greeting.dart';
import '../models/monthly_stats.dart';
import '../models/monthly_wrap.dart';
import '../models/yearly_wrap.dart';
import '../models/weekly_progress.dart';
import '../models/workout_model.dart';
import '../models/template_model.dart';
import '../state/auth_notifier.dart';
import '../state/navigation/tab_navigation_notifier.dart';
import '../state/drip_prompt.dart';
import '../state/workout_notifier.dart';
import '../state/exercise_db_notifier.dart';
import '../state/settings_notifier.dart';
import '../state/template_notifier.dart';
import '../models/user_goals.dart';
import '../models/user_settings.dart';
import '../screens/goal_setup_screen.dart';
import '../services/goal_setup.dart';
import '../widgets/drip.dart';
import '../widgets/drip_empty.dart';
import '../widgets/goal_setup_host.dart';
import '../widgets/personal_records.dart';
import '../widgets/workout_suggestion_sheet.dart';
import '../widgets/profile_photo.dart';
import '../services/coach_signals.dart';
import '../services/workout_suggester.dart';
import 'active_workout_screen.dart';
import 'routine_editor_screen.dart';
import 'routine_detail_screen.dart';
import 'settings_screen.dart';
import 'account_profile_screen.dart';
import 'workout_detail_screen.dart';
import 'stats_screen.dart';

class HomeScreen extends StatefulWidget {
  /// Current time; replaceable in tests.
  final DateTime Function()? clock;

  /// Reads each day's steps from Apple Health; replaceable in tests.
  final Future<List<int>?> Function(String? uid, DateTime start)? stepsReader;

  /// Reads walking and running metres for the week; replaceable in tests.
  final Future<double?> Function(String? uid, DateTime start, DateTime end)?
      distanceReader;

  /// Turns Apple Health on; replaceable in tests.
  final Future<bool> Function(String uid)? healthConnect;
  const HomeScreen(
      {super.key,
      this.clock,
      this.stepsReader,
      this.distanceReader,
      this.healthConnect});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  // This week's steps from Apple Health, one per day from Monday.
  List<int>? _steps;
  // This week's walking and running distance, in metres.
  double? _distance;
  String? _stepsKey;
  bool _connecting = false;

  /// What Drip remembers on this device ("Not today", nudges said).
  CoachMemory? _coach;
  String? _coachUid;

  void _loadCoach(String? uid) {
    final key = uid ?? 'local';
    if (_coachUid == key) return;
    _coachUid = key;
    CoachMemory.load(key).then((m) {
      if (mounted) setState(() => _coach = m);
    }).catchError((Object _) {});
  }

  Future<void> _askDrip({Nudge? nudge, Habit? habit}) async {
    if (context.read<WorkoutNotifier>().isWorkoutActive) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'You’ve got a workout going. Finish it and I’ll plan the next one.')));
      return;
    }
    final uid = _coachUid ?? 'local';
    if (nudge != null && _coach != null) {
      _coach = _coach!
          .copyWith(nudged: {..._coach!.nudged, nudge.key: DateTime.now()});
      await _coach!.save(uid);
    }
    if (!mounted) return;
    await showWorkoutSuggestion(context, pattern: nudge, habit: habit);
    _coachUid = null; // Read again: the sheet may have changed it.
    if (mounted) setState(() {});
  }

  Future<void> _notTodayDrip({Nudge? nudge}) async {
    final uid = _coachUid ?? 'local';
    final now = DateTime.now();
    final memory = (_coach ?? const CoachMemory()).copyWith(
        lastNotToday: now,
        nudged: nudge == null ? null : {...?_coach?.nudged, nudge.key: now});
    setState(() => _coach = memory);
    await memory.save(uid);
  }

  bool get _healthShown =>
      widget.stepsReader != null || AppleHealthService.instance.isAvailable;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppleHealthService.instance.changes.addListener(_readStepsAgain);
  }

  // Drip lives in the tab bar; Home tells it what to say.
  Nudge? _dripNudge;
  Habit? _dripHabit;
  late final _dripActions = (
    onTap: () => _askDrip(habit: _dripHabit),
    onYes: () => _askDrip(nudge: _dripNudge, habit: _dripHabit),
    onNotToday: () => _notTodayDrip(nudge: _dripNudge),
  );

  void _publishDrip(String? message) {
    final current = dripPrompt.value;
    if (current != null &&
        current.message == message &&
        identical(current.onTap, _dripActions.onTap)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      dripPrompt.value = DripPrompt(
          message: message,
          onTap: _dripActions.onTap,
          onYes: _dripActions.onYes,
          onNotToday: _dripActions.onNotToday);
    });
  }

  @override
  void dispose() {
    final onTap = _dripActions.onTap;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (identical(dripPrompt.value?.onTap, onTap)) dripPrompt.value = null;
    });
    WidgetsBinding.instance.removeObserver(this);
    AppleHealthService.instance.changes.removeListener(_readStepsAgain);
    super.dispose();
  }

  // Steps keep counting while the app is away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _readStepsAgain();
  }

  void _readStepsAgain() {
    if (mounted) setState(() => _stepsKey = null);
  }

  void _loadSteps(String? uid, DateTime now) {
    final monday = weekStart(now);
    final key = '$uid|${monday.toIso8601String()}|${now.day}';
    if (key == _stepsKey) return;
    _stepsKey = key;
    final reader =
        widget.stepsReader ?? AppleHealthService.instance.readDailySteps;
    reader(uid, monday).then((steps) {
      if (mounted && _stepsKey == key) setState(() => _steps = steps);
    });
    final distance = widget.distanceReader ??
        (widget.stepsReader == null
            ? AppleHealthService.instance.readDistance
            : null);
    distance?.call(uid, monday, now).then((metres) {
      if (mounted && _stepsKey == key) setState(() => _distance = metres);
    });
  }

  Future<void> _connectHealth(String? uid) async {
    if (uid == null || _connecting) {
      _showStats();
      return;
    }
    setState(() => _connecting = true);
    final on =
        await (widget.healthConnect ?? AppleHealthService.instance.enable)(uid);
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _stepsKey = null;
    });
    if (!on) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Apple Health was not turned on. You can allow it in the Health app under Sharing → Apps.')));
    }
  }

  ColorScheme get _colors => Theme.of(context).colorScheme;
  bool get _dark => Theme.of(context).brightness == Brightness.dark;
  Color get _panel =>
      _dark ? _colors.surfaceContainerLow : AppColors.referencePanel;
  Color get _lavenderPanel => _dark
      ? _colors.primaryContainer.withValues(alpha: .45)
      : AppColors.referenceLavenderPanel;
  Color get _muted =>
      _dark ? _colors.onSurfaceVariant : AppColors.referenceMuted;
  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  void _showStats() {
    final navigation = context.read<TabNavigationNotifier?>();
    if (navigation != null) {
      navigation.goTo(3);
    } else {
      _push(Scaffold(appBar: AppBar(), body: const StatsScreen()));
    }
  }

  /// "Finish your setup": the goal steps still waiting, with Drip. Tap opens
  /// the next one; the menu can stop asking about it.
  Widget _setupCard(List<SetupStep> open) {
    final next = open.first;
    final left = open.length;
    return Material(
      key: const ValueKey('home-setup-card'),
      color: _dark ? _colors.surfaceContainer : AppColors.paleLavender,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openSetupStep(context, next),
        child: Semantics(
          button: true,
          label: 'Finish your setup, $left left. ${GoalSetup.question(next)}',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
            child: Row(children: [
              const Drip(size: 52),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Finish your setup · $left left',
                          style: TextStyle(fontSize: 12, color: _muted)),
                      const SizedBox(height: 2),
                      Text(GoalSetup.question(next),
                          maxLines: 2,
                          style: const TextStyle(
                              fontSize: 15.5,
                              height: 1.2,
                              fontWeight: FontWeight.w500)),
                    ]),
              ),
              PopupMenuButton<String>(
                key: const ValueKey('home-setup-menu'),
                tooltip: 'Setup options',
                icon: Icon(Icons.more_horiz_rounded, color: _muted),
                onSelected: (_) {
                  context
                      .read<SettingsNotifier>()
                      .markSetupStep(next, StepStatus.dismissed);
                  showSetupDismissedNote(context);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'dismiss', child: Text('Don’t ask again')),
                ],
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// A month's wrap, featured from its 28th to the next 6th: opens the film.
  Widget _wrapCard(DateTime month) {
    final name = DateFormat('MMMM').format(month);
    void open() {
      final navigation = context.read<TabNavigationNotifier?>();
      if (navigation != null) {
        navigation.openWrap(month);
      } else {
        _showStats();
      }
    }

    return Material(
      key: const ValueKey('home-wrap-card'),
      color: AppColors.ink,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Semantics(
          button: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                    color: AppColors.lime, shape: BoxShape.circle),
                child: const Icon(Icons.play_arrow_rounded,
                    size: 28, color: AppColors.ink),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your $name wrap is ready',
                          maxLines: 2,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                      const SizedBox(height: 3),
                      Text('Watch your month as a short film',
                          style: TextStyle(
                              fontSize: 13.5,
                              color: Colors.white.withValues(alpha: .7))),
                    ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white70),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _yearWrapCard(int year) => Material(
        key: const ValueKey('home-year-wrap-card'),
        color: AppColors.paleLavender,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            final navigation = context.read<TabNavigationNotifier?>();
            if (navigation != null) {
              navigation.openYearWrap(year);
            } else {
              _showStats();
            }
          },
          child: Semantics(
            button: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
              child: Row(children: [
                ExcludeSemantics(
                    // A still picture: the card shouldn't loop forever.
                    child: MediaQuery(
                        data: MediaQuery.of(context)
                            .copyWith(disableAnimations: true),
                        child: const Drip(size: 62, mood: DripMood.cheer))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Your $year wrap is ready',
                            maxLines: 2,
                            style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink)),
                        const SizedBox(height: 3),
                        const Text('Watch your year in one film',
                            style: TextStyle(
                                fontSize: 13.5, color: AppColors.ink)),
                      ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.ink),
              ]),
            ),
          ),
        ),
      );

  Future<void> _start() async {
    await context.read<WorkoutNotifier>().resumeOrStart();
    if (!mounted) return;
    _push(const ActiveWorkoutScreen());
  }

  String _duration(int seconds) {
    if (seconds <= 0) return 'No time recorded';
    final minutes = (seconds / 60).round();
    if (minutes < 1) return '<1 min';
    return minutes < 60 ? '$minutes min' : '${minutes ~/ 60}h ${minutes % 60}m';
  }

  void _sheet(String title, Widget content, {String? subtitle}) {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
                child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheet).height * .8),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(title,
                                style:
                                    Theme.of(sheet).textTheme.headlineMedium)),
                        IconButton(
                            tooltip: 'Close details',
                            onPressed: () => Navigator.pop(sheet),
                            icon: const Icon(Icons.close_rounded))
                      ]),
                      if (subtitle != null)
                        Text(subtitle,
                            style: TextStyle(
                                color: _colors.onSurfaceVariant, fontSize: 13)),
                      const SizedBox(height: 20),
                      content,
                    ]),
              ),
            )));
  }

  Widget _workoutRow(WorkoutLog workout) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        title: Text(workout.workoutName),
        subtitle: Text(
            '${DateFormat('MMM d · h:mm a').format(workout.timestamp.toLocal())}\n${_duration(workout.durationSeconds)}'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => _push(WorkoutDetailScreen(workout: workout)),
      );

  // Decorative gradients; each ends dark so white text stays readable.
  static const _routineGradients = [
    [AppColors.lavender, AppColors.lavender, Color(0xFF3D2468)],
    [AppColors.coral, Color(0xFF9A3B8F), Color(0xFF3D2468)],
    [AppColors.lavender, Color(0xFF3D2468), AppColors.ink],
  ];

  /// A tap opens the routine preview; starting stays an explicit action there.
  Widget _routineCard(
      WorkoutTemplate routine, int index, List<WorkoutLog> history,
      {required VoidCallback onTap}) {
    final count = routine.exercises.length;
    // Workouts started from a routine carry its name; reuse the latest
    // recorded duration rather than estimating one.
    final lastSeconds = history
        .where((w) => w.workoutName == routine.name && w.durationSeconds > 0)
        .map((w) => w.durationSeconds)
        .firstOrNull;
    final details = [
      '$count ${count == 1 ? 'exercise' : 'exercises'}',
      if (lastSeconds != null) _duration(lastSeconds),
    ].join(' · ');
    return SizedBox(
      width: 180,
      child: Material(
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _routineGradients[index % _routineGradients.length],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              Positioned(
                right: -22,
                top: -10,
                child: Transform.rotate(
                  angle: -math.pi / 5,
                  child: Icon(Icons.fitness_center_rounded,
                      size: 130, color: Colors.white.withValues(alpha: .14)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Spacer(),
                      Text(routine.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 21,
                              height: 1.15,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                      const SizedBox(height: 6),
                      Row(children: [
                        Expanded(
                          child: Text(details,
                              maxLines: 2,
                              style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white.withValues(alpha: .78))),
                        ),
                        const Icon(Icons.play_arrow_rounded,
                            size: 30, color: Colors.white),
                      ]),
                    ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _card(Widget child,
          {Color? color,
          Color? border,
          double radius = 24,
          VoidCallback? onTap,
          Key? key}) =>
      Material(
        key: key,
        color: color ?? _colors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
            side: BorderSide(color: border ?? Colors.transparent)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      );

  Widget _badge(IconData icon, Color foreground, Color background,
          {double size = 34}) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Icon(icon, color: foreground, size: 19),
      );

  Widget _weeklyNumber(String value, String label, IconData icon,
          {bool lime = false}) =>
      _card(
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(children: [
              _badge(icon, lime ? AppColors.ink : Colors.white,
                  lime ? AppColors.lime : AppColors.lavender,
                  size: 32),
              const SizedBox(width: 8),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(label, style: TextStyle(fontSize: 12, color: _muted)),
                    const SizedBox(height: 3),
                    Text(value,
                        style: const TextStyle(
                            fontSize: 22,
                            height: 1.1,
                            fontWeight: FontWeight.w500)),
                  ])),
            ])),
      );

  /// The greeting with the name woven in, the name in bold. Fades when it
  /// changes, such as after a workout.
  Widget _greeting(HomeGreeting greeting, String? name, {bool ready = true}) {
    // Until history is read the line holds its place, blank, then fades in
    // once, so it never switches from a guess to the real greeting.
    final line = ready ? greeting.text(name) : '';
    const style =
        TextStyle(fontSize: 24, height: 1.22, fontWeight: FontWeight.w400);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      layoutBuilder: (current, previous) => Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [...previous, if (current != null) current]),
      child: !ready
          ? const SizedBox(key: ValueKey('greeting-loading'), height: 30)
          : Semantics(
              key: ValueKey(line),
              header: true,
              label: line,
              excludeSemantics: true,
              child: Text.rich(
                key: const ValueKey('home-greeting'),
                name == null || name.isEmpty
                    ? TextSpan(text: greeting.noName)
                    : TextSpan(children: [
                        TextSpan(text: greeting.before),
                        TextSpan(
                            text: name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        TextSpan(text: greeting.after),
                      ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(color: _colors.onSurface),
              ),
            ),
    );
  }

  /// A slim row in the weekly card: this week's steps from Apple Health,
  /// with a tiny bar for each day. Asks to connect Health when it's off.
  Widget _stepsTile(String? uid, DateTime now) {
    final steps = _steps;
    final badge = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
          color: _dark ? _colors.primaryContainer : AppColors.paleLavender,
          shape: BoxShape.circle),
      child: Icon(PhosphorIconsRegular.footprints,
          size: 17, color: _dark ? _colors.onSurface : AppColors.ink),
    );
    if (steps == null) {
      return _card(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            badge,
            const SizedBox(width: 8),
            Expanded(
              child: Text(_connecting ? 'Connecting…' : 'Connect Apple Health',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w500)),
            ),
            Text('steps', style: TextStyle(fontSize: 12, color: _muted)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 18, color: _muted),
          ]),
        ),
        key: const ValueKey('home-steps-connect'),
        onTap: () => _connectHealth(uid),
      );
    }
    final today = now.difference(weekStart(now)).inHours ~/ 24;
    final total = steps.fold<int>(0, (a, b) => a + b);
    final settings = context.read<SettingsNotifier>().userSettings;
    final goal = settings.goals.dailySteps;
    String k(int n) =>
        n % 1000 == 0 ? '${n ~/ 1000}k' : '${(n / 1000).toStringAsFixed(1)}k';
    final miles = settings.distanceUnit == DistanceUnit.miles;
    final metres = _distance;
    final distance = metres == null || metres <= 0
        ? null
        : '${(metres / (miles ? 1609.344 : 1000)).toStringAsFixed(1)} '
            '${miles ? 'mi' : 'km'}';
    // Bars scale to the best day, or the goal when that's higher.
    final top = math.max(steps.fold<int>(1, math.max), goal ?? 0);
    const barHeight = 30.0;
    final track = _dark
        ? _colors.surfaceContainerHighest
        : AppColors.paleLavender.withValues(alpha: .55);
    // Each day gets its own brand colour so the week reads at a glance.
    const palette = [
      AppColors.lavender,
      AppColors.coral,
      AppColors.lime,
    ];
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final chart = Semantics(
      label: 'Steps each day this week'
          '${goal == null ? '' : ', goal ${k(goal)} a day'}',
      excludeSemantics: true,
      child: SizedBox(
        width: 7 * 10 + 6 * 5,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: barHeight,
            child: Stack(children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Container(
                      key: ValueKey('home-steps-bar-$i'),
                      width: 10,
                      height: barHeight,
                      alignment: Alignment.bottomCenter,
                      decoration: BoxDecoration(
                          color: track, borderRadius: BorderRadius.circular(5)),
                      child: i > today || steps[i] <= 0
                          ? null
                          : Container(
                              height: math
                                  .max(6, barHeight * steps[i] / top)
                                  .toDouble(),
                              decoration: BoxDecoration(
                                  color: palette[i % palette.length]
                                      .withValues(alpha: i == today ? 1 : .85),
                                  borderRadius: BorderRadius.circular(5)),
                            ),
                    ),
                  ],
                ],
              ),
              // The daily goal, as a faint dashed line across the week.
              if (goal != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: barHeight * goal / top - 0.5,
                  child: Row(children: [
                    for (var d = 0; d < 14; d++) ...[
                      if (d > 0) const SizedBox(width: 3),
                      Expanded(
                          child: Container(
                              height: 1,
                              color: (_dark ? Colors.white : AppColors.ink)
                                  .withValues(alpha: .28))),
                    ],
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 3),
          Row(children: [
            for (var i = 0; i < 7; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              SizedBox(
                width: 10,
                child: Text(letters[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 9,
                        height: 1,
                        fontWeight:
                            i == today ? FontWeight.w700 : FontWeight.w400,
                        color: i == today
                            ? (_dark ? _colors.onSurface : AppColors.ink)
                            : _muted)),
              ),
            ],
          ]),
        ]),
      ),
    );
    return _card(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          badge,
          const SizedBox(width: 8),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  goal == null
                      ? 'steps this week'
                      : 'steps this week · goal ${k(goal)}/day',
                  key: const ValueKey('home-steps-label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: _muted)),
              const SizedBox(height: 2),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Text(NumberFormat('#,##0').format(total),
                    key: const ValueKey('home-steps-total'),
                    style: const TextStyle(
                        fontSize: 20,
                        height: 1.1,
                        fontWeight: FontWeight.w500)),
                if (distance != null) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      key: const ValueKey('home-steps-distance'),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                          color: AppColors.coral.withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(99)),
                      child: Text(distance,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _dark
                                  ? _colors.onSurface
                                  : const Color(0xFFC7343B))),
                    ),
                  ),
                ],
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          chart,
        ]),
      ),
      key: const ValueKey('home-steps'),
      onTap: _showStats,
    );
  }

  /// Working sets per body area since Monday, for the full-body gauge.
  static Map<BodyArea, int> _weekCoverage(List<WorkoutLog> history,
      DateTime now, Map<String, String> catalogMuscles) {
    final monday = weekStart(now);
    final sets = <BodyArea, int>{};
    for (final w in history) {
      final at = w.timestamp.toLocal();
      if (at.isBefore(monday) || w.timestamp.isAfter(now)) continue;
      for (final e in w.exercises) {
        final done = e.sets.where((s) => s.isWorkingSet).length;
        if (done == 0) continue;
        final area = BodyArea.of(e.muscleGroup ?? catalogMuscles[e.exerciseId]);
        if (area != null) sets[area] = (sets[area] ?? 0) + done;
      }
    }
    return sets;
  }

  void _showCoverage(Map<BodyArea, int> coverage) => _sheet(
      'This week’s muscles',
      Column(children: [
        for (final area in BodyArea.values)
          ListTile(
            key: ValueKey('coverage-${area.name}'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(
                coverage.containsKey(area)
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: coverage.containsKey(area)
                    ? AppColors.lavender
                    : _colors.outlineVariant),
            title: Text(area.label),
            trailing: Text(
                switch (coverage[area]) {
                  null => 'Not yet',
                  1 => '1 set',
                  final n => '$n sets',
                },
                style: TextStyle(color: _muted)),
          ),
      ]),
      subtitle: 'Hit every area once a week and nothing gets left behind.');

  Widget _weeklyProgress(WeeklyProgress progress, Map<BodyArea, int> coverage,
      {Widget? steps}) {
    final numbers = Column(children: [
      _weeklyNumber(
          '${progress.streak}', 'streak', Icons.local_fire_department_outlined),
      const SizedBox(height: 8),
      _weeklyNumber('${progress.count}/${progress.goal}', 'this week',
          Icons.flag_outlined,
          lime: true),
    ]);
    final gauge = _card(
        Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
            child: _WeeklyGauge(covered: coverage.keys.toSet())),
        key: const ValueKey('home-coverage'),
        onTap: () => _showCoverage(coverage));
    return _card(
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(0, 10, 0, 2),
                child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text('Your weekly progress',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w500))),
              ),
              const SizedBox(height: 8),
              LayoutBuilder(builder: (context, box) {
                if (box.maxWidth < 285 ||
                    MediaQuery.textScalerOf(context).scale(15) > 19) {
                  return Column(
                      children: [numbers, const SizedBox(height: 12), gauge]);
                }
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 5, child: numbers),
                      const SizedBox(width: 8),
                      Expanded(flex: 7, child: gauge),
                    ]);
              }),
              if (steps != null) ...[const SizedBox(height: 8), steps],
            ])),
        radius: 32,
        color: _lavenderPanel);
  }

  Widget _metric(
          {required String id,
          required IconData icon,
          required String value,
          required String label,
          required Color accent,
          required Color tint,
          required VoidCallback onTap}) =>
      _card(
        Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 13),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tint.withValues(alpha: .22)),
                  child: _badge(icon, accent, tint, size: 29),
                ),
                const Spacer(),
                Icon(Icons.more_vert_rounded,
                    size: 18, color: _colors.onSurface)
              ]),
              const SizedBox(height: 22),
              Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 5,
                  runSpacing: 3,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value,
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w500,
                              height: 1.15)),
                    ),
                    if (label.isNotEmpty)
                      Text(label,
                          style: TextStyle(fontSize: 12, color: _muted)),
                  ]),
            ])),
        key: ValueKey(id),
        onTap: onTap,
        border:
            _dark ? _colors.outlineVariant : AppColors.referenceLavenderPanel,
      );

  Widget _latest(WorkoutLog? workout) {
    const foreground = Colors.white;
    const secondary = Color(0xFFB3AFBB);
    return _card(
      Padding(
          padding: const EdgeInsets.all(8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                          color: AppColors.lime.withValues(alpha: .3),
                          shape: BoxShape.circle),
                      child: _badge(
                          Icons.history_rounded, AppColors.ink, AppColors.lime,
                          size: 30)),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        const Text('Last workout',
                            style: TextStyle(fontSize: 12, color: secondary)),
                        const SizedBox(height: 2),
                        Text(
                            workout == null
                                ? 'Ready?'
                                : isSameDay(workout.timestamp.toLocal(),
                                        DateTime.now())
                                    ? 'Today'
                                    : DateFormat('MMM d')
                                        .format(workout.timestamp.toLocal()),
                            style: const TextStyle(
                                fontSize: 15, color: foreground)),
                      ])),
                ])),
            const SizedBox(height: 18),
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(workout?.workoutName ?? 'A fresh start',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14,
                        height: 1.25,
                        fontWeight: FontWeight.w500,
                        color: foreground))),
            const SizedBox(height: 3),
            Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Row(children: [
                  Expanded(
                      child: Text(
                          workout == null
                              ? 'Start your first workout'
                              : _duration(workout.durationSeconds),
                          style:
                              const TextStyle(fontSize: 12, color: secondary))),
                  Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: .06)),
                      child: const Icon(Icons.chevron_right_rounded,
                          color: AppColors.lime, size: 22)),
                ])),
            const SizedBox(height: 5),
          ])),
      color: AppColors.ink,
      onTap: workout == null
          ? _start
          : () => _push(WorkoutDetailScreen(workout: workout)),
    );
  }

  /// This month's lifting: total weight moved and the muscles that did the
  /// most work. Weekly progress already leads Home, so this looks wider.
  Widget _volume(MonthlyStats month, String unit) {
    final amount = unit == 'lb' ? month.volumeKg * 2.20462 : month.volumeKg;
    final value = amount >= 100000
        ? NumberFormat.compact().format(amount)
        : NumberFormat.decimalPattern().format(amount.round());
    final muscles = (month.muscleSets.entries
            .where((e) => e.key != 'Unspecified' && e.value > 0)
            .toList()
          ..sort((a, b) => b.value != a.value
              ? b.value.compareTo(a.value)
              : a.key.compareTo(b.key)))
        .take(3)
        .map((e) => e.key)
        .toList();
    final lifted = amount > 0;
    return Semantics(
      button: true,
      label: lifted
          ? 'Lifted this month: $value $unit. Mostly ${muscles.join(', ')}. View stats'
          : 'Nothing lifted yet this month. View stats',
      excludeSemantics: true,
      child: _card(
          Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: _panel,
                            borderRadius: BorderRadius.circular(20)),
                        child: Row(children: [
                          Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                  color:
                                      AppColors.lavender.withValues(alpha: .22),
                                  shape: BoxShape.circle),
                              child: _badge(Icons.fitness_center_rounded,
                                  AppColors.ink, AppColors.lavender,
                                  size: 30)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('Lifted',
                                    style:
                                        TextStyle(fontSize: 12, color: _muted)),
                                const SizedBox(height: 2),
                                const Text('This month',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 15)),
                              ])),
                        ])),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text.rich(
                          key: const ValueKey('home-volume'),
                          TextSpan(children: [
                            TextSpan(
                                text: lifted ? value : '0',
                                style: const TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.w600)),
                            TextSpan(
                                text: ' $unit',
                                style: TextStyle(fontSize: 13, color: _muted)),
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                      child: lifted && muscles.isNotEmpty
                          ? Wrap(spacing: 4, runSpacing: 4, children: [
                              for (final m in muscles)
                                Container(
                                    key: ValueKey('home-volume-muscle-$m'),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                        color: AppColors.lavender
                                            .withValues(alpha: .18),
                                        borderRadius:
                                            BorderRadius.circular(20)),
                                    child: Text(m,
                                        style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500))),
                            ])
                          : Text('Log a lift to see it here',
                              style: TextStyle(fontSize: 12, color: _muted)),
                    ),
                  ])),
          key: const ValueKey('home-volume-card'),
          onTap: () => context.read<TabNavigationNotifier?>()?.goTo(3)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workouts = context.watch<WorkoutNotifier>();
    final settings = context.watch<SettingsNotifier>();
    final templates = context.watch<TemplateNotifier>().templates;
    final user = context.watch<AuthNotifier?>()?.user;
    final displayName = user?.displayName?.trim();
    final now = widget.clock?.call() ?? DateTime.now();
    if (_healthShown) _loadSteps(user?.uid, now);
    // Goal steps still waiting; only once the account has started setup, so
    // the full-screen welcome isn't doubled by a card.
    final goals = settings.userSettings.goals;
    final setupOpen = settings.userSettingsLoaded && goals.started
        ? GoalSetup.open(goals, workouts: setupWorkoutCount(workouts), now: now)
        : const <SetupStep>[];
    final history = countedWorkouts(workouts.workoutHistory, now);
    _loadCoach(user?.uid);
    final coachSignals = CoachSignals(
        history: workouts.workoutHistory,
        weeklyGoal: goalForWeek(settings.userSettings.weeklyGoals, now),
        now: now);
    final coach = _coach;
    final dripAsk = coach == null || workouts.isWorkoutActive
        ? null
        : coachSignals.ask(lastNotToday: coach.lastNotToday);
    final dripNudge = dripAsk == null
        ? null
        : coachSignals
            .recurring()
            .where((n) => coach!.canNudge(n.key, now))
            .firstOrNull;
    final dripHabit = coachSignals.habitToday();
    // Debug builds only: `--dart-define=DRIP_DEMO=true` makes Drip talk,
    // to check the bubble without waiting for a missed session.
    const dripDemo = kDebugMode && bool.fromEnvironment('DRIP_DEMO');
    final dripMessage = dripAsk == null
        ? (dripDemo
            ? 'Missed a session? Want me to suggest a workout for today?'
            : null)
        : dripNudge?.text ??
            (dripAsk == AskReason.away
                ? 'It’s been a few days. Want me to suggest an easy one to get going again?'
                : 'Missed a session? Want me to suggest a workout for today?');
    _dripNudge = dripNudge;
    _dripHabit = dripHabit;
    _publishDrip(dripMessage);
    final catalog = context.watch<ExerciseDbNotifier?>()?.exercises ?? [];
    final names = <String, String>{
      for (final workout in history.reversed)
        for (final exercise in workout.exercises)
          if (exercise.exerciseName != null)
            exercise.exerciseId: exercise.exerciseName!,
      for (final exercise in catalog) exercise.id: exercise.name,
    };
    final progress = WeeklyProgress.calculate(
        history, settings.userSettings.weeklyGoals, now);
    final month = MonthlyStats.calculate(history, now,
        now: now, catalog: {for (final e in catalog) e.id: e});
    final coverage = _weekCoverage(
        history, now, {for (final e in catalog) e.id: e.muscleGroup});
    final records = workouts.personalRecords
        .where((r) {
          final date = r.timestamp.toLocal();
          return !r.isBaseline &&
              date.year == now.year &&
              date.month == now.month &&
              !r.timestamp.isAfter(now);
        })
        .toList()
        .reversed
        .toList();
    final firstName = HomeGreeting.firstName(displayName);
    final greeting = HomeGreeting.pick(
        now: now,
        history: history,
        progress: progress,
        recordTimes: workouts.personalRecords
            .where((r) => !r.isBaseline)
            .map((r) => r.timestamp.toLocal()),
        historyKnown: workouts.historyLoaded || history.isNotEmpty);
    final monthLabel = DateFormat('MMMM yyyy').format(now);
    final minutes = (month.totalSeconds / 60).round();
    final featured = MonthlyWrap.featuredMonth(now);
    final wrapMonth = featured != null &&
            MonthlyStats.calculate(history, featured, now: now).workouts > 0
        ? featured
        : null;
    // The year's wrap takes the place of December's.
    final lastYear = YearlyWrap.featuredYear(now);
    final wrapYear = lastYear != null &&
            MonthlyStats.calculate(history, DateTime(lastYear),
                        now: now, year: true)
                    .workouts >
                0
        ? lastYear
        : null;
    void showWorkouts({bool time = false}) => _sheet(
        time ? 'Workout time' : 'Workouts',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (time) ...[
            Text('Total time · ${_duration(month.totalSeconds)}'),
            const SizedBox(height: 8),
            Text(
                'Average workout · ${month.averageSeconds == null ? '—' : _duration(month.averageSeconds!)}'),
            const SizedBox(height: 8),
            Text(
                'Includes rest. Workouts without a recorded duration are excluded from the average.',
                style:
                    TextStyle(fontSize: 13, color: _colors.onSurfaceVariant)),
            const SizedBox(height: 20),
          ],
          if (month.loggedWorkouts.isEmpty)
            const Text('Your completed workouts will appear here.'),
          for (final workout in month.loggedWorkouts) _workoutRow(workout),
        ]),
        subtitle: monthLabel);
    final metrics = [
      _metric(
          id: 'home-monthly-workouts',
          icon: Icons.fitness_center_rounded,
          value: '${month.workouts}',
          label: 'workouts',
          accent: Colors.white,
          tint: AppColors.lavender,
          onTap: () => showWorkouts()),
      _metric(
          id: 'home-monthly-time',
          icon: Icons.schedule_rounded,
          // Minutes up to an hour, then hours and minutes: "1h 15m".
          value: month.timedWorkouts == 0
              ? '—'
              : minutes < 1
                  ? '<1'
                  : minutes < 60
                      ? '$minutes'
                      : minutes % 60 == 0
                          ? '${minutes ~/ 60}h'
                          : '${minutes ~/ 60}h ${minutes % 60}m',
          label: month.timedWorkouts > 0 && minutes >= 60 ? '' : 'min',
          accent: Colors.white,
          tint: AppColors.ink,
          onTap: () => showWorkouts(time: true)),
      _metric(
          id: 'home-monthly-prs',
          icon: Icons.emoji_events_outlined,
          value: '${records.length}',
          label: 'new PRs',
          accent: Colors.white,
          tint: AppColors.coral,
          onTap: () => _sheet(
              'Personal Records',
              RecordList(records,
                  emptyMessage: 'Your next best starts with a workout.'),
              subtitle: monthLabel)),
    ];
    return Scaffold(
        body: SafeArea(
            bottom: false,
            child: Stack(children: [
              ListView(
                // The glass tab bar floats over the end; scroll clear of it.
                padding: EdgeInsets.fromLTRB(
                    20, 16, 20, 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    Expanded(
                        child: _greeting(greeting, firstName,
                            ready:
                                workouts.historyLoaded || history.isNotEmpty)),
                    const SizedBox(width: 8),
                    IconButton(
                        key: const ValueKey('home-settings'),
                        tooltip: 'Settings',
                        onPressed: () => _push(const SettingsScreen()),
                        icon: const Icon(Icons.settings_outlined),
                        style: IconButton.styleFrom(
                            backgroundColor: _panel,
                            minimumSize: const Size(48, 48))),
                    const SizedBox(width: 6),
                    IconButton(
                        tooltip: 'Profile',
                        onPressed: () => _push(const AccountProfileScreen()),
                        style: IconButton.styleFrom(
                            backgroundColor: AppColors.lavender,
                            minimumSize: const Size(48, 48)),
                        iconSize: user?.photoURL != null ? 40 : 24,
                        icon: user?.photoURL != null
                            ? ProfilePhoto(
                                url: user!.photoURL,
                                initials: AccountProfileScreen.initials(
                                    user.displayName, user.email),
                                size: 40)
                            : const Icon(Icons.person_outline_rounded,
                                color: AppColors.ink)),
                  ]),
                  const SizedBox(height: 22),
                  if (wrapYear != null) ...[
                    _yearWrapCard(wrapYear),
                    const SizedBox(height: 14),
                  ],
                  // From the 28th to the 6th, the month's wrap leads Home.
                  if (wrapMonth != null) ...[
                    _wrapCard(wrapMonth),
                    const SizedBox(height: 14),
                  ],
                  if (setupOpen.isNotEmpty) ...[
                    _setupCard(setupOpen),
                    const SizedBox(height: 14),
                  ],
                  _weeklyProgress(progress, coverage,
                      steps: _healthShown ? _stepsTile(user?.uid, now) : null),
                  const SizedBox(height: 4),
                  Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton(
                            style:
                                TextButton.styleFrom(padding: EdgeInsets.zero),
                            onPressed: _showStats,
                            child: Text('This month',
                                style: TextStyle(fontSize: 12, color: _muted))),
                        TextButton.icon(
                            onPressed: _start,
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: Text(workouts.isWorkoutActive
                                ? 'Resume workout'
                                : 'Start workout'),
                            style: TextButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                foregroundColor: _colors.onSurface,
                                textStyle: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(fontSize: 12))),
                      ]),
                  LayoutBuilder(builder: (context, box) {
                    if (MediaQuery.textScalerOf(context).scale(15) > 19) {
                      return Column(children: [
                        for (var i = 0; i < metrics.length; i++)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: SizedBox(
                                  width: double.infinity, child: metrics[i]))
                      ]);
                    }
                    return IntrinsicHeight(
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          for (var i = 0; i < metrics.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(child: metrics[i])
                          ],
                        ]));
                  }),
                  const SizedBox(height: 20),
                  _card(
                      Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(children: [
                            LayoutBuilder(builder: (context, box) {
                              final latest = _latest(
                                  history.isEmpty ? null : history.first);
                              final week = _volume(
                                  month,
                                  settings.userSettings.weightUnit ==
                                          WeightUnit.lb
                                      ? 'lb'
                                      : 'kg');
                              if (box.maxWidth < 300 ||
                                  MediaQuery.textScalerOf(context).scale(15) >
                                      19) {
                                return Column(children: [
                                  SizedBox(
                                      width: double.infinity, child: latest),
                                  const SizedBox(height: 8),
                                  week,
                                ]);
                              }
                              return IntrinsicHeight(
                                  child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                    Expanded(child: latest),
                                    const SizedBox(width: 8),
                                    Expanded(child: week),
                                  ]));
                            }),
                            if (progress.count >= progress.goal) ...[
                              const SizedBox(height: 14),
                              _card(Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(children: [
                                    _badge(Icons.emoji_events_outlined,
                                        Colors.white, AppColors.lavender,
                                        size: 42),
                                    const SizedBox(width: 12),
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          const Text(
                                              'You hit your weekly target!',
                                              style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w500)),
                                          const SizedBox(height: 4),
                                          Text(
                                              '${DateFormat('MMM d').format(weekStart(now))}–${DateFormat('MMM d').format(weekStart(now).add(const Duration(days: 6)))}',
                                              style: TextStyle(
                                                  fontSize: 13, color: _muted)),
                                        ])),
                                  ]))),
                            ],
                          ])),
                      radius: 32,
                      color: _panel),
                  const SizedBox(height: 16),
                  Row(children: [
                    Icon(Icons.grid_view_rounded,
                        size: 22, color: _colors.onSurface),
                    const SizedBox(width: 10),
                    const Expanded(
                        child: Text('My routines',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w500))),
                    Flexible(
                        child: TextButton(
                            onPressed: () => _push(const RoutineEditorScreen()),
                            child: const Text('New routine',
                                textAlign: TextAlign.end)))
                  ]),
                  const SizedBox(height: 8),
                  if (templates.isEmpty)
                    _card(const Padding(
                        padding: EdgeInsets.all(20),
                        child: SizedBox(
                          width: double.infinity,
                          child: DripEmpty(
                              title: 'Make it your routine',
                              text:
                                  'Save your go-to exercises with New routine, or save a finished workout as a routine.'),
                        )))
                  else
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(15) > 19
                          ? 260
                          : 220,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        itemCount: templates.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, index) => _routineCard(
                            templates[index], index, history,
                            onTap: () => _push(RoutineDetailScreen(
                                routine: templates[index], names: names))),
                      ),
                    ),
                ],
              ),
            ])));
  }
}

/// Full-body check for the week: one arc segment per body area, filled
/// once it has had a working set since Monday.
class _WeeklyGauge extends StatelessWidget {
  final Set<BodyArea> covered;
  const _WeeklyGauge({required this.covered});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final circleSize =
        68.0 * math.max(1.0, MediaQuery.textScalerOf(context).scale(21) / 21);
    final total = BodyArea.values.length;
    final hit = covered.length;
    final left = [
      for (final a in BodyArea.values)
        if (!covered.contains(a)) a.label
    ];
    final muted = dark ? colors.onSurfaceVariant : AppColors.referenceMuted;
    return Semantics(
        label: 'Muscles worked this week',
        value: hit == total
            ? 'Full body: all $total areas'
            : '$hit of $total areas. Still to do: ${left.join(', ')}',
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
              height: 120 + circleSize - 68,
              width: double.infinity,
              child: CustomPaint(
                  painter: _CoverageArc(
                      [for (final a in BodyArea.values) covered.contains(a)],
                      dark ? colors.surfaceContainerHighest : AppColors.ink),
                  child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                          width: circleSize,
                          height: circleSize,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: dark
                                  ? colors.primaryContainer
                                  : AppColors.referenceLavenderPanel),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('$hit/$total',
                                    key: const ValueKey('home-coverage-count'),
                                    style: const TextStyle(
                                        fontSize: 21,
                                        height: 1.1,
                                        fontWeight: FontWeight.w500)),
                                const SizedBox(height: 4),
                                Text('muscles hit',
                                    style:
                                        TextStyle(fontSize: 10, color: muted)),
                              ]))))),
          const SizedBox(height: 6),
          Text(
              hit == total
                  ? 'Full body this week'
                  : hit == 0
                      ? 'No areas trained yet'
                      : '${left.join(', ')} left',
              key: const ValueKey('home-coverage-left'),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11,
                  height: 1.2,
                  color: hit == total ? colors.onSurface : muted,
                  fontWeight: hit == total ? FontWeight.w600 : null)),
        ]));
  }
}

/// Six arc segments with small gaps: lavender where trained, the track
/// colour where not, and a lime rim on the trained ones.
class _CoverageArc extends CustomPainter {
  final List<bool> done;
  final Color track;
  const _CoverageArc(this.done, this.track);
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = (size.width * .15).clamp(16.0, 24.0);
    final radius = math.min((size.width - stroke - 12) / 2, size.height - 40);
    final center = Offset(size.width / 2, size.height - 30);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final outer =
        Rect.fromCircle(center: center, radius: radius + stroke / 2 + 4);
    const gap = 0.045;
    final step = math.pi / done.length;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = AppColors.lime;
    for (var i = 0; i < done.length; i++) {
      final start = math.pi + step * i + (i == 0 ? 0 : gap / 2);
      final sweep = step - (i == 0 || i == done.length - 1 ? gap / 2 : gap);
      canvas.drawArc(rect, start, sweep, false,
          paint..color = done[i] ? AppColors.lavender : track);
      if (done[i]) canvas.drawArc(outer, start + .02, sweep - .04, false, rim);
    }
  }

  @override
  bool shouldRepaint(_CoverageArc old) =>
      old.track != track || !listEquals(old.done, done);
}
