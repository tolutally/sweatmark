import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/monthly_wrap.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/screens/monthly_wrap_screen.dart';
import 'package:sweatmark/screens/wrap_film_screen.dart';
import 'package:sweatmark/services/wrap_video_encoder.dart';
import 'package:sweatmark/services/wrap_video_export.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/wrap_figure.dart';
import 'package:sweatmark/widgets/wrap_film.dart';
import 'monthly_wrap_test.dart' show lift, wrapFor;

class FakeEncoder extends WrapVideoEncoder {
  final calls = <String>[];
  final frames = <int>[];
  final repeats = <(int, int)>[];
  int? width, height, fps;
  String? path;

  @override
  Future<void> start(
      {required String path,
      required int width,
      required int height,
      required int fps}) async {
    calls.add('start');
    this.path = path;
    this.width = width;
    this.height = height;
    this.fps = fps;
  }

  @override
  Future<void> addFrame(Uint8List rgba, int index) async {
    expect(rgba.length, width! * height! * 4);
    frames.add(index);
  }

  @override
  Future<void> repeatLast(int from, int count) async =>
      repeats.add((from, count));

  @override
  Future<String> finish() async {
    calls.add('finish');
    return path!;
  }

  @override
  Future<void> cancel() async => calls.add('cancel');
}

class _FailingEncoder extends FakeEncoder {
  @override
  Future<void> addFrame(Uint8List rgba, int index) async {
    if (index == 1) throw StateError('disk full');
  }
}

void main() {
  final october = DateTime(2026, 10);
  final later = DateTime(2026, 11, 11);

  setUp(WrapVideoExport.clearCache);

  List<WorkoutLog> busyMonth() => [
        lift('Before', DateTime(2026, 9, 20, 7), weight: 40),
        for (var d = 1; d <= 20; d += 2)
          lift('Push $d', DateTime(2026, 10, d, 7), weight: 40.0 + d * 2),
        lift('Legs', DateTime(2026, 10, 4, 7),
            id: 'squat',
            exercise: 'Barbell Back Squat With A Very Long Name',
            muscle: 'Legs',
            weight: 120,
            sets: 5),
        WorkoutLog(
            workoutName: 'Run',
            timestamp: DateTime(2026, 10, 6, 7),
            durationSeconds: 1800,
            exercises: [
              WorkoutExerciseLog(
                  exerciseId: 'run',
                  exerciseName: 'Treadmill Run',
                  exerciseType: 'cardio',
                  muscleGroup: 'Cardio',
                  sets: [
                    WorkoutSet(
                        durationSeconds: 1800,
                        distance: 5,
                        distanceUnit: 'km',
                        isCompleted: true)
                  ])
            ]),
      ];

  MonthlyWrap busy() => wrapFor(busyMonth(), october, later);
  MonthlyWrap quiet() => wrapFor([
        lift('Mystery', DateTime(2026, 10, 12, 7),
            id: 'odd', exercise: 'Odd lift', muscle: null, weight: null),
      ], october, later);

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  test('a busy month gets every scene, a quiet one only what it has', () {
    final full = WrapFilmScript.of(busy()).scenes.map((s) => s.kind);
    expect(full, WrapSceneKind.values);
    final short = WrapFilmScript.of(quiet()).scenes.map((s) => s.kind);
    expect(short, [
      WrapSceneKind.intro,
      WrapSceneKind.days,
      WrapSceneKind.time,
      WrapSceneKind.topExercise,
      WrapSceneKind.card,
    ]);
    final script = WrapFilmScript.of(busy());
    expect(script.seconds, lessThan(27), reason: 'short enough for reels');
    expect(script.at(0).index, 0);
    expect(script.at(script.startOf(3) + .1).index, 3);
    expect(script.at(script.seconds + 5).index, script.scenes.length - 1);
    expect(script.at(script.stillFrom).index, script.scenes.length - 1,
        reason: 'the still part is the final card');
  });

  test('a month with almost no weight lifted skips the volume scene', () {
    final light = wrapFor([
      lift('Tiny', DateTime(2026, 10, 2, 7), weight: .1, sets: 1),
    ], october, later);
    expect(light.volumeKg, lessThan(1));
    expect(WrapFilmScript.of(light).scenes.map((s) => s.kind),
        isNot(contains(WrapSceneKind.volume)));
  });

  test('the wrap records which days had a workout', () {
    final wrap = busy();
    expect(wrap.trainedDays.length, 31);
    expect(wrap.trainedDays[0], isTrue, reason: 'Oct 1');
    expect(wrap.trainedDays[1], isFalse);
    expect(wrap.trainedDays[3], isTrue, reason: 'Oct 4 legs');
  });

  test('the go-to exercise is animated as the closest movement', () {
    expect(wrapMoveFor('Barbell Back Squat'), WrapMove.squat);
    expect(wrapMoveFor('Walking Lunges'), WrapMove.squat);
    expect(wrapMoveFor('Barbell Bench Press'), WrapMove.press);
    expect(wrapMoveFor('Dumbbell Hammer Curl'), WrapMove.curl);
    expect(wrapMoveFor('Romanian Deadlift'), WrapMove.hinge);
    expect(wrapMoveFor('Bent-Over Barbell Row'), WrapMove.hinge);
    expect(wrapMoveFor('Pull-Up'), WrapMove.pull);
    expect(wrapMoveFor('Lat Pulldown'), WrapMove.pull);
    expect(wrapMoveFor('Treadmill Run'), WrapMove.run);
    expect(wrapMoveFor('Odd lift'), WrapMove.press);
  });

  testWidgets('every movement draws through a whole rep', (tester) async {
    for (final move in WrapMove.values) {
      for (var s = 0.0; s <= 1.4; s += .1) {
        await tester.pumpWidget(
            Center(child: WrapFigure(move: move, seconds: s, size: 200)));
        expect(tester.takeException(), isNull, reason: '$move at $s');
      }
    }
    expect(WrapFigure.depth(0), 0, reason: 'a rep starts at the top');
    expect(WrapFigure.depth(WrapFigure.rep / 2), closeTo(1, 1e-9));
  });

  for (final (name, make) in [('busy', busy), ('quiet', quiet)]) {
    testWidgets('every frame of a $name film fits its 9:16 canvas',
        (tester) async {
      phone(tester);
      final wrap = make();
      final script = WrapFilmScript.of(wrap);
      for (var t = 0.0; t <= script.seconds + .2; t += .2) {
        await tester.pumpWidget(MaterialApp(
            theme: lightTheme,
            home: Center(child: WrapFilm(wrap: wrap, t: t, weightUnit: 'lb'))));
        expect(tester.takeException(), isNull, reason: 'at ${t}s');
        expect(tester.getSize(find.byType(WrapFilm)), WrapFilm.size);
      }
    });
  }

  testWidgets('the film shows real numbers and ends on the image wrap',
      (tester) async {
    phone(tester);
    final wrap = busy();
    final script = WrapFilmScript.of(wrap);
    Future<void> at(double t) => tester.pumpWidget(MaterialApp(
        theme: lightTheme, home: Center(child: WrapFilm(wrap: wrap, t: t))));
    final days = script.scenes.indexWhere((s) => s.kind == WrapSceneKind.days);
    await at(script.startOf(days) + 2.5);
    expect(
        find.byWidgetPredicate((w) =>
            w is Text &&
            w.data == '${wrap.workouts}' &&
            w.style?.fontSize == 58),
        findsOneWidget,
        reason: 'the big count, not the calendar day');
    final record =
        script.scenes.indexWhere((s) => s.kind == WrapSceneKind.record);
    await at(script.startOf(record) + 2.5);
    expect(find.text('${wrap.records.length} new PRs.'), findsOneWidget);
    expect(find.text('SweatMark'), findsOneWidget, reason: 'logo top left');
    await at(script.seconds);
    expect(find.byType(MonthlyWrapCard), findsOneWidget);
  });

  Future<void> openPlayer(WidgetTester tester, Widget screen) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(theme: lightTheme, home: screen));
  }

  Future<void> settleExport(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 600 && !done(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      // Fake time moves too, for the renderer's short warm-up wait.
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the player plays through and taps skip scenes', (tester) async {
    final wrap = busy();
    final script = WrapFilmScript.of(wrap);
    await openPlayer(tester, WrapFilmScreen(wrap: wrap, prepareAfter: null));
    double t() => tester.widget<WrapFilm>(find.byType(WrapFilm)).t;
    expect(t(), 0);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(t(), closeTo(1, .05));
    await tester.tapAt(const Offset(330, 400));
    await tester.pump();
    expect(t(), script.startOf(1));
    await tester.tapAt(const Offset(40, 400));
    await tester.pump();
    expect(t(), script.startOf(0));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(t(), script.seconds);
    expect(find.byKey(const ValueKey('wrap-film-replay')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Share video draws frames off screen, writes the still ending once, '
      'and reuses the finished video', (tester) async {
    final wrap = quiet();
    final encoder = FakeEncoder();
    final shared = <String>[];
    await openPlayer(
        tester,
        WrapFilmScreen(
            wrap: wrap,
            fps: 2,
            encoder: encoder,
            prepareAfter: null,
            folder: () async => '/tmp',
            share: (path, _) async => shared.add(path)));
    await tester.tap(find.byKey(const ValueKey('wrap-film-share')));
    await tester.pump();
    expect(find.byKey(const ValueKey('wrap-film-progress')), findsOneWidget);
    await settleExport(tester, () => shared.isNotEmpty);

    final script = WrapFilmScript.of(wrap);
    final total = (script.seconds * 2).ceil();
    final still = (script.stillFrom * 2).ceil();
    expect(encoder.width, 1080);
    expect(encoder.height, 1920);
    expect(encoder.frames, List.generate(still + 1, (i) => i),
        reason: 'frames are drawn up to the first still one');
    expect(encoder.repeats, [(still + 1, total - still - 1)],
        reason: 'the still card is repeated, not redrawn');
    expect(encoder.calls, ['start', 'finish']);
    expect(shared, ['/tmp/sweatmark-wrap-2026-10.mp4']);
    await tester.pump();
    expect(find.byKey(const ValueKey('wrap-film-progress')), findsNothing);

    // Opening the same wrap again shares at once, with no new encoding.
    final again = FakeEncoder();
    await tester.pumpWidget(const SizedBox());
    await openPlayer(
        tester,
        WrapFilmScreen(
            wrap: wrap,
            fps: 2,
            encoder: again,
            prepareAfter: null,
            folder: () async => '/tmp',
            share: (path, _) async => shared.add(path)));
    await tester.tap(find.byKey(const ValueKey('wrap-film-share')));
    await tester.pump();
    expect(shared, hasLength(2));
    expect(again.calls, isEmpty);
  });

  testWidgets('the video gets ready in the background while the film plays',
      (tester) async {
    final encoder = FakeEncoder();
    final shared = <String>[];
    await openPlayer(
        tester,
        WrapFilmScreen(
            wrap: quiet(),
            fps: 1,
            encoder: encoder,
            prepareAfter: const Duration(milliseconds: 10),
            folder: () async => '/tmp',
            share: (path, _) async => shared.add(path)));
    await tester.pump(const Duration(milliseconds: 20));
    await settleExport(tester, () => encoder.calls.contains('finish'));
    expect(encoder.calls, ['start', 'finish'], reason: 'nobody tapped Share');
    expect(shared, isEmpty);
    await tester.tap(find.byKey(const ValueKey('wrap-film-share')));
    await tester.pump();
    expect(shared, ['/tmp/sweatmark-wrap-2026-10.mp4']);
  });

  testWidgets('a failed export says so and cleans up', (tester) async {
    final encoder = _FailingEncoder();
    await openPlayer(
        tester,
        WrapFilmScreen(
            wrap: quiet(),
            fps: 1,
            encoder: encoder,
            prepareAfter: null,
            folder: () async => '/tmp',
            share: (_, __) async {}));
    await tester.tap(find.byKey(const ValueKey('wrap-film-share')));
    await settleExport(tester, () => encoder.calls.contains('cancel'));
    await tester.pump();
    expect(encoder.calls, contains('cancel'));
    expect(find.text('Could not make the video. Please try again.'),
        findsOneWidget);
    expect(find.text('Share video'), findsOneWidget);
  });
}
