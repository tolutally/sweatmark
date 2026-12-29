import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/models/health_activity.dart';
import 'package:sweatmark/models/monthly_wrap.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/screens/monthly_wrap_screen.dart';
import 'package:sweatmark/services/wrap_video_export.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/drip_fill.dart';
import 'package:sweatmark/widgets/exercise_clip.dart';
import 'package:sweatmark/widgets/muscle_icon.dart';
import 'package:sweatmark/widgets/wrap_film.dart';

import '../logging/monthly_wrap_test.dart' show lift, wrapFor;

/// Set WRAP_FRAMES to a folder to save frames of the film there.
final String? _folder = Platform.environment['WRAP_FRAMES'];

void main() {
  final october = DateTime(2026, 10);
  final later = DateTime(2026, 11, 11);
  const bench =
      'https://cdn.jsdelivr.net/gh/JahelCuadrado/ExerciseGymGifsDB@v1.1.0/pectorals/barbell-bench-press.gif';
  const treadmill =
      'https://cdn.jsdelivr.net/gh/JahelCuadrado/ExerciseGymGifsDB@v1.1.0/cardio/walking-on-incline-treadmill.gif';

  WorkoutLog run() => WorkoutLog(
          workoutName: 'Run',
          timestamp: DateTime(2026, 10, 6, 7),
          durationSeconds: 1800,
          exercises: [
            WorkoutExerciseLog(
                exerciseId: 'run',
                exerciseName: 'Treadmill Run',
                exerciseType: 'cardio',
                muscleGroup: 'Cardio',
                gifUrl: treadmill,
                sets: [
                  WorkoutSet(
                      durationSeconds: 1800,
                      distance: 5,
                      distanceUnit: 'km',
                      isCompleted: true)
                ])
          ]);

  MonthlyWrap busy() => wrapFor([
        lift('Before', DateTime(2026, 9, 20, 7), weight: 40),
        for (var d = 1; d <= 20; d += 2)
          lift('Push $d', DateTime(2026, 10, d, 7),
              weight: 40.0 + d * 2, gif: bench),
        lift('Legs', DateTime(2026, 10, 4, 7),
            id: 'squat',
            exercise: 'Barbell Back Squat',
            muscle: 'Legs',
            weight: 120,
            sets: 5),
        run(),
      ], october, later,
          health: HealthSummary(
              steps: 261392, distanceMeters: 184000, daysWithData: 31));
  MonthlyWrap quiet() => wrapFor([
        lift('Mystery', DateTime(2026, 10, 12, 7),
            id: 'odd', exercise: 'Odd lift', muscle: null, weight: null),
      ], october, later);

  for (final (name, make) in [('busy', busy), ('quiet', quiet)]) {
    test('a $name month fills Drip a little more each scene, and ends full',
        () {
      final script = WrapFilmScript.of(make());
      final last = script.scenes.length - 2;
      expect(script.levelAfter(0), 0, reason: 'the intro is empty');
      for (var i = 1; i <= last; i++) {
        expect(script.levelAfter(i), greaterThan(script.levelAfter(i - 1)));
        expect(script.landsAt(i) + WrapFilmScript.rise,
            lessThan(script.scenes[i].seconds),
            reason: 'the water settles before the next scene');
      }
      expect(script.levelAfter(last), 1);
      expect(script.levelAfter(script.dumbbellScene),
          greaterThanOrEqualTo(DripFill.dumbbellLevel),
          reason: 'the dumbbell never covers the face');
    });
  }

  test('the dumbbell stays off the face wherever the PR falls', () {
    for (var before = 0; before <= 4; before++) {
      for (var after = 0; after <= 2; after++) {
        final script = WrapFilmScript([
          const WrapScene(WrapSceneKind.intro, 2.6),
          for (var i = 0; i < before; i++)
            const WrapScene(WrapSceneKind.days, 3),
          const WrapScene(WrapSceneKind.record, 2.8),
          for (var i = 0; i < after; i++)
            const WrapScene(WrapSceneKind.muscles, 2.8),
          const WrapScene(WrapSceneKind.card, 3.4),
        ]);
        expect(script.dumbbellScene, before + 1);
        expect(script.levelAfter(before + 1),
            greaterThanOrEqualTo(DripFill.dumbbellLevel));
        expect(script.levelAfter(before + 1 + after), 1);
      }
    }
  });

  testWidgets('the card fills up for a finished month, and is part full before',
      (tester) async {
    Future<DripFill> card(MonthlyWrap wrap) async {
      await tester.pumpWidget(
          MaterialApp(home: Center(child: MonthlyWrapCard(wrap: wrap))));
      expect(tester.takeException(), isNull);
      return tester.widget<DripFill>(find.byType(DripFill));
    }

    expect((await card(busy())).level, 1);
    expect(find.text('October, filled up'), findsOneWidget);
    final soFar = await card(wrapFor([
      lift('Push', DateTime(2026, 10, 2, 7), weight: 40),
    ], october, DateTime(2026, 10, 10)));
    expect(soFar.level, closeTo(10 / 31, .001));
    expect(soFar.dumbbell, isNull);
    expect(find.text('Month so far'), findsOneWidget);
  });

  testWidgets('each month signs off in its own words, and they all fit',
      (tester) async {
    final font = FontLoader('General Sans');
    for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      font.addFont(
          rootBundle.load('assets/fonts/general_sans/GeneralSans-$w.otf'));
    }
    await font.load();
    String? last;
    for (var i = 0; i < 24; i++) {
      final month = DateTime(2026, 1 + i);
      final wrap = wrapFor(
          [lift('Push', DateTime(month.year, month.month, 2, 7))],
          month,
          DateTime(2029));
      expect(wrap.signOff, isNot(last), reason: 'never twice in a row');
      last = wrap.signOff;
      await tester.pumpWidget(MaterialApp(
          theme: lightTheme,
          // Material brings the app's own font, so widths are the real ones.
          home: Material(child: Center(child: MonthlyWrapCard(wrap: wrap)))));
      expect(tester.takeException(), isNull);
      final words = find.textContaining(', ${wrap.signOff}');
      expect(words, findsOneWidget);
      // getRect includes the shrinking, so this is the size people see.
      final label = tester.getRect(words);
      final card = tester.getRect(find.byType(MonthlyWrapCard));
      expect(label.right, lessThan(card.right - 12));
      expect(label.height, greaterThan(11), reason: 'still easy to read');
    }
  });

  testWidgets('Drip lands on the card exactly where the card draws it',
      (tester) async {
    final wrap = busy();
    final script = WrapFilmScript.of(wrap);
    Future<Rect> at(double t) async {
      await tester.pumpWidget(MaterialApp(
          theme: lightTheme, home: Center(child: WrapFilm(wrap: wrap, t: t))));
      expect(find.byType(DripFill), findsOneWidget, reason: 'never two Drips');
      return tester.getRect(find.byType(DripFill));
    }

    final landing = await at(script.stillFrom - .0001);
    final card = await at(script.stillFrom);
    expect((landing.center - card.center).distance, lessThan(.5));
    expect(landing.width, closeTo(card.width, .5));
  });

  testWidgets('the first frame is the finished first page, for the thumbnail',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme, home: Center(child: WrapFilm(wrap: busy(), t: 0))));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(DripFill)).width, greaterThan(200));
    final letter = find.text('O').first;
    for (final word in [letter, find.text('Let’s see what you poured in.')]) {
      for (final o in tester.widgetList<Opacity>(
          find.ancestor(of: word, matching: find.byType(Opacity)))) {
        expect(o.opacity, 1);
      }
    }
  });

  testWidgets('nothing flashes: brightness only drifts from frame to frame',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final wrap = busy();
    final script = WrapFilmScript.of(wrap);
    final key = GlobalKey();
    double? last;
    for (var t = 0.0; t < script.stillFrom + .2; t += .1) {
      await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: lightTheme,
          home: RepaintBoundary(key: key, child: WrapFilm(wrap: wrap, t: t))));
      final light = await tester.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: .1);
        final b = await _bytes(image);
        image.dispose();
        var sum = 0.0;
        for (var i = 0; i < b.length; i += 4) {
          sum += .2126 * b[i] + .7152 * b[i + 1] + .0722 * b[i + 2];
        }
        return sum / (b.length / 4) / 255;
      });
      if (last != null) {
        expect((light! - last).abs(), lessThan(.06),
            reason: 'at ${t.toStringAsFixed(1)}s');
      }
      last = light;
    }
  });

  // A month next to the one before it, [now] and [before] workouts each.
  MonthlyWrap against(int now, int before,
          {double weight = 60, int seconds = 3600}) =>
      wrapFor([
        for (var d = 1; d <= before; d++)
          lift('Sep $d', DateTime(2026, 9, d, 7), weight: 60),
        for (var d = 1; d <= now; d++)
          lift('Oct $d', DateTime(2026, 10, d, 7),
              weight: weight, seconds: seconds),
      ], october, later);

  Future<List<DripPose>> poses(
      WidgetTester tester, MonthlyWrap wrap, WrapSceneKind kind) async {
    final script = WrapFilmScript.of(wrap);
    final i = script.scenes.indexWhere((s) => s.kind == kind);
    final all = <DripPose>[];
    for (var s = 0.0; s < script.scenes[i].seconds; s += .1) {
      await tester.pumpWidget(MaterialApp(
          theme: lightTheme,
          home: Center(child: WrapFilm(wrap: wrap, t: script.startOf(i) + s))));
      all.add(tester.widget<DripFill>(find.byType(DripFill)).pose);
    }
    expect(tester.takeException(), isNull);
    return all;
  }

  bool frowns(List<DripPose> all) => all.any((p) => p.mood < -.9);
  bool cheers(List<DripPose> all) =>
      all.any((p) => p.lids > .9 && p.leftArm > .7 && p.rightArm > .7);

  testWidgets('Drip frowns once at fewer workouts, says why, then cheers',
      (tester) async {
    final less = against(4, 9);
    final days = await poses(tester, less, WrapSceneKind.days);
    expect(frowns(days), isTrue);
    expect(find.text('5 fewer than September'), findsOneWidget);
    expect(days.lastIndexWhere((p) => p.mood < 0),
        lessThan(days.lastIndexWhere((p) => p.lids > .9)),
        reason: 'the page ends happy');
    for (final kind in [WrapSceneKind.time, WrapSceneKind.volume]) {
      final all = await poses(tester, less, kind);
      expect(frowns(all), isFalse, reason: 'once is enough');
      expect(cheers(all), isTrue);
      expect(find.text('56% less than September'), findsOneWidget);
    }
  });

  testWidgets('a lighter month frowns on the weight page; a better one never',
      (tester) async {
    final lighter = against(6, 6, weight: 40);
    expect(frowns(await poses(tester, lighter, WrapSceneKind.days)), isFalse);
    expect(find.text('Same as September'), findsOneWidget);
    expect(frowns(await poses(tester, lighter, WrapSceneKind.volume)), isTrue);

    final better = against(9, 4);
    for (final scene in WrapFilmScript.of(better).scenes) {
      if (scene.kind == WrapSceneKind.card) continue;
      expect(frowns(await poses(tester, better, scene.kind)), isFalse);
    }
  });

  test('missing times or weights are never read as a drop', () {
    expect(against(4, 8, seconds: 0).timeChange, isNull);
    final unknown = wrapFor([
      lift('Sep', DateTime(2026, 9, 2, 7), weight: 60),
      lift('Oct', DateTime(2026, 10, 2, 7), weight: null),
    ], october, later);
    expect(unknown.volumeChange, isNull);
    expect(against(3, 0).workoutChange, isNull);
    expect(against(3, 0).timeChange, isNull);
  });

  testWidgets('Drip never jumps between poses, and is still on the card',
      (tester) async {
    for (final wrap in [busy(), against(4, 9)]) {
      final script = WrapFilmScript.of(wrap);
      DripPose? last;
      for (var t = 0.0; t < script.stillFrom; t += 1 / 15) {
        await tester.pumpWidget(MaterialApp(
            theme: lightTheme,
            home: Center(child: WrapFilm(wrap: wrap, t: t))));
        final pose = tester.widget<DripFill>(find.byType(DripFill)).pose;
        if (last != null) {
          expect((pose.leftArm - last.leftArm).abs(), lessThan(.35),
              reason: 'left arm at $t');
          expect((pose.rightArm - last.rightArm).abs(), lessThan(.35),
              reason: 'right arm at $t');
          expect((pose.mood - last.mood).abs(), lessThan(.6));
          expect((pose.lean - last.lean).abs(), lessThan(.05));
        }
        last = pose;
      }
      expect(last, same(DripPose.rest));
    }
  });

  test('the go-to clip plays by the film clock and loops', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(busy().topExercise?.media, bench);
    final clip = (await ExerciseClip.load(bench))!;
    expect(clip.frames.length, 12);
    expect(clip.loop,
        closeTo(2 * ExerciseClip.longestHold + 10 * ExerciseClip.blend, .001),
        reason: 'two held poses, with quick blends between them');
    expect(clip.frameAt(0), clip.frames.first);
    expect(clip.frameAt(.72), clip.frames[1]);
    expect(clip.frameAt(clip.loop + .72), clip.frames[1]);
    clip.dispose();
  });

  test('only bundled clips are used, never a picture someone added', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(await ExerciseClip.load(null), isNull);
    expect(await ExerciseClip.load('https://example.com/me.jpg'), isNull);
    expect(await ExerciseClip.load('file:///photos/me.gif'), isNull);
    expect(await ExerciseClip.load(bench.replaceFirst('barbell', 'made-up')),
        isNull);
  });

  testWidgets('cardio shows distance, time and steps, led by the daily average',
      (tester) async {
    Future<void> cardio(MonthlyWrap wrap) async {
      final script = WrapFilmScript.of(wrap);
      final i = script.scenes.indexWhere((s) => s.kind == WrapSceneKind.cardio);
      await tester.pumpWidget(MaterialApp(
          theme: lightTheme,
          home: Center(child: WrapFilm(wrap: wrap, t: script.startOf(i) + 3))));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('session'), findsNothing);
    }

    await cardio(busy());
    expect(find.text('8,432'), findsOneWidget);
    expect(find.text('steps a day on average'), findsOneWidget);
    expect(find.text('261,392'), findsOneWidget);
    expect(find.text('5.0'), findsOneWidget, reason: 'logged distance first');
    expect(find.text('30'), findsWidgets);
    expect(find.text('min'), findsOneWidget);

    // Without Apple Health there are no steps, and nothing says zero.
    await cardio(wrapFor([run()], october, later));
    expect(find.text('Heart rate up.'), findsOneWidget);
    expect(find.textContaining('steps'), findsNothing);
    expect(find.text('5.0'), findsOneWidget);

    // Steps alone still get the scene.
    await cardio(wrapFor(
        [lift('Push', DateTime(2026, 10, 2, 7))], october, later,
        health: HealthSummary(steps: 310000)));
    expect(find.text('10,000'), findsOneWidget);
    expect(find.text('min'), findsNothing);
  });

  testWidgets('the exported video draws the same frames as the player',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final font = FontLoader('General Sans');
      for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
        font.addFont(
            rootBundle.load('assets/fonts/general_sans/GeneralSans-$w.otf'));
      }
      await font.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

    for (final (name, wrap) in [('busy', busy()), ('quiet', quiet())]) {
      final script = WrapFilmScript.of(wrap);
      final key = GlobalKey();
      final clip = await tester
          .runAsync(() => ExerciseClip.load(wrap.topExercise?.media));
      expect(clip, name == 'busy' ? isNotNull : isNull);
      final cardio =
          await tester.runAsync(() => ExerciseClip.load(wrap.topCardio?.media));
      expect(cardio, name == 'busy' ? isNotNull : isNull);
      Widget film(double t) => WrapFilm(
          wrap: wrap, t: t, script: script, clip: clip, cardioClip: cardio);
      Widget screen(double t) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: lightTheme,
          home: RepaintBoundary(key: key, child: film(t)));
      final preload = Column(children: [
        MonthlyWrapCard.logo(16),
        for (final picture in DripFill.pictures)
          Image.asset(picture, width: 16, height: 16),
        for (final m in {...wrap.topMuscles, 'cardio'}) MuscleIcon(m, size: 16),
      ]);
      final renderer = OffscreenRenderer(
          view: tester.view,
          size: WrapFilm.size,
          pixelRatio: 1,
          preload: preload);

      await tester.pumpWidget(screen(0));
      final context = key.currentContext!;
      await tester.runAsync(() async {
        for (final p in [...DripFill.pictures, 'assets/icon-foreground.png']) {
          await precacheImage(AssetImage(p), context);
        }
        await renderer.warmUp(film(script.seconds));
      });

      final times = [
        for (final (i, scene) in script.scenes.indexed) ...[
          script.startOf(i) + .3,
          if (i > 0 && scene.kind != WrapSceneKind.card)
            script.startOf(i) + script.landsAt(i) - .15,
          if (scene.kind != WrapSceneKind.card)
            script.startOf(i) + scene.seconds - .1
          else
            script.startOf(i) + 1,
        ],
      ];
      for (final (n, t) in times.indexed) {
        await tester.pumpWidget(screen(t));
        await tester.pump();
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final shown = await boundary.toImage();
          final made = await renderer.capture(film(t));
          final a = await _bytes(shown), b = await _bytes(made);
          expect(a.length, b.length);
          var off = 0;
          for (var i = 0; i < a.length; i++) {
            if ((a[i] - b[i]).abs() > 24) off++;
          }
          expect(off / a.length, lessThan(.002),
              reason: '$name film at ${t.toStringAsFixed(2)}s');
          final folder = _folder;
          if (folder != null) {
            final png = await made.toByteData(format: ui.ImageByteFormat.png);
            File('$folder/${name}_${'$n'.padLeft(2, '0')}.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          }
          shown.dispose();
          made.dispose();
        });
      }
      renderer.dispose();
    }
  });
}

Future<Uint8List> _bytes(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();
