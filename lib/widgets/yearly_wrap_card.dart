import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../models/yearly_wrap.dart';
import '../screens/monthly_wrap_screen.dart' show MonthlyWrapCard;
import '../theme/app_theme.dart';
import 'drip_fill.dart';
import 'year_film.dart' show YearFilm;

/// "4.3M", "215k" or "8,240".
String compactNumber(double value) => value >= 1e6
    ? '${(value / 1e6).toStringAsFixed(1).replaceFirst('.0', '')}M'
    : value >= 1e4
        ? '${(value / 1e3).round()}k'
        : NumberFormat.decimalPattern().format(value.round());

const lbPerKg = 2.2046226218;

/// The colours every page of the year shares.
abstract final class YearColors {
  static const deep = Color(0xFF5B45B5);

  /// Soft cards, each with a deep shade of itself to write in.
  static const lavender = (Color(0xFFE4DAFD), Color(0xFF5B3FC0));
  static const coral = (Color(0xFFFFDDD9), Color(0xFFD23A44));
  static const lime = (Color(0xFFEDF9AE), Color(0xFF4A5600));
  static const pink = (Color(0xFFF7DAF0), Color(0xFF9C3A93));

  /// Lavender, violet, then warming to coral.
  static const flow = [
    AppColors.lavender,
    Color(0xFF7A5BE6),
    Color(0xFFB45FCB),
    Color(0xFFF2668A),
    AppColors.coral,
  ];

  /// The colour [at] a share, 0 to 1, of the way along [flow].
  static Color along(double at) {
    final x = at.clamp(0.0, 1.0) * (flow.length - 1);
    final i = math.min(x.floor(), flow.length - 2);
    return Color.lerp(flow[i], flow[i + 1], x - i)!;
  }
}

/// The lettering of the year's big words and numbers: light on its feet.
TextStyle yearBigStyle(double size, Color color,
        {FontWeight weight = FontWeight.w500}) =>
    TextStyle(
        fontSize: size,
        height: 1.0,
        fontWeight: weight,
        letterSpacing: -size * .03,
        color: color);

/// The logo on the left and the year on the right, on every page.
class YearHeader extends StatelessWidget {
  final int year;
  const YearHeader(this.year, {super.key});

  @override
  Widget build(BuildContext context) => Row(children: [
        MonthlyWrapCard.logo(26),
        const SizedBox(width: 8),
        const Text('SweatMark',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -.3)),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(99)),
          child: Text('$year',
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
        ),
      ]);
}

/// "3.1M+" from a million up, rounded down so the plus is always true.
String compactSteps(int steps) => steps >= 1000000
    ? '${(steps ~/ 100000 / 10).toString().replaceFirst('.0', '')}M+'
    : compactNumber(steps.toDouble());

/// The year on one 9:16 picture: a ring with a ray for every day trained,
/// longer the more was done, and a few totals. The film ends on it and it can be shared by itself.
class YearlyWrapCard extends StatelessWidget {
  final YearlyWrap wrap;
  final String weightUnit;
  final String? displayName;

  /// The film draws the header itself, over every page.
  final bool showHeader;
  const YearlyWrapCard(
      {super.key,
      required this.wrap,
      this.weightUnit = 'kg',
      this.displayName,
      this.showHeader = true});

  static const size = Size(360, 640);
  static const background = Color(0xFFF0EBFE);

  /// How Drip celebrates the year on Home and in Stats.
  static const dripPose = DripPose(leftArm: 1, rightArm: 1, lids: 1, lean: .05);

  static const monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  /// An untrained month is an empty, dozing Drip.
  static const dozing = DripPose(mood: .15, lids: .6);

  static const _deep = YearColors.deep;

  static TextStyle _light(double size, Color color) => TextStyle(
      fontSize: size,
      height: 1.12,
      fontWeight: FontWeight.w500,
      letterSpacing: -size * .03,
      color: color);

  static const _tints = [
    YearColors.lavender,
    YearColors.coral,
    YearColors.lime,
    YearColors.pink,
  ];

  static Widget _total(String value, String label, (Color, Color) tint) =>
      Container(
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
            color: tint.$1, borderRadius: BorderRadius.circular(22)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: _light(23, tint.$2)
                      .copyWith(fontWeight: FontWeight.w600))),
          const SizedBox(height: 3),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: tint.$2.withValues(alpha: .85)))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final number = NumberFormat.decimalPattern();
    final minutes = ((wrap.totalSeconds ?? 0) / 60).round();
    final hours = (minutes / 60).round();
    final volume = (wrap.volumeKg ?? 0) * (weightUnit == 'lb' ? lbPerKg : 1);
    final steps = wrap.steps ?? 0;
    String s(int n) => n == 1 ? '' : 's';

    final name = YearFilm.firstName(displayName);
    final did = wrap.started == null ? 'made' : 'started';
    // At most four, so each has room around it.
    final totals = [
      if (minutes >= 60)
        (number.format(hours), 'hour${s(hours)}')
      else if (minutes > 0)
        ('$minutes', 'minute${s(minutes)}'),
      if (wrap.weekStreak > 1) ('${wrap.weekStreak}', 'week streak'),
      if (volume >= 1) (compactNumber(volume), '$weightUnit lifted'),
      if (steps > 0) (compactSteps(steps), 'steps'),
      if (wrap.sets > 0) (number.format(wrap.sets), 'set${s(wrap.sets)}'),
      if (wrap.reps > 0) (number.format(wrap.reps), 'rep${s(wrap.reps)}'),
    ].take(4).toList();

    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(
            fontFamily: 'General Sans', color: AppColors.ink, height: 1.1),
        child: SizedBox.fromSize(
          size: size,
          child: DecoratedBox(
            decoration: const BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [background, Color(0xFFFDFCFF)])),
            child: Stack(children: [
              if (showHeader)
                Positioned(
                    left: 20, right: 20, top: 22, child: YearHeader(wrap.year)),
              Positioned(
                left: 30,
                right: 30,
                top: 72,
                child: Column(children: [
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(name == null ? 'You $did' : '$name, you $did',
                          style: _light(27, AppColors.ink))),
                  Text(
                      wrap.started == null
                          ? '${wrap.year} count.'
                          : 'something in ${wrap.year}.',
                      style: _light(27, AppColors.ink)),
                ]),
              ),
              Positioned(
                left: 0,
                top: _ringTop,
                child: CustomPaint(
                    size: const Size(360, _ringSize),
                    painter: _RingPainter(wrap.firstDay, wrap.dailySets)),
              ),
              Positioned(
                left: 120,
                top: _ringTop,
                width: 120,
                height: _ringSize,
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(number.format(wrap.workouts),
                              style: _light(56, _deep))),
                      Text('workout${s(wrap.workouts)}',
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: _deep)),
                    ]),
              ),
              Positioned(
                left: 18,
                right: 18,
                top: 470,
                child: Row(children: [
                  for (final (i, (value, label)) in totals.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _total(value, label, _tints[i])),
                  ],
                ]),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 554,
                child: Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                    decoration: BoxDecoration(
                        color: AppColors.lime,
                        borderRadius: BorderRadius.circular(99)),
                    child: Text('Now go even bigger in ${wrap.year + 1}.',
                        style: _light(16, AppColors.ink)),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 606,
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Text('Tracked with',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.referenceMuted)),
                  const SizedBox(width: 5),
                  MonthlyWrapCard.logo(14),
                  const SizedBox(width: 4),
                  const Text('SweatMark',
                      style: TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  static const _ringTop = 140.0, _ringSize = 316.0;
}

/// The year as a bloom, clockwise from the top: each day trained is a ray, as
/// long as its sets, deepening from the first day to the last. Rest days are
/// small dots.
class _RingPainter extends CustomPainter {
  final DateTime first;
  final List<int> days;
  const _RingPainter(this.first, this.days);

  static const _inner = 82.0, _outer = 152.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    final center = size.center(Offset.zero);
    final most = days.reduce(math.max);
    final turn = 2 * math.pi / days.length;
    Offset at(double angle, double radius) =>
        center + Offset(math.sin(angle), -math.cos(angle)) * radius;

    // A quiet glow behind it all.
    canvas.drawCircle(
        center,
        _outer + 10,
        Paint()
          ..shader = ui.Gradient.radial(center, _outer + 10, [
            Colors.white.withValues(alpha: .95),
            Colors.white.withValues(alpha: 0)
          ], const [
            .45,
            1
          ]));

    for (final (i, sets) in days.indexed) {
      final angle = (i + .5) * turn;
      final color = YearColors.along(i / days.length);
      if (sets == 0) {
        canvas.drawCircle(at(angle, _inner), .85,
            Paint()..color = color.withValues(alpha: .4));
        continue;
      }
      // Bent so a light day still shows and a huge one doesn't dwarf the rest.
      final reach =
          _inner + 14 + (_outer - _inner - 14) * math.pow(sets / most, 1.3);
      final half = math.min(turn * .44, .035);
      final tip = at(angle, reach);
      canvas.drawPath(
          Path()
            ..moveTo(at(angle - half * .7, _inner).dx,
                at(angle - half * .7, _inner).dy)
            ..lineTo(at(angle - half, reach).dx, at(angle - half, reach).dy)
            ..arcToPoint(at(angle + half, reach),
                radius: Radius.circular(reach * half))
            ..lineTo(at(angle + half * .7, _inner).dx,
                at(angle + half * .7, _inner).dy)
            ..close(),
          Paint()
            ..shader = ui.Gradient.linear(
                at(angle, _inner), tip, [color.withValues(alpha: .45), color]));
    }

    // The months, just inside.
    for (final (i, _) in days.indexed) {
      final day = DateTime.utc(first.year, first.month, first.day + i);
      if (day.day != 1 && i != 0) continue;
      final left = DateTime.utc(day.year, day.month + 1).difference(day).inDays;
      final spot = at((i + left / 2) * turn, _inner - 12);
      final text = TextPainter(
          text: TextSpan(
              text: YearlyWrapCard.monthNames[day.month - 1][0],
              style: const TextStyle(
                  fontFamily: 'General Sans',
                  fontSize: 9,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF9A8FC0))),
          textDirection: TextDirection.ltr)
        ..layout();
      text.paint(canvas, spot - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.days != days || old.first != first;
}
