import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import '../models/yearly_wrap.dart' show BodyPart;

/// An anatomical front and back figure, 360 × 310. Each muscle is drawn with
/// its fibres. The parts in [colors] are filled with their colour; the rest
/// stay pale.
class BodyMap extends StatelessWidget {
  /// An untrained muscle.
  static const pale = Color(0xFFE9E4F5);

  final Map<BodyPart, Color> colors;
  const BodyMap({super.key, required this.colors});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(360, 310), painter: _BodyPainter(colors));
}

/// One muscle on the figure's right half: its outline, and the line its
/// fibres run along ([ax], [ay]) to ([bx], [by]). A null part stays pale.
class _Muscle {
  final BodyPart? part;
  final List<double> outline;
  final double ax, ay, bx, by;

  /// How far the fibres spread at each end: 1 is the muscle's full width.
  final double from, to;
  const _Muscle(this.part, this.outline, this.ax, this.ay, this.bx, this.by,
      {this.from = .35, this.to = .35});
}

/// Outlines are drawn on a figure 805 tall, measured from the body's midline,
/// for one side; the other side is its mirror image.
class _BodyPainter extends CustomPainter {
  final Map<BodyPart, Color> colors;
  const _BodyPainter(this.colors);

  static const _scale = 310 / 805;

  static const _torso = <double>[
    0, 78, 21, 82, 24, 108, 36, 130, 70, 143, 100, 147, 120, 166, 113, 215, //
    98, 238, 92, 270, 78, 318, 69, 348, 74, 384, 84, 425, 60, 446, 0, 440
  ];
  static const _arm = <double>[
    94, 147, 120, 157, 134, 190, 137, 228, 149, 266, 157, 302, 171, 340, //
    178, 382, 179, 424, 165, 428, 154, 398, 137, 350, 124, 314, 110, 270,
    100, 225, 90, 188
  ];
  static const _hand = <double>[
    163, 418, 180, 418, 188, 436, 191, 458, 180, 468, 166, 464, 160, 442 //
  ];

  /// Each finger, thumb first: from the palm to its tip.
  static const _fingers = <(Offset, Offset)>[
    (Offset(163, 432), Offset(152, 464)),
    (Offset(169, 456), Offset(166, 494)),
    (Offset(175, 458), Offset(175, 501)),
    (Offset(181, 458), Offset(183, 498)),
    (Offset(186, 454), Offset(190, 486)),
  ];
  static const _leg = <double>[
    3, 424, 40, 408, 78, 396, 91, 446, 92, 505, 83, 556, 74, 592, 82, 634, //
    79, 672, 67, 716, 60, 752, 41, 752, 38, 715, 30, 672, 29, 634, 34, 594,
    22, 548, 9, 490
  ];
  static const _foot = <double>[
    39, 742, 61, 742, 70, 768, 78, 788, 62, 799, 42, 798, 34, 786, 37, 764 //
  ];

  static const _front = <_Muscle>[
    // Neck and the top of the traps.
    _Muscle(null, [3, 126, 17, 92, 23, 92, 19, 122, 8, 136], 20, 92, 6, 132),
    _Muscle(
        BodyPart.back,
        [25, 110, 36, 130, 68, 144, 42, 147, 23, 137], //
        64,
        144,
        26,
        116),
    // Core: serratus, obliques, then the abs.
    _Muscle(
        BodyPart.core,
        [96, 224, 97, 242, 84, 250, 72, 240, 80, 228], //
        96,
        230,
        74,
        242),
    _Muscle(
        BodyPart.core,
        [93, 247, 92, 262, 80, 268, 68, 258, 76, 249], //
        92,
        252,
        70,
        260),
    _Muscle(
        BodyPart.core,
        [90, 267, 87, 282, 76, 286, 64, 275, 72, 267], //
        88,
        272,
        66,
        278),
    _Muscle(
        BodyPart.core,
        [
          48, 246, 60, 262, 74, 288, 85, 292, 77, 318, 68, 346, 71, 376, //
          60, 392, 48, 366, 45, 310
        ],
        78,
        296,
        52,
        380,
        from: .8,
        to: .5),
    _Muscle(BodyPart.core, [3, 234, 24, 228, 43, 238, 43, 260, 22, 264, 3, 264],
        4, 250, 42, 246,
        from: .8, to: .8),
    _Muscle(BodyPart.core, [3, 269, 23, 269, 43, 266, 43, 294, 22, 298, 3, 297],
        4, 283, 42, 280,
        from: .8, to: .8),
    _Muscle(BodyPart.core, [3, 302, 23, 303, 43, 300, 43, 330, 22, 334, 3, 334],
        4, 318, 42, 316,
        from: .8, to: .8),
    _Muscle(
        BodyPart.core,
        [3, 339, 23, 339, 44, 336, 45, 366, 30, 398, 10, 424, 3, 426],
        20,
        340,
        8,
        420,
        from: .8,
        to: .3),
    // Chest, gathering towards the shoulder.
    _Muscle(
        BodyPart.chest,
        [
          3, 160, 18, 150, 50, 148, 80, 154, 96, 172, 99, 198, 84, 218, //
          56, 229, 26, 227, 3, 214
        ],
        2,
        190,
        100,
        180,
        from: 1,
        to: .28),
    // Arms.
    _Muscle(
        BodyPart.arms,
        [131, 226, 139, 236, 148, 268, 153, 300, 146, 300, 142, 262],
        134,
        230,
        150,
        298),
    _Muscle(
        BodyPart.arms,
        [
          105, 214, 118, 232, 131, 230, 141, 258, 146, 288, 140, 310, //
          128, 302, 115, 272
        ],
        114,
        220,
        140,
        308,
        from: .3,
        to: .2),
    _Muscle(
        BodyPart.arms,
        [
          146, 300, 154, 296, 168, 324, 177, 364, 175, 402, 167, 386, //
          157, 350, 146, 322
        ],
        150,
        298,
        173,
        398),
    _Muscle(
        BodyPart.arms,
        [
          127, 308, 141, 316, 154, 352, 165, 392, 172, 420, 164, 422, //
          152, 392, 137, 350
        ],
        132,
        310,
        168,
        420,
        from: .5,
        to: .2),
    // Shoulders: the front and side heads.
    _Muscle(
        BodyPart.shoulders,
        [
          82, 149, 103, 150, 113, 172, 114, 202, 107, 222, 99, 204, //
          97, 174
        ],
        92,
        150,
        108,
        218,
        from: .7,
        to: .15),
    _Muscle(
        BodyPart.shoulders,
        [
          105, 150, 122, 160, 133, 190, 133, 216, 122, 230, 111, 220, //
          118, 198, 116, 170
        ],
        112,
        152,
        120,
        228,
        from: .7,
        to: .15),
    // Legs.
    _Muscle(
        BodyPart.legs,
        [
          6, 432, 22, 414, 44, 402, 50, 418, 42, 458, 33, 506, 24, 536, //
          13, 490
        ],
        40,
        408,
        22,
        530,
        from: .7,
        to: .2),
    _Muscle(
        BodyPart.legs,
        [
          72, 404, 82, 416, 90, 452, 91, 502, 83, 548, 73, 576, 66, 552, //
          69, 492, 66, 440
        ],
        74,
        408,
        74,
        574,
        from: .5,
        to: .2),
    _Muscle(
        BodyPart.legs,
        [
          57, 404, 66, 430, 69, 490, 63, 545, 55, 572, 46, 546, 41, 492, //
          46, 440
        ],
        57,
        408,
        55,
        570,
        from: .25,
        to: .2),
    _Muscle(
        BodyPart.legs,
        [39, 494, 46, 548, 53, 578, 44, 594, 32, 580, 27, 546, 32, 512], //
        38,
        500,
        46,
        590),
    _Muscle(
        null,
        [45, 594, 54, 582, 64, 592, 63, 606, 54, 613, 45, 606], //
        54,
        584,
        54,
        612),
    _Muscle(
        BodyPart.legs,
        [33, 610, 43, 622, 45, 664, 41, 704, 33, 672, 30, 636],
        36,
        614,
        40,
        700),
    _Muscle(
        BodyPart.legs,
        [
          52, 616, 64, 620, 69, 660, 62, 706, 54, 742, 49, 712, //
          48, 660
        ],
        56,
        618,
        54,
        738,
        from: .4,
        to: .1),
    _Muscle(
        BodyPart.legs,
        [69, 612, 78, 630, 79, 668, 67, 712, 71, 664, 68, 634], //
        72,
        616,
        68,
        708),
  ];

  static const _rear = <_Muscle>[
    // Lower back, lats and the shoulder blades, then the traps over them.
    _Muscle(
        BodyPart.back,
        [
          2, 278, 13, 290, 20, 326, 34, 354, 31, 384, 14, 398, 2, 402 //
        ],
        6,
        282,
        16,
        396),
    _Muscle(
        BodyPart.back,
        [
          20, 244, 46, 210, 72, 220, 99, 230, 95, 264, 80, 308, 62, 338, //
          38, 350, 21, 322, 14, 280
        ],
        98,
        226,
        26,
        326,
        from: .12,
        to: 1),
    _Muscle(
        BodyPart.back,
        [
          48, 192, 66, 171, 86, 176, 106, 206, 98, 224, 72, 215, 47, 206 //
        ],
        50,
        200,
        102,
        214,
        from: .8,
        to: .3),
    _Muscle(
        BodyPart.back,
        [
          0, 98, 15, 98, 25, 122, 62, 139, 92, 149, 66, 167, 42, 190, //
          22, 236, 0, 280
        ],
        84,
        149,
        2,
        196,
        from: .1,
        to: 1),
    _Muscle(
        BodyPart.core,
        [
          64, 338, 79, 312, 71, 346, 74, 378, 56, 380, 40, 357 //
        ],
        72,
        324,
        58,
        378),
    // Arms: the triceps' two heads, then the forearm.
    _Muscle(
        BodyPart.arms,
        [
          102, 214, 115, 226, 126, 260, 131, 296, 121, 298, 111, 270 //
        ],
        108,
        220,
        127,
        296),
    _Muscle(
        BodyPart.arms,
        [
          118, 228, 131, 226, 142, 248, 148, 280, 143, 302, 134, 296, //
          129, 262
        ],
        124,
        228,
        140,
        300),
    _Muscle(
        BodyPart.arms,
        [
          146, 298, 157, 302, 170, 338, 178, 382, 174, 416, 163, 382, //
          151, 346
        ],
        150,
        300,
        173,
        412),
    _Muscle(
        BodyPart.arms,
        [
          126, 304, 142, 306, 150, 346, 162, 386, 169, 420, 159, 410, //
          139, 356
        ],
        132,
        306,
        166,
        418),
    _Muscle(
        BodyPart.shoulders,
        [
          84, 154, 104, 150, 123, 163, 134, 194, 131, 222, 119, 227, //
          104, 200, 88, 175
        ],
        88,
        160,
        124,
        224,
        from: .7,
        to: .15),
    // Legs: glutes, hamstrings, calves.
    _Muscle(
        BodyPart.legs,
        [84, 432, 91, 470, 90, 522, 81, 562, 83, 500], //
        86,
        440,
        83,
        556),
    _Muscle(
        BodyPart.legs,
        [
          46, 462, 68, 458, 81, 478, 82, 530, 73, 578, 63, 602, 56, 562, //
          48, 510
        ],
        58,
        462,
        64,
        598,
        from: .6,
        to: .2),
    _Muscle(
        BodyPart.legs,
        [
          11, 464, 42, 464, 47, 510, 52, 560, 41, 602, 31, 578, 20, 526 //
        ],
        28,
        466,
        40,
        598,
        from: .6,
        to: .2),
    _Muscle(
        BodyPart.legs,
        [
          4, 398, 30, 382, 58, 380, 78, 402, 84, 434, 70, 458, 40, 467, //
          13, 462, 3, 442
        ],
        10,
        402,
        78,
        446,
        from: .8,
        to: .6),
    _Muscle(
        BodyPart.legs,
        [
          35, 688, 48, 700, 62, 698, 74, 680, 62, 722, 57, 750, 45, 750, //
          41, 720
        ],
        52,
        694,
        51,
        748,
        from: .8,
        to: .1),
    _Muscle(
        BodyPart.legs,
        [
          35, 606, 51, 602, 54, 650, 49, 692, 35, 676, 28, 638 //
        ],
        44,
        604,
        44,
        690),
    _Muscle(
        BodyPart.legs,
        [
          55, 602, 71, 606, 82, 640, 76, 674, 62, 690, 56, 652 //
        ],
        63,
        604,
        66,
        688),
  ];

  /// A smooth closed shape through [points].
  static Path _smooth(List<double> points) {
    final n = points.length ~/ 2;
    Offset at(int i) => Offset(points[i % n * 2], points[i % n * 2 + 1]);
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 0; i < n; i++) {
      final a = at(i + n - 1), b = at(i), c = at(i + 1), d = at(i + 2);
      final p = b + (c - a) / 6.5, q = c - (d - b) / 6.5;
      path.cubicTo(p.dx, p.dy, q.dx, q.dy, c.dx, c.dy);
    }
    return path..close();
  }

  static Path? _skinPath;
  static Path get _skin => _skinPath ??= [_torso, _arm, _hand, _leg, _foot]
      .map(_smooth)
      .reduce((a, b) => Path.combine(PathOperation.union, a, b));

  static final _shapes = <_Muscle, Path>{};

  void _muscle(Canvas canvas, _Muscle muscle) {
    final shape = _shapes[muscle] ??= _smooth(muscle.outline);
    final color = colors[muscle.part] ?? BodyMap.pale;
    final light = Color.lerp(color, Colors.white, .42)!;
    final dark = Color.lerp(color, const Color(0xFF24124F), .36)!;
    final a = Offset(muscle.ax, muscle.ay), b = Offset(muscle.bx, muscle.by);
    final along = b - a;
    final across = Offset(-along.dy, along.dx) / along.distance;

    // How wide the muscle is on each side of its fibres' line.
    var low = 0.0, high = 0.0;
    for (var i = 0; i < muscle.outline.length; i += 2) {
      final p = Offset(muscle.outline[i], muscle.outline[i + 1]) - a;
      final side = p.dx * across.dx + p.dy * across.dy;
      low = math.min(low, side);
      high = math.max(high, side);
    }
    final middle = a + along / 2;

    canvas.save();
    canvas.clipPath(shape);
    // Rounded: lit along one side, in shadow on the other.
    canvas.drawPath(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(
              middle + across * low,
              middle + across * high,
              [dark, color, light, color, dark],
              const [0, .24, .46, .72, 1]));
    final fibre = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final count = math.max(5, ((high - low) / 4.2).round());
    for (var i = 0; i <= count; i++) {
      final side = low + (high - low) * i / count;
      final start = a + across * side * muscle.from - along * .04;
      final end = b + across * side * muscle.to + along * .04;
      final belly = across * side * 1.18;
      fibre.color = i.isEven
          ? dark.withValues(alpha: .42)
          : Colors.white.withValues(alpha: .26);
      canvas.drawPath(
          Path()
            ..moveTo(start.dx, start.dy)
            ..cubicTo(
                a.dx + along.dx * .33 + belly.dx,
                a.dy + along.dy * .33 + belly.dy,
                a.dx + along.dx * .67 + belly.dx,
                a.dy + along.dy * .67 + belly.dy,
                end.dx,
                end.dy),
          fibre);
    }
    // A darker rim, so each muscle stands out from the next.
    canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = dark.withValues(alpha: .3));
    canvas.restore();
    canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withValues(alpha: .9));
  }

  void _figure(Canvas canvas, double x, List<_Muscle> muscles) {
    final skin = Paint()
      ..shader = ui.Gradient.linear(
          const Offset(-190, 0),
          const Offset(190, 0),
          const [Color(0xFFCFC5E8), Color(0xFFE6E0F4), Color(0xFFCFC5E8)],
          const [0, .5, 1]);
    canvas.save();
    canvas.translate(x, 0);
    canvas.scale(_scale);
    final head = _smooth(const [
      0, 4, 20, 9, 32, 30, 32, 54, 25, 78, 12, 95, 0, 99, //
      -12, 95, -25, 78, -32, 54, -32, 30, -20, 9
    ]);
    for (final side in const [1.0, -1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      canvas.drawOval(const Rect.fromLTWH(28, 44, 10, 21), skin);
      canvas.drawPath(_skin, skin);
      for (final (from, to) in _fingers) {
        canvas.drawLine(
            from,
            to,
            Paint()
              ..color = const Color(0xFFD1C7E9)
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 6.4);
      }
      canvas.restore();
    }
    canvas.drawPath(
        head,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(0, 38), 62,
              const [Color(0xFFF0EBFA), Color(0xFFD0C6E9)]));
    for (final side in const [1.0, -1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      for (final muscle in muscles) {
        _muscle(canvas, muscle);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    _figure(canvas, 96, _front);
    _figure(canvas, 264, _rear);
  }

  @override
  bool shouldRepaint(_BodyPainter old) => !mapEquals(old.colors, colors);
}
