/// What someone is training for, plus the body and activity numbers they
/// chose to share. Every field is optional: goal setup can always be skipped.
enum MainGoal {
  buildMuscle('Build muscle'),
  getStronger('Get stronger'),
  loseFat('Lose fat'),
  stayActive('Stay active'),
  event('Train for an event');

  final String label;
  const MainGoal(this.label);

  static MainGoal? named(Object? name) =>
      values.where((g) => g.name == name).firstOrNull;
}

enum BodySex {
  female('Female'),
  male('Male'),
  other('Other'),
  preferNot('Prefer not to say');

  final String label;
  const BodySex(this.label);

  static BodySex? named(Object? name) =>
      values.where((s) => s.name == name).firstOrNull;
}

/// How long someone has been training, so Drip pitches plans right.
enum TrainingLevel {
  beginner('New to this'),
  some('Some experience'),
  experienced('Experienced');

  final String label;
  const TrainingLevel(this.label);

  static TrainingLevel? named(Object? name) =>
      values.where((l) => l.name == name).firstOrNull;
}

/// Where someone trains, which decides the exercises Drip can suggest.
enum TrainingPlace {
  gym('Gym'),
  homeSome('Home, some kit'),
  none('No equipment');

  final String label;
  const TrainingPlace(this.label);

  static TrainingPlace? named(Object? name) =>
      values.where((p) => p.name == name).firstOrNull;
}

/// The goal-setup steps, asked one at a time over the first days.
enum SetupStep {
  mainGoal,
  weeklyWorkouts,

  /// Level and where they train, asked on one screen.
  training,
  bodyMetrics,
  activity;

  static SetupStep? named(Object? name) =>
      values.where((s) => s.name == name).firstOrNull;
}

enum StepStatus {
  /// Not answered yet; may be due now or later.
  pending,
  done,

  /// Skipped for now: reminders still come.
  skipped,

  /// "Don't ask again": no card, no reminders. Still editable in Settings.
  dismissed;

  bool get finished => this == done || this == dismissed;

  static StepStatus named(Object? name) =>
      values.where((s) => s.name == name).firstOrNull ?? pending;
}

class StepState {
  final StepStatus status;

  /// When the step was first offered (Home card / reminders count from here).
  final DateTime? dueAt;

  /// Setup reminders already sent for this step.
  final int remindersSent;

  const StepState(
      {this.status = StepStatus.pending, this.dueAt, this.remindersSent = 0});

  StepState copyWith(
          {StepStatus? status, DateTime? dueAt, int? remindersSent}) =>
      StepState(
          status: status ?? this.status,
          dueAt: dueAt ?? this.dueAt,
          remindersSent: remindersSent ?? this.remindersSent);

  factory StepState.fromJson(Map json) => StepState(
      status: StepStatus.named(json['status']),
      dueAt: DateTime.tryParse('${json['dueAt'] ?? ''}'),
      remindersSent: (json['remindersSent'] as num?)?.toInt() ?? 0);

  Map<String, dynamic> toJson() => {
        'status': status.name,
        if (dueAt != null) 'dueAt': dueAt!.toUtc().toIso8601String(),
        if (remindersSent > 0) 'remindersSent': remindersSent,
      };
}

class UserGoals {
  final MainGoal? mainGoal;

  /// An optional second goal, picked after [mainGoal].
  final MainGoal? secondGoal;
  final String? eventNote;
  final DateTime? targetDate;
  final double? targetWeightChangeKg;
  final double? bodyWeightKg;
  final double? heightCm;
  final int? birthYear;
  final BodySex? sex;
  final int? dailySteps;
  final int? weeklyCardioMinutes;
  final TrainingLevel? level;
  final TrainingPlace? place;
  final Map<SetupStep, StepState> steps;

  const UserGoals({
    this.mainGoal,
    this.secondGoal,
    this.eventNote,
    this.targetDate,
    this.targetWeightChangeKg,
    this.bodyWeightKg,
    this.heightCm,
    this.birthYear,
    this.sex,
    this.dailySteps,
    this.weeklyCardioMinutes,
    this.level,
    this.place,
    this.steps = const {},
  });

  /// True once any step has been offered, answered or skipped. Accounts
  /// without this have never seen goal setup.
  bool get started => steps.isNotEmpty;

  /// What they train for, main goal first.
  List<MainGoal> get mainGoals => [
        if (mainGoal != null) mainGoal!,
        if (secondGoal != null) secondGoal!,
      ];

  StepState step(SetupStep s) => steps[s] ?? const StepState();

  UserGoals withStep(SetupStep s, StepState state) =>
      _copy(steps: {...steps, s: state});

  /// Copies with new answers. Pass `clear` to blank fields on purpose.
  UserGoals copyWith({
    MainGoal? mainGoal,
    MainGoal? secondGoal,
    String? eventNote,
    DateTime? targetDate,
    double? targetWeightChangeKg,
    double? bodyWeightKg,
    double? heightCm,
    int? birthYear,
    BodySex? sex,
    int? dailySteps,
    int? weeklyCardioMinutes,
    TrainingLevel? level,
    TrainingPlace? place,
    Set<String> clear = const {},
  }) =>
      _copy(
        mainGoal: clear.contains('mainGoal') ? null : mainGoal ?? this.mainGoal,
        secondGoal:
            clear.contains('secondGoal') ? null : secondGoal ?? this.secondGoal,
        eventNote:
            clear.contains('eventNote') ? null : eventNote ?? this.eventNote,
        targetDate:
            clear.contains('targetDate') ? null : targetDate ?? this.targetDate,
        targetWeightChangeKg: clear.contains('targetWeightChangeKg')
            ? null
            : targetWeightChangeKg ?? this.targetWeightChangeKg,
        bodyWeightKg: bodyWeightKg ?? this.bodyWeightKg,
        heightCm: heightCm ?? this.heightCm,
        birthYear: birthYear ?? this.birthYear,
        sex: sex ?? this.sex,
        dailySteps: dailySteps ?? this.dailySteps,
        weeklyCardioMinutes: weeklyCardioMinutes ?? this.weeklyCardioMinutes,
        level: level ?? this.level,
        place: place ?? this.place,
      );

  UserGoals _copy({
    Object? mainGoal = _keep,
    Object? secondGoal = _keep,
    Object? eventNote = _keep,
    Object? targetDate = _keep,
    Object? targetWeightChangeKg = _keep,
    Object? bodyWeightKg = _keep,
    Object? heightCm = _keep,
    Object? birthYear = _keep,
    Object? sex = _keep,
    Object? dailySteps = _keep,
    Object? weeklyCardioMinutes = _keep,
    Object? level = _keep,
    Object? place = _keep,
    Map<SetupStep, StepState>? steps,
  }) {
    T pick<T>(Object? v, T old) => identical(v, _keep) ? old : v as T;
    return UserGoals(
      mainGoal: pick(mainGoal, this.mainGoal),
      secondGoal: pick(secondGoal, this.secondGoal),
      eventNote: pick(eventNote, this.eventNote),
      targetDate: pick(targetDate, this.targetDate),
      targetWeightChangeKg:
          pick(targetWeightChangeKg, this.targetWeightChangeKg),
      bodyWeightKg: pick(bodyWeightKg, this.bodyWeightKg),
      heightCm: pick(heightCm, this.heightCm),
      birthYear: pick(birthYear, this.birthYear),
      sex: pick(sex, this.sex),
      dailySteps: pick(dailySteps, this.dailySteps),
      weeklyCardioMinutes: pick(weeklyCardioMinutes, this.weeklyCardioMinutes),
      level: pick(level, this.level),
      place: pick(place, this.place),
      steps: steps ?? this.steps,
    );
  }

  static const _keep = Object();

  static double? _num(Object? v, double min, double max) {
    final n = (v as num?)?.toDouble();
    return n == null || !n.isFinite || n < min || n > max ? null : n;
  }

  static int? _int(Object? v, int min, int max) =>
      _num(v, min.toDouble(), max.toDouble())?.round();

  factory UserGoals.fromJson(Map json) {
    final steps = <SetupStep, StepState>{};
    final rawSteps = json['steps'];
    if (rawSteps is Map) {
      for (final entry in rawSteps.entries) {
        final step = SetupStep.named(entry.key);
        if (step != null && entry.value is Map) {
          steps[step] = StepState.fromJson(entry.value as Map);
        }
      }
    }
    final note = json['eventNote'];
    final main = MainGoal.named(json['mainGoal']);
    final second = MainGoal.named(json['secondGoal']);
    return UserGoals(
      mainGoal: main,
      secondGoal: main == null || second == main ? null : second,
      eventNote: note is String && note.trim().isNotEmpty
          ? note.trim().substring(0, note.trim().length.clamp(0, 60))
          : null,
      targetDate: DateTime.tryParse('${json['targetDate'] ?? ''}'),
      targetWeightChangeKg: _num(json['targetWeightChangeKg'], -80, 80),
      bodyWeightKg: _num(json['bodyWeightKg'], 25, 350),
      heightCm: _num(json['heightCm'], 100, 250),
      birthYear: _int(json['birthYear'], 1900, 2100),
      sex: BodySex.named(json['sex']),
      dailySteps: _int(json['dailySteps'], 500, 60000),
      weeklyCardioMinutes: _int(json['weeklyCardioMinutes'], 0, 3000),
      level: TrainingLevel.named(json['level']),
      place: TrainingPlace.named(json['place']),
      steps: steps,
    );
  }

  Map<String, dynamic> toJson() => {
        if (mainGoal != null) 'mainGoal': mainGoal!.name,
        if (secondGoal != null) 'secondGoal': secondGoal!.name,
        if (eventNote != null) 'eventNote': eventNote,
        if (targetDate != null)
          'targetDate': targetDate!.toIso8601String().split('T').first,
        if (targetWeightChangeKg != null)
          'targetWeightChangeKg': targetWeightChangeKg,
        if (bodyWeightKg != null) 'bodyWeightKg': bodyWeightKg,
        if (heightCm != null) 'heightCm': heightCm,
        if (birthYear != null) 'birthYear': birthYear,
        if (sex != null) 'sex': sex!.name,
        if (dailySteps != null) 'dailySteps': dailySteps,
        if (weeklyCardioMinutes != null)
          'weeklyCardioMinutes': weeklyCardioMinutes,
        if (level != null) 'level': level!.name,
        if (place != null) 'place': place!.name,
        if (steps.isNotEmpty)
          'steps': {
            for (final e in steps.entries) e.key.name: e.value.toJson()
          },
      };
}

/// Unit helpers for showing and reading body numbers in the person's units.
abstract final class BodyUnits {
  static const kgPerLb = 0.45359237;
  static double lbToKg(double lb) => lb * kgPerLb;
  static double kgToLb(double kg) => kg / kgPerLb;
  static double inchesToCm(double inches) => inches * 2.54;

  /// 178 cm → (5, 10).
  static (int feet, int inches) cmToFeetInches(double cm) {
    final total = (cm / 2.54).round();
    return (total ~/ 12, total % 12);
  }
}
