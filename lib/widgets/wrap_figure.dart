import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Movements the wrap film can animate. Each is a side-on figure with
/// circular plates, timed by the film clock so export matches playback.
enum WrapMove { squat, press, curl, hinge, pull, run }

/// Picks the closest movement for an exercise name.
WrapMove wrapMoveFor(String name, {String? type}) {
  final n = name.toLowerCase();
  if (RegExp(r'squat|lunge|leg press|step[ -]?up|split|hack').hasMatch(n)) {
    return WrapMove.squat;
  }
  if (type == 'cardio' ||
      RegExp(r'\b(run|jog|treadmill|sprint|walk|bike|cycl|elliptical|stair)')
          .hasMatch(n)) {
    return WrapMove.run;
  }
  if (n.contains('curl')) return WrapMove.curl;
  if (RegExp(r'pull[ -]?up|chin[ -]?up|pulldown|pull-down|lat ').hasMatch(n)) {
    return WrapMove.pull;
  }
  if (RegExp(r'deadlift|\brdl\b|good morning|swing|\brow|hip thrust|hinge')
      .hasMatch(n)) {
    return WrapMove.hinge;
  }
  return WrapMove.press;
}

/// Draws one moment of [move] at [seconds] into the clip. Lifts repeat
/// every [rep] seconds, starting at the top of the movement.
class WrapFigure extends StatelessWidget {
  final WrapMove move;
  final double seconds;
  final double size;
  const WrapFigure(
      {super.key, required this.move, required this.seconds, this.size = 200});

  static const rep = 1.3;

  /// 0 at the top of a rep, 1 at the bottom.
  static double depth(double seconds) =>
      (1 - math.cos(2 * math.pi * seconds / rep)) / 2;

  @override
  Widget build(BuildContext context) => SizedBox(
      width: size,
      height: size * 1.1,
      child: CustomPaint(painter: _FigurePainter(move, seconds)));
}

class _Pose {
  final Offset head, shoulder, hip;
  final List<Offset> arm, armBack, leg, legBack; // joint chains
  final Offset? weight;
  final double weightRadius;
  const _Pose(
      {required this.head,
      required this.shoulder,
      required this.hip,
      required this.arm,
      required this.armBack,
      required this.leg,
      required this.legBack,
      this.weight,
      this.weightRadius = 22});
}

class _FigurePainter extends CustomPainter {
  final WrapMove move;
  final double s;
  _FigurePainter(this.move, this.s);

  // Bone lengths in a 200 × 220 space; the ground is at y = 200.
  static const torso = 52.0, upper = 28.0, fore = 26.0, thigh = 36.0;
  static const shin = 36.0, ground = 200.0;

  /// Two-bone reach from [a] towards [c]: returns the middle joint and the
  /// end, which stops short if [c] is out of reach.
  static (Offset, Offset) reach(Offset a, Offset c, double l1, double l2,
      {bool forward = true}) {
    final d = c - a;
    final len = d.distance;
    final dist = len.clamp(1.0, l1 + l2 - .01);
    final dir = len == 0 ? const Offset(0, 1) : d / len;
    final end = a + dir * dist;
    final cosA =
        ((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist)).clamp(-1.0, 1.0);
    final base = math.atan2(dir.dy, dir.dx);
    final angle = base + (forward ? -math.acos(cosA) : math.acos(cosA));
    return (a + Offset(math.cos(angle), math.sin(angle)) * l1, end);
  }

  static Offset _lean(Offset from, double angle, double length) =>
      from + Offset(math.sin(angle), -math.cos(angle)) * length;

  _Pose _pose() {
    final p = WrapFigure.depth(s);
    switch (move) {
      case WrapMove.squat:
        const ankle = Offset(100, ground);
        final hip = Offset(100 - 26 * p, 128 + 34 * p);
        final (knee, foot) = reach(hip, ankle, thigh, shin);
        final lean = .12 + .55 * p;
        final shoulder = _lean(hip, lean, torso);
        final bar = shoulder + const Offset(-3, 3);
        final (elbow, hand) = reach(
            shoulder, bar + const Offset(8, 2), upper, fore,
            forward: false);
        return _Pose(
            head: _lean(shoulder, lean, 17),
            shoulder: shoulder,
            hip: hip,
            arm: [shoulder, elbow, hand],
            armBack: [shoulder, elbow + const Offset(-3, -2), hand],
            leg: [hip, knee, foot],
            legBack: [
              hip,
              knee + const Offset(-5, -1),
              foot + const Offset(-5, 0)
            ],
            weight: bar,
            weightRadius: 24);
      case WrapMove.press:
        const hip = Offset(100, 128);
        const shoulder = Offset(100, 76);
        final hand =
            Offset.lerp(const Offset(104, 22), const Offset(112, 74), p)!;
        final (elbow, end) = reach(shoulder, hand, upper, fore);
        return _Pose(
            head: const Offset(98, 59),
            shoulder: shoulder,
            hip: hip,
            arm: [shoulder, elbow, end],
            armBack: [
              shoulder,
              elbow + const Offset(-4, 1),
              end + const Offset(-4, 0)
            ],
            leg: const [hip, Offset(102, 164), Offset(102, ground)],
            legBack: const [hip, Offset(96, 164), Offset(94, ground)],
            weight: end,
            weightRadius: 22);
      case WrapMove.curl:
        const hip = Offset(100, 128);
        const shoulder = Offset(100, 76);
        const elbow = Offset(102, 104);
        final a = math.pi / 2 - 2.5 * p;
        final hand = elbow + Offset(math.cos(a), math.sin(a)) * fore;
        return _Pose(
            head: const Offset(99, 59),
            shoulder: shoulder,
            hip: hip,
            arm: [shoulder, elbow, hand],
            armBack: [
              shoulder,
              elbow + const Offset(-5, 0),
              hand + const Offset(-5, 0)
            ],
            leg: const [hip, Offset(102, 164), Offset(102, ground)],
            legBack: const [hip, Offset(96, 164), Offset(94, ground)],
            weight: hand,
            weightRadius: 12);
      case WrapMove.hinge:
        const ankle = Offset(100, ground);
        final hip = Offset(100 - 30 * p, 128 + 14 * p);
        final (knee, foot) = reach(hip, ankle, thigh, shin);
        final lean = 1.25 * p;
        final shoulder = _lean(hip, lean, torso);
        final hand = Offset(shoulder.dx + 2, math.min(shoulder.dy + 54, 178));
        final (elbow, end) = reach(shoulder, hand, upper, fore);
        return _Pose(
            head: _lean(shoulder, lean, 17),
            shoulder: shoulder,
            hip: hip,
            arm: [shoulder, elbow, end],
            armBack: [
              shoulder,
              elbow + const Offset(-4, 0),
              end + const Offset(-4, 0)
            ],
            leg: [hip, knee, foot],
            legBack: [
              hip,
              knee + const Offset(-5, -1),
              foot + const Offset(-5, 0)
            ],
            weight: end,
            weightRadius: 24);
      case WrapMove.pull:
        final shoulder = Offset(100, 74 - 34 * p);
        final (elbow, hand) =
            reach(shoulder, const Offset(108, 26), upper, fore);
        final (elbowB, handB) =
            reach(shoulder, const Offset(92, 26), upper, fore, forward: false);
        final hip = shoulder + const Offset(0, torso);
        final knee = hip + const Offset(4, 34);
        return _Pose(
            head: shoulder + const Offset(0, -17),
            shoulder: shoulder,
            hip: hip,
            arm: [shoulder, elbow, hand],
            armBack: [shoulder, elbowB, handB],
            leg: [hip, knee, knee + const Offset(-16, 30)],
            legBack: [
              hip,
              knee + const Offset(-5, 0),
              knee + const Offset(-20, 28)
            ],
            weight: null);
      case WrapMove.run:
        final phase = 2 * math.pi * s / .72;
        final hip = Offset(100, 122 + 4 * math.sin(phase * 2).abs());
        const lean = .22;
        final shoulder = _lean(hip, lean, torso);
        List<Offset> leg(double f) {
          final swing = math.sin(f);
          final lift = math.max(0.0, math.cos(f));
          final foot = Offset(hip.dx + 30 * swing, ground - 2 - 22 * lift);
          final (knee, end) = reach(hip, foot, thigh, shin);
          return [hip, knee, end];
        }

        List<Offset> arm(double f) {
          final a = .9 * math.sin(f + math.pi);
          final elbow = shoulder + Offset(math.sin(a), math.cos(a)) * upper;
          final hand =
              elbow + Offset(math.sin(a + 1.6), math.cos(a + 1.6)) * fore * .9;
          return [shoulder, elbow, hand];
        }

        return _Pose(
            head: _lean(shoulder, lean, 17),
            shoulder: shoulder,
            hip: hip,
            arm: arm(phase),
            armBack: arm(phase + math.pi),
            leg: leg(phase),
            legBack: leg(phase + math.pi));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200);
    final pose = _pose();

    Paint limb(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    void chain(List<Offset> points, Paint paint) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }

    void plate(Offset at, double r, {bool back = false}) {
      canvas.drawCircle(at, r,
          Paint()..color = back ? const Color(0xFFFFB3B6) : AppColors.coral);
      canvas.drawCircle(
          at,
          r * .55,
          Paint()
            ..color = back ? const Color(0xFFFFD0D2) : const Color(0xFFFF7A80));
      canvas.drawCircle(at, r * .2, Paint()..color = AppColors.lime);
    }

    // Ground shadow and, for pull-ups, the bar.
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(pose.hip.dx + 4, ground + 6),
            width: 110,
            height: 12),
        Paint()..color = AppColors.ink.withValues(alpha: .08));
    if (move == WrapMove.pull) {
      canvas.drawLine(
          const Offset(56, 24), const Offset(144, 24), limb(AppColors.ink, 6));
    }

    const back = Color(0xFFB9A8F2);
    chain(pose.legBack, limb(back, 11));
    chain(pose.armBack, limb(back, 9));
    if (move == WrapMove.curl && pose.weight != null) {
      plate(pose.weight! + const Offset(-5, 0), pose.weightRadius, back: true);
    }
    chain(pose.leg, limb(AppColors.ink, 12));
    canvas.drawLine(pose.hip, pose.shoulder, limb(AppColors.ink, 14));
    canvas.drawCircle(pose.head, 12, Paint()..color = AppColors.ink);
    if (move != WrapMove.curl && pose.weight != null) {
      // Bar seen end-on: the plate sits behind the near arm.
      plate(pose.weight!, pose.weightRadius);
    }
    chain(pose.arm, limb(AppColors.ink, 10));
    if (move == WrapMove.curl && pose.weight != null) {
      plate(pose.weight!, pose.weightRadius);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FigurePainter old) => old.s != s || old.move != move;
}
