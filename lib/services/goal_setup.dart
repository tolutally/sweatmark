import '../models/user_goals.dart';

/// One "finish your setup" notification from Drip.
class SetupReminder {
  final int id;
  final DateTime at;
  final SetupStep step;
  final String title;
  final String body;
  const SetupReminder(
      {required this.id,
      required this.at,
      required this.step,
      required this.title,
      required this.body});

  /// Opens [step] when the notification is tapped.
  String get payload => payloadFor(step);

  static String payloadFor(SetupStep step) => 'setup:${step.name}';

  /// The step in a setup payload, or null for any other notification.
  static SetupStep? stepOf(String? payload) {
    if (payload == null || !payload.startsWith('setup:')) return null;
    return SetupStep.named(payload.substring('setup:'.length));
  }
}

/// When each goal-setup step is asked, and when Drip reminds about it.
///
/// - Main goal, weekly workouts and how they train: right after the first
///   sign-in.
/// - Body metrics: after the first finished workout.
/// - Steps and cardio: two days after body metrics came up, or at the third
///   workout, whichever is first.
///
/// A step that's skipped (or never answered) stays on Home and gets a push
/// 1, 3, 7 and 14 days after it came up, at 18:30, at most one a day, never
/// on the 1st to 4th (the monthly wrap has those). "Don't ask again" or an
/// answer stops it.
abstract final class GoalSetup {
  static const reminderDays = [1, 3, 7, 14];
  static const reminderTime = (18, 30);
  static const firstId = 1200;
  static final allIds = [
    for (final step in SetupStep.values)
      for (var i = 0; i < reminderDays.length; i++) idFor(step, i)
  ];

  static int idFor(SetupStep step, int index) =>
      firstId + step.index * 10 + index;

  /// Whether [step] has come up, ignoring its status.
  static bool isDue(SetupStep step, UserGoals goals,
      {required int workouts, required DateTime now}) {
    switch (step) {
      case SetupStep.mainGoal:
      case SetupStep.weeklyWorkouts:
      case SetupStep.training:
        return true;
      case SetupStep.bodyMetrics:
        return workouts >= 1;
      case SetupStep.activity:
        final body = goals.step(SetupStep.bodyMetrics).dueAt;
        return workouts >= 3 ||
            (body != null && !now.isBefore(body.add(const Duration(days: 2))));
    }
  }

  /// [goals] with a due date on every step that has just come up, so
  /// reminders count from when it was first shown. Returns the same object
  /// when nothing changed.
  static UserGoals stamp(UserGoals goals,
      {required int workouts, required DateTime now}) {
    var next = goals;
    for (final step in SetupStep.values) {
      final state = next.step(step);
      if (state.dueAt != null || state.status.finished) continue;
      if (isDue(step, next, workouts: workouts, now: now)) {
        next = next.withStep(step, state.copyWith(dueAt: now));
      }
    }
    return next;
  }

  /// Steps waiting for an answer, in order: due, not answered, not dismissed.
  static List<SetupStep> open(UserGoals goals,
          {required int workouts, required DateTime now}) =>
      [
        for (final step in SetupStep.values)
          if (!goals.step(step).status.finished &&
              isDue(step, goals, workouts: workouts, now: now))
            step
      ];

  /// The steps shown full screen right after sign-up.
  static const welcomeSteps = [
    SetupStep.mainGoal,
    SetupStep.weeklyWorkouts,
    SetupStep.training,
  ];

  /// Whether to show the first steps full screen after sign-in: only
  /// for accounts that have never seen goal setup and haven't trained yet.
  /// Everyone else gets them as a Home card.
  static bool showWelcome(UserGoals goals, {required int workouts}) =>
      !goals.started && workouts == 0;

  /// People who signed up before goal setup existed: Drip asks once, the
  /// first time they open the app with it. Setup then counts as started,
  /// so it never asks again; the Home card and reminders take over.
  static bool showCatchUp(UserGoals goals, {required int workouts}) =>
      !goals.started && workouts > 0;

  /// Questions added after this account started setup (such as "How do
  /// you train?"): first-day steps with no state at all, because the
  /// account was stamped before they existed. Drip asks these once, when
  /// the app next opens.
  static List<SetupStep> newQuestions(UserGoals goals) => [
        if (goals.started)
          for (final step in welcomeSteps)
            if (!goals.steps.containsKey(step)) step
      ];

  static String question(SetupStep step) => switch (step) {
        SetupStep.mainGoal => "What are we training for?",
        SetupStep.weeklyWorkouts => 'How many workouts a week feels right?',
        SetupStep.training => 'How do you train?',
        SetupStep.bodyMetrics => 'Want to add your body numbers?',
        SetupStep.activity => "What's your daily step goal?",
      };

  /// Push notifications still to come after [now].
  static List<SetupReminder> plan(UserGoals goals, {required DateTime now}) {
    final byDay = <DateTime, SetupReminder>{};
    for (final step in SetupStep.values) {
      final state = goals.step(step);
      final due = state.dueAt?.toLocal();
      if (due == null || state.status.finished) continue;
      for (final (i, days) in reminderDays.indexed) {
        final day = DateTime(due.year, due.month, due.day + days);
        if (day.day <= 4) continue;
        final at = DateTime(
            day.year, day.month, day.day, reminderTime.$1, reminderTime.$2);
        if (!at.isAfter(now) || byDay.containsKey(day)) continue;
        byDay[day] = SetupReminder(
          id: idFor(step, i),
          at: at,
          step: step,
          title: _title(step, i),
          body: _body(step),
        );
      }
    }
    return byDay.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  }

  static String _title(SetupStep step, int i) => switch ((step, i)) {
        (SetupStep.mainGoal, 0) => 'Drip here 💧 What are we training for?',
        (SetupStep.mainGoal, _) => 'Tell Drip your goal 💧',
        (SetupStep.weeklyWorkouts, _) => 'How many workouts a week? 💧',
        (SetupStep.training, _) => 'Gym, home or no kit? 💧',
        (SetupStep.bodyMetrics, 0) => 'Nice first workout 💧',
        (SetupStep.bodyMetrics, _) => 'Add your body numbers? 💧',
        (SetupStep.activity, _) => "What's your step goal? 💧",
      };

  static String _body(SetupStep step) => switch (step) {
        SetupStep.mainGoal =>
          'One tap, or say it in your own words. Takes 10 seconds.',
        SetupStep.weeklyWorkouts =>
          'Pick a number and Home tracks your week around it.',
        SetupStep.training =>
          'Two taps so Drip can suggest workouts that fit how you train.',
        SetupStep.bodyMetrics =>
          'Weight and height help Drip track your progress. Optional.',
        SetupStep.activity =>
          'Set a daily target and watch your steps tile fill up.',
      };
}
