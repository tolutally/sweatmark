import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// How Drip looks right now.
enum DripMood {
  /// Friendly hello: a little wave of the body.
  hello,

  /// Waiting for an answer from AI: eyes up, three dots.
  thinking,

  /// Got an answer: a small bounce.
  happy,

  /// Step done: a jump with sparkles.
  cheer,

  /// Coming back after a break: sleepy eyes and a "z".
  sleepy,
}

/// Drip, SweatMark's sweat-drop guide: a lavender drop with lime cheeks,
/// drawn in code so it can blink, bounce and cheer. Stays still when the
/// system asks for reduced motion.
class Drip extends StatefulWidget {
  final DripMood mood;
  final double size;
  const Drip({super.key, this.mood = DripMood.hello, this.size = 88});

  @override
  State<Drip> createState() => _DripState();
}

class _DripState extends State<Drip> with TickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));
  late final AnimationController _blink = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 160));
  Timer? _blinkTimer;
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still != _still || (!still && !_motion.isAnimating)) {
      _still = still;
      _start();
    }
  }

  @override
  void didUpdateWidget(Drip old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _start();
  }

  void _start() {
    _blinkTimer?.cancel();
    if (_still) {
      _motion.stop();
      _motion.value = 0;
      return;
    }
    switch (widget.mood) {
      case DripMood.cheer:
      case DripMood.happy:
        _motion.duration =
            Duration(milliseconds: widget.mood == DripMood.cheer ? 700 : 900);
        _motion.forward(from: 0).whenComplete(() {
          if (mounted && !_still) _motion.repeat();
        });
      default:
        _motion.duration = const Duration(milliseconds: 1800);
        _motion.repeat();
    }
    _scheduleBlink();
  }

  void _scheduleBlink() {
    if (widget.mood == DripMood.sleepy) return;
    _blinkTimer = Timer(
        Duration(milliseconds: 2200 + math.Random().nextInt(2400)), () async {
      if (!mounted) return;
      await _blink.forward(from: 0);
      if (!mounted) return;
      await _blink.reverse();
      if (mounted) _scheduleBlink();
    });
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _motion.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Drip, your SweatMark guide',
      image: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_motion, _blink]),
          builder: (context, _) => CustomPaint(
              painter: DripPainter(
                  mood: widget.mood, t: _motion.value, blink: _blink.value)),
        ),
      ),
    );
  }
}

/// Paints Drip. [t] runs 0→1 through one loop of the mood's motion; [blink]
/// closes the eyes (0 open, 1 shut).
class DripPainter extends CustomPainter {
  final DripMood mood;
  final double t;
  final double blink;
  const DripPainter({required this.mood, this.t = 0, this.blink = 0});

  static const body = AppColors.lavender;
  static const deep = AppColors.lavender;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final wave = math.sin(t * 2 * math.pi);
    var dy = 0.0, tilt = 0.0, squash = 1.0;
    switch (mood) {
      case DripMood.hello:
        tilt = wave * 0.07;
        dy = -wave.abs() * s * 0.015;
      case DripMood.thinking:
        dy = wave * s * 0.012;
      case DripMood.happy:
        dy = -(math.sin(t * math.pi)).abs() * s * 0.06;
        squash = 1 - 0.04 * math.cos(t * 2 * math.pi).abs();
      case DripMood.cheer:
        dy = -(math.sin(t * math.pi)).abs() * s * 0.1;
        squash = 1 + 0.05 * math.sin(t * math.pi);
      case DripMood.sleepy:
        dy = wave * s * 0.008;
    }

    // Soft shadow on the ground, smaller when Drip is in the air.
    final lift = (-dy / (s * 0.1)).clamp(0.0, 1.0);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(s / 2, s * 0.95),
            width: s * (0.5 - 0.15 * lift),
            height: s * 0.06),
        Paint()..color = deep.withValues(alpha: 0.12));

    canvas.save();
    canvas.translate(s / 2, s * 0.9 + dy);
    canvas.rotate(tilt);
    canvas.scale(1 / squash, squash);
    canvas.translate(-s / 2, -s * 0.9);

    // The drop: a point on top, round at the bottom.
    final drop = Path()
      ..moveTo(s * 0.5, s * 0.06)
      ..cubicTo(s * 0.62, s * 0.26, s * 0.86, s * 0.42, s * 0.86, s * 0.62)
      ..arcToPoint(Offset(s * 0.14, s * 0.62),
          radius: Radius.circular(s * 0.36), clockwise: true)
      ..cubicTo(s * 0.14, s * 0.42, s * 0.38, s * 0.26, s * 0.5, s * 0.06)
      ..close();
    canvas.drawPath(
        drop,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFC3B4F7), body, Color(0xFFC3B4F7)])
              .createShader(Offset.zero & size));
    // Shine.
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(s * 0.34, s * 0.46),
            width: s * 0.09,
            height: s * 0.16),
        Paint()..color = Colors.white.withValues(alpha: 0.55));

    // Cheeks.
    final cheek = Paint()..color = AppColors.lime.withValues(alpha: 0.9);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(s * 0.3, s * 0.71),
            width: s * 0.11,
            height: s * 0.07),
        cheek);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(s * 0.7, s * 0.71),
            width: s * 0.11,
            height: s * 0.07),
        cheek);

    // Eyes.
    final ink = Paint()
      ..color = AppColors.ink
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.035;
    final lookUp = mood == DripMood.thinking ? -s * 0.025 : 0.0;
    for (final x in [s * 0.4, s * 0.6]) {
      final c = Offset(x, s * 0.6 + lookUp);
      if (mood == DripMood.sleepy) {
        canvas.drawLine(
            c.translate(-s * 0.035, 0), c.translate(s * 0.035, 0), ink);
      } else if (mood == DripMood.cheer || mood == DripMood.happy) {
        // Happy arcs ^ ^.
        canvas.drawArc(
            Rect.fromCenter(center: c, width: s * 0.08, height: s * 0.07),
            math.pi * 1.1,
            math.pi * 0.8,
            false,
            ink);
      } else {
        final h = s * 0.075 * (1 - blink * 0.9);
        canvas.drawOval(Rect.fromCenter(center: c, width: s * 0.06, height: h),
            Paint()..color = AppColors.ink);
        if (blink < 0.5) {
          canvas.drawCircle(c.translate(s * 0.012, -s * 0.015), s * 0.012,
              Paint()..color = Colors.white);
        }
      }
    }

    // Mouth.
    final mouth = Offset(s * 0.5, s * 0.72 + lookUp * 0.4);
    switch (mood) {
      case DripMood.cheer:
        canvas.drawPath(
            Path()
              ..moveTo(mouth.dx - s * 0.06, mouth.dy - s * 0.01)
              ..quadraticBezierTo(mouth.dx, mouth.dy + s * 0.09,
                  mouth.dx + s * 0.06, mouth.dy - s * 0.01)
              ..close(),
            Paint()..color = AppColors.ink);
      case DripMood.thinking:
        canvas.drawCircle(mouth.translate(s * 0.02, s * 0.01), s * 0.018,
            Paint()..color = AppColors.ink);
      case DripMood.sleepy:
        canvas.drawOval(
            Rect.fromCenter(
                center: mouth.translate(0, s * 0.01),
                width: s * 0.035,
                height: s * 0.045),
            Paint()..color = AppColors.ink);
      default:
        canvas.drawArc(
            Rect.fromCenter(
                center: mouth.translate(0, -s * 0.02),
                width: s * 0.1,
                height: s * 0.08),
            math.pi * 0.15,
            math.pi * 0.7,
            false,
            ink);
    }
    canvas.restore();

    // Extras around Drip.
    if (mood == DripMood.thinking) {
      for (var i = 0; i < 3; i++) {
        final on = ((t * 3).floor() % 3) >= i;
        canvas.drawCircle(
            Offset(s * (0.8 + i * 0.07), s * (0.2 - i * 0.05)),
            s * (0.025 + i * 0.008),
            Paint()..color = deep.withValues(alpha: on ? 0.8 : 0.25));
      }
    }
    if (mood == DripMood.cheer) {
      final sparkle = Paint()..color = AppColors.lime;
      for (final (x, y, r) in [
        (0.12, 0.2, 0.05),
        (0.88, 0.28, 0.04),
        (0.82, 0.1, 0.03)
      ]) {
        final k = 0.6 + 0.4 * math.sin((t + x) * 2 * math.pi);
        _star(canvas, Offset(s * x, s * y), s * r * k, sparkle);
      }
    }
    if (mood == DripMood.sleepy) {
      final tp = TextPainter(
          text: TextSpan(
              text: 'z',
              style: TextStyle(
                  fontFamily: 'General Sans',
                  fontSize: s * 0.16,
                  fontWeight: FontWeight.w700,
                  color:
                      deep.withValues(alpha: 0.6 + 0.3 * math.sin(t * 6.28)))),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(s * 0.78, s * (0.1 - 0.03 * t)));
    }
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 - math.pi / 2;
      final len = i.isEven ? r : r * 0.35;
      final p = c + Offset(math.cos(a), math.sin(a)) * len;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(DripPainter old) =>
      old.mood != mood || old.t != t || old.blink != blink;
}

/// What Drip says: a speech bubble that types itself out.
class DripBubble extends StatefulWidget {
  final String text;
  final TextStyle? style;
  const DripBubble(this.text, {super.key, this.style});

  @override
  State<DripBubble> createState() => _DripBubbleState();
}

class _DripBubbleState extends State<DripBubble> {
  int _shown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _type());
  }

  @override
  void didUpdateWidget(DripBubble old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _type();
  }

  void _type() {
    _timer?.cancel();
    if (!mounted) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      setState(() => _shown = widget.text.length);
      return;
    }
    setState(() => _shown = 0);
    _timer = Timer.periodic(const Duration(milliseconds: 22), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _shown = math.min(_shown + 1, widget.text.length));
      if (_shown >= widget.text.length) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = widget.style ??
        TextStyle(
            fontSize: 20,
            height: 1.3,
            fontWeight: FontWeight.w500,
            color: colors.onSurface);
    return Semantics(
      label: widget.text,
      liveRegion: true,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomRight: Radius.circular(20),
              bottomLeft: Radius.circular(6)),
          boxShadow: [
            BoxShadow(
                color: DripPainter.deep.withValues(alpha: 0.08),
                blurRadius: 18,
                offset: const Offset(0, 6))
          ],
        ),
        // The full text sizes the bubble; the typed part shows on top.
        child: Stack(children: [
          Opacity(opacity: 0, child: Text(widget.text, style: style)),
          Text(widget.text.substring(0, _shown.clamp(0, widget.text.length)),
              style: style),
        ]),
      ),
    );
  }
}
