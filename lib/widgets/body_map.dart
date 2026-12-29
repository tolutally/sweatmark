import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/yearly_wrap.dart' show BodyPart;

/// A front and a back figure, 360 × 310, whose muscles fill with water.
/// [levels] runs from 0 (empty) to 1 (full); [t] moves the waterlines.
class BodyMap extends StatelessWidget {
  final Map<BodyPart, double> levels;
  final double t;
  const BodyMap({super.key, required this.levels, this.t = 0});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(360, 310), painter: _BodyPainter(levels, t));
}

class _BodyPainter extends CustomPainter {
  final Map<BodyPart, double> levels;
  final double t;
  const _BodyPainter(this.levels, this.t);

  static Path _box(double x, double y, double w, double h, double r) => Path()
    ..addRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)));

  static Path _oval(double x, double y, double w, double h) => Path()
    ..addOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h));

  /// A rounded limb from [a] to [b], [wa] and [wb] thick at its ends.
  static Path _limb(Offset a, Offset b, double wa, double wb) {
    final n = (b - a) / (b - a).distance;
    final q = Offset(-n.dy, n.dx);
    final a1 = a + q * wa, a2 = a - q * wa, b1 = b + q * wb, b2 = b - q * wb;
    return Path()
      ..moveTo(a1.dx, a1.dy)
      ..lineTo(b1.dx, b1.dy)
      ..arcToPoint(b2, radius: Radius.circular(wb), clockwise: false)
      ..lineTo(a2.dx, a2.dy)
      ..arcToPoint(a1, radius: Radius.circular(wa), clockwise: false)
      ..close();
  }

  void _muscle(Canvas canvas, Path shape, BodyPart part) {
    final level = (levels[part] ?? 0).clamp(0.0, 1.0);
    final box = shape.getBounds();
    canvas.drawPath(shape, Paint()..color = Colors.white);
    if (level > 0) {
      // A full muscle has its waterline just out of sight.
      final top = box.bottom - (box.height + 3) * level;
      final water = Path()..moveTo(box.left, box.bottom);
      for (var x = box.left; x <= box.right + 2; x += 2) {
        water.lineTo(x, top + 2 * math.sin(x * .28 + t * 3));
      }
      water
        ..lineTo(box.right + 2, box.bottom)
        ..close();
      canvas.save();
      canvas.clipPath(shape);
      canvas.drawPath(
          water,
          Paint()
            ..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter,
                const [Color(0xFFBBA8F6), Color(0xFF9479EC)]));
      canvas.restore();
    }
    canvas.drawPath(
        shape,
        Paint()
          ..color = const Color(0x806E5AB8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
  }

  void _figure(Canvas canvas, double x, {required bool back}) {
    // One soft silhouette behind the muscles, so the body reads as one.
    var skin = _oval(x, 20, 37, 42);
    void add(Path path) => skin = Path.combine(PathOperation.union, skin, path);
    add(_box(x - 11, 32, 22, 26, 8));
    add(Path()
      ..moveTo(x - 12, 46)
      ..quadraticBezierTo(x - 48, 48, x - 54, 72)
      ..lineTo(x - 40, 96)
      ..quadraticBezierTo(x - 26, 130, x - 34, 178)
      ..lineTo(x + 34, 178)
      ..quadraticBezierTo(x + 26, 130, x + 40, 96)
      ..lineTo(x + 54, 72)
      ..quadraticBezierTo(x + 48, 48, x + 12, 46)
      ..close());
    for (final m in const [-1.0, 1.0]) {
      add(_limb(Offset(x + m * 44, 70), Offset(x + m * 62, 168), 15, 9));
      add(_oval(x + m * 63, 176, 17, 22));
      add(_limb(Offset(x + m * 17, 176), Offset(x + m * 20, 298), 19.5, 10));
      add(_box(x + m * 22 - 12, 294, 24, 14, 7));
    }
    canvas.drawPath(skin, Paint()..color = const Color(0xFFE3DBF9));

    for (final m in const [-1.0, 1.0]) {
      _muscle(
          canvas,
          _limb(Offset(x + m * 47, 88), Offset(x + m * 61, 160), 10.5, 6.5),
          BodyPart.arms);
      _muscle(
          canvas,
          _limb(Offset(x + m * 17.5, 182), Offset(x + m * 20, 288), 15.5, 7.5),
          BodyPart.legs);
      _muscle(canvas, _oval(x + m * 42, 65, 23, 23), BodyPart.shoulders);
    }
    if (back) {
      _muscle(
          canvas,
          Path()
            ..moveTo(x - 28, 54)
            ..quadraticBezierTo(x, 46, x + 28, 54)
            ..quadraticBezierTo(x + 38, 88, x + 25, 122)
            ..lineTo(x + 24, 154)
            ..quadraticBezierTo(x, 164, x - 24, 154)
            ..lineTo(x - 25, 122)
            ..quadraticBezierTo(x - 38, 88, x - 28, 54)
            ..close(),
          BodyPart.back);
    } else {
      _muscle(canvas, _box(x - 30, 58, 28.5, 36, 12), BodyPart.chest);
      _muscle(canvas, _box(x + 1.5, 58, 28.5, 36, 12), BodyPart.chest);
      _muscle(canvas, _box(x - 20, 98, 40, 58, 14), BodyPart.core);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _figure(canvas, 100, back: false);
    _figure(canvas, 260, back: true);
  }

  @override
  bool shouldRepaint(_BodyPainter old) => old.t != t || old.levels != levels;
}
