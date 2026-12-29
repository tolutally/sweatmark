import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/monthly_wrap.dart';
import '../screens/monthly_wrap_screen.dart' show MonthlyWrapCard;
import '../theme/app_theme.dart';
import 'drip_fill.dart';
import 'exercise_clip.dart';
import 'muscle_icon.dart';
import 'wrap_figure.dart';

/// The scenes a month's wrap film can have. Scenes without data are left
/// out, so a quiet month makes a shorter film instead of showing zeros.
/// Every scene between the intro and the card pours into Drip.
/// The film always ends on the still wrap card.
enum WrapSceneKind {
  intro,
  days,
  time,
  volume,
  topExercise,
  record,
  cardio,
  muscles,
  card,
}

class WrapScene {
  final WrapSceneKind kind;
  final double seconds;
  const WrapScene(this.kind, this.seconds);
}

/// Which scenes play, in order, and for how long.
class WrapFilmScript {
  final List<WrapScene> scenes;
  const WrapFilmScript(this.scenes);

  /// How long one scene melts into the next. Slow and soft on purpose:
  /// quick cuts and pops read as flashing.
  static const fade = 1.0;

  /// A scene's own content waits this long, while the last one clears.
  static const settle = .45;

  factory WrapFilmScript.of(MonthlyWrap wrap) => WrapFilmScript([
        const WrapScene(WrapSceneKind.intro, 3.6),
        if (wrap.workouts > 0) const WrapScene(WrapSceneKind.days, 5.0),
        if ((wrap.totalSeconds ?? 0) >= 60)
          const WrapScene(WrapSceneKind.time, 4.4),
        // Rounds to at least 1 in kg or lb, so it never shows "0".
        if ((wrap.volumeKg ?? 0) >= 1)
          const WrapScene(WrapSceneKind.volume, 4.6),
        if (wrap.topExercise != null)
          const WrapScene(WrapSceneKind.topExercise, 5.4),
        if (wrap.records.isNotEmpty) const WrapScene(WrapSceneKind.record, 5.0),
        if (wrap.hasMovement) const WrapScene(WrapSceneKind.cardio, 5.4),
        if (wrap.topMuscles.isNotEmpty)
          const WrapScene(WrapSceneKind.muscles, 4.4),
        const WrapScene(WrapSceneKind.card, 4.0),
      ]);

  double get seconds => scenes.fold(0.0, (sum, s) => sum + s.seconds);

  /// When [index] starts, in seconds.
  double startOf(int index) =>
      scenes.take(index).fold(0.0, (sum, s) => sum + s.seconds);

  /// From here on every frame is the same still card, so export can
  /// repeat one frame instead of drawing each.
  double get stillFrom => startOf(scenes.length - 1) + fade;

  /// How long before a scene ends its droplet sets off, and its flight.
  static const pourBefore = 1.9;
  static const flight = .6;

  /// How long the water takes to rise once something lands in it.
  static const rise = .8;

  /// When the dumbbell starts falling into Drip on the PR scene, and how
  /// long it falls.
  static const dumbbellFrom = .9;
  static const dumbbellFall = .5;

  /// The scene whose pour is the dumbbell: the month's PR, or the last
  /// scene before the card when there wasn't one.
  int get dumbbellScene {
    final record = scenes.indexWhere((s) => s.kind == WrapSceneKind.record);
    return record >= 0 ? record : scenes.length - 2;
  }

  /// How full Drip is once [index]'s pour has settled, 0 to 1. Each scene
  /// pours an equal share, so every month ends full however quiet it was;
  /// the PR splashes higher when the dumbbell needs the depth.
  double levelAfter(int index) {
    final pours = scenes.length - 2;
    if (index <= 0 || pours <= 0) return 0;
    if (index >= pours) return 1;
    final at = dumbbellScene;
    final deep = math.max(at / pours, DripFill.dumbbellLevel);
    return index <= at
        ? deep * index / at
        : deep + (1 - deep) * (index - at) / (pours - at);
  }

  /// When something lands in Drip, in seconds into scene [index].
  double landsAt(int index) => scenes[index].kind == WrapSceneKind.record
      ? dumbbellFrom + dumbbellFall
      : scenes[index].seconds - pourBefore + flight;

  /// The scene playing at [t] and how far into it, in seconds.
  ({int index, double local}) at(double t) {
    var start = 0.0;
    for (var i = 0; i < scenes.length; i++) {
      final end = start + scenes[i].seconds;
      if (t < end || i == scenes.length - 1) {
        return (index: i, local: (t - start).clamp(0.0, scenes[i].seconds));
      }
      start = end;
    }
    return (index: 0, local: 0);
  }
}

/// One frame of a month's wrap film at [t] seconds, on a 360 × 640 canvas
/// (exported at 1080 × 1920). A pure function of time, so playback and
/// video export draw exactly the same frames.
///
/// Light and airy: soft brand tints, circles as the graphic language
/// (orbits, ripples, plates, bubbles), slow fades between scenes, and an
/// animated figure doing the month's go-to exercise.
class WrapFilm extends StatelessWidget {
  final MonthlyWrap wrap;
  final double t;
  final String weightUnit;
  final bool miles;
  final String? displayName;
  final WrapFilmScript script;

  /// The go-to exercise's demonstration; a drawn figure stands in without it.
  final ExerciseClip? clip;

  /// The same for the month's main cardio exercise.
  final ExerciseClip? cardioClip;

  WrapFilm({
    super.key,
    required this.wrap,
    required this.t,
    this.weightUnit = 'kg',
    this.miles = false,
    this.displayName,
    this.clip,
    this.cardioClip,
    WrapFilmScript? script,
  }) : script = script ?? WrapFilmScript.of(wrap);

  static const size = Size(360, 640);
  static const purple = AppColors.lavender;
  static const _muted = AppColors.referenceMuted;
  static final _number = NumberFormat.decimalPattern();

  /// Average car weight used for the volume comparison.
  static const carKg = 1500.0;

  static Color background(WrapSceneKind kind) => switch (kind) {
        WrapSceneKind.days || WrapSceneKind.record => const Color(0xFFFBFAFE),
        WrapSceneKind.time => const Color(0xFFF0EBFE),
        WrapSceneKind.volume || WrapSceneKind.cardio => const Color(0xFFFFF1F0),
        WrapSceneKind.topExercise => const Color(0xFFF8FBE3),
        _ => const Color(0xFFF6F4FC),
      };

  static Color accent(WrapSceneKind kind) => switch (kind) {
        WrapSceneKind.days || WrapSceneKind.topExercise => AppColors.lime,
        WrapSceneKind.volume ||
        WrapSceneKind.record ||
        WrapSceneKind.cardio =>
          AppColors.coral,
        _ => AppColors.lavender,
      };

  @override
  Widget build(BuildContext context) {
    final at = script.at(t);
    final scene = script.scenes[at.index];
    final s = at.local;
    final fading = at.index > 0 && s < WrapFilmScript.fade;
    final isCard = scene.kind == WrapSceneKind.card;

    Widget ambient(WrapSceneKind kind) =>
        CustomPaint(painter: _Ambient(t, accent(kind), kind.index));
    Widget content(WrapSceneKind kind, double local) => Padding(
          // Drip stands under the numbers, so they keep to the space above
          // and shrink a little when a scene is tall.
          padding: switch (kind) {
            WrapSceneKind.intro => const EdgeInsets.fromLTRB(26, 72, 26, 40),
            WrapSceneKind.record => const EdgeInsets.fromLTRB(26, 62, 26, 30),
            _ => const EdgeInsets.fromLTRB(26, 60, 26, 184),
          },
          child: kind == WrapSceneKind.intro || kind == WrapSceneKind.record
              ? _scene(kind, local)
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(width: 308, child: _scene(kind, local))),
        );

    // One soft move between scenes: the colours blend while the old numbers
    // clear, then the new ones arrive. Nothing cuts, and the page is never
    // blank or bright in between.
    final previous = at.index > 0 ? script.scenes[at.index - 1] : null;
    final p = fading ? _span(s, 0, WrapFilmScript.fade, Curves.easeInOut) : 1.0;
    final clear = fading ? 1 - _span(s, 0, .55, Curves.easeInOut) : 0.0;
    final frame = Stack(fit: StackFit.expand, children: [
      ColoredBox(
          color: previous == null
              ? background(scene.kind)
              : Color.lerp(
                  background(previous.kind), background(scene.kind), p)!),
      if (fading) Opacity(opacity: 1 - p, child: ambient(previous!.kind)),
      if (clear > 0)
        Opacity(
            opacity: clear,
            child: content(
                previous!.kind, previous.seconds - WrapFilmScript.settle)),
      if (isCard)
        Opacity(
            opacity: fading
                ? _span(s, .3, WrapFilmScript.fade, Curves.easeInOut)
                : 1,
            child: MonthlyWrapCard(
                wrap: wrap,
                // Drip flies in over the fade, then the card draws it.
                showDrip: !fading,
                weightUnit: weightUnit,
                miles: miles,
                displayName: displayName))
      else ...[
        Opacity(opacity: p, child: ambient(scene.kind)),
        Opacity(
            opacity: previous == null
                ? 1
                : _span(s, WrapFilmScript.settle, 1.25, Curves.easeInOut),
            child: content(scene.kind, s - WrapFilmScript.settle)),
      ],
    ]);

    // The logo rides on top, and hands over to the card's own branding.
    final header = isCard ? 1 - _span(s, 0, WrapFilmScript.fade) : 1.0;

    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(
            fontFamily: 'General Sans', color: AppColors.ink, height: 1.1),
        child: SizedBox.fromSize(
          size: size,
          child: ClipRect(
            child: Stack(fit: StackFit.expand, children: [
              frame,
              if (!isCard || fading) ..._drip(at.index, s),
              if (header > 0)
                Positioned(
                  left: 20,
                  right: 20,
                  top: 22,
                  child: Opacity(
                    opacity: header,
                    child: Row(children: [
                      MonthlyWrapCard.logo(26),
                      const SizedBox(width: 8),
                      const Text('SweatMark',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -.3)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 5),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .85),
                            borderRadius: BorderRadius.circular(99)),
                        child: Text(DateFormat('MMM yyyy').format(wrap.month),
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w500)),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _scene(WrapSceneKind kind, double s) => switch (kind) {
        WrapSceneKind.intro => _intro(s),
        WrapSceneKind.days => _days(s),
        WrapSceneKind.time => _time(s),
        WrapSceneKind.volume => _volume(s),
        WrapSceneKind.topExercise => _topExercise(s),
        WrapSceneKind.record => _record(s),
        WrapSceneKind.cardio => _cardio(s),
        WrapSceneKind.muscles => _muscles(s),
        WrapSceneKind.card => const SizedBox(),
      };

  /// Where Drip stands in each scene: biggest for the hello and the PR, under
  /// the numbers while they talk, and in its place on the card.
  static ({Offset center, double size}) dripSpot(WrapSceneKind kind) =>
      switch (kind) {
        WrapSceneKind.intro => (center: const Offset(222, 236), size: 236),
        WrapSceneKind.record => (center: const Offset(180, 204), size: 212),
        WrapSceneKind.card => (
            center: MonthlyWrapCard.dripCenter,
            size: MonthlyWrapCard.dripSize
          ),
        _ => (center: const Offset(180, 549), size: 172),
      };

  // Where each scene's droplet leaves from: the number it stands for.
  static Offset _source(WrapSceneKind kind) => switch (kind) {
        WrapSceneKind.days => const Offset(85, 170),
        WrapSceneKind.volume => const Offset(180, 330),
        WrapSceneKind.muscles => const Offset(120, 270),
        _ => const Offset(180, 320),
      };

  /// A change worth a word: any workouts, or a tenth more or less of a total.
  static const _notable = .1;
  static bool _dropped(double? change) => change != null && change <= -_notable;

  /// The first page with less than last month: Drip frowns there, once.
  /// Later drops are only written down. One "aw" is sweet; three is nagging.
  WrapSceneKind? get _letdown {
    if ((wrap.workoutChange ?? 0) < 0) return WrapSceneKind.days;
    if (_dropped(wrap.timeChange)) return WrapSceneKind.time;
    if (_dropped(wrap.volumeChange)) return WrapSceneKind.volume;
    return null;
  }

  String? get _workoutsLine {
    final change = wrap.workoutChange;
    if (change == null) return null;
    return change == 0
        ? 'Same as ${wrap.previousMonthName}'
        : '${change.abs()} ${change > 0 ? 'more' : 'fewer'} than ${wrap.previousMonthName}';
  }

  String? _shareLine(double? change) => change == null ||
          change.abs() < _notable
      ? null
      : change >= 1
          ? '${_number.format((change + 1).floor())}× ${wrap.previousMonthName}'
          : '${(change.abs() * 100).round()}% ${change > 0 ? 'more' : 'less'} than ${wrap.previousMonthName}';

  /// When Drip's face falls on the let-down page, and picks up again.
  static const _awFrom = 1.3, _awTo = 2.8;

  /// What Drip does in a scene, [s] seconds in: waves, dances, lifts and jogs
  /// along, frowns at a drop, and cheers whenever something lands. Always back
  /// at rest by the scene's end, so scenes join up and the card is still.
  DripPose _pose(int index, double s) {
    final scene = script.scenes[index];
    final kind = scene.kind;
    if (kind == WrapSceneKind.card) return DripPose.rest;
    final intro = kind == WrapSceneKind.intro;
    final end = scene.seconds;
    final on = (intro ? 1.0 : _span(s, .7, 1.4, Curves.easeInOut)) *
        (1 - _span(s, end - .5, end, Curves.easeInOut));
    // Two sways to a beat; easy to follow, never jittery.
    final beat = math.sin(t * math.pi * 1.7);
    final bob = -.022 * beat.abs();
    double up(double v) => (v + 1) / 2;

    final aw = kind == _letdown
        ? _span(s, _awFrom, _awFrom + .45, Curves.easeInOut) *
            (1 - _span(s, _awTo, _awTo + .4, Curves.easeInOut))
        : 0.0;

    final act = switch (kind) {
      WrapSceneKind.intro =>
        DripPose(rightArm: .85 + .16 * math.sin(t * 7), lean: .03 * beat),
      WrapSceneKind.topExercise => _lifting(s),
      WrapSceneKind.cardio => DripPose(
          leftArm: .1 + .32 * math.sin(t * 7.4),
          rightArm: .1 - .32 * math.sin(t * 7.4),
          leftFoot: .05 * math.max(0, math.sin(t * 7.4)),
          rightFoot: .05 * math.max(0, -math.sin(t * 7.4)),
          lean: .05,
          dy: -.02 * math.sin(t * 7.4).abs()),
      // Arms go up with the plates.
      WrapSceneKind.volume => DripPose(
          leftArm: .95 * _span(s, 1.0, 2.0) + .04 * math.sin(t * 9),
          rightArm: .95 * _span(s, 1.0, 2.0) - .04 * math.sin(t * 9),
          lean: .025 * beat),
      WrapSceneKind.muscles => DripPose(
          leftArm: .8 + .2 * beat,
          rightArm: .8 + .2 * beat,
          lean: .07 * math.sin(t * math.pi * .85),
          dy: bob),
      WrapSceneKind.record => DripPose(lean: .025 * beat, dy: bob * .5),
      _ => DripPose(
          leftArm: .15 + .6 * up(beat),
          rightArm: .15 + .6 * up(-beat),
          leftFoot: .035 * math.max(0, beat),
          rightFoot: .035 * math.max(0, -beat),
          lean: .075 * beat,
          dx: .014 * beat,
          dy: bob),
    };
    var pose = DripPose.lerp(DripPose.rest, act, on);
    pose = DripPose.lerp(
        pose,
        const DripPose(
            mood: -1, leftArm: -.14, rightArm: -.14, lean: -.035, dy: .014),
        aw);

    // Something landed: arms up and eyes shut with joy. The PR and the last
    // pour get a longer party.
    if (!intro) {
      final since = s - script.landsAt(index);
      final big =
          kind == WrapSceneKind.record || index == script.scenes.length - 2;
      final stop = big ? end - .45 : end - .35;
      final party = since <= 0
          ? 0.0
          : _span(since, 0, .5, Curves.easeInOut) *
              (1 - _span(s, stop - .6, stop, Curves.easeInOut));
      final wave = .1 * math.sin(t * 8.5);
      pose = DripPose.lerp(
          pose,
          DripPose(
              leftArm: .95 + wave,
              rightArm: .95 - wave,
              lids: 1,
              lean: big ? .07 * beat : .03 * beat,
              dy: big ? bob * 1.6 : bob),
          party);
    }

    // A blink now and then keeps the open face alive.
    final blink = (t % 3.3) - 2.6;
    final lids = blink > 0 && blink < .2 ? math.sin(blink / .2 * math.pi) : 0.0;
    return lids > pose.lids
        ? DripPose.lerp(
            pose,
            DripPose(
                leftArm: pose.leftArm,
                rightArm: pose.rightArm,
                leftFoot: pose.leftFoot,
                rightFoot: pose.rightFoot,
                lean: pose.lean,
                dx: pose.dx,
                dy: pose.dy,
                mood: pose.mood,
                lids: 1),
            lids)
        : pose;
  }

  /// Arms press in time with the go-to exercise, one rep each.
  DripPose _lifting(double s) {
    final rep = clip?.loop ?? WrapFigure.rep;
    final moving = math.max(0.0, s - WrapFilmScript.settle - .4);
    final press = (1 - math.cos(moving / rep * 2 * math.pi)) / 2;
    return DripPose(
        leftArm: .1 + .85 * press,
        rightArm: .1 + .85 * press,
        dy: .014 * (1 - press));
  }

  /// Drip rides on top of every scene and the fades between them, filling
  /// up as each one pours in.
  List<Widget> _drip(int index, double s) {
    final kind = script.scenes[index].kind;
    final isCard = kind == WrapSceneKind.card;
    final to = dripSpot(kind);
    final from = index == 0 ? to : dripSpot(script.scenes[index - 1].kind);
    final move = index == 0
        ? 1.0
        : _span(s, 0, WrapFilmScript.fade, Curves.easeInOutCubic);
    final size = from.size + (to.size - from.size) * move;
    // Everything comes to rest as Drip lands on the card.
    final life = isCard ? 1 - move : 1.0;

    final pours = index > 0 && !isCard;
    final lands = pours ? script.landsAt(index) : double.infinity;
    final before = script.levelAfter(index - 1);
    final level = isCard
        ? 1.0
        : before +
            (script.levelAfter(index) - before) *
                _span(s, lands, lands + WrapFilmScript.rise);
    final since = s - lands;
    final settle = since < 0 ? 0.0 : math.exp(-since * 3.2);
    final bell = script.dumbbellScene;
    final fallFrom = lands - WrapFilmScript.dumbbellFall;
    final dumbbell = index > bell
        ? 1.0
        : index == bell && s >= fallFrom
            ? _span(s, fallFrom, lands, Curves.linear)
            : null;
    final isBell = pours && index == bell;

    // A squash as something lands, then a little hop.
    final big = isBell || index == script.scenes.length - 2;
    final hop = since < .1
        ? 0.0
        : math.sin(((since - .1) / .45).clamp(0.0, 1.0) * math.pi) *
            (big ? .1 : .05);
    final squash = since < 0
        ? 0.0
        : math.sin((since / .22).clamp(0.0, 1.0) * math.pi) * .06;
    final center = Offset.lerp(from.center, to.center, move)! -
        Offset(0, size * (hop + .012 * life * math.sin(t * 2.2)));
    final corner = center - Offset(size / 2, size / 2);
    final pose = _pose(index, s);
    final tip = corner + DripFill.tipFor(pose).scale(size, size);

    final pour =
        pours && !isBell ? (s - lands) / WrapFilmScript.flight + 1 : -1.0;
    final glow = big && since >= 0
        ? math.sin((since / 1.1).clamp(0.0, 1.0) * math.pi)
        : 0.0;

    return [
      if (glow > 0)
        Positioned.fill(
            child: CustomPaint(painter: _Glow(center, size * .75, glow))),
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
                level: level,
                t: t,
                slosh: life * (1 + 3 * settle),
                dumbbell: dumbbell,
                pose: pose),
          ),
        ),
      ),
      if (pour > 0 && pour < 1)
        Positioned.fill(
            child: CustomPaint(
                painter: _Droplet(_source(kind), tip, pour, accent(kind)))),
      if (since > 0 && since < .8)
        Positioned.fill(
            child: CustomPaint(
                painter: _Splash(tip, since / .8, size * (big ? .5 : .32)))),
    ];
  }

  // 0 → 1 between [from] and [to] seconds.
  static double _span(double s, double from, double to,
      [Curve curve = Curves.easeOutCubic]) {
    if (to <= from) return s >= to ? 1 : 0;
    return curve.transform(((s - from) / (to - from)).clamp(0.0, 1.0));
  }

  /// Fades and slides [child] up into place from [at] seconds.
  static Widget _rise(double s, double at, Widget child,
      {double dy = 26, double over = .55}) {
    final p = _span(s, at, at + over);
    return Opacity(
        opacity: p,
        child:
            Transform.translate(offset: Offset(0, dy * (1 - p)), child: child));
  }

  /// Grows gently into place while it fades in.
  static Widget _pop(double s, double at, Widget child,
      {double over = .5, Alignment alignment = Alignment.center}) {
    final p = _span(s, at, at + over + .25);
    return Opacity(
        opacity: p,
        child: Transform.scale(
            scale: .88 + .12 * p, alignment: alignment, child: child));
  }

  /// How the month compares with the last one.
  static Widget _compare(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(text,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)));

  static Widget _label(String text) => Text(text.toUpperCase(),
      style: const TextStyle(
          fontSize: 12.5,
          letterSpacing: 2.2,
          fontWeight: FontWeight.w600,
          color: _muted));

  static TextStyle _bigStyle(double size, Color color) => TextStyle(
      fontSize: size,
      height: 1.0,
      fontWeight: FontWeight.w600,
      letterSpacing: -size * .035,
      color: color);

  static Widget _big(String text,
          {double size = 64, Color color = AppColors.ink, int lines = 1}) =>
      Text(text,
          maxLines: lines,
          softWrap: lines > 1,
          overflow: lines > 1 ? TextOverflow.ellipsis : TextOverflow.visible,
          style: _bigStyle(size, color));

  /// Letters rise one after another, from [at] seconds.
  static Widget _kinetic(double s, double at, String text,
      {double size = 64, Color color = AppColors.ink}) {
    final letters = text.characters.toList();
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, letter) in letters.indexed)
          Builder(builder: (_) {
            final p =
                _span(s, at + i * .045, at + i * .045 + .5, Curves.easeOutBack);
            return Opacity(
              opacity: p.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, size * .6 * (1 - p)),
                child: Text(letter, style: _bigStyle(size, color)),
              ),
            );
          }),
      ]),
    );
  }

  /// A number that counts up between [from] and [to] seconds.
  static double _count(double s, double value, double from, double to) =>
      value * _span(s, from, to, Curves.easeOutQuart);

  static Widget _circle(double size, Color color, {Widget? child}) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: child);

  /// Complete from the very first frame, which is the video's thumbnail;
  /// only Drip and the moons move.
  Widget _intro(double _) {
    const s = 9.0;
    final month = DateFormat('MMMM').format(wrap.month);
    return Stack(clipBehavior: Clip.none, children: [
      // A big lavender sun with an orbit of brand-coloured moons.
      Positioned(
        right: -70,
        top: 0,
        child: _pop(
            s,
            0,
            SizedBox(
              width: 340,
              height: 340,
              child: Stack(alignment: Alignment.center, children: [
                _circle(250, AppColors.paleLavender),
                _circle(170, AppColors.lavender.withValues(alpha: .55)),
                CustomPaint(
                    size: const Size(340, 340), painter: _Orbit(t * .22, 1)),
              ]),
            ),
            over: .9),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 34,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _pop(
              s,
              .75,
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(18),
                        topRight: Radius.circular(4),
                        bottomLeft: Radius.circular(18),
                        bottomRight: Radius.circular(18))),
                child: const Text('Let’s see what you poured in.',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              ),
              alignment: Alignment.topRight),
          const SizedBox(height: 18),
          _rise(s, .25, _label('Your month, wrapped')),
          const SizedBox(height: 10),
          _kinetic(s, .4, month, size: 74),
          const SizedBox(height: 16),
          _rise(
              s,
              1.1,
              Row(children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                      color: purple, borderRadius: BorderRadius.circular(99)),
                  child: Text('${wrap.month.year}',
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink)),
                ),
                const SizedBox(width: 10),
                _circle(34, AppColors.lime),
                const SizedBox(width: 6),
                _circle(34, AppColors.coral),
              ])),
        ]),
      ),
    ]);
  }

  Widget _days(double s) {
    final month = wrap.month;
    final length = DateUtils.getDaysInMonth(month.year, month.month);
    final lead = (DateTime(month.year, month.month).weekday - 1) % 7;
    final order = [
      for (var d = 0; d < length; d++)
        if (d < wrap.trainedDays.length && wrap.trainedDays[d]) d
    ];
    final step = order.isEmpty ? 0.0 : 1.7 / order.length;

    Widget cell(int day) {
      final index = order.indexOf(day);
      final start = .5 + index * step;
      final pop = index < 0 ? 0.0 : _span(s, start, start + .5);
      final ripple =
          index < 0 ? 0.0 : _span(s, start, start + .8, Curves.easeOut);
      return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Container(
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: AppColors.ink.withValues(alpha: .1),
                        width: 1.5))),
            if (index >= 0 && ripple > 0 && ripple < 1)
              Transform.scale(
                scale: 1 + ripple * 1.2,
                child: Container(
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: purple.withValues(alpha: .25 * (1 - ripple)),
                            width: 2))),
              ),
            if (index >= 0)
              Transform.scale(
                  scale: pop.clamp(0.0, 1.2),
                  child: Container(
                      decoration: const BoxDecoration(
                          color: purple, shape: BoxShape.circle))),
            Text('${day + 1}',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: index >= 0 && pop > .5
                        ? AppColors.ink
                        : AppColors.ink.withValues(alpha: .4))),
          ]);
    }

    final workouts = _count(s, wrap.workouts.toDouble(), .3, 2.0).round();
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _pop(
                s,
                .05,
                _circle(118, AppColors.lime,
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: _big('$workouts', size: 58))))),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _rise(s, .15, _label('You showed up')),
                    const SizedBox(height: 8),
                    _rise(
                        s,
                        .3,
                        _big(wrap.workouts == 1 ? 'workout' : 'workouts',
                            size: 30)),
                    const SizedBox(height: 6),
                    _rise(
                        s,
                        .45,
                        Text(
                            '${wrap.activeDays} active ${wrap.activeDays == 1 ? 'day' : 'days'}',
                            style:
                                const TextStyle(fontSize: 15, color: _muted))),
                    if (_workoutsLine case final line?) ...[
                      const SizedBox(height: 4),
                      _rise(s, .8, _compare(line)),
                    ],
                  ]),
            ),
          ]),
          const SizedBox(height: 26),
          _rise(
              s,
              .2,
              GridView.count(
                  crossAxisCount: 7,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 9,
                  crossAxisSpacing: 9,
                  padding: EdgeInsets.zero,
                  children: [
                    for (var i = 0; i < lead; i++) const SizedBox(),
                    for (var d = 0; d < length; d++) cell(d),
                  ])),
          if (wrap.longestStreak > 1) ...[
            const SizedBox(height: 22),
            _pop(
                s,
                1.9,
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 7, 16, 7),
                  decoration: BoxDecoration(
                      color: AppColors.coral,
                      borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    _circle(26, Colors.white,
                        child: const Icon(Icons.local_fire_department_rounded,
                            size: 17, color: AppColors.coral)),
                    const SizedBox(width: 8),
                    Text('${wrap.longestStreak}-day streak',
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white)),
                  ]),
                ),
                alignment: Alignment.centerLeft),
          ],
        ]);
  }

  Widget _time(double s) {
    final seconds = wrap.totalSeconds ?? 0;
    final hours = seconds / 3600;
    final inHours = hours >= 1;
    final sweep = _span(s, .3, 1.7, Curves.easeOutQuart);
    final shown = (inHours ? hours : seconds / 60) * sweep;
    final value = inHours
        ? shown.toStringAsFixed(hours >= 10 ? 0 : 1)
        : '${shown.round()}';
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _rise(s, .05, _label('Time training')),
          const SizedBox(height: 8),
          _rise(s, .15, _big('On the clock.', size: 40)),
          if (_shareLine(wrap.timeChange) case final line?) ...[
            const SizedBox(height: 8),
            _rise(s, .8, _compare(line)),
          ],
          const SizedBox(height: 26),
          Center(
            child: _pop(
                s,
                .05,
                SizedBox(
                  width: 260,
                  height: 260,
                  child: CustomPaint(
                    painter: _Clock(sweep, t),
                    child: Center(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      _big(value, size: 66),
                      const SizedBox(height: 4),
                      Text(inHours ? 'hours' : 'minutes',
                          style: const TextStyle(fontSize: 17, color: _muted)),
                    ])),
                  ),
                ),
                over: .7),
          ),
        ]);
  }

  Widget _volume(double s) {
    final kg = wrap.volumeKg ?? 0;
    final value = kg * (weightUnit == 'lb' ? 2.2046226218 : 1);
    final cars = (kg / carKg).floor();
    // Plates load onto the bar one by one, biggest first.
    const plates = [
      (220.0, AppColors.coral),
      (176.0, AppColors.ink),
      (132.0, AppColors.lavender),
      (88.0, AppColors.lime),
    ];
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _rise(s, .05, _label('You lifted')),
          const SizedBox(height: 8),
          FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                _big(_number.format(_count(s, value, .3, 1.7).round()),
                    size: 64, color: AppColors.coral),
                const SizedBox(width: 8),
                Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _big(weightUnit, size: 26)),
              ])),
          if (_shareLine(wrap.volumeChange) case final line?) ...[
            const SizedBox(height: 8),
            _rise(s, .8, _compare(line)),
          ],
          const SizedBox(height: 26),
          Center(
            child: SizedBox(
              width: 240,
              height: 240,
              child: Transform.rotate(
                angle: t * .35,
                child: Stack(alignment: Alignment.center, children: [
                  for (final (i, (d, color)) in plates.indexed)
                    _pop(s, .25 + i * .22, _circle(d, color), over: .45),
                  _pop(s, 1.2, _circle(30, Colors.white), over: .4),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 22),
          _rise(
              s,
              1.5,
              Center(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 7, 16, 7),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    _circle(28, AppColors.paleLavender,
                        child: Icon(
                            cars >= 1
                                ? Icons.directions_car_rounded
                                : Icons.fitness_center_rounded,
                            size: 16,
                            color: AppColors.ink)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                          cars >= 1
                              ? 'About ${_number.format(cars)} ${cars == 1 ? 'car' : 'cars'} worth'
                              : 'Every rep added up',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              )),
        ]);
  }

  Widget _topExercise(double s) {
    final top = wrap.topExercise!;
    final move = wrapMoveFor(top.name);
    final moving = math.max(0.0, s - .4);
    final clip = this.clip;
    final rep = clip?.loop ?? WrapFigure.rep;
    final reps = (moving / rep).floor();
    // A ripple leaves the circle at the bottom of every rep.
    final sinceBottom = (moving - rep / 2) % rep;
    final ripple = moving < rep / 2 ? 1.0 : sinceBottom / .8;
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _rise(s, .05, _label('Your go-to')),
          const SizedBox(height: 10),
          _rise(s, .15, _big(top.name, size: 34, lines: 2), dy: 34),
          const SizedBox(height: 18),
          Center(
            child: SizedBox(
              width: 290,
              height: 290,
              child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    if (ripple < 1)
                      Transform.scale(
                        scale: 1 + ripple * .25,
                        child: Container(
                          width: 260,
                          height: 260,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: AppColors.ink
                                      .withValues(alpha: .18 * (1 - ripple)),
                                  width: 2)),
                        ),
                      ),
                    _pop(s, .05, _circle(260, AppColors.lime), over: .6),
                    _pop(
                        s,
                        .25,
                        clip == null
                            ? Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: WrapFigure(
                                    move: move, seconds: moving, size: 236),
                              )
                            // The clips are drawn on white, so they sit in a
                            // white circle inside the lime one.
                            : ClipOval(
                                child: Container(
                                  width: 236,
                                  height: 236,
                                  color: Colors.white,
                                  padding: const EdgeInsets.all(22),
                                  child: RawImage(
                                      image: clip.frameAt(moving),
                                      fit: BoxFit.contain,
                                      filterQuality: FilterQuality.medium),
                                ),
                              ),
                        over: .5),
                    Positioned(
                      right: 4,
                      top: 18,
                      child: _pop(
                          s,
                          .7,
                          _circle(64, AppColors.ink,
                              child: Text('×${reps + 1}',
                                  style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.lime))),
                          over: .4),
                    ),
                  ]),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: _rise(
                s,
                1.0,
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(
                      color: purple, borderRadius: BorderRadius.circular(99)),
                  child: Text(
                      '${top.sets} ${top.sets == 1 ? 'set' : 'sets'} this month',
                      style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink)),
                )),
          ),
        ]);
  }

  Widget _record(double s) {
    final records = wrap.records;
    const lands = WrapFilmScript.dumbbellFrom +
        WrapFilmScript.dumbbellFall -
        WrapFilmScript.settle;
    final burst = _span(s, lands, lands + 1.6, Curves.easeOut);
    return Column(
        // From the top, so the rings stay centred on Drip.
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 27),
          Center(
            child: SizedBox(
              width: 260,
              height: 230,
              child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // Shockwave rings as the dumbbell drops into Drip.
                    for (final (i, color) in [
                      AppColors.coral,
                      AppColors.lime,
                      AppColors.lavender
                    ].indexed)
                      Builder(builder: (_) {
                        final p = (burst - i * .15).clamp(0.0, 1.0);
                        return Opacity(
                          opacity: p > 0 ? .55 * (1 - p) : 0,
                          child: Transform.scale(
                            scale: .4 + p * 1.6,
                            child: Container(
                                width: 150,
                                height: 150,
                                decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border:
                                        Border.all(color: color, width: 8))),
                          ),
                        );
                      }),
                    for (final (i, (dx, dy, d, color)) in [
                      (-110.0, -70.0, 26.0, AppColors.lime),
                      (105.0, -84.0, 18.0, purple),
                      (118.0, 60.0, 30.0, AppColors.lavender),
                      (-98.0, 78.0, 16.0, AppColors.coral),
                    ].indexed)
                      Transform.translate(
                        offset: Offset(dx, dy) * (.6 + .4 * burst) +
                            Offset(0, 4 * math.sin(t * 2 + i)),
                        child:
                            _pop(s, .5 + i * .08, _circle(d, color), over: .4),
                      ),
                  ]),
            ),
          ),
          const SizedBox(height: 14),
          _rise(
              s,
              .55,
              _big(
                  records.length == 1
                      ? 'New PR.'
                      : '${records.length} new PRs.',
                  size: 48)),
          const SizedBox(height: 16),
          for (final (i, record) in records.take(2).indexed) ...[
            _rise(
                s,
                .9 + i * .2,
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                  decoration: BoxDecoration(
                      color: i == 0 ? AppColors.ink : AppColors.paleLavender,
                      borderRadius: BorderRadius.circular(99)),
                  child: Row(children: [
                    _circle(34, i == 0 ? AppColors.lime : Colors.white,
                        child: const Icon(Icons.arrow_upward_rounded,
                            size: 18, color: AppColors.ink)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(record.exerciseName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: i == 0 ? Colors.white : AppColors.ink)),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(record.label(weightUnit),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color:
                                  i == 0 ? AppColors.lime : AppColors.coral)),
                    ),
                  ]),
                )),
            const SizedBox(height: 8),
          ],
          if (records.length > 2)
            _rise(
                s,
                1.4,
                Text('+${records.length - 2} more',
                    style: const TextStyle(fontSize: 14, color: _muted))),
        ]);
  }

  /// "45 min" or "5.2 hrs", counted up to by [share].
  static (String, String) _clock(int seconds, double share) {
    if (seconds < 3600) return ('${(seconds / 60 * share).round()}', 'min');
    final hours = seconds / 3600;
    return ((hours * share).toStringAsFixed(hours >= 10 ? 0 : 1), 'hours');
  }

  /// Distance, time and steps, led by the daily step average when Apple
  /// Health has one.
  Widget _cardio(double s) {
    final km = wrap.movedKm;
    final distance = km == null ? null : (miles ? km / 1.609344 : km);
    final perDay = wrap.stepsPerDay;
    final steps = wrap.health?.steps ?? 0;
    final up = _span(s, .5, 1.9, Curves.easeOutQuart);
    final clock =
        wrap.cardioSeconds >= 60 ? _clock(wrap.cardioSeconds, up) : null;
    final stats = [
      if (distance != null)
        (
          (distance * up).toStringAsFixed(distance >= 100 ? 0 : 1),
          miles ? 'miles' : 'km',
          Icons.route_rounded,
          AppColors.lime,
        ),
      if (clock != null)
        (clock.$1, clock.$2, Icons.timer_outlined, AppColors.paleLavender),
      if (steps > 0)
        (
          _number.format((steps * up).round()),
          'steps',
          Icons.directions_walk_rounded,
          Colors.white,
        ),
    ];
    final runner = SizedBox(
      width: 210,
      height: 210,
      child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            _pop(s, .05, _circle(206, AppColors.coral), over: .6),
            if (cardioClip case final clip?)
              _pop(
                  s,
                  .25,
                  ClipOval(
                    child: Container(
                      width: 186,
                      height: 186,
                      color: Colors.white,
                      padding: const EdgeInsets.all(16),
                      child: RawImage(
                          image: clip.frameAt(math.max(0, s - .4)),
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium),
                    ),
                  ),
                  over: .5)
            else ...[
              // The ground streams past the runner.
              Positioned(
                left: 22,
                right: 22,
                bottom: 40,
                child:
                    CustomPaint(size: const Size(166, 8), painter: _Track(t)),
              ),
              _pop(
                  s, .25, WrapFigure(move: WrapMove.run, seconds: t, size: 146),
                  over: .5),
            ],
            if (wrap.topCardio case final top?)
              Positioned(
                bottom: -8,
                child: _rise(
                    s,
                    .8,
                    Container(
                      constraints: const BoxConstraints(maxWidth: 230),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                          color: purple,
                          borderRadius: BorderRadius.circular(99)),
                      child: Text(top.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                    )),
              ),
          ]),
    );
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _rise(
              s, .05, _label(clock == null ? 'On the move' : 'Cardio & steps')),
          const SizedBox(height: 8),
          if (perDay == null)
            _rise(s, .15, _big('Heart rate up.', size: 40))
          else ...[
            _rise(
                s,
                .15,
                FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: _big(_number.format((perDay * up).round()),
                        size: 68, color: AppColors.coral))),
            const SizedBox(height: 4),
            _rise(
                s,
                .3,
                const Text('steps a day on average',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
          ],
          const SizedBox(height: 16),
          Center(child: runner),
          const SizedBox(height: 18),
          Row(children: [
            for (final (i, (value, unit, icon, color)) in stats.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _pop(
                    s,
                    .5 + i * .15,
                    Container(
                      height: 92,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(24)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon, size: 19, color: AppColors.ink),
                            const Spacer(),
                            FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: _big(value, size: 23)),
                            const SizedBox(height: 3),
                            Text(unit,
                                style: const TextStyle(
                                    fontSize: 12.5, color: AppColors.ink)),
                          ]),
                    ),
                    over: .45),
              ),
            ],
          ]),
        ]);
  }

  Widget _muscles(double s) {
    final muscles = wrap.topMuscles;
    // A bubble chart: the most-trained muscle is the biggest bubble.
    const layout = [
      (Offset(0, 0), 190.0, AppColors.lime, AppColors.ink),
      (Offset(160, 150), 140.0, AppColors.lavender, AppColors.ink),
      (Offset(24, 200), 108.0, AppColors.coral, Colors.white),
    ];
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _rise(s, .05, _label('Built this month')),
          const SizedBox(height: 8),
          _kinetic(s, .15, muscles.first, size: 50),
          const SizedBox(height: 26),
          SizedBox(
            width: 308,
            height: 310,
            child: Stack(clipBehavior: Clip.none, children: [
              for (final (i, muscle) in muscles.take(3).indexed)
                Builder(builder: (_) {
                  final (offset, d, color, ink) = layout[i];
                  final float = Offset(
                      3 * math.sin(t * 1.3 + i * 2), 6 * math.cos(t + i * 1.7));
                  return Positioned(
                    left: offset.dx + float.dx,
                    top: offset.dy + float.dy,
                    child: _pop(
                        s,
                        .45 + i * .25,
                        _circle(d, color,
                            child: Padding(
                              padding: EdgeInsets.all(d * .14),
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    MuscleIcon(muscle,
                                        size: d * .24, color: ink),
                                    SizedBox(height: d * .04),
                                    Text(muscle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: d * .1,
                                            fontWeight: FontWeight.w600,
                                            color: ink)),
                                  ]),
                            )),
                        over: .55),
                  );
                }),
            ]),
          ),
        ]);
  }
}

/// A droplet flying from a scene's number into Drip, turning from the
/// scene's colour to lavender on the way.
class _Droplet extends CustomPainter {
  final Offset from, to;
  final double p;
  final Color color;
  const _Droplet(this.from, this.to, this.p, this.color);

  /// The scene's colour, then a quick turn to lavender by way of a paler
  /// one: lime blended straight to lavender goes grey.
  Color _tint(double e) => e < .55
      ? Color.lerp(
          color, AppColors.paleLavender, ((e - .4) / .15).clamp(0.0, 1.0))!
      : Color.lerp(AppColors.paleLavender, AppColors.lavender,
          ((e - .55) / .15).clamp(0.0, 1.0))!;

  Offset _at(double p) {
    // Up and over, so it drops into the tip from above.
    final over = Offset(to.dx, math.min(from.dy, to.dy) - 90);
    final q = 1 - p;
    return from * (q * q) + over * (2 * q * p) + to * (p * p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = Curves.easeIn.transform(p);
    final at = _at(e);
    final ahead = _at(math.min(1, e + .02)) - _at(math.max(0, e - .02));
    final r = 11 * Curves.easeOutBack.transform((p * 4).clamp(0.0, 1.0));
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(math.atan2(ahead.dy, ahead.dx) - math.pi / 2);
    final path = Path()
      ..moveTo(0, -r * 2.1)
      ..cubicTo(r * .5, -r * 1.1, r, -r * .6, r, 0)
      ..arcToPoint(Offset(-r, 0), radius: Radius.circular(r))
      ..cubicTo(-r, -r * .6, -r * .5, -r * 1.1, 0, -r * 2.1)
      ..close();
    canvas.drawPath(path, Paint()..color = _tint(e));
    canvas.drawCircle(Offset(-r * .35, r * .05), r * .22,
        Paint()..color = Colors.white.withValues(alpha: .8));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Droplet old) => old.p != p || old.to != to;
}

/// Beads thrown up where something lands in the water.
class _Splash extends CustomPainter {
  final Offset at;
  final double p, reach;
  const _Splash(this.at, this.p, this.reach);

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [AppColors.lavender, AppColors.lime, AppColors.lavender];
    for (var i = 0; i < 9; i++) {
      final a = -math.pi / 2 + (i - 4) * .3;
      final far = reach * (.7 + .3 * ((i * 5) % 3) / 2);
      final out = Curves.easeOut.transform(p);
      final pos = at +
          Offset(math.cos(a) * far * out,
              math.sin(a) * far * out + reach * .9 * p * p);
      canvas.drawCircle(pos, reach * .06 * (1 - p) + 1,
          Paint()..color = colors[i % 3].withValues(alpha: 1 - p));
    }
  }

  @override
  bool shouldRepaint(_Splash old) => old.p != p || old.at != at;
}

/// A soft light behind Drip for the PR and the last drop.
class _Glow extends CustomPainter {
  final Offset center;
  final double radius, strength;
  const _Glow(this.center, this.radius, this.strength);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(colors: [
            AppColors.lavender.withValues(alpha: .55 * strength),
            AppColors.lavender.withValues(alpha: 0),
          ]).createShader(rect));
  }

  @override
  bool shouldRepaint(_Glow old) =>
      old.strength != strength || old.center != center;
}

/// Soft drifting circles and a thin rotating orbit behind each scene.
class _Ambient extends CustomPainter {
  final double t;
  final Color accent;
  final int seed;
  const _Ambient(this.t, this.accent, this.seed);

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(seed * 7 + 3);
    for (var i = 0; i < 3; i++) {
      final base =
          Offset(r.nextDouble() * size.width, r.nextDouble() * size.height);
      final radius = 60 + r.nextDouble() * 110;
      final drift = Offset(
          18 * math.sin(t * .5 + i * 2.1), 22 * math.cos(t * .4 + i * 1.3));
      canvas.drawCircle(
          base + drift,
          radius,
          Paint()
            ..color = (i == 0 ? accent : AppColors.lavender)
                .withValues(alpha: i == 0 ? .16 : .1));
    }
    // A faint orbit with travelling dots.
    final center = Offset(size.width * (seed.isEven ? .15 : .88),
        size.height * (seed.isEven ? .88 : .12));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = AppColors.ink.withValues(alpha: .07);
    canvas.drawCircle(center, 120, ring);
    canvas.drawCircle(center, 170, ring);
    final a = t * .9 + seed;
    canvas.drawCircle(center + Offset(math.cos(a), math.sin(a)) * 120, 6,
        Paint()..color = accent.withValues(alpha: .8));
    canvas.drawCircle(
        center + Offset(math.cos(-a * .7), math.sin(-a * .7)) * 170,
        4,
        Paint()..color = AppColors.ink.withValues(alpha: .25));
  }

  @override
  bool shouldRepaint(_Ambient old) =>
      old.t != t || old.accent != accent || old.seed != seed;
}

/// Three coloured moons on orbits round the intro's sun.
class _Orbit extends CustomPainter {
  final double angle, show;
  const _Orbit(this.angle, this.show);

  @override
  void paint(Canvas canvas, Size size) {
    if (show <= 0) return;
    final c = size.center(Offset.zero);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = AppColors.ink.withValues(alpha: .12 * show);
    // Slow, and kept to the top half so none slides behind the words.
    for (final (radius, speed, dot, color, start) in [
      (160.0, 1.0, 13.0, AppColors.coral, 3.5),
      (118.0, -1.0, 10.0, AppColors.lime, 5.7),
      (142.0, 1.0, 8.0, WrapFilm.purple, 4.5),
    ]) {
      canvas.drawCircle(c, radius * show, ring);
      final a = angle * speed + start;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * radius * show,
          dot * show, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Orbit old) => old.angle != angle || old.show != show;
}

/// A white clock face whose purple arc sweeps as the time counts up.
class _Clock extends CustomPainter {
  final double sweep, t;
  const _Clock(this.sweep, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = Colors.white);
    for (var i = 0; i < 60; i++) {
      final a = i / 60 * 2 * math.pi;
      final major = i % 5 == 0;
      final dir = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(
          c + dir * (r - 12),
          c + dir * (r - (major ? 24 : 17)),
          Paint()
            ..strokeWidth = major ? 3 : 1.4
            ..strokeCap = StrokeCap.round
            ..color = AppColors.ink.withValues(alpha: major ? .35 : .15));
    }
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - 40),
        -math.pi / 2,
        2 * math.pi * sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..strokeCap = StrokeCap.round
          ..color = WrapFilm.purple);
    // A lime bead rides the end of the arc, then keeps ticking round.
    final a = sweep * 2 * math.pi + t * .6;
    canvas.drawCircle(c + Offset(math.sin(a), -math.cos(a)) * (r - 40), 10,
        Paint()..color = AppColors.lime);
  }

  @override
  bool shouldRepaint(_Clock old) => old.sweep != sweep || old.t != t;
}

/// Dots streaming left under the runner.
class _Track extends CustomPainter {
  final double t;
  const _Track(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 22.0;
    final shift = (t * 140) % gap;
    for (var x = -shift; x < size.width + gap; x += gap) {
      final edge = math.min(x, size.width - x).clamp(0.0, 40.0) / 40;
      canvas.drawCircle(Offset(x, size.height / 2), 3,
          Paint()..color = Colors.white.withValues(alpha: .8 * edge));
    }
  }

  @override
  bool shouldRepaint(_Track old) => old.t != t;
}
