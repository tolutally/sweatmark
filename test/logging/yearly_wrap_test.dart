import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sweatmark/models/health_activity.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/models/yearly_wrap.dart';
import 'package:sweatmark/screens/home_screen.dart';
import 'package:sweatmark/screens/stats_screen.dart';
import 'package:sweatmark/screens/year_film_screen.dart';
import 'package:sweatmark/services/wrap_video_export.dart';
import 'package:sweatmark/state/navigation/tab_navigation_notifier.dart';
import 'package:sweatmark/state/settings_notifier.dart';
import 'package:sweatmark/state/template_notifier.dart';
import 'package:sweatmark/state/workout_notifier.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/drip_fill.dart';
import 'package:sweatmark/widgets/year_film.dart';
import 'package:sweatmark/widgets/yearly_wrap_card.dart';
import 'home_test.dart' show Settings, Templates;
import 'monthly_wrap_test.dart' show History, lift;
import 'wrap_film_test.dart' show FakeEncoder;

void main() {
  final newYear = DateTime(2027, 1, 1, 9);

  setUp(WrapVideoExport.clearCache);

  YearlyWrap year(List<WorkoutLog> history, {DateTime? now, int year = 2026}) =>
      YearlyWrap.from(year: year, history: history, now: now ?? newYear);

  /// One workout every week of 2026, getting heavier.
  List<WorkoutLog> everyWeek({Set<int> skip = const {}}) => [
        for (var week = 0; week < 53; week++)
          if (!skip.contains(week))
            lift('Week $week', DateTime(2026, 1, 1 + week * 7, 7),
                weight: 60.0 + week),
      ];

  /// A full year that reaches every page it can.
  List<WorkoutLog> busyYear({String name = 'Bench Press'}) => [
        ...everyWeek().map((w) => lift(w.workoutName, w.timestamp,
            exercise: name, weight: w.exercises.first.sets.first.weight)),
        for (var month = 1; month <= 12; month++) ...[
          lift('Legs', DateTime(2026, month, 5, 18),
              id: 'squat',
              exercise: 'Barbell Back Squat',
              muscle: 'Quadriceps',
              weight: 100.0 + month * 5,
              sets: 5),
          lift('Back', DateTime(2026, month, 9, 18),
              id: 'row',
              exercise: 'Row',
              muscle: 'Lats',
              weight: 50.0 + month,
              sets: 4),
          lift('Arms', DateTime(2026, month, 11, 18),
              id: 'curl',
              exercise: 'Curl',
              muscle: 'Biceps',
              weight: 12,
              sets: 2),
        ],
        lift('Extra', DateTime(2026, 10, 20, 18), weight: 60),
        lift('Long', DateTime(2026, 9, 23, 7), seconds: 10080),
        for (var month = 1; month <= 12; month++)
          WorkoutLog(
              workoutName: 'Run',
              timestamp: DateTime(2026, month, 14, 7),
              durationSeconds: 1800,
              exercises: [
                WorkoutExerciseLog(
                    exerciseId: 'run',
                    exerciseName: 'Running',
                    exerciseType: 'cardio',
                    muscleGroup: 'Cardio',
                    sets: [
                      WorkoutSet(
                          isCompleted: true,
                          durationSeconds: 1800,
                          distance: 5,
                          distanceUnit: 'km')
                    ])
              ]),
      ];

  test('the year adds up, month by month', () {
    final wrap = year([
      lift('Old', DateTime(2025, 12, 20, 7)),
      lift('Jan', DateTime(2026, 1, 10, 7), seconds: 3000),
      lift('Mar', DateTime(2026, 3, 10, 7), seconds: 0),
      lift('Mar again', DateTime(2026, 3, 12, 7), seconds: 4200),
      lift('New', DateTime(2027, 1, 1, 7)),
    ]);
    expect(wrap.workouts, 3);
    expect(wrap.months, [1, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    expect(wrap.biggestMonth, 2);
    expect(wrap.monthLevel(2), 1);
    expect(wrap.monthLevel(1), 0);
    expect(wrap.totalSeconds, 7200);
    expect(wrap.averageSeconds, 3600, reason: 'untimed workouts left out');
    expect(wrap.sets, 9);
    expect(wrap.reps, 45);
    expect(wrap.volumeKg, 2700);
  });

  test('every day is marked, from the first one covered', () {
    final whole = year([
      lift('Jan', DateTime(2026, 1, 1, 7)),
      lift('Dec', DateTime(2026, 12, 31, 7)),
    ]);
    expect(whole.dailySets.length, 365);
    expect(whole.dailySets.first, 3);
    expect(whole.dailySets.last, 3);
    expect(whole.dailySets.where((n) => n > 0).length, 2);
    final since = year([lift('Nov', DateTime(2026, 11, 1, 7))]);
    expect(since.firstDay, DateTime(2026, 11, 1));
    expect(since.dailySets.length, 61);
  });

  test('the power hour narrows to half an hour when nearly all fit in it', () {
    YearlyWrap at(int Function(int) minute) => year([
          for (var i = 0; i < 10; i++)
            lift('W$i', DateTime(2026, 2, i + 1, 6, minute(i))),
        ]);
    expect(at((i) => i * 3).powerHalf, 0);
    expect(at((i) => 30 + i).powerHalf, 1);
    expect(at((i) => i * 6).powerHalf, isNull);
  });

  test('a typical week needs at least two workouts and eight weeks', () {
    expect(year(everyWeek()).workoutsPerWeek, isNull);
    expect(
        year([
          for (var d = 0; d < 360; d += 2)
            lift('D$d', DateTime(2026, 1, 1 + d, 7))
        ]).workoutsPerWeek,
        3);
    expect(
        year([
          for (var d = 1; d < 28; d++) lift('D$d', DateTime(2026, 12, d, 7))
        ]).workoutsPerWeek,
        isNull);
  });

  test('steps round down past a million', () {
    expect(compactSteps(3142000), '3.1M+');
    expect(compactSteps(2990000), '2.9M+');
    expect(compactSteps(2000000), '2M+');
    expect(compactSteps(495600), '496k');
  });

  test('two equal months: neither is called the biggest', () {
    final wrap = year([
      lift('Jan', DateTime(2026, 1, 10, 7)),
      lift('Mar', DateTime(2026, 3, 10, 7)),
    ]);
    expect(wrap.biggestMonth, isNull);
    expect(wrap.fullestMonth, 0);
  });

  test('calendar weeks: 53 in 2026, 52 in 2025, and none missed', () {
    final full = year(everyWeek());
    expect(full.weeks, 53);
    expect(full.weekStreak, 53);
    expect(full.everyWeek, isTrue);
    expect(
        year([
          lift('Before', DateTime(2024, 5, 5, 7)),
          lift('One', DateTime(2025, 5, 5, 7))
        ], year: 2025)
            .weeks,
        52);

    final gap = year(everyWeek(skip: {20}));
    expect(gap.weekStreak, 32);
    expect(gap.everyWeek, isFalse);
  });

  test('a week still running on New Year\'s Day is not a missed one', () {
    final history = everyWeek(skip: {52});
    final morning = year(history, now: DateTime(2027, 1, 1, 0, 30));
    expect(morning.weeks, 52);
    expect(morning.everyWeek, isTrue);
    final later = year(history, now: DateTime(2027, 1, 8));
    expect(later.weeks, 53);
    expect(later.everyWeek, isFalse);
  });

  test('breaks are missed weeks they came back from', () {
    final wrap = year(everyWeek(skip: {8, 20, 21, 29, 40}));
    expect(wrap.breaks, 4);
    expect(wrap.longestBreak, 20, reason: 'two weeks and the days around');
    expect(wrap.bestRun, (from: 41, weeks: 12));
    expect(wrap.endedTraining, isTrue);
    expect(wrap.showsRoad, isTrue);
    expect(wrap.showsStreak, isFalse);

    final joined = year(everyWeek(skip: {for (var i = 0; i < 30; i++) i}));
    expect(joined.breaks, 0, reason: 'joining in July is not a break');
    expect(joined.showsStreak, isTrue);
    expect(joined.showsRoad, isFalse);

    final quiet = year(everyWeek(skip: {20, 51, 52}));
    expect(quiet.breaks, 1, reason: 'the last one has no return yet');
    expect(quiet.endedTraining, isFalse);
    expect(year(everyWeek()).showsRoad, isFalse);
  });

  test('longest and shortest leave out times nobody trained', () {
    List<WorkoutLog> of(List<int> minutes) => [
          for (final (i, m) in minutes.indexed)
            lift('T$i', DateTime(2026, 3, 1 + i, 7), seconds: m * 60),
        ];
    final sessions = year(of([60, 168, 14, 50, 70, 900, 1, 0])).sessions!;
    expect(sessions.longest.seconds, 168 * 60);
    expect(sessions.longest.day, DateTime(2026, 3, 2, 7));
    expect(sessions.longest.parts, [BodyPart.chest]);
    expect(sessions.shortest.seconds, 14 * 60);
    expect(year(of([60, 168, 14, 50])).sessions, isNull, reason: 'too few');
    expect(year(of([60, 61, 62, 63, 64])).sessions, isNull,
        reason: 'all the same');
  });

  test('the power hour has to win clearly', () {
    List<WorkoutLog> at(List<int> hours) => [
          for (final (i, h) in hours.indexed)
            lift('H$i', DateTime(2026, 3, 2 + i * 7, h, 40)),
        ];
    final wrap = year(at([6, 6, 6, 6, 18, 18, 12, 9]));
    expect(wrap.powerHour, 6);
    expect(wrap.powerDay, 0, reason: 'all on Mondays');
    expect(year(at([6, 6, 6, 18, 18, 18, 12, 9])).powerHour, isNull);
    expect(year(at([6, 6, 6])).powerHour, isNull, reason: 'too few');
    expect(year(at([6, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15])).powerHour, isNull,
        reason: 'barely ahead');
  });

  group('cardio', () {
    WorkoutLog run(DateTime at, int minutes,
            {String name = 'Running', double? km, String? unit = 'km'}) =>
        WorkoutLog(
            workoutName: name,
            timestamp: at,
            durationSeconds: minutes * 60,
            exercises: [
              WorkoutExerciseLog(
                  exerciseId: 'cardio-$name',
                  exerciseName: name,
                  exerciseType: 'cardio',
                  muscleGroup: 'Cardio',
                  sets: [
                    WorkoutSet(
                        isCompleted: true,
                        durationSeconds: minutes * 60,
                        distance: km,
                        distanceUnit: unit)
                  ])
            ]);
    List<WorkoutLog> weekly(int minutes, {String name = 'Running'}) => [
          for (var i = 0; i < 53; i++)
            run(DateTime(2026, 1, 1 + i * 7, 18), minutes, name: name, km: 10),
        ];
    List<WorkoutLog> strength(int perWeek) => [
          for (var i = 0; i < 53 * 7; i++)
            if (i % 7 < perWeek && i < 365)
              lift('S$i', DateTime(2026, 1, 1 + i, 7)),
        ];

    test('time, distance and the favourite add up', () {
      final wrap = year(weekly(30));
      expect(wrap.cardioSeconds, 53 * 1800);
      expect(wrap.movedKm, closeTo(530, .01));
      expect(wrap.topCardio!.name, 'Running');
      expect(wrap.showsCardio, isTrue);
      expect(wrap.showsStreak, isTrue, reason: 'cardio counts as training');
      expect(year(everyWeek()).showsCardio, isFalse);
    });

    test('ahead of US adults only when the guideline is really met', () {
      int? ahead(List<WorkoutLog> h) => year(h).aheadOf;
      expect(ahead([...weekly(80), ...strength(2)]), 77);
      expect(ahead([...weekly(80), ...strength(1)]), 52);
      expect(ahead([...weekly(60), ...strength(3)]), isNull);
      expect(ahead([...weekly(80, name: 'Walking'), ...strength(3)]), isNull,
          reason: 'only running counts double');
      expect(
          ahead([...weekly(80, name: 'Stationary Bike Run'), ...strength(3)]),
          isNull);
      expect(ahead([...weekly(155, name: 'Walking'), ...strength(3)]), 77);
      expect(ahead(strength(5)), isNull);
    });

    test('steps come from Apple Health, over the days it has', () {
      final wrap = YearlyWrap.from(
          year: 2026,
          history: everyWeek(),
          now: newYear,
          health: HealthSummary(
              steps: 1000000, distanceMeters: 700000, daysWithData: 100));
      expect(wrap.steps, 1000000);
      expect(wrap.stepsPerDay, 10000);
      expect(wrap.movedKm, 700);
      expect(wrap.aheadOf, isNull, reason: 'steps say nothing about effort');
      expect(wrap.showsCardio, isTrue);
    });
  });

  test('jumps are heavier weights, not a light first day', () {
    List<WorkoutLog> bench(List<double> weights, {int month = 1}) => [
          for (final (i, w) in weights.indexed)
            lift('B$i', DateTime(2026, month, 3 + i * 3, 7), weight: w),
        ];
    final wrap = year(bench([20, 60, 57.5, 62.5, 70, 65]));
    expect(wrap.jumps.single.fromKg, 60, reason: 'not the 20 kg warm-in');
    expect(wrap.jumps.single.toKg, 70);
    expect(wrap.jumpsFromJanuary, isTrue);
    expect(year(bench([60, 60, 60, 70], month: 5)).jumpsFromJanuary, isFalse);
    expect(year(bench([60, 60, 70])).jumps, isEmpty, reason: 'too few days');
    expect(year(bench([60, 60, 60, 61])).jumps, isEmpty);
    expect(year(bench([70, 60, 60, 60])).jumps, isEmpty, reason: 'no gain');
    final assisted = [
      for (final (i, w) in [20.0, 20.0, 20.0, 40.0].indexed)
        lift('A$i', DateTime(2026, 2, 3 + i * 3, 7),
            id: 'ap', exercise: 'Assisted Pull Up', weight: w),
    ];
    expect(year(assisted).jumps, isEmpty, reason: 'more help is not stronger');
  });

  test('the weight is compared with something it really beats', () {
    YearlyWrap lifted(double kg) => YearlyWrap(
        year: 2026, workouts: 1, months: List.filled(12, 0), volumeKg: kg);
    expect(lifted(1400).lifted, isNull);
    expect(lifted(5000).lifted, (thing: LiftedThing.car, count: 3));
    expect(lifted(100000).lifted, (thing: LiftedThing.bus, count: 7));
    expect(
        lifted(4300000 / lbPerKg).lifted, (thing: LiftedThing.jet, count: 10));
    for (final kg in [5000.0, 100000.0, 1950000.0]) {
      final (:thing, :count) = lifted(kg).lifted!;
      expect(thing.kg * count, lessThan(kg));
    }
  });

  test('every library muscle group has a place on the figure', () {
    for (final muscle in [
      'Abs', 'Chest', 'Biceps', 'Glutes', 'Shoulders', 'Triceps', //
      'Upper back', 'Lats', 'Calves', 'Quadriceps', 'Forearms', 'Hamstrings',
      'Lower back', 'Traps', 'Adductors', 'Serratus', 'Abductors', 'Neck'
    ]) {
      expect(BodyPart.of(muscle), isNotNull, reason: muscle);
    }
    expect(BodyPart.of('Unspecified'), isNull);
  });

  test('a year opens on December 28 and is featured until January 6', () {
    expect(YearlyWrap.isReady(2026, DateTime(2026, 12, 27, 23, 59)), isFalse);
    expect(YearlyWrap.isReady(2026, DateTime(2026, 12, 28)), isTrue);
    expect(YearlyWrap.featuredYear(DateTime(2026, 12, 27, 23)), isNull);
    expect(YearlyWrap.featuredYear(DateTime(2026, 12, 28)), 2026);
    expect(YearlyWrap.featuredYear(DateTime(2027, 1, 6, 23)), 2026);
    expect(YearlyWrap.featuredYear(DateTime(2027, 1, 7)), isNull);
    expect(YearlyWrap.featuredYear(DateTime(2026, 10, 28)), isNull);
  });

  test('a year seen on December 28 is not marked down for the days left', () {
    final wrap = year(everyWeek(), now: DateTime(2026, 12, 28, 9));
    expect(wrap.weeks, 52, reason: 'the week that just began is not missed');
    expect(wrap.everyWeek, isTrue);
  });

  test('someone who started partway gets the time since', () {
    final history = [
      for (var week = 0; week < 8; week++)
        lift('Week $week', DateTime(2026, 11, 5 + week * 7, 7)),
    ];
    final wrap = year(history);
    expect(wrap.started, DateTime(2026, 11, 5));
    expect(wrap.firstMonth, 10);
    expect(wrap.monthCount, 2);
    expect(wrap.weeks, 8, reason: 'none from before they started');
    expect(wrap.everyWeek, isTrue);
    // Training last year, or from January, makes it a whole year.
    expect(year([lift('Old', DateTime(2025, 12, 20, 7)), ...history]).started,
        isNull);
    expect(year([lift('Jan', DateTime(2026, 1, 31, 7)), ...history]).started,
        isNull);
    // The next year is a whole one too.
    expect(
        year([...history, lift('Feb', DateTime(2027, 2, 3, 7))],
                now: DateTime(2028, 1, 2), year: 2027)
            .started,
        isNull);
    // A few weeks are too few to compare with anyone's habits.
    expect(
        year([lift('Late', DateTime(2026, 12, 9, 7))]).weeklyStrengthDays, 0);
  });

  test('a busy year gets every page, a tiny one only what it has', () {
    expect(YearFilmScript.of(year(busyYear())).scenes, [
      YearScene.year,
      YearScene.gym,
      YearScene.sessions,
      YearScene.hour,
      YearScene.streak,
      YearScene.muscles,
      YearScene.race,
      YearScene.jumps,
      YearScene.volume,
      YearScene.cardio,
      YearScene.card,
    ]);
    final tiny = year([
      lift('Odd', DateTime(2026, 5, 5, 7), muscle: null, weight: null),
    ]);
    expect(YearFilmScript.of(tiny).scenes, [YearScene.year, YearScene.card]);
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> realFont() async {
    final font = FontLoader('General Sans');
    for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      font.addFont(
          rootBundle.load('assets/fonts/general_sans/GeneralSans-$w.otf'));
    }
    await font.load();
  }

  final shortYear = [
    for (var d = 1; d <= 9; d += 2) lift('A$d', DateTime(2026, 6, d, 7)),
    for (var d = 1; d <= 9; d += 2) lift('B$d', DateTime(2026, 7, d, 7)),
  ];
  final films = <String, (List<WorkoutLog>, String)>{
    'busy': (busyYear(), 'lb'),
    'long-named': (
      busyYear(
          name: 'Dumbbell Single Arm Overhead Triceps Extension On '
              'Exercise Ball With Extraordinarily Long Name'),
      'kg'
    ),
    'short': (shortYear, 'kg'),
    'broken-up': (everyWeek(skip: {8, 20, 21, 29, 40, 51, 52}), 'lb'),
    'tiny': (
      [lift('Odd', DateTime(2026, 5, 5, 7), muscle: null, weight: null)],
      'kg'
    ),
  };
  for (final MapEntry(key: name, value: (history, unit)) in films.entries) {
    testWidgets('every frame of a $name year fits, and Drip never jumps',
        (tester) async {
      phone(tester);
      await realFont();
      final wrap = year(history);
      final script = YearFilmScript.of(wrap);
      Future<(Offset, double, double)?> at(double t) async {
        await tester.pumpWidget(MaterialApp(
            theme: lightTheme,
            home: Material(
                child: Center(
                    child: YearFilm(
                        wrap: wrap,
                        t: t,
                        weightUnit: unit,
                        displayName: 'Alexandria-Josephine Longsurname')))));
        expect(tester.takeException(), isNull, reason: 'at ${t}s');
        // The film's own Drip is the last one drawn; it leaves for the card.
        if (find.byType(DripFill).evaluate().isEmpty) {
          expect(script.scenes[script.at(t).index], YearScene.card);
          return null;
        }
        final drip = find.byType(DripFill).last;
        return (
          tester.getCenter(drip),
          tester.getSize(drip).width,
          tester.widget<DripFill>(drip).level
        );
      }

      void joined((Offset, double, double)? a, (Offset, double, double)? b,
          double far, double grow, double fill, String when) {
        if (a == null || b == null) return;
        expect((b.$1 - a.$1).distance, lessThan(far), reason: when);
        expect((b.$2 - a.$2).abs(), lessThan(grow), reason: when);
        expect((b.$3 - a.$3).abs(), lessThan(fill), reason: when);
      }

      var last = await at(0);
      for (var t = .05; t < script.stillFrom; t += .05) {
        final now = await at(t);
        // The longest flight, 436 px in a second, peaks at 3 × 436 × .05.
        joined(last, now, 66, 18, .12, '${t}s');
        last = now;
      }
      // Pages join without a jump, down to a millisecond.
      for (var i = 1; i < script.scenes.length; i++) {
        final start = script.startOf(i);
        joined(await at(start - .001), await at(start + .001), 1, 1, .01,
            'into ${script.scenes[i]}');
      }
      await at(script.stillFrom + .5);
      expect(find.byType(YearlyWrapCard), findsOneWidget);
      expect(find.byType(DripFill), findsNothing);
    });
  }

  testWidgets('the first frame is the whole first page, for the thumbnail',
      (tester) async {
    phone(tester);
    final wrap = year(busyYear());
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme, home: Center(child: YearFilm(wrap: wrap, t: 0))));
    expect(find.text('${wrap.workouts}'), findsOneWidget);
    expect(find.text('October was your biggest'), findsOneWidget);
    expect(find.byType(DripFill), findsNWidgets(12));
  });

  testWidgets('the year opens with their first name, when there is one',
      (tester) async {
    phone(tester);
    await realFont();
    final wrap = year(busyYear());
    for (final (name, first, second) in [
      ('Sam Rivers', 'Sam,', 'this is your 2026.'),
      ('  Zoë ', 'Zoë,', 'this is your 2026.'),
      (
        'Wolfeschlegelsteinhausenbergerdorff Jr',
        'Wolfeschlegelsteinhausenbergerdorff,',
        'this is your 2026.'
      ),
      (null, 'This is', 'your 2026.'),
      ('', 'This is', 'your 2026.'),
      ('someone@example.com', 'This is', 'your 2026.'),
    ]) {
      await tester.pumpWidget(MaterialApp(
          theme: lightTheme,
          home: Center(child: YearFilm(wrap: wrap, t: 0, displayName: name))));
      expect(find.text(first), findsOneWidget);
      expect(find.text(second), findsOneWidget);
      expect(tester.takeException(), isNull);
      final film = tester.getRect(find.byType(YearFilm));
      expect(tester.getRect(find.text(first)).right,
          lessThanOrEqualTo(film.right - 24));
    }
  });

  testWidgets('starting in any month fits the first page, streak and card',
      (tester) async {
    phone(tester);
    await realFont();
    const names = [
      'February', 'March', 'April', 'May', 'June', 'July', 'August', //
      'September', 'October', 'November', 'December'
    ];
    for (final (i, name) in names.indexed) {
      final first = DateTime(2026, i + 2, 2, 7);
      final wrap = year([
        for (var day = first;
            day.year == 2026;
            day = DateTime(day.year, day.month, day.day + 7, 7))
          lift('Push', day),
      ]);
      final script = YearFilmScript.of(wrap);
      expect(script.scenes, contains(YearScene.streak), reason: name);
      for (final (page, scene) in script.scenes.indexed) {
        await tester.pumpWidget(MaterialApp(
            theme: lightTheme,
            home: Center(
                child: YearFilm(
                    wrap: wrap,
                    t: page == 0
                        ? 0
                        : script.startOf(page) + scene.seconds * .9,
                    displayName: 'Sam Rivers'))));
        expect(tester.takeException(), isNull, reason: '$name, $scene');
        if (page > 0) continue;
        expect(find.text('since $name.'), findsOneWidget);
        final film = tester.getRect(find.byType(YearFilm));
        final drips = find.byType(DripFill);
        expect(drips, findsNWidgets(11 - i));
        final all = [
          for (var d = 0; d < 11 - i; d++) tester.getRect(drips.at(d))
        ];
        for (final (d, rect) in all.indexed) {
          expect(rect.left, greaterThanOrEqualTo(film.left), reason: name);
          expect(rect.right, lessThanOrEqualTo(film.right), reason: name);
          for (final other in all.skip(d + 1)) {
            expect(rect.overlaps(other), isFalse, reason: name);
          }
        }
      }
      expect(find.text('Sam, you started'), findsOneWidget);
      expect(find.text('something in 2026.'), findsOneWidget);
    }
  });

  testWidgets('the card shows the totals it has and hides the rest',
      (tester) async {
    phone(tester);
    Future<void> show(YearlyWrap wrap) => tester.pumpWidget(MaterialApp(
        theme: lightTheme,
        home: Center(child: YearlyWrapCard(wrap: wrap, weightUnit: 'lb'))));
    await show(year(busyYear()));
    expect(find.text('You made'), findsOneWidget);
    expect(find.text('2026 count.'), findsOneWidget);
    expect(find.text('Now go even bigger in 2027.'), findsOneWidget);
    expect(find.text('week streak'), findsOneWidget);
    expect(find.text('lb lifted'), findsOneWidget);
    await show(year([
      lift('Odd', DateTime(2026, 5, 5, 7),
          muscle: null, weight: null, seconds: 0),
    ]));
    expect(find.text('workout'), findsOneWidget);
    expect(find.text('hours'), findsNothing);
    expect(find.text('lb lifted'), findsNothing);
    expect(find.text('week streak'), findsNothing);
  });

  testWidgets('the year plays and is shared as a video', (tester) async {
    phone(tester);
    final encoder = FakeEncoder();
    final shared = <String>[];
    final wrap = year(shortYear);
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme,
        home: YearFilmScreen(
            wrap: wrap,
            fps: 1,
            encoder: encoder,
            prepareAfter: null,
            folder: () async => '/tmp',
            share: (path, _) async => shared.add(path))));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<YearFilm>(find.byType(YearFilm)).t, closeTo(1, .05));
    await tester.tap(find.byKey(const ValueKey('wrap-film-share')));
    for (var i = 0; i < 600 && shared.isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(shared, ['/tmp/sweatmark-wrap-2026.mp4']);
    expect((encoder.width, encoder.height), (1080, 1920));
    expect(encoder.repeats, hasLength(1), reason: 'the still card, once');
    expect(tester.takeException(), isNull);
  });

  Future<TabNavigationNotifier> pumpApp(WidgetTester tester, DateTime now,
      List<WorkoutLog> history, Widget screen,
      {TabNavigationNotifier? navigation}) async {
    // Drip keeps moving on some pages, so nothing would ever settle.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final nav = navigation ?? TabNavigationNotifier();
    await tester.pumpWidget(MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider<WorkoutNotifier>(
              create: (_) => History(history)),
          ChangeNotifierProvider<SettingsNotifier>(create: (_) => Settings()),
          ChangeNotifierProvider<TemplateNotifier>(create: (_) => Templates()),
          ChangeNotifierProvider.value(value: nav),
        ],
        child: MaterialApp(theme: lightTheme, home: screen)));
    await tester.pump();
    return nav;
  }

  Widget stats(DateTime now) =>
      StatsScreen(healthAvailable: false, clock: () => now);

  testWidgets('Stats features the year for ten days, then keeps it by year',
      (tester) async {
    final history = [lift('June', DateTime(2026, 6, 10, 7))];
    final opens = DateTime(2026, 12, 28, 9);
    await pumpApp(tester, opens, history, stats(opens));
    await tester.pumpAndSettle();
    expect(find.text('Your 2026 wrap is ready'), findsOneWidget);
    final january = DateTime(2027, 1, 6, 9);
    await pumpApp(tester, january, history, stats(january));
    await tester.pumpAndSettle();
    expect(find.text('Your 2026 wrap is ready'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stats-year-wrap')));
    await tester.pumpAndSettle();
    expect(find.byType(YearFilm), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wrap-film-image')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('yearly-wrap-card')), findsOneWidget);
    expect(tester.takeException(), isNull);

    final march = DateTime(2027, 3, 5, 9);
    await pumpApp(tester, march, history, stats(march));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-year-wrap')), findsNothing);
    await tester.tap(find.text('Year'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-year-wrap')), findsNothing,
        reason: '2027 is not over');
    await tester.tap(find.byTooltip('Previous year'));
    await tester.pumpAndSettle();
    expect(find.text('Your 2026 wrap'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous year'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-year-wrap')), findsNothing,
        reason: 'nothing logged in 2025');

    // December keeps the year's wrap in place of its own.
    await tester.pumpWidget(const SizedBox());
    final later = DateTime(2027, 1, 20, 9);
    await pumpApp(tester, later, history, stats(later));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-year-wrap')), findsNothing);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('Your 2026 wrap'), findsOneWidget);
    expect(find.textContaining('December wrap'), findsNothing);
  });

  testWidgets('steps and Watch times reach the film from Apple Health',
      (tester) async {
    final january = DateTime(2027, 1, 3, 9);
    final at = DateTime(2026, 6, 10, 7);
    final asked = <DateTime>[];
    await pumpApp(
        tester,
        january,
        [lift('June', at, seconds: 1200)],
        StatsScreen(
            healthAvailable: true,
            clock: () => january,
            healthReader: (_, from, __) async {
              asked.add(from);
              return HealthSummary(steps: 2050000, sessions: [
                HealthActivity(
                    id: 'watch',
                    start: at,
                    end: at.add(const Duration(minutes: 45)),
                    sourceName: 'Apple Watch')
              ]);
            }));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stats-year-wrap')));
    await tester.pumpAndSettle();
    expect(asked, contains(DateTime(2026, 6, 10)),
        reason: 'only since they started');
    final film = tester.widget<YearFilm>(find.byType(YearFilm));
    expect(film.wrap.stepsPerDay, 10000);
    expect(film.wrap.totalSeconds, 45 * 60);
    expect(film.miles, isTrue, reason: 'the distance unit in Settings');
    expect(film.script.scenes, contains(YearScene.cardio));
  });

  testWidgets('Home leads with the year until the 6th and opens it on Stats',
      (tester) async {
    final history = [lift('June', DateTime(2026, 6, 10, 7))];
    Widget home(DateTime now) => HomeScreen(clock: () => now);
    final early = DateTime(2027, 1, 2, 9);
    final nav = await pumpApp(tester, early, history, home(early));
    expect(find.text('Your 2026 wrap is ready'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-year-wrap-card')));
    await tester.pump();
    expect(nav.currentIndex, TabNavigationNotifier.stats);
    expect(nav.pendingYear, 2026);
    expect(tester.takeException(), isNull);

    await pumpApp(tester, early, history, stats(early), navigation: nav);
    await tester.pumpAndSettle();
    expect(find.byType(YearFilm), findsOneWidget);
    expect(nav.pendingYear, isNull, reason: 'opens once');

    final late = DateTime(2027, 1, 7, 9);
    await pumpApp(tester, late, history, home(late));
    expect(find.byKey(const ValueKey('home-year-wrap-card')), findsNothing);
    await pumpApp(
        tester, early, [lift('Old', DateTime(2025, 6, 1, 7))], home(early));
    expect(find.byKey(const ValueKey('home-year-wrap-card')), findsNothing);
  });
}
