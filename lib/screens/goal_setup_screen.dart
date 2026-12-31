import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../ai/ai_workers.dart';
import '../models/home_greeting.dart';
import '../models/user_goals.dart';
import '../models/user_settings.dart';
import '../services/goal_setup.dart';
import '../state/auth_notifier.dart';
import '../state/settings_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/drip.dart';

/// Turns what someone typed into goal fields (and a reply from Drip).
typedef GoalParser = Future<Map<String, dynamic>> Function(
    SetupStep step, String text,
    {required String weightUnit, required String distanceUnit, String? name});

/// Where a dismissed goal step can be found again.
const setupWhereToFind = 'Settings → Your goals';

/// Drip's one-time "hold up" for people who signed up before goal setup.
/// True when they want to set goals now.
Future<bool> showSetupCatchUp(BuildContext context) async {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final colors = Theme.of(context).colorScheme;
  final name =
      HomeGreeting.firstName(context.read<AuthNotifier?>()?.user?.displayName);
  final yes = await showDialog<bool>(
    context: context,
    builder: (dialog) => Dialog(
      key: const ValueKey('setup-catch-up'),
      backgroundColor:
          dark ? colors.surfaceContainerHigh : AppColors.referenceLavenderPanel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 36),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Drip(size: 76),
          const SizedBox(height: 10),
          Text('Hold up${name == null ? '' : ', $name'}!',
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
              'You haven’t set your goals yet. Want to do it now? '
              'It takes about a minute.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14.5,
                  height: 1.35,
                  color: colors.onSurfaceVariant)),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('setup-catch-up-yes'),
              onPressed: () => Navigator.of(dialog).pop(true),
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: const StadiumBorder()),
              child: const Text('Let’s do it',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            key: const ValueKey('setup-catch-up-later'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text('Later',
                style: TextStyle(fontSize: 15, color: colors.onSurfaceVariant)),
          ),
        ]),
      ),
    ),
  );
  return yes ?? false;
}

/// A small popup after "Don't ask again": says where the step lives now.
Future<void> showSetupDismissedNote(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final colors = Theme.of(context).colorScheme;
  return showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      key: const ValueKey('setup-dismissed-note'),
      backgroundColor:
          dark ? colors.surfaceContainerHigh : AppColors.referenceLavenderPanel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 40),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Drip(mood: DripMood.happy, size: 64),
          const SizedBox(height: 10),
          const Text('Okay, I won’t ask again',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Change your mind? Find it any time in '),
              TextSpan(
                  text: setupWhereToFind,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: dark ? colors.onSurface : DripPainter.deep)),
              const TextSpan(text: '.'),
            ]),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 14.5, height: 1.35, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('setup-dismissed-ok'),
              onPressed: () => Navigator.of(dialog).pop(),
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: const StadiumBorder()),
              child: const Text('Got it',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
      ),
    ),
  );
}

/// Body numbers from Apple Health, or null when there are none.
typedef BodyMetricsReader = Future<
        ({double? weightKg, double? heightCm, int? birthYear, BodySex? sex})?>
    Function();

Future<Map<String, dynamic>> _aiParser(SetupStep step, String text,
        {required String weightUnit,
        required String distanceUnit,
        String? name}) =>
    AiWorkers.instance.parseGoal(
        step: step.name,
        text: text,
        weightUnit: weightUnit,
        distanceUnit: distanceUnit,
        name: name);

/// Shows goal setup. With [welcome], the steps run full screen one after
/// the other (right after sign-up); otherwise a sheet for one step.
Future<void> showGoalSetup(BuildContext context,
    {required List<SetupStep> steps,
    bool welcome = false,
    bool fromReminder = false,
    GoalParser? parser,
    BodyMetricsReader? healthReader}) {
  final flow = GoalSetupFlow(
      steps: steps,
      welcome: welcome,
      fromReminder: fromReminder,
      parser: parser,
      healthReader: healthReader);
  if (welcome) {
    return Navigator.of(context)
        .push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => flow));
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    // The flow draws its own handle.
    showDragHandle: false,
    builder: (_) => flow,
  );
}

class GoalSetupFlow extends StatefulWidget {
  final List<SetupStep> steps;
  final bool welcome;

  /// Opened from a reminder or Home card: offers "Don't ask again".
  final bool fromReminder;
  final GoalParser? parser;
  final BodyMetricsReader? healthReader;

  const GoalSetupFlow(
      {super.key,
      required this.steps,
      this.welcome = false,
      this.fromReminder = false,
      this.parser,
      this.healthReader});

  @override
  State<GoalSetupFlow> createState() => _GoalSetupFlowState();
}

class _GoalSetupFlowState extends State<GoalSetupFlow> {
  int _index = 0;
  DripMood _mood = DripMood.hello;
  String? _said;
  bool _thinking = false;
  bool _done = false;
  final _text = TextEditingController();

  // Draft answers for the current step.
  // Up to [_maxGoals], main goal first.
  static const _maxGoals = 2;
  List<MainGoal> _goals = [];
  String? _eventNote;
  DateTime? _targetDate;
  double? _targetChangeKg;
  int? _weekly;
  TrainingLevel? _level;
  TrainingPlace? _place;
  double? _weightKg;
  double? _heightCm;
  int? _birthYear;
  BodySex? _sex;
  int? _steps;
  int? _cardio;

  final _weightField = TextEditingController();
  final _heightField = TextEditingController();
  final _heightInField = TextEditingController();
  final _yearField = TextEditingController();

  SetupStep get _step => widget.steps[_index];
  SettingsNotifier get _settings => context.read<SettingsNotifier>();
  UserSettings get _units => _settings.userSettings;
  bool get _lb => _units.weightUnit == WeightUnit.lb;
  bool get _miles => _units.distanceUnit == DistanceUnit.miles;

  String? get _name =>
      HomeGreeting.firstName(context.read<AuthNotifier?>()?.user?.displayName);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefill());
  }

  @override
  void dispose() {
    for (final c in [
      _text,
      _weightField,
      _heightField,
      _heightInField,
      _yearField
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Starts a step from what's already saved (Settings > Goals edits).
  void _prefill() {
    if (!mounted) return;
    final g = _units.goals;
    setState(() {
      _goals = g.mainGoals;
      _level = g.level;
      _place = g.place;
      _eventNote = g.eventNote;
      _targetDate = g.targetDate;
      _targetChangeKg = g.targetWeightChangeKg;
      _weightKg = g.bodyWeightKg;
      _heightCm = g.heightCm;
      _birthYear = g.birthYear;
      _sex = g.sex;
      _steps = g.dailySteps;
      _cardio = g.weeklyCardioMinutes;
      _said = null;
      _mood = DripMood.hello;
      _text.clear();
    });
    _syncBodyFields();
  }

  void _syncBodyFields() {
    String fmt(double v) {
      final r = (v * 10).round() / 10;
      return r == r.roundToDouble()
          ? r.toStringAsFixed(0)
          : r.toStringAsFixed(1);
    }

    _weightField.text = _weightKg == null
        ? ''
        : fmt(_lb ? BodyUnits.kgToLb(_weightKg!) : _weightKg!);
    if (_heightCm == null) {
      _heightField.clear();
      _heightInField.clear();
    } else if (_miles) {
      final (ft, inch) = BodyUnits.cmToFeetInches(_heightCm!);
      _heightField.text = '$ft';
      _heightInField.text = '$inch';
    } else {
      _heightField.text = _heightCm!.round().toString();
    }
    _yearField.text = _birthYear?.toString() ?? '';
  }

  String get _greeting {
    final name = _name;
    final hi = name == null ? 'Hey!' : 'Hey $name!';
    return switch (_step) {
      SetupStep.mainGoal when widget.welcome =>
        "$hi I'm Drip. What are we training for?",
      SetupStep.bodyMetrics when !widget.welcome =>
        'Nice work${name == null ? '' : ', $name'}. Want to add your body numbers? Only you see them.',
      _ => GoalSetup.question(_step),
    };
  }

  String _reaction() => switch (_step) {
        SetupStep.mainGoal when _goals.length > 1 =>
          '${_goals.first.label} and ${_goals.last.label.toLowerCase()}. Let’s do both.',
        SetupStep.mainGoal => switch (_goals.firstOrNull) {
            MainGoal.buildMuscle => 'Gains it is. Love it.',
            MainGoal.getStronger => 'Stronger every week. Let’s go.',
            MainGoal.loseFat => 'We’ll get there together.',
            MainGoal.stayActive => 'Moving is winning.',
            MainGoal.event => 'An event! Let’s get you ready.',
            null => _greeting,
          },
        SetupStep.weeklyWorkouts => '${_weekly ?? 3} a week it is.',
        SetupStep.training => switch ((_level, _place)) {
            (_, TrainingPlace.none) => 'No kit, no problem. Bodyweight it is.',
            (_, TrainingPlace.homeSome) =>
              'Home workouts. I’ll work with what you’ve got.',
            (TrainingLevel.beginner, _) =>
              'Everyone starts somewhere. I’ve got you.',
            (TrainingLevel.experienced, _) =>
              'A pro! I’ll keep it challenging.',
            _ => 'Got it. I’ll plan around that.',
          },
        SetupStep.bodyMetrics => 'Got it. Only you see these.',
        SetupStep.activity => _steps == null
            ? 'Cardio goal noted.'
            : '${(_steps! / 1000).toStringAsFixed(_steps! % 1000 == 0 ? 0 : 1)}k steps a day. Let’s walk it.',
      };

  bool get _hasAnswer => switch (_step) {
        SetupStep.mainGoal => _goals.isNotEmpty,
        SetupStep.weeklyWorkouts => _weekly != null,
        SetupStep.training => _level != null || _place != null,
        SetupStep.bodyMetrics => _readBodyFields() &&
            (_weightKg != null ||
                _heightCm != null ||
                _birthYear != null ||
                _sex != null),
        SetupStep.activity => _steps != null || _cardio != null,
      };

  /// Reads the typed body numbers back into kg/cm. False when one is out of
  /// range.
  bool _readBodyFields() {
    double? n(TextEditingController c) =>
        double.tryParse(c.text.trim().replaceAll(',', '.'));
    final w = n(_weightField);
    final h = n(_heightField);
    final hIn = n(_heightInField) ?? 0;
    final y = int.tryParse(_yearField.text.trim());
    final kg = w == null ? null : (_lb ? BodyUnits.lbToKg(w) : w);
    final cm =
        h == null ? null : (_miles ? BodyUnits.inchesToCm(h * 12 + hIn) : h);
    final thisYear = DateTime.now().year;
    if (kg != null && (kg < 25 || kg > 350)) return false;
    if (cm != null && (cm < 100 || cm > 250)) return false;
    if (y != null && (y < thisYear - 100 || y > thisYear - 10)) return false;
    _weightKg = kg;
    _heightCm = cm;
    _birthYear = y;
    return true;
  }

  void _picked(VoidCallback change) {
    HapticFeedback.selectionClick();
    setState(() {
      change();
      _mood = DripMood.happy;
      _said = _reaction();
    });
  }

  /// Adds or drops a goal. A third is turned down rather than quietly
  /// replacing one they chose.
  void _toggleGoal(MainGoal goal) {
    if (!_goals.contains(goal) && _goals.length >= _maxGoals) {
      HapticFeedback.selectionClick();
      setState(() {
        _mood = DripMood.hello;
        _said = 'Two is plenty to focus on. Tap one to drop it first.';
      });
      return;
    }
    _picked(() => _goals = _goals.contains(goal)
        ? [
            for (final g in _goals)
              if (g != goal) g
          ]
        : [..._goals, goal]);
  }

  Future<void> _ask() async {
    final text = _text.text.trim();
    if (text.isEmpty || _thinking) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _thinking = true;
      _mood = DripMood.thinking;
      _said = 'Hmm, let me think…';
    });
    try {
      final result = await (widget.parser ?? _aiParser)(_step, text,
          weightUnit: _lb ? 'lb' : 'kg',
          distanceUnit: _miles ? 'mi' : 'km',
          name: _name);
      if (!mounted) return;
      final understood = _apply(result);
      setState(() {
        _thinking = false;
        _mood = understood ? DripMood.happy : DripMood.hello;
        final reply = result['reply'];
        _said = understood
            ? (reply is String && reply.trim().isNotEmpty
                ? reply.trim()
                : _reaction())
            : 'I didn’t quite catch that. Tap one for me?';
      });
      if (understood) _text.clear();
    } on AiUnavailable catch (error) {
      if (!mounted) return;
      setState(() {
        _thinking = false;
        _mood = DripMood.hello;
        _said = error.message;
      });
    }
  }

  /// Copies an AI answer into the draft. True when anything was understood.
  bool _apply(Map<String, dynamic> r) {
    double? d(String k) => (r[k] as num?)?.toDouble();
    int? i(String k) => (r[k] as num?)?.round();
    var any = false;
    switch (_step) {
      case SetupStep.mainGoal:
        final goal = MainGoal.named(r['goal']);
        if (goal != null) {
          // Typed words add to a tapped goal while there is room.
          if (!_goals.contains(goal)) {
            _goals = _goals.length < _maxGoals ? [..._goals, goal] : [goal];
          }
          any = true;
        }
        final note = r['eventNote'];
        if (note is String && note.trim().isNotEmpty) _eventNote = note.trim();
        final date = DateTime.tryParse('${r['targetDate'] ?? ''}');
        if (date != null) _targetDate = date;
        _targetChangeKg = d('targetWeightChangeKg') ?? _targetChangeKg;
      case SetupStep.weeklyWorkouts:
        final n = i('weeklyWorkouts');
        if (n != null && n >= 1 && n <= 14) {
          _weekly = n;
          any = true;
        }
      case SetupStep.training:
        final level = TrainingLevel.named(r['level']);
        final place = TrainingPlace.named(r['place']);
        if (level != null) _level = level;
        if (place != null) _place = place;
        any = level != null || place != null;
      case SetupStep.bodyMetrics:
        final w = d('bodyWeightKg'), h = d('heightCm'), y = i('birthYear');
        final sex = BodySex.named(r['sex']);
        if (w != null) _weightKg = w;
        if (h != null) _heightCm = h;
        if (y != null) _birthYear = y;
        if (sex != null) _sex = sex;
        any = w != null || h != null || y != null || sex != null;
        _syncBodyFields();
      case SetupStep.activity:
        final s = i('dailySteps'), c = i('weeklyCardioMinutes');
        if (s != null) _steps = s;
        if (c != null) _cardio = c;
        any = s != null || c != null;
    }
    return any;
  }

  Future<void> _fromHealth() async {
    final reader = widget.healthReader;
    if (reader == null) return;
    setState(() {
      _mood = DripMood.thinking;
      _said = 'Checking Apple Health…';
    });
    final m = await reader();
    if (!mounted) return;
    setState(() {
      if (m == null) {
        _mood = DripMood.hello;
        _said = 'Nothing in Apple Health yet. Add them here?';
        return;
      }
      _weightKg = m.weightKg ?? _weightKg;
      _heightCm = m.heightCm ?? _heightCm;
      _birthYear = m.birthYear ?? _birthYear;
      _sex = m.sex ?? _sex;
      _mood = DripMood.happy;
      _said = 'Found them. Look right?';
    });
    _syncBodyFields();
  }

  Future<void> _save() async {
    if (!_hasAnswer) return;
    final settings = _settings;
    var goals = settings.userSettings.goals;
    switch (_step) {
      case SetupStep.mainGoal:
        goals = goals.copyWith(
            mainGoal: _goals.first,
            secondGoal: _goals.elementAtOrNull(1),
            eventNote: _goals.contains(MainGoal.event) ? _eventNote : null,
            targetDate: _targetDate,
            targetWeightChangeKg: _targetChangeKg,
            clear: {
              if (_goals.length < 2) 'secondGoal',
              if (!_goals.contains(MainGoal.event)) 'eventNote',
            });
      case SetupStep.weeklyWorkouts:
        await settings.setWeeklyGoal(_weekly!, fromThisWeek: widget.welcome);
        goals = settings.userSettings.goals;
      case SetupStep.training:
        goals = goals.copyWith(level: _level, place: _place);
      case SetupStep.bodyMetrics:
        goals = goals.copyWith(
            bodyWeightKg: _weightKg,
            heightCm: _heightCm,
            birthYear: _birthYear,
            sex: _sex);
      case SetupStep.activity:
        goals =
            goals.copyWith(dailySteps: _steps, weeklyCardioMinutes: _cardio);
    }
    await _finish(goals, StepStatus.done);
  }

  Future<void> _finish(UserGoals goals, StepStatus status) async {
    final now = DateTime.now();
    final state = goals.step(_step);
    await _settings.setGoals(goals.withStep(
        _step, state.copyWith(status: status, dueAt: state.dueAt ?? now)));
    if (!mounted) return;
    if (_index + 1 < widget.steps.length) {
      setState(() => _index++);
      _prefill();
      return;
    }
    if (status == StepStatus.done) {
      HapticFeedback.mediumImpact();
      setState(() {
        _done = true;
        _mood = DripMood.cheer;
        _said = widget.welcome
            ? 'You’re all set${_name == null ? '' : ', $_name'}! Let’s train.'
            : 'Saved. Nice one!';
      });
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _skip() =>
      _finish(_settings.userSettings.goals, StepStatus.skipped);

  /// Stops asking about this step, after Drip says where to find it again.
  Future<void> _dismiss() async {
    HapticFeedback.selectionClick();
    await showSetupDismissedNote(context);
    if (!mounted) return;
    await _finish(_settings.userSettings.goals, StepStatus.dismissed);
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final panel =
        dark ? colors.surfaceContainer : AppColors.referenceLavenderPanel;
    final content = SafeArea(
      top: widget.welcome,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: widget.welcome ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _topBar(colors),
            (widget.welcome ? Expanded.new : Flexible.new)(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Drip(mood: _mood, size: widget.welcome ? 96 : 76),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: DripBubble(_said ?? _greeting,
                            key: const ValueKey('drip-says')),
                      )),
                    ]),
                    const SizedBox(height: 20),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: KeyedSubtree(
                          key: ValueKey(_step), child: _answers(colors)),
                    ),
                    const SizedBox(height: 16),
                    _typeBox(colors),
                  ],
                ),
              ),
            ),
            _actions(colors),
          ],
        ),
      ),
    );
    if (widget.welcome) {
      // [content] already leaves room for the keyboard; doing it here too
      // squeezed the box being typed in off the screen.
      return Scaffold(
          backgroundColor: panel,
          resizeToAvoidBottomInset: false,
          body: content);
    }
    return Material(
      color: panel,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }

  Widget _topBar(ColorScheme colors) {
    final count = widget.steps.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
      child: SizedBox(
        height: 40,
        child: Stack(alignment: Alignment.center, children: [
          if (count > 1)
            Align(
              alignment: Alignment.centerLeft,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < count; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.only(right: 6),
                    width: i == _index ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                        color: i <= _index
                            ? DripPainter.deep
                            : DripPainter.deep.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(99)),
                  ),
              ]),
            )
          else if (!widget.welcome)
            Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(99))),
          if (widget.fromReminder)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  key: const ValueKey('setup-dismiss'),
                  onPressed: _done ? null : _dismiss,
                  child: Text('Don’t ask again',
                      style: TextStyle(
                          fontSize: 13, color: colors.onSurfaceVariant))),
            ),
        ]),
      ),
    );
  }

  /// The usual choices, plus a value Drip read from typed words when it
  /// isn't one of them, so what was understood shows as a selected chip.
  static List<int> _withPicked(List<int> options, int? picked) =>
      picked == null || options.contains(picked)
          ? options
          : ([...options, picked]..sort());

  static String _thousands(int n) =>
      n % 1000 == 0 ? '${n ~/ 1000}k' : '${(n / 1000).toStringAsFixed(1)}k';

  Widget _chip(String label, bool selected, VoidCallback onTap,
      {Key? key, String? emoji}) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        key: key,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: selected ? DripPainter.deep : colors.surface,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
                color: selected
                    ? DripPainter.deep
                    : DripPainter.deep.withValues(alpha: 0.12)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (emoji != null) ...[
              Text(emoji, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
            ],
            Text(label,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: selected ? AppColors.ink : colors.onSurface)),
          ]),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );

  Widget _answers(ColorScheme colors) {
    switch (_step) {
      case SetupStep.mainGoal:
        const emoji = {
          MainGoal.buildMuscle: '💪',
          MainGoal.getStronger: '🏋️',
          MainGoal.loseFat: '🔥',
          MainGoal.stayActive: '🌿',
          MainGoal.event: '🏁',
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('Pick up to two'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final g in MainGoal.values)
                _chip(g.label, _goals.contains(g), () => _toggleGoal(g),
                    key: ValueKey('goal-${g.name}'), emoji: emoji[g]),
            ]),
            if (_eventNote != null && _goals.contains(MainGoal.event) ||
                _targetDate != null ||
                _targetChangeKg != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  if (_goals.contains(MainGoal.event) && _eventNote != null)
                    _tag('🏁 $_eventNote'),
                  if (_targetChangeKg != null) _tag(_changeLabel()),
                  if (_targetDate != null) _tag('📅 by ${_dateLabel()}'),
                ]),
              ),
          ],
        );
      case SetupStep.weeklyWorkouts:
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in _withPicked([2, 3, 4, 5, 6], _weekly))
            _chip('$n', _weekly == n, () => _picked(() => _weekly = n),
                key: ValueKey('weekly-$n')),
        ]);
      case SetupStep.training:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('Your level'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final l in TrainingLevel.values)
                _chip(l.label, _level == l, () => _picked(() => _level = l),
                    key: ValueKey('level-${l.name}')),
            ]),
            const SizedBox(height: 12),
            _label('Where you train'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in TrainingPlace.values)
                _chip(p.label, _place == p, () => _picked(() => _place = p),
                    key: ValueKey('place-${p.name}'),
                    emoji: switch (p) {
                      TrainingPlace.gym => '🏋️',
                      TrainingPlace.homeSome => '🏠',
                      TrainingPlace.none => '🙌',
                    }),
            ]),
          ],
        );
      case SetupStep.bodyMetrics:
        return _bodyFields(colors);
      case SetupStep.activity:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('Steps a day'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in _withPicked([6000, 8000, 10000, 12000], _steps))
                _chip(
                    _thousands(s), _steps == s, () => _picked(() => _steps = s),
                    key: ValueKey('steps-$s')),
            ]),
            const SizedBox(height: 12),
            _label('Cardio a week'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in _withPicked([0, 60, 120, 150], _cardio))
                _chip(m == 0 ? 'None' : '$m min', _cardio == m,
                    () => _picked(() => _cardio = m),
                    key: ValueKey('cardio-$m')),
            ]),
          ],
        );
    }
  }

  String _changeLabel() {
    final kg = _targetChangeKg!;
    final v = _lb ? BodyUnits.kgToLb(kg.abs()) : kg.abs();
    return '${kg < 0 ? '⬇️ lose' : '⬆️ gain'} ${v.round()} ${_lb ? 'lb' : 'kg'}';
  }

  String _dateLabel() {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final d = _targetDate!;
    return '${months[d.month - 1]} ${d.year}';
  }

  Widget _tag(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
            color: AppColors.lime.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(99)),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.ink)),
      );

  Widget _numberField(TextEditingController c, String hint, String suffix,
          {Key? key, int flex = 1}) =>
      Expanded(
        flex: flex,
        child: TextField(
          key: key,
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: hint.isEmpty ? null : hint,
            suffixText: suffix,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            isDense: true,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
          ),
        ),
      );

  Widget _bodyFields(ColorScheme colors) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.healthReader != null) ...[
            OutlinedButton.icon(
              key: const ValueKey('setup-health'),
              onPressed: _fromHealth,
              icon:
                  const Icon(Icons.favorite, color: AppColors.coral, size: 18),
              label: const Text('Fill from Apple Health'),
              style: OutlinedButton.styleFrom(
                  backgroundColor: colors.surface,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
            ),
            const SizedBox(height: 12),
          ],
          Row(children: [
            _numberField(_weightField, 'Weight', _lb ? 'lb' : 'kg',
                key: const ValueKey('setup-weight')),
            const SizedBox(width: 8),
            if (_miles) ...[
              _numberField(_heightField, 'Height (ft)', 'ft',
                  key: const ValueKey('setup-height')),
              const SizedBox(width: 8),
              _numberField(_heightInField, 'Inches', 'in',
                  key: const ValueKey('setup-height-in')),
            ] else
              _numberField(_heightField, 'Height', 'cm',
                  key: const ValueKey('setup-height')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            _numberField(_yearField, 'Birth year', '',
                key: const ValueKey('setup-year')),
            const Spacer(flex: 1),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in BodySex.values)
              _chip(s.label, _sex == s, () => _picked(() => _sex = s),
                  key: ValueKey('sex-${s.name}')),
          ]),
        ],
      );

  Widget _typeBox(ColorScheme colors) => Container(
        decoration: BoxDecoration(
            color: colors.surface, borderRadius: BorderRadius.circular(18)),
        padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
        child: Row(children: [
          const Icon(Icons.auto_awesome, size: 18, color: DripPainter.deep),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const ValueKey('setup-text'),
              controller: _text,
              enabled: !_thinking,
              maxLength: 300,
              minLines: 1,
              maxLines: 3,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _ask(),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: _hint,
                counterText: '',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('setup-send'),
            tooltip: 'Ask Drip',
            onPressed: _text.text.trim().isEmpty || _thinking ? null : _ask,
            icon: _thinking
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.arrow_upward_rounded),
            style: IconButton.styleFrom(
                backgroundColor: AppColors.lime,
                foregroundColor: AppColors.ink,
                disabledBackgroundColor:
                    AppColors.lime.withValues(alpha: 0.35)),
          ),
        ]),
      );

  String get _hint => switch (_step) {
        SetupStep.mainGoal => 'or tell me: “lose 10 lb before June”',
        SetupStep.weeklyWorkouts => 'or tell me: “Mon, Wed and Fri”',
        SetupStep.training => 'or tell me: “2 years, dumbbells at home”',
        SetupStep.bodyMetrics => "or tell me: “5'10, 180 lb, born 1993”",
        SetupStep.activity => 'or tell me: “walk more, about 10k”',
      };

  Widget _actions(ColorScheme colors) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Row(children: [
          TextButton(
            key: const ValueKey('setup-skip'),
            onPressed: _done || _thinking ? null : _skip,
            // With more steps after this one, skipping moves on to the next.
            child: Text(
                _index + 1 < widget.steps.length ? 'Skip' : 'Skip for now',
                style: TextStyle(fontSize: 15, color: colors.onSurfaceVariant)),
          ),
          const Spacer(),
          FilledButton(
            key: const ValueKey('setup-save'),
            onPressed: _hasAnswer && !_done && !_thinking ? _save : null,
            style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                shape: const StadiumBorder()),
            child: Text(_index + 1 < widget.steps.length ? 'Next' : 'Save',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}
