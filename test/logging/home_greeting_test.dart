import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/home_greeting.dart';
import 'package:sweatmark/models/weekly_progress.dart';
import 'package:sweatmark/models/workout_model.dart';

WorkoutLog _at(DateTime time) => WorkoutLog(
    workoutName: 'W',
    timestamp: time,
    durationSeconds: 1800,
    exercises: const []);

String _say(DateTime now,
        {List<DateTime> workouts = const [],
        WeeklyProgress progress = const WeeklyProgress(0, 0, 3),
        List<DateTime> records = const [],
        String? name = 'Toni'}) =>
    HomeGreeting.pick(
            now: now,
            history: [for (final w in workouts) _at(w)],
            progress: progress,
            recordTimes: records)
        .text(name);

void main() {
  // A Wednesday, so the Monday line stays out of the way.
  final wed = DateTime(2026, 12, 16, 9);
  final lastWeek = DateTime(2026, 12, 13, 18);

  test('the name is woven into the line', () {
    final morning = _say(wed, workouts: [lastWeek]);
    expect(morning, contains('Toni'));
    expect(morning, isNot(startsWith('Hello')));
    expect(morning, anyOf('Good morning, Toni.', 'Morning, Toni. Ready?'));
  });

  test('time of day', () {
    final at =
        (int hour) => _say(DateTime(2026, 12, 16, hour), workouts: [lastWeek]);
    expect(at(6), anyOf('Up early, Toni?', 'Rise and grind, Toni.'));
    expect(at(14), anyOf('Good afternoon, Toni.', 'Midday lift, Toni?'));
    expect(at(19), anyOf('Good evening, Toni.', 'Evening session, Toni?'));
    expect(at(23), anyOf('Late one, Toni?', 'Night owl, Toni?'));
    expect(at(2), anyOf('Up late, Toni?', 'Night owl mode, Toni?'));
  });

  test('what they did comes before the clock', () {
    expect(_say(wed, workouts: [DateTime(2026, 12, 16, 7)]),
        anyOf('Nice work today, Toni.', 'That\'s one in the bag, Toni.'));
    expect(
        _say(wed,
            workouts: [DateTime(2026, 12, 16, 7)],
            progress: const WeeklyProgress(1, 3, 3)),
        anyOf('Goal smashed, Toni.', 'Week complete. Proud of you, Toni.'));
    expect(
        _say(wed, workouts: [lastWeek], records: [DateTime(2026, 12, 15, 18)]),
        anyOf('Toni, that PR still looks good.', 'New PR energy, Toni.'));
    expect(
        _say(wed,
            workouts: [lastWeek], progress: const WeeklyProgress(4, 1, 3)),
        anyOf('4 weeks strong, Toni.', 'Toni, that\'s 4 weeks in a row.'));
    expect(_say(wed, workouts: [DateTime(2026, 12, 9)]),
        anyOf('Missed you, Toni.', 'Ready for a comeback, Toni?'));
    expect(_say(wed),
        anyOf('Welcome, Toni. Let\'s start.', 'Let\'s get you moving, Toni.'));
    expect(_say(DateTime(2026, 12, 14, 9), workouts: [lastWeek]),
        'Fresh week, Toni.');
  });

  test('the same all day, a new one another day', () {
    final morning = _say(DateTime(2026, 12, 16, 8), workouts: [lastWeek]);
    expect(_say(DateTime(2026, 12, 16, 11, 59), workouts: [lastWeek]), morning);
    expect(
        _say(DateTime(2026, 12, 17, 8), workouts: [lastWeek]), isNot(morning));
  });

  test('no welcome while history is still loading', () {
    final loading = HomeGreeting.pick(
            now: wed,
            history: const [],
            progress: const WeeklyProgress(0, 0, 3),
            historyKnown: false)
        .text('Toni');
    expect(loading, anyOf('Good morning, Toni.', 'Morning, Toni. Ready?'));
  });

  test('reads well without a name, and uses only the first name', () {
    expect(_say(wed, workouts: [lastWeek], name: null),
        anyOf('Good morning.', 'Morning. Ready to train?'));
    expect(HomeGreeting.firstName('  Toni  Smith '), 'Toni');
    expect(HomeGreeting.firstName('  '), isNull);
  });
}
