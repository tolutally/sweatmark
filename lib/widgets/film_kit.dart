import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// When each scene of a film plays. Shared by the monthly and yearly wraps,
/// so one player and one video export work for both.
abstract class FilmTimeline {
  const FilmTimeline();

  /// How long each scene lasts, in seconds.
  List<double> get lengths;

  /// How long one scene melts into the next. Slow and soft on purpose:
  /// quick cuts and pops read as flashing.
  static const fade = 1.0;

  /// A scene's own content waits this long, while the last one clears.
  static const settle = .45;

  double get seconds => lengths.fold(0.0, (sum, s) => sum + s);

  /// When [index] starts, in seconds.
  double startOf(int index) =>
      lengths.take(index).fold(0.0, (sum, s) => sum + s);

  /// From here on every frame is the same still card, so export can
  /// repeat one frame instead of drawing each.
  double get stillFrom => startOf(lengths.length - 1) + fade;

  /// The scene playing at [t] and how far into it, in seconds.
  ({int index, double local}) at(double t) {
    final all = lengths;
    var start = 0.0;
    for (var i = 0; i < all.length; i++) {
      final end = start + all[i];
      if (t < end || i == all.length - 1) {
        return (index: i, local: (t - start).clamp(0.0, all[i]));
      }
      start = end;
    }
    return (index: 0, local: 0);
  }
}

/// 0 → 1 between [from] and [to] seconds.
double filmSpan(double s, double from, double to,
    [Curve curve = Curves.easeOutCubic]) {
  if (to <= from) return s >= to ? 1 : 0;
  return curve.transform(((s - from) / (to - from)).clamp(0.0, 1.0));
}

/// Fades and slides [child] up into place from [at] seconds.
Widget filmRise(double s, double at, Widget child,
    {double dy = 26, double over = .55}) {
  final p = filmSpan(s, at, at + over);
  return Opacity(
      opacity: p,
      child:
          Transform.translate(offset: Offset(0, dy * (1 - p)), child: child));
}

/// Grows gently into place while it fades in.
Widget filmPop(double s, double at, Widget child,
    {double over = .5, Alignment alignment = Alignment.center}) {
  final p = filmSpan(s, at, at + over + .25);
  return Opacity(
      opacity: p,
      child: Transform.scale(
          scale: .88 + .12 * p, alignment: alignment, child: child));
}

Widget filmLabel(String text) => Text(text.toUpperCase(),
    style: const TextStyle(
        fontSize: 12.5,
        letterSpacing: 2.2,
        fontWeight: FontWeight.w600,
        color: AppColors.referenceMuted));

TextStyle filmBigStyle(double size, Color color) => TextStyle(
    fontSize: size,
    height: 1.0,
    fontWeight: FontWeight.w600,
    letterSpacing: -size * .035,
    color: color);

Widget filmBig(String text,
        {double size = 64, Color color = AppColors.ink, int lines = 1}) =>
    Text(text,
        maxLines: lines,
        softWrap: lines > 1,
        overflow: lines > 1 ? TextOverflow.ellipsis : TextOverflow.visible,
        style: filmBigStyle(size, color));

/// Letters rise one after another, from [at] seconds.
Widget filmKinetic(double s, double at, String text,
    {double size = 64, Color color = AppColors.ink}) {
  final letters = text.characters.toList();
  return FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, letter) in letters.indexed)
        Builder(builder: (_) {
          final p = filmSpan(
              s, at + i * .045, at + i * .045 + .5, Curves.easeOutBack);
          return Opacity(
            opacity: p.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, size * .6 * (1 - p)),
              child: Text(letter, style: filmBigStyle(size, color)),
            ),
          );
        }),
    ]),
  );
}

/// A number that counts up between [from] and [to] seconds.
double filmCount(double s, double value, double from, double to) =>
    value * filmSpan(s, from, to, Curves.easeOutQuart);

Widget filmCircle(double size, Color color, {Widget? child}) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    alignment: Alignment.center,
    child: child);

/// A droplet flying from a scene's number into Drip, turning from the
/// scene's colour to lavender on the way.
class FilmDroplet extends CustomPainter {
  final Offset from, to;
  final double p;
  final Color color;
  const FilmDroplet(this.from, this.to, this.p, this.color);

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
  bool shouldRepaint(FilmDroplet old) => old.p != p || old.to != to;
}

/// Beads thrown up where something lands in the water.
class FilmSplash extends CustomPainter {
  final Offset at;
  final double p, reach;
  const FilmSplash(this.at, this.p, this.reach);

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
  bool shouldRepaint(FilmSplash old) => old.p != p || old.at != at;
}

/// A soft light behind Drip for the big moments.
class FilmGlow extends CustomPainter {
  final Offset center;
  final double radius, strength;
  const FilmGlow(this.center, this.radius, this.strength);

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
  bool shouldRepaint(FilmGlow old) =>
      old.strength != strength || old.center != center;
}

/// Soft drifting circles and a thin rotating orbit behind each scene.
class FilmAmbient extends CustomPainter {
  final double t;
  final Color accent;
  final int seed;
  const FilmAmbient(this.t, this.accent, this.seed);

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
  bool shouldRepaint(FilmAmbient old) =>
      old.t != t || old.accent != accent || old.seed != seed;
}
