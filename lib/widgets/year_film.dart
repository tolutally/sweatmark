import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../models/yearly_wrap.dart';
import '../theme/app_theme.dart';
import 'body_map.dart';
import 'drip_fill.dart';
import 'exercise_clip.dart';
import 'film_kit.dart';
import 'yearly_wrap_card.dart';

/// The pages a year's film can have, in order. Pages without data are left
/// out, and an unbroken streak takes the place of the year's road.
enum YearScene {
  year(4.8),
  gym(5.8),
  sessions(5.6),
  hour(5.4),
  streak(5.6),
  road(5.8),
  muscles(4.8),
  race(5.6),
  jumps(5.6),
  volume(5.4),
  cardio(6.2),
  card(4.4);

  final double seconds;
  const YearScene(this.seconds);
}

class YearFilmScript extends FilmTimeline {
  final List<YearScene> scenes;
  const YearFilmScript(this.scenes);

  factory YearFilmScript.of(YearlyWrap wrap) => YearFilmScript([
        YearScene.year,
        if (wrap.showsGymTime) YearScene.gym,
        if (wrap.sessions != null) YearScene.sessions,
        if (wrap.powerHour != null) YearScene.hour,
        if (wrap.showsStreak) YearScene.streak,
        if (wrap.showsRoad) YearScene.road,
        if (wrap.parts.isNotEmpty) YearScene.muscles,
        // One exercise can't race itself.
        if (wrap.exercises.length > 1) YearScene.race,
        if (wrap.jumps.isNotEmpty) YearScene.jumps,
        if (wrap.lifted != null) YearScene.volume,
        if (wrap.showsCardio) YearScene.cardio,
        YearScene.card,
      ]);

  @override
  List<double> get lengths => [for (final s in scenes) s.seconds];

  /// The page where the dumbbell drops into Drip, or -1 when it never does.
  /// Not on pages where Drip has the hands full.
  int get dumbbellScene => scenes.lastIndexWhere((s) =>
      s == YearScene.jumps ||
      s == YearScene.race ||
      s == YearScene.muscles ||
      s == YearScene.streak);

  /// How full Drip is once page [index] is done. The first page's little Drip
  /// grows into the big one, and the same water fills less of it.
  double levelAfter(int index) {
    const start = .3;
    final pours = scenes.length - 2;
    if (index <= 0) return start;
    if (index >= pours) return 1;
    double even(int i) => start + (1 - start) * i / pours;
    final bell = dumbbellScene;
    if (bell <= 0) return even(index);
    // Deep enough for the dumbbell by the time it drops.
    final deep = math.max(even(bell), DripFill.dumbbellLevel);
    return index <= bell
        ? start + (deep - start) * index / bell
        : deep + (1 - deep) * (index - bell) / (pours - bell);
  }
}

/// One frame of a year's wrap film at [t] seconds, on a 360 × 640 canvas
/// (exported at 1080 × 1920). A pure function of time, so playback and video
/// export draw exactly the same frames.
class YearFilm extends StatelessWidget {
  final YearlyWrap wrap;
  final double t;
  final String weightUnit;
  final bool miles;
  final String? displayName;
  final YearFilmScript script;

  /// Demonstrations by their address, for the race, jumps and cardio. An
  /// exercise without one gets a dumbbell icon.
  final Map<String, ExerciseClip> clips;

  YearFilm({
    super.key,
    required this.wrap,
    required this.t,
    this.weightUnit = 'kg',
    this.miles = false,
    this.displayName,
    this.clips = const {},
    YearFilmScript? script,
  }) : script = script ?? YearFilmScript.of(wrap);

  static const size = Size(360, 640);
  static const _coral = AppColors.coral, _lime = AppColors.lime;
  static const _lavender = AppColors.lavender, _pale = AppColors.paleLavender;
  static const _muted = AppColors.referenceMuted;
  static const _settle = FilmTimeline.settle;
  static final _number = NumberFormat.decimalPattern();

  /// Each page's own soft blend, top to bottom.
  static (Color, Color) background(YearScene scene) => switch (scene) {
        YearScene.sessions => (
            const Color(0xFFFFEFF0),
            const Color(0xFFF4EEFE)
          ),
        YearScene.streak || YearScene.road => (
            const Color(0xFFF7F2FE),
            const Color(0xFFFFF5F2)
          ),
        YearScene.muscles => (const Color(0xFFF1ECFE), const Color(0xFFFDF5FA)),
        YearScene.race => (const Color(0xFFF9FBE4), const Color(0xFFF3EDFE)),
        YearScene.jumps => (const Color(0xFFF6F1FE), const Color(0xFFFAFCE8)),
        YearScene.volume => (const Color(0xFFFFF0F0), const Color(0xFFF3EDFE)),
        YearScene.cardio => (const Color(0xFFF8FBE2), const Color(0xFFFCF1F8)),
        _ => (YearlyWrapCard.background, const Color(0xFFFDFCFF)),
      };

  // Soft glows that melt into each page: centre, radius, colour.
  static List<(Offset, double, Color)> _circles(YearScene scene) {
    final white = Colors.white.withValues(alpha: .8);
    final pink = const Color(0xFFF9CFE6).withValues(alpha: .55);
    final blush = const Color(0xFFFFCFC9).withValues(alpha: .6);
    final lavender = const Color(0xFFCFC0FB).withValues(alpha: .55);
    final lime = const Color(0xFFE6F788).withValues(alpha: .5);
    return switch (scene) {
      YearScene.year => [
          (const Offset(340, 70), 210, pink),
          (const Offset(20, 590), 230, lavender),
        ],
      YearScene.streak => [(const Offset(180, 317), 210, blush)],
      YearScene.gym => [
          (const Offset(330, 60), 200, pink),
          (const Offset(232, 366), 150, white),
        ],
      YearScene.sessions => [
          (const Offset(60, 430), 230, blush),
          (const Offset(330, 590), 200, lavender),
        ],
      YearScene.hour => const [],
      YearScene.road => [
          (const Offset(340, 80), 190, lavender),
          (const Offset(60, 560), 200, blush),
        ],
      YearScene.muscles => [
          (const Offset(60, 330), 210, lavender),
          (const Offset(330, 440), 200, pink),
        ],
      YearScene.race => [
          (const Offset(320, 200), 220, lime),
          (const Offset(30, 560), 210, lavender),
        ],
      YearScene.jumps => [
          (const Offset(320, 160), 200, lavender),
          (const Offset(60, 600), 200, lime),
        ],
      YearScene.volume => [
          (const Offset(80, 300), 220, blush),
          (const Offset(320, 560), 220, lavender),
        ],
      YearScene.cardio => [
          (const Offset(320, 230), 210, lime),
          (const Offset(40, 600), 210, pink),
        ],
      YearScene.card => const [],
    };
  }

  static Color _accent(YearScene scene) => switch (scene) {
        YearScene.volume => _coral,
        YearScene.sessions ||
        YearScene.hour ||
        YearScene.streak ||
        YearScene.road ||
        YearScene.muscles =>
          _lavender,
        _ => _lime,
      };

  @override
  Widget build(BuildContext context) {
    final at = script.at(t);
    final scene = script.scenes[at.index];
    final s = at.local;
    final fading = at.index > 0 && s < FilmTimeline.fade;
    final previous = at.index > 0 ? script.scenes[at.index - 1] : null;
    final isCard = scene == YearScene.card;

    // The colours blend while the old page clears, then the new one arrives.
    final p =
        fading ? filmSpan(s, 0, FilmTimeline.fade, Curves.easeInOut) : 1.0;
    final clear = fading ? 1 - filmSpan(s, 0, .55, Curves.easeInOut) : 0.0;
    final own = background(scene), before = background(previous ?? scene);
    Widget circles(YearScene scene) =>
        CustomPaint(painter: _Circles(_circles(scene), t));

    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(
            fontFamily: 'General Sans', color: AppColors.ink, height: 1.1),
        child: SizedBox.fromSize(
          size: size,
          child: ClipRect(
            child: Stack(fit: StackFit.expand, children: [
              DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                    Color.lerp(before.$1, own.$1, p)!,
                    Color.lerp(before.$2, own.$2, p)!,
                  ]))),
              if (fading) Opacity(opacity: 1 - p, child: circles(previous!)),
              if (!isCard) Opacity(opacity: p, child: circles(scene)),
              if (clear > 0)
                Opacity(
                    opacity: clear,
                    child: _page(previous!, previous.seconds - _settle)),
              if (isCard)
                Opacity(
                    opacity: fading
                        ? filmSpan(s, .3, FilmTimeline.fade, Curves.easeInOut)
                        : 1,
                    child: YearlyWrapCard(
                        wrap: wrap,
                        weightUnit: weightUnit,
                        displayName: displayName,
                        showHeader: false))
              else
                Opacity(
                    opacity: previous == null
                        ? 1
                        : filmSpan(s, _settle, 1.25, Curves.easeInOut),
                    child: _page(scene, s - _settle)),
              if (!isCard)
                ..._drip(at.index, s)
              else if (clear > 0)
                Positioned.fill(
                    child: Opacity(
                        opacity: clear,
                        child: Stack(
                            children: _drip(
                                at.index - 1, previous!.seconds - .001)))),
              Positioned(
                  left: 20, right: 20, top: 22, child: YearHeader(wrap.year)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _page(YearScene scene, double s) => Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: switch (scene) {
        YearScene.year => _year(),
        YearScene.streak => _streak(s),
        YearScene.gym => _gym(s),
        YearScene.sessions => _sessions(s),
        YearScene.hour => _hour(s),
        YearScene.road => _road(s),
        YearScene.muscles => _muscles(s),
        YearScene.race => _race(s),
        YearScene.jumps => _jumps(s),
        YearScene.volume => _volume(s),
        YearScene.cardio => _cardio(s),
        YearScene.card => const [],
      });

  // ---- Drip ----

  /// The little Drip of a month (0 is January) on the first page. Someone who
  /// started partway gets only the months since, each bigger.
  ({Offset at, double size}) _cell(int month) {
    if (wrap.started == null) {
      return (
        at: Offset(20 + (month % 4) * 81, 212 + (month ~/ 4) * 108),
        size: 78
      );
    }
    final n = wrap.monthCount, i = month - wrap.firstMonth;
    final columns = n <= 3
        ? n
        : n == 4
            ? 2
            : n <= 9
                ? 3
                : 4;
    final rows = (n / columns).ceil(), row = i ~/ columns;
    final width = 324 / columns, height = 282 / rows;
    final size = math.min(math.min(height - 26, width - 8), 170.0);
    // A last row that isn't full stands in the middle.
    final inRow = math.min(columns, n - row * columns);
    return (
      at: Offset(
          18 +
              (columns - inRow) * width / 2 +
              (i % columns + .5) * width -
              size / 2,
          250 + (row + .5) * height - (size + 18) / 2),
      size: size
    );
  }

  /// Where Drip stands [s] seconds into a page.
  ({Offset center, double size}) _spot(YearScene scene, double s) {
    switch (scene) {
      case YearScene.year:
        final cell = _cell(wrap.fullestMonth);
        return (
          center: cell.at + Offset(cell.size / 2, cell.size / 2),
          size: cell.size
        );
      case YearScene.streak:
        return (center: const Offset(283, 523), size: 150);
      case YearScene.gym:
        return (center: _Trip.at(_tripAt(s)), size: 124);
      case YearScene.sessions:
        // Standing on the longest workout as it grows.
        return (
          center: Offset(122, _barsFloor - _longBar(s - _settle) - 58),
          size: 176
        );
      case YearScene.hour:
        return (center: const Offset(180, 308), size: 172);
      case YearScene.road:
        return (center: const Offset(297, 540), size: 120);
      case YearScene.cardio:
        return (center: Offset(274, 298 + _cardioDrop), size: 148);
      case YearScene.muscles:
        // Between the front and the back.
        return (center: const Offset(180, 478), size: 86);
      case YearScene.race:
        // Standing on the winner, all the way up.
        return (
          center: Offset(_barLeft(0) + _barWidth / 2,
              _barsBottom - _barHeight(0, s - _settle) - 53),
          size: 121
        );
      case YearScene.jumps:
        return (center: const Offset(281, 161), size: 138);
      case YearScene.volume:
        return (center: const Offset(180, 490), size: 196);
      // Drip has gone by then.
      case YearScene.card:
        return (center: const Offset(180, 320), size: 120);
    }
  }

  /// Where a page's droplet sets off from; null when nothing is poured.
  static Offset? _source(YearScene scene) => switch (scene) {
        YearScene.gym => const Offset(290, 560),
        YearScene.sessions => const Offset(285, 548),
        YearScene.hour => const Offset(60, 440),
        YearScene.streak => const Offset(176, 330),
        YearScene.road => const Offset(218, 530),
        YearScene.race => const Offset(222, 345),
        YearScene.jumps => const Offset(250, 300),
        YearScene.cardio => const Offset(180, 430),
        _ => null,
      };

  static const _flight = .6;

  /// When a page's water reaches Drip, in seconds into the page.
  static double _lands(YearScene scene) => switch (scene) {
        YearScene.year || YearScene.card => double.infinity,
        YearScene.volume => 3.3,
        _ => scene.seconds - 1.3,
      };

  double _level(int index, double s) {
    final scene = script.scenes[index];
    final before = script.levelAfter(index - 1);
    final after = script.levelAfter(index);
    final lands = _lands(scene);
    return switch (scene) {
      YearScene.year => wrap.monthLevel(wrap.fullestMonth),
      YearScene.card => 1,
      // Fills as the weight adds up.
      YearScene.volume => before +
          (after - before) * filmSpan(s, 1.0, lands + .3, Curves.easeInOut),
      _ => before + (after - before) * filmSpan(s, lands, lands + .8),
    };
  }

  DripPose _pose(int index, double s) {
    final scene = script.scenes[index];
    final end = scene.seconds;
    final beat = math.sin(t * math.pi * 1.7);
    final bob = -.022 * beat.abs();
    double up(double v) => (v + 1) / 2;
    final off = 1 - filmSpan(s, end - .5, end, Curves.easeInOut);
    if (scene == YearScene.year) {
      // Cheering from the very first frame, which is the thumbnail.
      final wave = .1 * math.sin(t * 6);
      return DripPose.lerp(
          DripPose.rest,
          DripPose(
              leftArm: 1 + wave,
              rightArm: 1 - wave,
              lids: 1,
              lean: .05 * beat,
              dy: bob),
          off);
    }
    final on = filmSpan(s, .7, 1.4, Curves.easeInOut) * off;

    final act = switch (scene) {
      YearScene.muscles => DripPose(
          leftArm: .25 + .8 * up(beat),
          rightArm: .25 + .8 * up(-beat),
          lean: .06 * beat),
      YearScene.volume => DripPose(
          leftArm: 1.12 + .02 * math.sin(t * 9),
          rightArm: 1.12 - .02 * math.sin(t * 9),
          mood: .35,
          lean: .02 * beat),
      _ => DripPose(
          leftArm: .15 + .6 * up(beat),
          rightArm: .15 + .6 * up(-beat),
          leftFoot: .035 * math.max(0, beat),
          rightFoot: .035 * math.max(0, -beat),
          lean: .07 * beat,
          dy: bob),
    };
    var pose = DripPose.lerp(DripPose.rest, act, on);
    if (scene == YearScene.sessions) {
      // A long one wears Drip out, until the water comes.
      pose = DripPose.lerp(
          pose, _spent, filmSpan(s, 1.8, 3.0, Curves.easeInOut) * off);
    }

    // Joy when the water arrives.
    final party = filmSpan(s - _lands(scene), 0, .5, Curves.easeInOut) * off;
    final wave = .1 * math.sin(t * 8.5);
    pose = DripPose.lerp(
        pose,
        scene == YearScene.volume
            ? const DripPose(leftArm: 1.12, rightArm: 1.12, lids: 1)
            : DripPose(
                leftArm: .95 + wave,
                rightArm: .95 - wave,
                lids: 1,
                lean: .06 * beat,
                dy: bob * 1.3),
        party);

    // A blink now and then.
    final blink = (t % 3.3) - 2.6;
    final winking =
        blink > 0 && blink < .2 ? math.sin(blink / .2 * math.pi) : 0.0;
    // Eyes shut quickly on the way to a cheer: half shut looks sleepy, which
    // is only right at the end of the longest workout.
    final resting = scene == YearScene.sessions && s < _lands(scene);
    final joy =
        resting ? pose.lids : filmSpan(pose.lids, .35, .65, Curves.easeInOut);
    return DripPose(
        leftArm: pose.leftArm,
        rightArm: pose.rightArm,
        leftFoot: pose.leftFoot,
        rightFoot: pose.rightFoot,
        lean: pose.lean,
        dx: pose.dx,
        dy: pose.dy,
        mood: pose.mood,
        lids: math.max(winking, joy));
  }

  /// Worn out, and pleased about it.
  static const _spent =
      DripPose(leftArm: .1, rightArm: .1, mood: .3, lids: .5, lean: .09);

  /// Drip rides on top of every page and the moves between them.
  List<Widget> _drip(int index, double s) {
    final scene = script.scenes[index];
    final to = _spot(scene, s);
    final from = index == 0
        ? to
        : _spot(script.scenes[index - 1], script.scenes[index - 1].seconds);
    final move = index == 0
        ? 1.0
        : filmSpan(s, 0, FilmTimeline.fade, Curves.easeInOutCubic);
    final size = from.size + (to.size - from.size) * move;

    final lands = _lands(scene);
    final since = s - lands;
    final entered = index == 0
        ? _level(0, s)
        : _level(index - 1, script.scenes[index - 1].seconds);
    final level = _level(index, s);

    final bell = script.dumbbellScene;
    final isBell = index == bell;
    final double? dumbbell = index > bell && bell >= 0
        ? 1
        : isBell && since >= -.5
            ? filmSpan(since, -.5, 0, Curves.linear)
            : null;

    final squash = since < 0
        ? 0.0
        : math.sin((since / .22).clamp(0.0, 1.0) * math.pi) * .05;
    // Under the bar Drip stands firm; everywhere else a little hop.
    final hop = since < .1 || scene == YearScene.volume
        ? 0.0
        : math.sin(((since - .1) / .45).clamp(0.0, 1.0) * math.pi) * .06;
    final center = Offset.lerp(from.center, to.center, move)! -
        Offset(0, size * (hop + .01 * math.sin(t * 2.2)));
    final corner = center - Offset(size / 2, size / 2);
    final pose = _pose(index, s);
    final tip = corner + DripFill.tipFor(pose).scale(size, size);
    final source = _source(scene);
    final pour = source == null || isBell ? -1.0 : since / _flight + 1;
    final splashes = source != null && since > 0 && since < .8;

    return [
      Positioned(
        left: corner.dx,
        top: corner.dy,
        child: ExcludeSemantics(
          child: Transform.scale(
            alignment: Alignment.bottomCenter,
            scaleX: 1 + squash,
            scaleY: 1 - squash,
            child: DripFill(
                size: size,
                // As the first page's Drip grows, its water spreads out.
                level: entered + (level - entered) * move,
                t: t,
                slosh: 1 + (since < 0 ? 0 : 3 * math.exp(-since * 3.2)),
                dumbbell: dumbbell,
                pose: pose),
          ),
        ),
      ),
      if (pour > 0 && pour < 1)
        Positioned.fill(
            child: CustomPaint(
                painter: FilmDroplet(source!, tip, pour, _accent(scene)))),
      if (splashes)
        Positioned.fill(
            child:
                CustomPaint(painter: FilmSplash(tip, since / .8, size * .38))),
    ];
  }

  // ---- Shared pieces ----

  static Widget _at(double left, double top, Widget child,
          {double width = 312}) =>
      Positioned(
          left: left,
          top: top,
          width: width,
          child: Align(alignment: Alignment.topLeft, child: child));

  /// Shrinks long words to fit instead of cutting them off.
  static Widget _fit(Widget child) => FittedBox(
      fit: BoxFit.scaleDown, alignment: Alignment.topLeft, child: child);

  static Widget _text(String text,
          {double size = 15.5,
          FontWeight weight = FontWeight.w500,
          Color color = AppColors.ink}) =>
      Text(text,
          style: TextStyle(
              fontSize: size, height: 1.2, fontWeight: weight, color: color));

  /// A page's biggest number with its unit beside it.
  static Widget _figure(String value, String unit,
          {double size = 84,
          double unitSize = 26,
          double gap = 10,
          Color color = AppColors.ink}) =>
      _fit(Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(value, style: yearBigStyle(size, color)),
            SizedBox(width: gap),
            Text(unit, style: yearBigStyle(unitSize, AppColors.ink)),
          ]));

  static Widget _card(double width, double height, Color color, Widget child,
          {double radius = 26, double padding = 18}) =>
      Container(
          width: width,
          height: height,
          padding: EdgeInsets.symmetric(horizontal: padding),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(radius)),
          child: child);

  static Widget _tinted(String text, (Color, Color) tint) =>
      _pill(text, tint.$1, ink: tint.$2);

  static Widget _pill(String text, Color color, {Color ink = AppColors.ink}) =>
      Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(99)),
          child: _text(text, size: 14, color: ink));

  static List<Widget> _title(double s, String label, String title,
          {double size = 44, double height = 104, double width = 312}) =>
      [
        _at(24, 66, filmRise(s, 0, filmLabel(label)), width: width),
        _at(
            24,
            87,
            filmRise(
                s,
                .12,
                SizedBox(
                    height: height,
                    width: width,
                    child: _fit(Text(title,
                        style: yearBigStyle(size, AppColors.ink))))),
            width: width),
      ];

  Widget _clip(String? media, double s, double size) {
    final clip = clips[media];
    return clip == null
        ? Icon(Icons.fitness_center_rounded,
            size: size * .5, color: AppColors.ink)
        : RawImage(
            image: clip.frameAt(math.max(0, s)),
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium);
  }

  // ---- Pages ----

  String? get _timeLine {
    final total = wrap.totalSeconds, average = wrap.averageSeconds;
    if (total == null || average == null || total < 60) return null;
    final minutes = (total / 60).round();
    final all = minutes < 60
        ? '$minutes ${minutes == 1 ? 'minute' : 'minutes'}.'
        : '${_number.format((minutes / 60).round())} ${(minutes / 60).round() == 1 ? 'hour' : 'hours'}.';
    final each = average / 60;
    if (each < 5) return all;
    if (each < 52) {
      return '$all About ${(each / 5).round() * 5} minutes each time.';
    }
    final halves = (each / 30).round();
    return halves <= 2
        ? '$all About an hour each time.'
        : '$all About ${halves ~/ 2}${halves.isOdd ? '½' : ''} hours each time.';
  }

  /// What to call someone: their first name, or null when there isn't one
  /// that reads like a name.
  static String? firstName(String? displayName) {
    final first = displayName?.trim().split(RegExp(r'\s+')).first ?? '';
    return first.isEmpty || first.contains('@') ? null : first;
  }

  /// Complete from the very first frame, which is the video's thumbnail; the
  /// little Drips then hop one after another, month by month.
  List<Widget> _year() {
    final name = firstName(displayName);
    final started = wrap.started;
    final months = wrap.monthCount;
    // One month has nothing to be bigger than.
    final biggest = months > 1 ? wrap.biggestMonth : null;
    final trained = wrap.months.where((n) => n > 0).length;
    // The hours have their own page, when there are enough of them.
    final line = wrap.showsGymTime && wrap.sets > 0 && wrap.reps > 0
        ? '${_number.format(wrap.sets)} ${wrap.sets == 1 ? 'set' : 'sets'}. '
            '${_number.format(wrap.reps)} ${wrap.reps == 1 ? 'rep' : 'reps'}.'
        : _timeLine;
    return [
      // Each line shrinks by itself, so a long name leaves the rest alone.
      _at(
          24,
          64,
          SizedBox(
              height: 40,
              child: _fit(Text(name == null ? 'This is' : '$name,',
                  style: yearBigStyle(39, AppColors.ink))))),
      _at(
          24,
          103,
          _fit(Text(
              '${name == null ? 'your' : 'this is your'} ${wrap.year}'
              '${started == null ? '.' : ''}',
              style: yearBigStyle(39, AppColors.ink)))),
      if (started != null)
        _at(
            24,
            142,
            _fit(Text('since ${DateFormat('MMMM').format(started)}.',
                style: yearBigStyle(39, AppColors.ink)))),
      _at(
          24,
          started == null ? 150 : 189,
          _figure(_number.format(wrap.workouts),
              wrap.workouts == 1 ? 'workout' : 'workouts',
              size: 52, unitSize: 24, gap: 8, color: _deep)),
      if (biggest != null)
        Positioned(
            left: _cell(biggest).at.dx - 3,
            top: _cell(biggest).at.dy - 2,
            child: filmCircle(_cell(biggest).size + 5, YearColors.lime.$1)),
      for (var month = wrap.firstMonth; month < 12; month++) ...[
        if (month != wrap.fullestMonth)
          Positioned(
              left: _cell(month).at.dx,
              top: _cell(month).at.dy,
              child: ExcludeSemantics(child: _month(month))),
        Positioned(
          left: _cell(month).at.dx,
          top: _cell(month).at.dy + _cell(month).size - 2,
          width: _cell(month).size,
          child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: '${YearlyWrapCard.monthNames[month]} ',
                    style: const TextStyle(color: _muted)),
                TextSpan(
                    text: '${wrap.months[month]}',
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: wrap.months[month] == 0 ? _muted : null)),
              ]),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5)),
        ),
      ],
      _at(
          24,
          546,
          _pill(
              biggest != null
                  ? '${DateFormat('MMMM').format(DateTime(wrap.year, biggest + 1))} was your biggest'
                  : started != null && months == 1
                      ? 'It all began on ${DateFormat('MMMM d').format(started)}'
                      : trained == months
                          ? 'You trained in every month'
                          : 'You trained in $trained of $months months',
              _lime)),
      if (line != null) _at(24, 594, _fit(_text(line))),
    ];
  }

  Widget _month(int month) {
    if (wrap.months[month] == 0) {
      return DripFill(
          size: _cell(month).size, level: 0, pose: YearlyWrapCard.dozing);
    }
    // A slow wave across the year.
    final since = t - .5 - month * .24;
    final hop = since <= 0 || since >= 1 ? 0.0 : math.sin(since * math.pi);
    final side = month.isEven ? 1 : -1;
    return DripFill(
        size: _cell(month).size,
        level: wrap.monthLevel(month),
        t: t + month * 1.7,
        slosh: 1 + hop,
        pose: DripPose(
            leftArm: (month.isEven ? .4 : 0) + .7 * hop,
            rightArm: (month % 3 == 0 ? .5 : 0) + .7 * hop,
            lean: .045 * side * math.cos(t * 1.6),
            lids: hop,
            dy: -.07 * hop));
  }

  List<Widget> _streak(double s) {
    final every = wrap.everyWeek;
    final lit = filmSpan(s, .6, 3.4, Curves.easeInOut);
    return [
      ..._title(s, 'Weekly streak',
          every ? 'Every.\nSingle. Week.' : 'You kept\nthe fire going.',
          size: 42, height: 86),
      Positioned(
          left: 0,
          top: 184,
          child: CustomPaint(
              size: const Size(360, 310),
              painter:
                  _Flames(weeks: wrap.weeks, lit: wrap.weekStreak, p: lit))),
      _at(
          24,
          508,
          Text('${(wrap.weekStreak * lit).round()}',
              style: yearBigStyle(86, _coral))),
      _at(
          24,
          598,
          filmRise(
              s,
              2.6,
              _text(every
                  ? wrap.started == null
                      ? 'weeks in a row. Not one missed.'
                      : 'weeks in a row, since day one.'
                  : 'weeks in a row. Your longest run.'))),
    ];
  }

  /// How far along the trip to the Moon and back Drip is by [s] seconds.
  double _tripAt(double s) =>
      _Trip.after(wrap.totalSeconds! / 3600) *
      filmSpan(s, .8, 3.6, Curves.easeInOut);

  /// "1h 32m", "2h" or "14 min".
  static String _length(num seconds) {
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60}h${minutes % 60 == 0 ? '' : ' ${minutes % 60}m'}';
  }

  /// The year's hours next to Apollo 11, which reached the Moon after 76
  /// hours, walked on it at 109, set off home at 135 and landed at 195.
  static (String, String) _tripWords(double hours) => switch (hours) {
        >= 196 => (
            'Enough to fly to the Moon.',
            'And back. With time to spare.'
          ),
        >= 136 => ('Enough to fly to the Moon.', 'And be on the way home.'),
        >= 110 => ('Enough to fly to the Moon.', 'And take a walk on it.'),
        >= 76 => ('Enough to fly to the Moon.', 'That’s how far you went.'),
        _ => (
            '${(hours / 76 * 100).floor()}% of the way to the Moon.',
            'Next year, touchdown.'
          ),
      };

  List<Widget> _gym(double s) {
    final hours = wrap.totalSeconds! / 3600;
    final up = filmSpan(s, .2, 2.6, Curves.easeOutQuart);
    final (first, second) = _tripWords(hours);
    return [
      Positioned.fill(
          child: CustomPaint(painter: _Trip(_tripAt(s + _settle), t))),
      _at(24, 66, filmRise(s, 0, filmLabel('Time in the gym'))),
      _at(
          24,
          86,
          _figure(_number.format((hours * up).round()), 'hours',
              size: 88, unitSize: 30)),
      _at(24, 180, filmRise(s, .8, _fit(_text(first, size: 20)))),
      _at(24, 206,
          filmRise(s, 1.3, _fit(_text(second, size: 20, color: _deep)))),
      Positioned(
          left: 24,
          top: 554,
          child: filmRise(
              s,
              2.4,
              _card(
                  312,
                  66,
                  YearColors.lime.$1,
                  Row(children: [
                    Expanded(
                        child: _fit(Text(_length(wrap.averageSeconds!),
                            style: yearBigStyle(31, YearColors.lime.$2)))),
                    const SizedBox(width: 10),
                    _text('average workout.\nAll in, every time.',
                        size: 14, color: YearColors.lime.$2),
                  ])))),
    ];
  }

  /// Lavender dark enough to read on the pale pages.
  static const _deep = YearColors.deep;

  // The longest workout's bar, which Drip rides up.
  static const _barsFloor = 596.0;
  static double _longBar(double s) =>
      130 + 100 * filmSpan(s, .6, 2.9, Curves.easeInOut);

  List<Widget> _sessions(double s) {
    final (:longest, :shortest) = wrap.sessions!;
    final p = filmSpan(s, .6, 2.9, Curves.easeInOut);
    final times = longest.seconds ~/ shortest.seconds;
    final trained = switch (longest.parts) {
      [final a, final b] => ' ${a.label} and ${b.label.toLowerCase()}.',
      [final a] => ' ${a.label}.',
      _ => '',
    };
    return [
      ..._title(
          s,
          'Longest and shortest',
          longest.seconds >= 2 * 3600
              ? 'You refused\nto leave.'
              : longest.seconds >= 3600
                  ? 'You went\nthe distance.'
                  : 'You gave it\neverything.',
          size: 45,
          height: 92),
      _at(
          24,
          186,
          filmRise(
              s,
              .3,
              _fit(_text(
                  '${DateFormat('EEEE, MMMM d').format(longest.day)}.$trained',
                  size: 16)))),
      Positioned(
        left: 24,
        top: _barsFloor - _longBar(s),
        child: Container(
          width: 196,
          height: _longBar(s),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(34),
              gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFFF9C96),
                    Color(0xFFDB79B8),
                    Color(0xFF8262E4)
                  ])),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _text('Longest', size: 14, color: Colors.white),
                const SizedBox(height: 2),
                SizedBox(
                    height: 42,
                    child: _fit(Text(
                        _length(shortest.seconds +
                            (longest.seconds - shortest.seconds) * p),
                        style: yearBigStyle(42, Colors.white)))),
                const SizedBox(height: 2),
                _fit(_text(
                    times >= 2
                        ? '$times times your shortest'
                        : '${_length(longest.seconds - shortest.seconds)} longer than your shortest',
                    size: 13,
                    color: Colors.white)),
              ]),
        ),
      ),
      Positioned(
        left: 232,
        top: 500,
        child: filmRise(
            s,
            .5,
            Container(
              width: 104,
              height: 96,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(28)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _text('Shortest', size: 13, color: YearColors.lavender.$2),
                    const SizedBox(height: 3),
                    _fit(Text(_length(shortest.seconds),
                        style: yearBigStyle(25, YearColors.lavender.$2))),
                  ]),
            )),
      ),
      // The short one has energy to spare.
      Positioned(
          left: 242,
          top: 421,
          child: ExcludeSemantics(
              child: filmRise(
                  s,
                  .5,
                  DripFill(
                      size: 84,
                      level: .22,
                      t: t + 2,
                      slosh: 1,
                      pose: DripPose(
                          leftArm: .7 + .3 * math.sin(t * 4),
                          rightArm: .7 - .3 * math.sin(t * 4),
                          lean: .05 * math.sin(t * 2.6)))))),
      Positioned(
          left: 224,
          top: 604,
          width: 120,
          child: filmRise(
              s, 3.0, Center(child: _text('Still counts.', size: 13.5)))),
    ];
  }

  static String _clock(int hour) =>
      '${(hour + 11) % 12 + 1} ${hour < 12 ? 'AM' : 'PM'}';

  static String _halfPast(int hour) => _clock(hour).replaceFirst(' ', ':30 ');

  /// The sky's colour, the sun's (or moon's) and a line for the time of day.
  static (Color, Color, String) _sky(int hour) => switch (hour) {
        >= 3 && < 8 => (
            const Color(0xFFDCD2FB),
            const Color(0xFFFFB07A),
            'First you. Then the rest of the world.'
          ),
        >= 8 && < 11 => (
            const Color(0xFFD9E8FF),
            const Color(0xFFFFC56B),
            'Morning, handled.'
          ),
        >= 11 && < 14 => (
            const Color(0xFFD3E8FF),
            const Color(0xFFFFD75E),
            'Lunch could wait.'
          ),
        >= 14 && < 17 => (
            const Color(0xFFDDE6FF),
            const Color(0xFFFFC56B),
            'The afternoon was all yours.'
          ),
        >= 17 && < 21 => (
            const Color(0xFFE3CFF8),
            const Color(0xFFFF9B7D),
            'The day was done. You weren’t.'
          ),
        _ => (
            const Color(0xFFCBBDF6),
            const Color(0xFFFFFFFF),
            'The night shift was yours.'
          ),
      };

  static const _dayNames = [
    'Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', //
    'Fridays', 'Saturdays', 'Sundays'
  ];

  List<Widget> _hour(double s) {
    final hour = wrap.powerHour!, day = wrap.powerDay;
    final (sky, sun, line) = _sky(hour);
    final most = wrap.hours[hour], busiest = wrap.weekdays.reduce(math.max);
    final rise = 46 * (1 - filmSpan(s, .2, 2.4, Curves.easeInOut));
    return [
      Positioned.fill(
          child: DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [
            0,
            .5,
            .74
          ],
                      colors: [
            sky,
            Color.lerp(sun, Colors.white, .62)!,
            const Color(0xFFFBF8FF)
          ])))),
      for (final (size, alpha) in const [(248.0, .38), (180.0, .55)])
        Positioned(
            left: 180 - size / 2,
            top: 330 - size / 2 + rise,
            child: filmCircle(size, sun.withValues(alpha: alpha))),
      _at(24, 66, filmRise(s, 0, filmLabel('Your power hour'))),
      _at(
          24,
          86,
          filmRise(
              s,
              .12,
              _fit(Text(
                  switch (wrap.powerHalf) {
                    0 => '${_clock(hour).split(' ').first}–${_halfPast(hour)}',
                    1 => '${_halfPast(hour).split(' ').first}–'
                        '${_clock((hour + 1) % 24)}',
                    _ => _clock(hour),
                  },
                  style: yearBigStyle(84, AppColors.ink))))),
      _at(24, 174, filmRise(s, .5, _fit(_text(line, size: 17)))),
      for (var i = 0; i < 24; i++)
        Builder(builder: (_) {
          final grow =
              filmSpan(s, .7 + i * .05, 1.7 + i * .05, Curves.easeInOut);
          final height = 6 + 82 * wrap.hours[i] / most * grow;
          return Positioned(
              left: 24 + i * 13.1,
              top: 478 - height,
              child: Container(
                  width: 9.5,
                  height: height,
                  decoration: BoxDecoration(
                      color: i == hour
                          ? _coral
                          : _lavender.withValues(
                              alpha: wrap.hours[i] == 0 ? .28 : .8),
                      borderRadius: BorderRadius.circular(9))));
        }),
      for (final h in const [0, 6, 12, 18])
        Positioned(
            left: 24 + h * 13.1 - (h == 0 ? 0 : 14),
            top: 484,
            child: _text(_clock(h),
                size: 12,
                weight: h == hour ? FontWeight.w600 : FontWeight.w500,
                color: h == hour ? AppColors.ink : _muted)),
      Positioned(
        left: 24,
        top: 512,
        child: filmRise(
            s,
            1.9,
            Container(
              width: 312,
              height: 106,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .8),
                  borderRadius: BorderRadius.circular(26)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fit(_text(day == null
                        ? 'Any day was a good day to train.'
                        : '${_dayNames[day]} never stood a chance.')),
                    const Spacer(),
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final (i, count) in wrap.weekdays.indexed)
                            Column(children: [
                              Container(
                                  width: 34,
                                  height: 28,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      color: i == day
                                          ? _lime
                                          : Color.lerp(
                                              const Color(0xFFF6F3FE),
                                              YearColors.lavender.$1,
                                              count / busiest),
                                      borderRadius: BorderRadius.circular(11)),
                                  child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: _text('$count', size: 13.5))),
                              const SizedBox(height: 3),
                              _text('MTWTFSS'[i],
                                  size: 11.5,
                                  weight: FontWeight.w500,
                                  color: i == day ? AppColors.ink : _muted),
                            ]),
                        ]),
                  ]),
            )),
      ),
    ];
  }

  List<Widget> _road(double s) {
    final breaks = wrap.breaks, run = wrap.bestRun;
    final perWeek = wrap.workoutsPerWeek;
    final p = filmSpan(s, .5, 3.3, Curves.easeInOut);
    Widget count(
            double left, int value, String words, Color color, double at) =>
        Positioned(
            left: left,
            top: 508,
            child: filmRise(
                s,
                at,
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$value', style: yearBigStyle(66, color)),
                  const SizedBox(height: 5),
                  _text(words, size: 14),
                ])));
    return [
      ..._title(
          s,
          'Streaks and breaks',
          wrap.endedTraining
              ? 'Every break,\nyou came back.'
              : 'You know how\nto come back.',
          size: 42,
          height: 86),
      _at(
          24,
          180,
          filmRise(
              s,
              .4,
              SizedBox(
                width: 312,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _text(
                      '${breaks == 1 ? '1 comeback.' : '$breaks comebacks.'}'
                      '${perWeek == null ? '' : ' An average of $perWeek workouts a week.'}',
                      size: 17,
                      color: YearColors.coral.$2),
                ),
              ))),
      Positioned(
          left: 0,
          top: 210,
          child: CustomPaint(
              size: const Size(360, 280),
              painter: _Road(wrap.trainedWeeks, run.from, run.weeks, p))),
      count(24, run.weeks, 'weeks on fire.\nBest streak.', _coral, 2.0),
      count(
          132,
          wrap.longestBreak,
          '${wrap.longestBreak == 1 ? 'day' : 'days'} off.\nLongest break.',
          _deep,
          2.4),
    ];
  }

  int get _dailySteps => (wrap.stepsPerDay ?? 0).round();

  /// With little to list, the cardio page's picture and boxes move down so
  /// the bottom isn't left empty.
  double get _cardioDrop {
    final km = wrap.movedKm != null, steps = _dailySteps > 0;
    final listed = (km && steps ? 88 : 0) +
        (steps || (km && wrap.cardioSeconds >= 600) ? 62 : 0) +
        (wrap.aheadOf != null ? 82 : 0);
    return (224 - listed).clamp(0, 224) * .4;
  }

  List<Widget> _cardio(double s) {
    final km = wrap.movedKm;
    final up = filmSpan(s, .4, 2.4, Curves.easeOutQuart);
    final perDay = _dailySteps, drop = _cardioDrop;
    final steps = wrap.steps ?? 0;
    final minutes = wrap.cardioSeconds ~/ 60;
    final (time, timeUnit) = minutes < 120
        ? (minutes, minutes == 1 ? 'minute' : 'minutes')
        : ((minutes / 60).round(), 'hours');
    final marathons = (km ?? 0) / 42.195;
    final (String, String, String) head;
    if (km != null) {
      final distance = miles ? km / 1.609344 : km;
      head = (
        distance < 10
            ? (distance * up).toStringAsFixed(1)
            : _number.format((distance * up).round()),
        miles ? 'miles' : 'km',
        marathons >= 2
            ? '${_number.format(marathons.floor())} marathons. And you kept going.'
            : marathons >= 1
                ? 'A full marathon. And then some.'
                : marathons >= .5
                    ? 'Past the half marathon mark.'
                    : 'Every one of them counted.'
      );
    } else if (perDay > 0) {
      head = (
        _number.format((perDay * up).round()),
        'steps',
        'a day, on average.'
      );
    } else {
      head = ('${(time * up).round()}', timeUnit, 'Heart up. Head clear.');
    }
    // The steps are the highlight; whatever isn't there closes up.
    final small = [
      if (minutes >= 10 && (km != null || perDay > 0))
        ('$time', '$timeUnit of cardio'),
      if (steps > 0 && perDay > 0) (compactSteps(steps), 'total steps'),
    ];
    final ahead = wrap.aheadOf;
    var top = 396.0 + drop;
    Widget row(double height, double at, Widget child) {
      final placed =
          Positioned(left: 24, top: top, child: filmRise(s, at, child));
      top += height + 8;
      return placed;
    }

    return [
      _at(24, 66,
          filmRise(s, 0, filmLabel(minutes >= 10 ? 'Cardio' : 'On the move'))),
      _at(24, 86, _figure(head.$1, head.$2, unitSize: 29)),
      _at(24, 178, filmRise(s, .5, _fit(_text(head.$3, size: 17)))),
      Positioned(
        left: 24,
        top: 212 + drop,
        child: filmRise(
            s,
            .3,
            Container(
                width: 172,
                height: 172,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(34)),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      clips[wrap.topCardio?.media] == null
                          ? Icon(
                              minutes >= 10
                                  ? Icons.directions_run_rounded
                                  : Icons.directions_walk_rounded,
                              size: 92,
                              color: _lavender)
                          // Slowed a little, so the movement can be taken in.
                          : _clip(wrap.topCardio!.media, s * .8, 122),
                      if (wrap.topCardio case final top?)
                        Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                            child: Text(top.name,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.1,
                                    fontWeight: FontWeight.w600))),
                    ]))),
      ),
      if (km != null && perDay > 0)
        row(
            80,
            1.0,
            _card(
                312,
                80,
                YearColors.lavender.$1,
                Row(children: [
                  Expanded(
                      child: _fit(Text(_number.format((perDay * up).round()),
                          style: yearBigStyle(42, YearColors.lavender.$2)))),
                  const SizedBox(width: 10),
                  _text('steps a day,\non average',
                      size: 15, color: YearColors.lavender.$2),
                ]))),
      if (small.isNotEmpty)
        row(
            54,
            1.5,
            Row(children: [
              for (final (i, (value, words)) in small.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                _card(
                    small.length == 1 ? 312 : 152,
                    54,
                    (i == 0 ? YearColors.coral : YearColors.pink).$1,
                    _fit(Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(value,
                              style: yearBigStyle(
                                  22,
                                  (i == 0 ? YearColors.coral : YearColors.pink)
                                      .$2)),
                          const SizedBox(width: 6),
                          _text(words,
                              size: 12.5,
                              weight: FontWeight.w500,
                              color:
                                  (i == 0 ? YearColors.coral : YearColors.pink)
                                      .$2),
                        ])),
                    radius: 22,
                    padding: 14),
              ],
            ])),
      if (ahead != null)
        row(
            74,
            2.6,
            _card(
                312,
                74,
                YearColors.lime.$1,
                Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fit(Text('Ahead of $ahead% of US adults',
                          style: yearBigStyle(22, YearColors.lime.$2))),
                      const SizedBox(height: 5),
                      _text(
                          ahead > 52
                              ? 'on weekly cardio and strength goals'
                              : 'on weekly cardio goals',
                          size: 13,
                          color: YearColors.lime.$2),
                    ]))),
    ];
  }

  List<Widget> _muscles(double s) {
    final parts = wrap.parts;
    final names = [for (final p in parts.take(3)) p.part.label];
    final title = switch (names) {
      [final a] => 'All about\n${a.toLowerCase()}.',
      [final a, final b] => '$a and\n${b.toLowerCase()}.',
      [final a, final b, final c, ...] =>
        '$a, ${b.toLowerCase()}\nand ${c.toLowerCase()}.',
      _ => '',
    };
    // Each part has a colour of its own, on the figure and on its card.
    final colors = [
      for (var i = 0; i < parts.length; i++)
        YearColors.along(.25 + .75 * i / math.max(1, parts.length - 1))
    ];
    const wide = 312.0, gap = 8.0;
    // Up to three in a row, and never one card alone under three.
    final first = parts.length == 4 ? 2 : math.min(3, parts.length);
    Widget card(int i) {
      final below = i >= first;
      final inRow = below ? parts.length - first : first;
      final width = (wide - gap * (inRow - 1)) / inRow;
      final ink = Color.lerp(colors[i], const Color(0xFF2A1452), .38)!;
      final (:part, :sets) = parts[i];
      return Positioned(
          left: 24 + (below ? i - first : i) * (width + gap),
          top: below ? 588 : (parts.length > first ? 546 : 562),
          child: filmPop(
              s,
              .9 + i * .3,
              _card(
                  width,
                  36,
                  Color.lerp(colors[i], Colors.white, .8)!,
                  Center(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(children: [
                            _text(part.label, size: 13, color: ink),
                            const SizedBox(width: 5),
                            _text(
                                parts.length > 1
                                    ? _number.format(sets)
                                    : '${_number.format(sets)} ${sets == 1 ? 'set' : 'sets'}',
                                size: 13,
                                weight: FontWeight.w600,
                                color: ink),
                          ]))),
                  radius: 18,
                  padding: 9)));
    }

    return [
      ..._title(s, 'Where the work went', title, height: 90),
      _at(
          24,
          186,
          filmRise(
              s,
              .3,
              _text(
                  parts.length == 1
                      ? 'This did the heavy lifting.'
                      : 'Here are your sets, area by area.',
                  size: 16,
                  color: _muted))),
      Positioned(
        left: 0,
        top: 216,
        child: BodyMap(colors: {
          for (final (i, p) in parts.indexed)
            // The most trained stand out; the rest get softer in turn.
            p.part: Color.lerp(
                BodyMap.pale,
                Color.lerp(colors[i], Colors.white,
                    .5 * i / math.max(1, parts.length - 1))!,
                filmSpan(s, .5 + i * .3, 1.7 + i * .3, Curves.easeInOut))!,
        }),
      ),
      for (final (x, label) in const [(96.0, 'Front'), (264.0, 'Back')])
        Positioned(
            left: x - 40,
            top: 527,
            width: 80,
            child: Center(child: _text(label, size: 12, color: _muted))),
      for (var i = 0; i < parts.length; i++) card(i),
    ];
  }

  // The race: each bar grows at the same speed and stops at its own count.
  static const _barWidth = 74.0, _barStep = 81.0, _barsBottom = 548.0;
  static const _tallest = 244.0, _shortest = 124.0;

  double _barLeft(int i) =>
      (size.width - (wrap.exercises.length * _barStep - 7)) / 2 + i * _barStep;

  double _barTarget(int i) => math.max(
      _shortest, _tallest * wrap.exercises[i].sets / wrap.exercises.first.sets);

  double _barHeight(int i, double s) =>
      math.min(_barTarget(i), _shortest + (_tallest - _shortest) * _raceAt(s));

  static double _raceAt(double s) => filmSpan(s, .6, 3.1, Curves.easeInOut);

  List<Widget> _race(double s) {
    final all = wrap.exercises;
    final lead = all[0].sets - all[1].sets;
    return [
      ..._title(
          s,
          'The exercise race',
          lead == 0
              ? 'Too close\nto call.'
              : '${_short(all[0].name)}\nwon the year.',
          height: 90),
      for (final (i, exercise) in all.indexed) ...[
        Positioned(
          left: _barLeft(i),
          top: _barsBottom - _barHeight(i, s),
          child: Container(
            width: _barWidth,
            height: _barHeight(i, s),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_barWidth / 2),
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: i == 0 || exercise.sets == all[0].sets
                        ? const [Color(0xFFEAFA8C), _lime]
                        : const [
                            [Color(0xFFDDD2FC), _lavender],
                            [Color(0xFFF3CDEE), Color(0xFFD590DB)],
                            [Color(0xFFFFD6D1), Color(0xFFFF9C98)],
                          ][(i - 1) % 3])),
          ),
        ),
        Positioned(
          left: _barLeft(i) + 4,
          top: _barsBottom - _barHeight(i, s) + 4,
          child: Container(
              width: 66,
              height: 66,
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: ClipOval(child: _clip(exercise.media, s, 54))),
        ),
        Positioned(
          left: _barLeft(i) + 4,
          top: _barsBottom - 50,
          width: _barWidth - 8,
          height: 40,
          child: Opacity(
            opacity: filmSpan(s, 1.0, 1.5),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(children: [
                Text(
                    // One shared count: each stops at its own total.
                    '${math.min(exercise.sets, (all[0].sets * _raceAt(s)).round())}',
                    style: yearBigStyle(i == 0 ? 32 : 27, AppColors.ink)),
                _text(exercise.sets == 1 ? 'set' : 'sets',
                    size: 12, weight: FontWeight.w500),
              ]),
            ),
          ),
        ),
        Positioned(
          left: _barLeft(i) - 2,
          top: _barsBottom + 8,
          width: _barWidth + 4,
          child: Text(exercise.name,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 12, height: 1.2, fontWeight: FontWeight.w500)),
        ),
      ],
      if (lead > 0)
        Positioned(
            right: 24,
            top: 236,
            child: filmPop(
                s,
                3.2,
                _tinted('$lead ${lead == 1 ? 'set' : 'sets'} clear of second',
                    YearColors.lime))),
    ];
  }

  /// Long names break over two lines, near the middle.
  static String _short(String name) {
    if (name.length <= 18) return name;
    final middle = name.length ~/ 2;
    var best = -1;
    for (var i = 0; i < name.length; i++) {
      if (name[i] == ' ' && (i - middle).abs() < (best - middle).abs()) {
        best = i;
      }
    }
    return best < 0 ? name : name.replaceRange(best, best + 1, '\n');
  }

  double _shown(double kg) => kg * (weightUnit == 'lb' ? lbPerKg : 1);

  static String _weight(double value) =>
      value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

  List<Widget> _jumps(double s) {
    final jumps = wrap.jumps;
    final heaviest = jumps.map((j) => j.toKg).reduce(math.max);
    return [
      ..._title(s, jumps.length == 1 ? 'Biggest jump' : 'Biggest jumps',
          'Look how\nfar you\ncame.',
          size: 46, height: 140, width: 188),
      for (final (i, jump) in jumps.indexed)
        Positioned(
          left: 18,
          top: 252 + i * 106,
          child:
              filmRise(s, .4 + i * .3, _jump(jump, heaviest, s, 1.2 + i * .35)),
        ),
      _at(
          24,
          252 + jumps.length * 106 + 18,
          filmRise(
              s,
              2.8,
              _text(
                  '${wrap.jumpsFromJanuary ? 'January' : 'Past'} you would be impressed.',
                  size: 16))),
    ];
  }

  Widget _jump(YearJump jump, double heaviest, double s, double from) {
    final p = filmSpan(s, from, from + 1.2, Curves.easeInOut);
    final start = _shown(jump.fromKg), end = _shown(jump.toKg);
    final now =
        p >= 1 ? _weight(end) : '${(start + (end - start) * p).round()}';
    // What's shown is what's subtracted, so the numbers always add up.
    final gain = double.parse(_weight(end)) - double.parse(_weight(start));
    Widget bar(double share, List<Color> colors) => FractionallySizedBox(
        widthFactor: share.clamp(0.0, 1.0),
        child: Container(
            height: 8,
            decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors),
                borderRadius: BorderRadius.circular(9))));
    return Container(
      width: 324,
      height: 97,
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(26)),
      child: Row(children: [
        SizedBox(
            width: 72,
            height: 72,
            child: Center(child: _clip(jump.media, s, 72))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(jump.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w500)),
                  ),
                  const SizedBox(width: 6),
                  filmPop(
                      s,
                      from + .9,
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                              color: YearColors.lime.$1,
                              borderRadius: BorderRadius.circular(99)),
                          child: _text('+${_weight(gain)} $weightUnit',
                              size: 12, color: YearColors.lime.$2))),
                ]),
                const SizedBox(height: 3),
                _fit(Row(children: [
                  Text(_weight(start), style: yearBigStyle(20, _muted)),
                  const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(Icons.arrow_forward_rounded,
                          size: 17, color: _muted)),
                  Text(now, style: yearBigStyle(28, _deep)),
                  const SizedBox(width: 4),
                  _text(weightUnit,
                      size: 12, weight: FontWeight.w500, color: _muted),
                ])),
                const SizedBox(height: 6),
                // Pale is where the year started, the colour what it added.
                Stack(children: [
                  bar((jump.fromKg + (jump.toKg - jump.fromKg) * p) / heaviest,
                      const [_lavender, Color(0xFFB45FCB), _coral]),
                  bar(jump.fromKg / heaviest,
                      [YearColors.lavender.$1, const Color(0xFFD3C5FB)]),
                ]),
              ]),
        ),
      ]),
    );
  }

  List<Widget> _volume(double s) {
    final (:thing, :count) = wrap.lifted!;
    final total = _shown(wrap.volumeKg!) * filmSpan(s, .2, 2.4);
    final stack = math.min(count, 10);
    // Rows of a pyramid, widest at the bottom: 4, 3, 2, 1.
    final rows = <int>[];
    for (var left = stack, width = _pyramidBase(stack); left > 0; width--) {
      rows.add(math.min(width, left));
      left -= rows.last;
    }
    const colors = [
      Color(0xFF7A5BE6),
      Color(0xFFB45FCB),
      Color(0xFFF2668A),
      _coral
    ];
    final icon = switch (thing) {
      LiftedThing.jet => Icons.flight_rounded,
      LiftedThing.bus => Icons.directions_bus_rounded,
      LiftedThing.car => Icons.directions_car_filled_rounded,
    };
    final rowStep = thing == LiftedThing.jet ? 37.0 : 41.0;
    var n = 0;
    return [
      _at(24, 66, filmRise(s, 0, filmLabel('You lifted'))),
      _at(
          24,
          86,
          _figure(compactNumber(total), weightUnit,
              size: 88, unitSize: 30, gap: 8, color: _coral)),
      _at(
          24,
          184,
          filmRise(
              s,
              .9,
              _fit(Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'That’s more than '),
                    TextSpan(
                        text:
                            '${_number.format(count)} ${count == 1 ? thing.one : thing.many}.',
                        style: const TextStyle(color: _coral)),
                  ]),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w500))))),
      Positioned(
        left: 0,
        top: 240,
        child: Transform.rotate(
          angle: -.03 + .025 * math.sin(t * 1.9),
          child: SizedBox(
            width: 360,
            height: 170,
            child: Stack(clipBehavior: Clip.none, children: [
              for (final (row, width) in rows.indexed)
                for (var k = 0; k < width; k++)
                  Builder(builder: (_) {
                    final at = .5 + (n++) * .2;
                    final drop = filmSpan(s, at, at + .55, Curves.easeOutCubic);
                    return Positioned(
                      left: 180 + (k - (width - 1) / 2) * 70 - 31,
                      top: 100 - row * rowStep - 34 * (1 - drop),
                      child: Opacity(
                        opacity: drop,
                        child: Transform.rotate(
                            angle: thing == LiftedThing.jet ? math.pi / 2 : 0,
                            child:
                                Icon(icon, size: 62, color: colors[row % 4])),
                      ),
                    );
                  }),
              Positioned(
                left: 22,
                top: 157,
                child: Container(
                    width: 316,
                    height: 9,
                    decoration: BoxDecoration(
                        color: _deep, borderRadius: BorderRadius.circular(9))),
              ),
            ]),
          ),
        ),
      ),
      _at(24, 598,
          filmRise(s, 2.8, _text('Every workout added up.', size: 16))),
    ];
  }

  static int _pyramidBase(int count) {
    var base = 1;
    while (base * (base + 1) / 2 < count) {
      base++;
    }
    return base;
  }
}

/// Soft glows that drift a few pixels.
class _Circles extends CustomPainter {
  final List<(Offset, double, Color)> circles;
  final double t;
  const _Circles(this.circles, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, (center, radius, color)) in circles.indexed) {
      final at = center +
          Offset(6 * math.sin(t * .5 + i * 2), 7 * math.cos(t * .4 + i));
      canvas.drawCircle(
          at,
          radius,
          Paint()
            ..shader = ui.Gradient.radial(
                at, radius, [color, color.withValues(alpha: 0)]));
    }
  }

  @override
  bool shouldRepaint(_Circles old) => old.t != t || old.circles != circles;
}

/// A flame for each week, together shaped like one big flame.
/// The [lit] weeks catch from the bottom up; the rest stay pale.
class _Flames extends CustomPainter {
  final int weeks, lit;
  final double p;
  const _Flames({required this.weeks, required this.lit, required this.p});

  static const _shape = [1, 2, 3, 3, 4, 5, 6, 7, 7, 6, 5, 4];
  static const _shift = [-14.0, -8.0, 0.0, 8.0, 10.0, 6.0, 2.0];

  /// How many flames go in each row: the whole shape for a year's weeks, and
  /// a smaller one like it for fewer.
  static List<int> _rowsFor(int weeks) {
    for (var height = 2; height < _shape.length; height++) {
      final rows = [
        for (var i = 0; i < height; i++)
          math.max(
              1,
              (_shape[(i + .5) * _shape.length ~/ height] *
                      height /
                      _shape.length)
                  .round())
      ];
      if (rows.fold(0, (a, b) => a + b) >= weeks) return rows;
    }
    return _shape;
  }

  @override
  void paint(Canvas canvas, Size size) {
    TextPainter flame(Paint paint) {
      const icon = Icons.local_fire_department_rounded;
      return TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
              text: String.fromCharCode(icon.codePoint),
              style: TextStyle(
                  fontFamily: icon.fontFamily,
                  fontSize: 29,
                  foreground: paint)))
        ..layout();
    }

    final burning = flame(Paint()
      ..shader = const RadialGradient(
              colors: [Color(0xFFFFB07A), Color(0xFFFF7A63), AppColors.coral],
              stops: [0, .5, 1])
          .createShader(
              Rect.fromCircle(center: const Offset(176, 206), radius: 185)));
    final unlit = flame(Paint()..color = const Color(0xFFF3CFCB));
    final half = Offset(burning.width / 2, burning.height / 2);

    final rows = _rowsFor(weeks);
    // A smaller shape is drawn bigger, around the same middle.
    const middle = Offset(176, 162.25);
    final grow = math.min(2.2, _shape.length / rows.length);
    canvas.save();
    canvas.translate(middle.dx, middle.dy);
    canvas.scale(grow);
    canvas.translate(-middle.dx, -middle.dy);
    // Whatever the shape has too many, 52-week years included, comes off the
    // bottom.
    var spare = rows.fold(0, (a, b) => a + b) - weeks;
    var n = 0;
    for (var row = rows.length - 1; row >= 0; row--) {
      final take = math.min(math.max(0, spare), rows[row]);
      spare -= take;
      final count = rows[row] - take;
      final lean = row * _shape.length ~/ rows.length;
      for (var k = 0; k < count; k++) {
        final at = Offset(
            176 +
                (lean < _shift.length ? _shift[lean] / grow : 0) +
                (k - (count - 1) / 2) * 30,
            middle.dy + (row - (rows.length - 1) / 2) * 25.5);
        final glow = n < lit ? (p * (lit + 3) - n).clamp(0.0, 3.0) / 3 : 0.0;
        n++;
        if (glow < 1) unlit.paint(canvas, at - half);
        if (glow <= 0) continue;
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.scale(glow);
        canvas.translate(-at.dx, -at.dy);
        burning.paint(canvas, at - half);
        canvas.restore();
      }
    }
    canvas.restore();
    burning.dispose();
    unlit.dispose();
  }

  @override
  bool shouldRepaint(_Flames old) =>
      old.p != p || old.lit != lit || old.weeks != weeks;
}

/// The year's weeks as one winding road: a flame for each trained week, a dot
/// for each one off, and the best run lit in coral. They appear in order.
class _Road extends CustomPainter {
  final List<bool> weeks;
  final int from, run;
  final double p;
  const _Road(this.weeks, this.from, this.run, this.p);

  // Fewer weeks make a shorter, wider road.
  int get _columns => weeks.length > 35
      ? 9
      : weeks.length > 20
          ? 7
          : 5;
  double get _scale => switch (_columns) { 9 => 1, 7 => 1.2, _ => 1.5 };

  Offset _spot(int week) {
    final row = week ~/ _columns, k = week % _columns;
    final side = 12 + 36 * _scale, high = 44 * _scale;
    // In the middle of the space a full year takes.
    final top = weeks.length > 45
        ? 24.0
        : 134 - (weeks.length - 1) ~/ _columns * high / 2;
    return Offset(
        side +
            (row.isEven ? k : _columns - 1 - k) *
                (360 - 2 * side) /
                (_columns - 1),
        top + row * high);
  }

  Path _way(int from, int to) {
    final path = Path()..moveTo(_spot(from).dx, _spot(from).dy);
    for (var i = from + 1; i <= to; i++) {
      final next = _spot(i);
      if (next.dy == _spot(i - 1).dy) {
        path.lineTo(next.dx, next.dy);
      } else {
        path.arcToPoint(next,
            radius: Radius.circular(22 * _scale),
            clockwise: (i ~/ _columns).isOdd);
      }
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    Paint band(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 32 * _scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    TextPainter flame(double size, Color color) {
      const icon = Icons.local_fire_department_rounded;
      return TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
              text: String.fromCharCode(icon.codePoint),
              style: TextStyle(
                  fontFamily: icon.fontFamily, fontSize: size, color: color)))
        ..layout();
    }

    canvas.drawPath(_way(0, weeks.length - 1), band(const Color(0xFFEFE8FD)));
    final head = p * (weeks.length + 3);
    // The best run's own stretch follows its flames.
    final best = ((head - from - 1) / run).clamp(0.0, 1.0);
    if (best > 0) {
      for (final metric in _way(from, from + run - 1).computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * best),
            band(YearColors.coral.$1));
      }
    }
    final lit = flame(25 * _scale, const Color(0xFFFFB3A6));
    final hot = flame(30 * _scale, AppColors.coral);
    final started = weeks.indexOf(true);
    for (final (i, trained) in weeks.indexed) {
      final show = ((head - i) / 3).clamp(0.0, 1.0);
      if (show <= 0) continue;
      final at = _spot(i);
      if (!trained) {
        // Before the first workout there was nothing to take a break from.
        canvas.drawCircle(
            at,
            (i < started ? 3 : 6) * _scale * show,
            Paint()
              ..color =
                  AppColors.lavender.withValues(alpha: i < started ? .4 : 1));
        continue;
      }
      final painter = i >= from && i < from + run ? hot : lit;
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.scale(show);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
    }
    lit.dispose();
    hot.dispose();
  }

  @override
  bool shouldRepaint(_Road old) => old.p != p || old.weeks != weeks;
}

/// The Earth, the Moon and the way there and back, flown up to [p].
class _Trip extends CustomPainter {
  final double p, t;
  const _Trip(this.p, this.t);

  static const _earth = Offset(28, 500), _moon = Offset(232, 366);
  static const _orbit = 80.0;

  static final _way = (Path()
        ..moveTo(62, 430)
        ..cubicTo(70, 350, 140, 286, _moon.dx, _moon.dy - _orbit)
        ..arcToPoint(Offset(_moon.dx, _moon.dy + _orbit),
            radius: const Radius.circular(_orbit))
        ..cubicTo(190, 446, 150, 458, 112, 478))
      .computeMetrics()
      .first;

  // Shares of the way at which the Moon is reached and left again.
  static const _arrive = .42, _leave = .78;

  /// How much of the way [hours] of flight cover, by Apollo 11's clock.
  static double after(double hours) => hours <= 76
      ? _arrive * hours / 76
      : hours <= 135
          ? _arrive + (_leave - _arrive) * (hours - 76) / 59
          : _leave + (1 - _leave) * math.min(1, (hours - 135) / 60);

  static Offset at(double p) =>
      _way.getTangentForOffset(_way.length * p.clamp(0.0, 1.0))!.position;

  @override
  void paint(Canvas canvas, Size size) {
    void world(Offset center, double radius, Color base, Color marks,
        List<(Offset, double, double)> spots) {
      final circle = Path()
        ..addOval(Rect.fromCircle(center: center, radius: radius));
      canvas.drawPath(circle, Paint()..color = base);
      canvas.save();
      canvas.clipPath(circle);
      for (final (offset, width, height) in spots) {
        canvas.drawOval(
            Rect.fromCenter(
                center: center + offset, width: width, height: height),
            Paint()..color = marks);
      }
      canvas.restore();
    }

    for (final (i, star) in const [
      Offset(40, 300), Offset(110, 262), Offset(330, 480), //
      Offset(24, 382), Offset(338, 262), Offset(216, 520)
    ].indexed) {
      canvas.drawCircle(star, 2.4 + .5 * math.sin(t * 1.3 + i * 2),
          Paint()..color = AppColors.lavender);
    }
    world(_moon, 56, Colors.white, AppColors.paleLavender, const [
      (Offset(-20, -17), 24, 24),
      (Offset(17, 19), 32, 32),
      (Offset(24, -24), 15, 15),
      (Offset(-19, 26), 15, 15),
      (Offset(2, -39), 11, 11),
    ]);
    world(_earth, 72, AppColors.lavender, AppColors.lime, const [
      (Offset(30, -34), 62, 34),
      (Offset(-6, -8), 44, 40),
      (Offset(50, 14), 40, 26),
    ]);
    // Dots ahead, a solid line behind.
    for (var d = _way.length * p + 10; d < _way.length; d += 13) {
      canvas.drawCircle(_way.getTangentForOffset(d)!.position, 2.6,
          Paint()..color = AppColors.lavender);
    }
    if (p <= 0) return;
    canvas.drawPath(
        _way.extractPath(0, _way.length * p),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = AppColors.lavender);
  }

  @override
  bool shouldRepaint(_Trip old) => old.p != p || old.t != t;
}
