import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// How Drip is standing and feeling at one moment.
class DripPose {
  /// Arms: 0 hangs down as drawn, 1 is straight up in a cheer.
  final double leftArm, rightArm;

  /// Feet off the ground, as a share of Drip's size.
  final double leftFoot, rightFoot;

  /// Body tilt in radians, and its shift as a share of Drip's size.
  final double lean, dx, dy;

  /// 1 is the big smile, 0 a straight face, -1 a frown with worried brows.
  final double mood;

  /// Eyelids: 0 open, 1 shut.
  final double lids;

  const DripPose(
      {this.leftArm = 0,
      this.rightArm = 0,
      this.leftFoot = 0,
      this.rightFoot = 0,
      this.lean = 0,
      this.dx = 0,
      this.dy = 0,
      this.mood = 1,
      this.lids = 0});

  static const rest = DripPose();

  static DripPose lerp(DripPose a, DripPose b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    double mix(double x, double y) => lerpDouble(x, y, t)!;
    return DripPose(
        leftArm: mix(a.leftArm, b.leftArm),
        rightArm: mix(a.rightArm, b.rightArm),
        leftFoot: mix(a.leftFoot, b.leftFoot),
        rightFoot: mix(a.rightFoot, b.rightFoot),
        lean: mix(a.lean, b.lean),
        dx: mix(a.dx, b.dx),
        dy: mix(a.dy, b.dy),
        mood: mix(a.mood, b.mood),
        lids: mix(a.lids, b.lids));
  }
}

/// Drip as a glass that fills with water: an empty body, a full body and a
/// moving waterline between them, with arms, feet and a face that move on
/// their own. Everything is a pure function of its values, so a film and its
/// exported video draw exactly the same frames.
class DripFill extends StatelessWidget {
  static const _folder = 'assets/drip/fill_';
  static const dumbbellPicture = '${_folder}dumbbell.webp';
  static const pictures = [
    '${_folder}body_full.webp',
    '${_folder}body_empty.webp',
    '${_folder}arm_left_full.webp',
    '${_folder}arm_left_empty.webp',
    '${_folder}arm_right_full.webp',
    '${_folder}arm_right_empty.webp',
    '${_folder}leg_left.webp',
    '${_folder}leg_right.webp',
    dumbbellPicture,
  ];

  /// Below this the dumbbell would float in front of Drip's face.
  static const dumbbellLevel = .72;

  /// Where droplets go in: the tip, as a share of the picture.
  static const tip = Offset(.585, .05);

  // Joints, as shares of the picture.
  static const _hips = Offset(.475, .8);
  static const _leftShoulder = Offset(.248, .64);
  static const _rightShoulder = Offset(.748, .647);
  static const _armSwing = 1.35;

  final double size;

  /// 0 is a puddle at the bottom, 1 is filled to the tip.
  final double level;

  /// Film time in seconds, for the waves and the floating dumbbell.
  final double t;

  /// How rough the water is: 0 still, 1 gentle, more after a pour.
  final double slosh;

  /// The dumbbell's fall into the water: 0 above Drip, 1 floating inside.
  /// Null leaves it out.
  final double? dumbbell;

  final DripPose pose;

  const DripFill(
      {super.key,
      required this.size,
      required this.level,
      this.t = 0,
      this.slosh = 0,
      this.dumbbell,
      this.pose = DripPose.rest});

  /// The waterline's height at [level], as a share of the picture from the
  /// top. The feet are always full.
  static double waterline(double level) =>
      .72 + (-.03 - .72) * level.clamp(0.0, 1.0);

  /// Where the tip is once the body leans and shifts with [pose].
  static Offset tipFor(DripPose pose) {
    final from = tip - _hips;
    final c = math.cos(pose.lean), s = math.sin(pose.lean);
    return _hips +
        Offset(from.dx * c - from.dy * s + pose.dx,
            from.dx * s + from.dy * c + pose.dy);
  }

  static Alignment _at(Offset share) =>
      Alignment(share.dx * 2 - 1, share.dy * 2 - 1);

  Widget _picture(String name, {double? width, BoxFit fit = BoxFit.fill}) =>
      Image.asset(name.startsWith('assets') ? name : '$_folder$name.webp',
          width: width ?? size,
          height: width ?? size,
          fit: fit,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          excludeFromSemantics: true);

  @override
  Widget build(BuildContext context) {
    final water = waterline(level);
    final drop = dumbbell;
    const bell = .155;
    final rest = math.max(water + .1, .37) + .006 * slosh * math.sin(t * 3.2);
    // Falls faster as it goes, like the real thing.
    final y = drop == null ? 0.0 : -.12 + (rest + .12) * drop * drop;
    final clip = _Water(water, t, slosh);

    // A raised arm also reaches out a little, clear of the round body.
    Widget arm(String side, Offset shoulder, double raise, double out) =>
        Transform.translate(
            offset: Offset(out * .022, -.012) * size * raise.clamp(0.0, 1.0),
            child: Transform.rotate(
                angle: -out * raise * _armSwing,
                alignment: _at(shoulder),
                child: Stack(children: [
                  _picture('arm_${side}_empty'),
                  ClipPath(clipper: clip, child: _picture('arm_${side}_full')),
                ])));
    Widget body(String name, Color lid) => CustomPaint(
        foregroundPainter: _Face(pose.mood, pose.lids, lid),
        child: _picture(name));

    return SizedBox.square(
      dimension: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Transform.translate(
            offset: Offset(0, -pose.leftFoot * size),
            child: _picture('leg_left')),
        Transform.translate(
            offset: Offset(0, -pose.rightFoot * size),
            child: _picture('leg_right')),
        Transform.translate(
          offset: Offset(pose.dx, pose.dy) * size,
          child: Transform.rotate(
            angle: pose.lean,
            alignment: _at(_hips),
            child: Stack(clipBehavior: Clip.none, children: [
              arm('left', _leftShoulder, pose.leftArm, -1),
              arm('right', _rightShoulder, pose.rightArm, 1),
              body('body_empty', const Color(0xFFDCD2F8)),
              ClipPath(
                  clipper: clip,
                  child: body('body_full', const Color(0xFFBEA5F2))),
              if (drop != null)
                Positioned(
                  left: size * (.532 - bell / 2),
                  top: size * (y - bell / 2),
                  child: Transform.rotate(
                      angle:
                          (1 - drop) * -1.2 + .08 * slosh * math.sin(t * 2.3),
                      child: _picture(dumbbellPicture,
                          width: size * bell, fit: BoxFit.contain)),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Brows, eyelids and mouth. The eyes are part of the pictures.
class _Face extends CustomPainter {
  final double mood, lids;
  final Color lid;
  const _Face(this.mood, this.lids, this.lid);

  static const _dark = Color(0xFF35184F);
  static const _brow = Color(0xFF8A50C6);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width);
    final smile = mood.clamp(0.0, 1.0);
    final sad = (-mood).clamp(0.0, 1.0);
    final joy = lids * smile;
    Offset mix(Offset a, Offset flat, Offset frown) =>
        sad > 0 ? Offset.lerp(flat, frown, sad)! : Offset.lerp(flat, a, smile)!;

    // Eyelids come down over the eyes; happy ones shut into little arches.
    final shut = math.max(lids, sad * .2);
    if (shut > .01) {
      for (final (center, tilt) in const [
        (Offset(.374, .523), 1.0),
        (Offset(.616, .565), -1.0)
      ]) {
        final eye = Rect.fromCenter(center: center, width: .146, height: .154);
        final edge = eye.top + eye.height * shut;
        // Worried lids slope down towards the outside.
        final slope = .018 * sad * tilt;
        canvas.save();
        canvas.clipPath(Path()..addOval(eye));
        canvas.drawPath(
            Path()
              ..moveTo(eye.left, eye.top)
              ..lineTo(eye.right, eye.top)
              ..lineTo(eye.right, edge - slope)
              ..quadraticBezierTo(
                  center.dx, edge + .014 * (1 - shut), eye.left, edge + slope)
              ..close(),
            Paint()..color = lid);
        canvas.restore();
        if (shut > .9) {
          // A soft edge, so a shut eye melts into the water around it.
          canvas.drawOval(
              eye,
              Paint()
                ..color = lid
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .012));
        }
        if (shut > .55) {
          final p = ((shut - .55) / .45).clamp(0.0, 1.0);
          final low = center.dy + .026;
          canvas.drawPath(
              Path()
                ..moveTo(center.dx - .056, low)
                ..quadraticBezierTo(
                    center.dx, low + .03 - .105 * joy, center.dx + .056, low),
              Paint()
                ..color = _dark.withValues(alpha: p)
                ..style = PaintingStyle.stroke
                ..strokeCap = StrokeCap.round
                ..strokeWidth = .015);
        }
      }
    }

    // Brows lift with joy; worried ones rise in the middle.
    final up = Offset(0, -.012 * joy);
    void brow(Offset from, Offset bend, Offset to) {
      final line = Path()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, to.dx, to.dy);
      canvas.drawPath(
          line,
          Paint()
            ..color = _brow
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = .019);
      canvas.drawPath(
          line.shift(const Offset(-.001, -.004)),
          Paint()
            ..color = const Color(0x66C9A4F0)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = .006);
    }

    Offset worry(Offset a, double x, double y) => a + Offset(x, y) * sad + up;
    brow(
        worry(const Offset(.355, .433), -.012, .008),
        worry(const Offset(.388, .403), .004, -.004),
        worry(const Offset(.427, .418), .006, -.034));
    brow(
        worry(const Offset(.614, .455), -.006, -.034),
        worry(const Offset(.655, .452), -.004, -.002),
        worry(const Offset(.675, .492), .014, .008));

    // The mouth: an open smile that closes to a line, then turns down.
    final left = mix(const Offset(.439, .607), const Offset(.446, .638),
        const Offset(.448, .661));
    final right = mix(const Offset(.534, .618), const Offset(.53, .645),
        const Offset(.525, .669));
    final top = mix(const Offset(.488, .626), const Offset(.488, .643),
        const Offset(.489, .612));
    final lowLeft = mix(const Offset(.439, .672), const Offset(.474, .643),
        const Offset(.475, .632));
    final lowRight = mix(const Offset(.52, .706), const Offset(.504, .646),
        const Offset(.502, .635));
    final mouth = Path()
      ..moveTo(left.dx, left.dy)
      ..quadraticBezierTo(top.dx, top.dy, right.dx, right.dy)
      ..cubicTo(
          lowRight.dx, lowRight.dy, lowLeft.dx, lowLeft.dy, left.dx, left.dy)
      ..close();
    canvas.drawPath(
        mouth,
        Paint()
          ..color = _dark
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = .012);
    canvas.drawPath(mouth, Paint()..color = _dark);
    if (smile > .3) {
      canvas.save();
      canvas.clipPath(mouth);
      final tongue = Rect.fromCenter(
          center: const Offset(.482, .664), width: .074, height: .044);
      canvas.drawOval(
          tongue,
          Paint()
            ..shader = const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFD87BDD), Color(0xFFA94DB8)])
                .createShader(tongue));
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Face old) =>
      old.mood != mood || old.lids != lids || old.lid != lid;
}

/// Everything under a wavy waterline.
class _Water extends CustomClipper<Path> {
  final double y, t, slosh;
  const _Water(this.y, this.t, this.slosh);

  @override
  Path getClip(Size size) {
    final path = Path()..moveTo(0, size.height);
    const steps = 32;
    for (var i = 0; i <= steps; i++) {
      final x = i / steps;
      final wave = slosh *
          (.007 * math.sin(x * 13 + t * 5) + .003 * math.sin(x * 29 - t * 7));
      path.lineTo(x * size.width, (y + wave) * size.height);
    }
    return path
      ..lineTo(size.width, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_Water old) =>
      old.y != y || old.slosh != slosh || (slosh > 0 && old.t != t);
}
