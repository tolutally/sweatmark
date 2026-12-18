import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/monthly_wrap.dart';
import '../screens/monthly_wrap_screen.dart' show MonthlyWrapCard;
import '../theme/app_theme.dart';
import 'muscle_icon.dart';
import 'wrap_figure.dart';

/// The scenes a month's wrap film can have. Scenes without data are left
/// out, so a quiet month makes a shorter film instead of showing zeros.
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

  /// How long the circle wipe into each scene takes.
  static const wipe = .55;

  factory WrapFilmScript.of(MonthlyWrap wrap) => WrapFilmScript([
        const WrapScene(WrapSceneKind.intro, 2.6),
        if (wrap.workouts > 0) const WrapScene(WrapSceneKind.days, 3.0),
        if ((wrap.totalSeconds ?? 0) >= 60)
          const WrapScene(WrapSceneKind.time, 2.4),
        // Rounds to at least 1 in kg or lb, so it never shows "0".
        if ((wrap.volumeKg ?? 0) >= 1)
          const WrapScene(WrapSceneKind.volume, 2.8),
        if (wrap.topExercise != null)
          const WrapScene(WrapSceneKind.topExercise, 3.4),
        if (wrap.records.isNotEmpty) const WrapScene(WrapSceneKind.record, 2.8),
        if (wrap.cardioSessions > 0) const WrapScene(WrapSceneKind.cardio, 2.8),
        if (wrap.topMuscles.isNotEmpty)
          const WrapScene(WrapSceneKind.muscles, 2.8),
        const WrapScene(WrapSceneKind.card, 3.4),
      ]);

  double get seconds => scenes.fold(0.0, (sum, s) => sum + s.seconds);

  /// When [index] starts, in seconds.
  double startOf(int index) =>
      scenes.take(index).fold(0.0, (sum, s) => sum + s.seconds);

  /// From here on every frame is the same still card, so export can
  /// repeat one frame instead of drawing each.
  double get stillFrom => startOf(scenes.length - 1) + wipe;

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
/// (orbits, ripples, plates, bubbles), circle wipes between scenes, and an
/// animated figure doing the month's go-to exercise.
class WrapFilm extends StatelessWidget {
  final MonthlyWrap wrap;
  final double t;
  final String weightUnit;
  final bool miles;
  final String? displayName;
  final WrapFilmScript script;

  WrapFilm({
    super.key,
    required this.wrap,
    required this.t,
    this.weightUnit = 'kg',
    this.miles = false,
    this.displayName,
    WrapFilmScript? script,
  }) : script = script ?? WrapFilmScript.of(wrap);

  static const size = Size(360, 640);
  static const purple = AppColors.lavender;
  static const _muted = AppColors.referenceMuted;
  static final _number = NumberFormat.decimalPattern();

  /// Average car weight used for the volume comparison.
  static const carKg = 1500.0;

  static Color background(WrapSceneKind kind) => switch (kind) {
        WrapSceneKind.days || WrapSceneKind.record => Colors.white,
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

  // Where each scene's circle wipe grows from, as a share of the canvas.
  static const _origins = [
    Offset(.82, .18),
    Offset(.18, .78),
    Offset(.5, .45),
    Offset(.85, .75),
    Offset(.2, .25),
  ];

  @override
  Widget build(BuildContext context) {
    final at = script.at(t);
    final scene = script.scenes[at.index];
    final s = at.local;
    final wiping = at.index > 0 && s < WrapFilmScript.wipe;
    final isCard = scene.kind == WrapSceneKind.card;

    Widget layer(WrapSceneKind kind, double local) => kind == WrapSceneKind.card
        // The card's rounded corners sit on the page colour, never on
        // black, in the video.
        ? ColoredBox(
            color: background(kind),
            child: MonthlyWrapCard(
                wrap: wrap,
                weightUnit: weightUnit,
                miles: miles,
                displayName: displayName))
        : Stack(fit: StackFit.expand, children: [
            ColoredBox(color: background(kind)),
            CustomPaint(painter: _Ambient(t, accent(kind), kind.index)),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 72, 26, 40),
              child: _scene(kind, local),
            ),
          ]);

    final current = layer(scene.kind, s);
    Widget frame = current;
    if (wiping) {
      final previous = script.scenes[at.index - 1];
      final p = Curves.easeInOutCubic
          .transform((s / WrapFilmScript.wipe).clamp(0.0, 1.0));
      final o = _origins[at.index % _origins.length];
      final center = Offset(o.dx * size.width, o.dy * size.height);
      final radius = p * 760;
      frame = Stack(fit: StackFit.expand, children: [
        layer(previous.kind, previous.seconds),
        ClipPath(clipper: _CircleClip(center, radius), child: current),
        CustomPaint(
            painter: _WipeRing(center, radius, accent(scene.kind), 1 - p)),
      ]);
    }

    // The logo rides on top, and hands over to the card's own branding.
    final header = isCard ? 1 - _span(s, 0, WrapFilmScript.wipe) : 1.0;

    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(
            fontFamily: 'General Sans', color: AppColors.ink, height: 1.1),
        child: SizedBox.fromSize(
          size: size,
          child: ClipRect(
            child: Stack(fit: StackFit.expand, children: [
              frame,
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

  /// A pop-in with a little overshoot.
  static Widget _pop(double s, double at, Widget child,
      {double over = .5, Alignment alignment = Alignment.center}) {
    final p = _span(s, at, at + over, Curves.easeOutBack);
    return Opacity(
        opacity: p.clamp(0.0, 1.0),
        child: Transform.scale(
            scale: p.clamp(0.0, 1.2), alignment: alignment, child: child));
  }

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

  Widget _intro(double s) {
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
                    size: const Size(340, 340),
                    painter: _Orbit(t * 1.1, _span(s, .3, 1.2))),
              ]),
            ),
            over: .9),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 60,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
    final step = order.isEmpty ? 0.0 : 1.2 / order.length;

    Widget cell(int day) {
      final index = order.indexOf(day);
      final start = .5 + index * step;
      final pop =
          index < 0 ? 0.0 : _span(s, start, start + .35, Curves.easeOutBack);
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
                            color: purple.withValues(alpha: .5 * (1 - ripple)),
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

    final workouts = _count(s, wrap.workouts.toDouble(), .5, 1.9).round();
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
          const SizedBox(height: 30),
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
    final reps = (moving / WrapFigure.rep).floor();
    // A ripple leaves the circle at the bottom of every rep.
    final sinceBottom = (moving - WrapFigure.rep / 2) % WrapFigure.rep;
    final ripple = moving < WrapFigure.rep / 2 ? 1.0 : sinceBottom / .8;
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
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: WrapFigure(
                              move: move, seconds: moving, size: 236),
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
    final burst = _span(s, .15, 1.3, Curves.easeOut);
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: SizedBox(
              width: 260,
              height: 230,
              child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // Shockwave rings, then the trophy lands.
                    for (final (i, color) in [
                      AppColors.coral,
                      AppColors.lime,
                      AppColors.lavender
                    ].indexed)
                      Builder(builder: (_) {
                        final p = (burst - i * .15).clamp(0.0, 1.0);
                        return Opacity(
                          opacity: p > 0 ? 1 - p : 0,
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
                    _pop(
                        s,
                        .2,
                        _circle(150, AppColors.coral,
                            child: const Icon(Icons.emoji_events_rounded,
                                size: 70, color: Colors.white)),
                        over: .55),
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

  Widget _cardio(double s) {
    final minutes = wrap.cardioSeconds / 60;
    final km = wrap.cardioKm;
    final distance = km == null ? null : (miles ? km / 1.609344 : km);
    final stats = [
      (
        '${_count(s, wrap.cardioSessions.toDouble(), .6, 1.4).round()}',
        wrap.cardioSessions == 1 ? 'session' : 'sessions',
        AppColors.lime,
      ),
      if (minutes >= 1)
        (
          '${_count(s, minutes, .8, 1.6).round()}',
          'minutes',
          AppColors.paleLavender
        ),
      if (distance != null && distance > 0)
        (
          _count(s, distance, 1.0, 1.8).toStringAsFixed(1),
          miles ? 'miles' : 'km',
          Colors.white
        ),
    ];
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _rise(s, .05, _label('Cardio')),
          const SizedBox(height: 8),
          _rise(s, .15, _big('Heart rate up.', size: 40)),
          const SizedBox(height: 20),
          Center(
            child: SizedBox(
              width: 250,
              height: 250,
              child: Stack(alignment: Alignment.center, children: [
                _pop(s, .05, _circle(240, AppColors.coral), over: .6),
                // The ground streams past the runner.
                Positioned(
                  left: 25,
                  right: 25,
                  bottom: 48,
                  child:
                      CustomPaint(size: const Size(200, 8), painter: _Track(t)),
                ),
                _pop(s, .25,
                    WrapFigure(move: WrapMove.run, seconds: t, size: 170),
                    over: .5),
              ]),
            ),
          ),
          const SizedBox(height: 22),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final (i, (value, unit, color)) in stats.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              _pop(
                  s,
                  .5 + i * .15,
                  _circle(92, color,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            _big(value, size: 28),
                            const SizedBox(height: 2),
                            Text(unit,
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.ink)),
                          ]),
                        ),
                      )),
                  over: .45),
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

class _CircleClip extends CustomClipper<Path> {
  final Offset center;
  final double radius;
  _CircleClip(this.center, this.radius);

  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(_CircleClip old) =>
      old.center != center || old.radius != radius;
}

/// The bright edge of a circle wipe.
class _WipeRing extends CustomPainter {
  final Offset center;
  final double radius, alpha;
  final Color color;
  const _WipeRing(this.center, this.radius, this.color, this.alpha);

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0 || radius <= 0) return;
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..color = color.withValues(alpha: alpha));
  }

  @override
  bool shouldRepaint(_WipeRing old) =>
      old.radius != radius || old.alpha != alpha || old.color != color;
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
    for (final (i, (radius, speed, dot, color)) in [
      (160.0, 1.0, 13.0, AppColors.coral),
      (118.0, -1.4, 10.0, AppColors.lime),
      (72.0, 1.9, 8.0, WrapFilm.purple),
    ].indexed) {
      canvas.drawCircle(c, radius * show, ring);
      final a = angle * speed + i * 2.1;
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
