import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/user_goals.dart';
import 'package:sweatmark/models/user_settings.dart';
import 'package:sweatmark/services/goal_setup.dart';

void main() {
  final signUp = DateTime(2026, 12, 7, 9); // a Monday, after the wrap days

  test('first three steps come up at once; body after a workout', () {
    const goals = UserGoals();
    expect(GoalSetup.showWelcome(goals, workouts: 0), isTrue);
    expect(GoalSetup.showWelcome(goals, workouts: 2), isFalse);
    expect(GoalSetup.open(goals, workouts: 0, now: signUp),
        GoalSetup.welcomeSteps);
    expect(GoalSetup.open(goals, workouts: 1, now: signUp), [
      SetupStep.mainGoal,
      SetupStep.weeklyWorkouts,
      SetupStep.training,
      SetupStep.bodyMetrics
    ]);
  });

  test('people who already train get one catch-up ask, never again', () {
    expect(GoalSetup.showCatchUp(const UserGoals(), workouts: 4), isTrue);
    expect(GoalSetup.showCatchUp(const UserGoals(), workouts: 0), isFalse);
    final stamped =
        GoalSetup.stamp(const UserGoals(), workouts: 4, now: signUp);
    expect(GoalSetup.showCatchUp(stamped, workouts: 4), isFalse);
    expect(GoalSetup.showWelcome(stamped, workouts: 0), isFalse);
  });

  test('steps and cardio: two days after body, or at the third workout', () {
    var goals = GoalSetup.stamp(const UserGoals(), workouts: 1, now: signUp);
    expect(goals.step(SetupStep.bodyMetrics).dueAt, signUp);
    expect(
        GoalSetup.isDue(SetupStep.activity, goals,
            workouts: 1, now: signUp.add(const Duration(days: 1))),
        isFalse);
    expect(
        GoalSetup.isDue(SetupStep.activity, goals,
            workouts: 1, now: signUp.add(const Duration(days: 2))),
        isTrue);
    expect(
        GoalSetup.isDue(SetupStep.activity, const UserGoals(),
            workouts: 3, now: signUp),
        isTrue);
    // Stamping again changes nothing.
    expect(identical(GoalSetup.stamp(goals, workouts: 1, now: signUp), goals),
        isTrue);
  });

  test('answered and dismissed steps leave Home; skipped ones stay', () {
    var goals = GoalSetup.stamp(const UserGoals(), workouts: 0, now: signUp);
    goals = goals
        .withStep(SetupStep.mainGoal,
            goals.step(SetupStep.mainGoal).copyWith(status: StepStatus.done))
        .withStep(
            SetupStep.weeklyWorkouts,
            goals
                .step(SetupStep.weeklyWorkouts)
                .copyWith(status: StepStatus.skipped))
        .withStep(SetupStep.training,
            goals.step(SetupStep.training).copyWith(status: StepStatus.done));
    expect(GoalSetup.open(goals, workouts: 0, now: signUp),
        [SetupStep.weeklyWorkouts]);
    goals = goals.withStep(
        SetupStep.weeklyWorkouts,
        goals
            .step(SetupStep.weeklyWorkouts)
            .copyWith(status: StepStatus.dismissed));
    expect(GoalSetup.open(goals, workouts: 0, now: signUp), isEmpty);
    expect(GoalSetup.plan(goals, now: signUp), isEmpty);
  });

  test('reminders on days 1, 3, 7 and 14 at 18:30, one a day', () {
    final goals = GoalSetup.stamp(const UserGoals(), workouts: 0, now: signUp);
    final plan = GoalSetup.plan(goals, now: signUp);
    // Both first steps share dates, so only one reminder per day.
    expect(plan.map((r) => r.at), [
      DateTime(2026, 12, 8, 18, 30),
      DateTime(2026, 12, 10, 18, 30),
      DateTime(2026, 12, 14, 18, 30),
      DateTime(2026, 12, 21, 18, 30),
    ]);
    expect(plan.every((r) => r.step == SetupStep.mainGoal), isTrue);
    expect(plan.map((r) => r.id).toSet().length, plan.length);
    expect(SetupReminder.stepOf(plan.first.payload), SetupStep.mainGoal);
    expect(SetupReminder.stepOf('wrap:2026-11'), isNull);
    // Later on, only what's still ahead.
    expect(GoalSetup.plan(goals, now: DateTime(2026, 12, 15)).length, 1);
  });

  test('no setup reminders on the 1st to 4th (wrap days)', () {
    final due = DateTime(2026, 11, 30, 9);
    final goals = GoalSetup.stamp(const UserGoals(), workouts: 0, now: due);
    final days = GoalSetup.plan(goals, now: due).map((r) => r.at.day);
    expect(days.where((d) => d <= 4), isEmpty);
    expect(days, [7, 14]);
  });

  test('goals round-trip through settings and drop bad values', () {
    final goals = const UserGoals(
      mainGoal: MainGoal.event,
      eventNote: 'Half marathon',
      targetWeightChangeKg: -4.5,
      bodyWeightKg: 80,
      heightCm: 178,
      birthYear: 1993,
      sex: BodySex.preferNot,
      dailySteps: 10000,
      weeklyCardioMinutes: 120,
    ).withStep(
        SetupStep.activity,
        StepState(
            status: StepStatus.skipped, dueAt: DateTime.utc(2026, 12, 9)));
    final back =
        UserSettings.fromJson(UserSettings(goals: goals).toJson()).goals;
    expect(back.toJson(), goals.toJson());
    expect(back.step(SetupStep.activity).status, StepStatus.skipped);

    final bad = UserGoals.fromJson({
      'mainGoal': 'flying',
      'bodyWeightKg': 9000,
      'heightCm': 20,
      'dailySteps': -5,
      'steps': {'nope': {}, 'mainGoal': 'x'},
    });
    expect(bad.mainGoal, isNull);
    expect(bad.bodyWeightKg, isNull);
    expect(bad.heightCm, isNull);
    expect(bad.dailySteps, isNull);
    expect(bad.started, isFalse);
    expect(UserSettings.fromJson({}).goals.started, isFalse);
  });

  test('unit helpers', () {
    expect(BodyUnits.lbToKg(180), closeTo(81.6, 0.1));
    expect(BodyUnits.kgToLb(80), closeTo(176.4, 0.1));
    expect(BodyUnits.cmToFeetInches(178), (5, 10));
    expect(BodyUnits.inchesToCm(70), closeTo(177.8, 0.01));
  });

  test('a second goal is saved, and older or odd data still reads', () {
    const two =
        UserGoals(mainGoal: MainGoal.buildMuscle, secondGoal: MainGoal.loseFat);
    expect(two.toJson(), {'mainGoal': 'buildMuscle', 'secondGoal': 'loseFat'});
    expect(UserGoals.fromJson(two.toJson()).mainGoals, two.mainGoals);
    expect(UserGoals.fromJson({'mainGoal': 'loseFat'}).mainGoals,
        [MainGoal.loseFat]);
    expect(
        UserGoals.fromJson({'mainGoal': 'loseFat', 'secondGoal': 'loseFat'})
            .mainGoals,
        [MainGoal.loseFat]);
    expect(UserGoals.fromJson({'secondGoal': 'loseFat'}).mainGoals, isEmpty);
    expect(two.copyWith(dailySteps: 8000).mainGoals, two.mainGoals);
    expect(
        two.copyWith(clear: {'secondGoal'}).mainGoals, [MainGoal.buildMuscle]);
  });

  test('level and where you train round-trip and stay in range', () {
    const goals =
        UserGoals(level: TrainingLevel.some, place: TrainingPlace.homeSome);
    final back = UserGoals.fromJson(goals.toJson());
    expect(back.level, TrainingLevel.some);
    expect(back.place, TrainingPlace.homeSome);
    final odd = UserGoals.fromJson({'level': 'wizard', 'place': 'moon'});
    expect(odd.level, isNull);
    expect(odd.place, isNull);
    expect(UserGoals.fromJson(const {}).toJson().containsKey('level'), isFalse);
  });

  test('set up before "How do you train?" existed: asked once, then the card',
      () {
    final now = DateTime(2026, 12, 30, 9);
    // An account from before: the first steps stamped, training never seen.
    final old = UserGoals.fromJson(const {
      'mainGoal': 'buildMuscle',
      'steps': {
        'mainGoal': {'status': 'done'},
        'weeklyWorkouts': {'status': 'done'},
        'bodyMetrics': {'status': 'skipped'},
      },
    });
    expect(GoalSetup.showWelcome(old, workouts: 5), isFalse);
    expect(GoalSetup.showCatchUp(old, workouts: 5), isFalse);
    expect(GoalSetup.newQuestions(old), [SetupStep.training]);
    // Asking stamps it, so it isn't asked again; the Home card keeps it.
    final asked = GoalSetup.stamp(old, workouts: 5, now: now);
    expect(GoalSetup.newQuestions(asked), isEmpty);
    expect(GoalSetup.open(asked, workouts: 5, now: now),
        contains(SetupStep.training));
    // New and not-started accounts get the full welcome instead.
    expect(GoalSetup.newQuestions(const UserGoals()), isEmpty);
  });
}
