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

/// The sharp picture for half and full-screen moments. Every mood but
/// thinking has one.
String dripBigPicture(DripMood mood, {required bool still}) =>
    'assets/drip/${mood.name}_big${still ? '_still' : ''}.webp';

/// Drip, SweatMark's guide: a glass drop of lavender water with a little lime
/// dumbbell inside. Each mood plays a short bundled loop. Shows a still picture
/// when the system asks for reduced motion.
class Drip extends StatefulWidget {
  final DripMood mood;
  final double size;
  const Drip({super.key, this.mood = DripMood.hello, this.size = 88});

  @override
  State<Drip> createState() => _DripState();
}

class _DripState extends State<Drip> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this);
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
    if (_still) {
      _motion.stop();
      _motion.value = 0;
      return;
    }
    _motion.value = 0;
    _motion.repeat(period: const Duration(milliseconds: 1800));
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _still ? widget.mood.name : '${widget.mood.name}_loop';
    // The cheer loop has room for the hop above Drip's head.
    final side =
        widget.size * (!_still && widget.mood == DripMood.cheer ? 1.2 : 1);
    final picture = OverflowBox(
      alignment: Alignment.bottomCenter,
      minWidth: side,
      maxWidth: side,
      minHeight: side,
      maxHeight: side,
      child: Image.asset('assets/drip/$file.webp',
          width: side,
          height: side,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          excludeFromSemantics: true),
    );
    return Semantics(
      label: 'Drip, your SweatMark guide',
      image: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _motion,
          child: picture,
          builder: (context, child) => CustomPaint(
            foregroundPainter:
                _DripExtras(mood: widget.mood, t: _still ? 0.5 : _motion.value),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Drip's accent colour, shared by the goal setup screen.
abstract final class DripPainter {
  static const deep = AppColors.lavender;
}

/// The little signs around Drip that keep moods apart at small sizes:
/// thinking dots, cheer sparkles and a sleepy "z".
class _DripExtras extends CustomPainter {
  final DripMood mood;
  final double t;
  const _DripExtras({required this.mood, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    if (mood == DripMood.thinking) {
      for (var i = 0; i < 3; i++) {
        final on = ((t * 3).floor() % 3) >= i;
        canvas.drawCircle(
            Offset(s * (0.79 + i * 0.075), s * (0.24 - i * 0.055)),
            s * (0.025 + i * 0.008),
            Paint()
              ..color = AppColors.lavender.withValues(alpha: on ? 0.9 : 0.35));
      }
    }
    if (mood == DripMood.cheer) {
      final sparkle = Paint()..color = AppColors.lime;
      for (final (x, y, r) in [
        (0.2, 0.12, 0.06),
        (0.86, 0.1, 0.05),
        (0.94, 0.62, 0.04)
      ]) {
        final k = 0.75 + 0.25 * math.sin((t + x) * 2 * math.pi);
        _star(canvas, Offset(s * x, s * y), s * r * k, sparkle);
      }
    }
    if (mood == DripMood.sleepy) {
      final tp = TextPainter(
          text: TextSpan(
              text: 'z',
              style: TextStyle(
                  fontFamily: 'General Sans',
                  fontSize: s * 0.18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.lavender.withValues(
                      alpha: 0.75 + 0.25 * math.sin(t * 2 * math.pi)))),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(s * 0.8, s * (0.1 - 0.03 * t)));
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
  bool shouldRepaint(_DripExtras old) => old.mood != mood || old.t != t;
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
                color: AppColors.lavender.withValues(alpha: 0.08),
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
