import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/gym_buddy.dart';
import '../theme/app_theme.dart';
import 'drip.dart';

/// What a celebration says, top to bottom.
class CelebrationMoment {
  /// The big line: "New PR!".
  final String title;

  /// What it was for: the exercise, or the week.
  final String subject;

  /// The number that earned it: "225 lb × 5".
  final String result;

  /// A quiet last line: "Before: 215 lb × 5".
  final String? detail;

  /// How Drip looks: flexing, unless said otherwise.
  final DripMood mood;
  const CelebrationMoment(
      {required this.title,
      required this.subject,
      required this.result,
      this.detail,
      this.mood = DripMood.cheer});
}

/// Plays a full-screen moment: Drip falls in, lands with a splash of confetti
/// and cheers. It leaves by itself, or at a tap.
Future<void> showDripCelebration(BuildContext context, CelebrationMoment moment,
        {bool haptics = true}) =>
    Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => DripCelebration(moment, haptics: haptics),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    ));

class DripCelebration extends StatefulWidget {
  final CelebrationMoment moment;
  final bool haptics;
  const DripCelebration(this.moment, {super.key, this.haptics = true});

  /// From the fall to the moment it leaves by itself.
  static const length = Duration(milliseconds: 5200);

  @override
  State<DripCelebration> createState() => _DripCelebrationState();
}

class _DripCelebrationState extends State<DripCelebration>
    with SingleTickerProviderStateMixin {
  /// When Drip touches the ground, as a part of the whole length.
  static const _landing = 0.12;

  late final AnimationController _film =
      AnimationController(vsync: this, duration: DripCelebration.length)
        ..addListener(_onTick)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed && !_still) _leave();
        });
  Timer? _startAnyway;
  bool _ready = false, _still = false, _landed = false, _left = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    // Someone using a screen reader, or reduced motion, closes it themself.
    _still = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (_still) {
      _film.value = 1;
      return;
    }
    // Start once the picture is decoded, so Drip never falls in unseen.
    _startAnyway = Timer(const Duration(milliseconds: 400), _start);
    precacheImage(AssetImage(_picture), context, onError: (_, __) {})
        .then((_) => _start());
  }

  /// One Drip for the whole moment, even over midnight.
  final _buddy = GymBuddy.today();
  String get _picture =>
      dripPicture(widget.moment.mood, _buddy, big: true, still: _still);

  void _start() {
    _startAnyway?.cancel();
    if (mounted && !_film.isAnimating && _film.value == 0) _film.forward();
  }

  void _onTick() {
    if (_landed || _still || _film.value < _landing) return;
    _landed = true;
    if (widget.haptics) HapticFeedback.heavyImpact();
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    final route = ModalRoute.of(context);
    if (route == null) return;
    // Never close a screen that opened on top of this one.
    route.isCurrent
        ? Navigator.of(context).pop()
        : Navigator.of(context).removeRoute(route);
  }

  @override
  void dispose() {
    _startAnyway?.cancel();
    _film.dispose();
    super.dispose();
  }

  /// Progress of one part of the film, from 0 to 1.
  double _part(double from, double to, [Curve curve = Curves.linear]) =>
      curve.transform(((_film.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : AppColors.ink;
    final muted = ink.withValues(alpha: 0.68);
    final moment = widget.moment;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: [
        moment.title,
        moment.subject,
        moment.result,
        if (moment.detail != null) moment.detail!
      ].join('. '),
      child: Material(
        color:
            dark ? const Color(0xFF17151D) : AppColors.referenceLavenderPanel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: _leave,
          child: LayoutBuilder(builder: (context, box) {
            final drip = math.min(box.maxWidth * 0.74, box.maxHeight * 0.36);
            final centre = Offset(box.maxWidth / 2, box.maxHeight * 0.36);
            return AnimatedBuilder(
              animation: _film,
              builder: (context, _) => Stack(children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _Stage(
                        centre: centre,
                        reach: drip,
                        open: _part(_landing, 0.3, Curves.easeOutCubic),
                        turn: _still ? 0 : _film.value,
                        ring: _still ? 1 : _part(_landing, 0.32),
                        dark: dark),
                  ),
                ),
                // No confetti for a telling-off.
                if (!_still && moment.mood != DripMood.stern)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                          painter: _Burst(
                              from: centre + Offset(0, drip * 0.3),
                              t: _part(_landing, 0.72),
                              size: box.biggest)),
                    ),
                  ),
                Positioned(
                  left: centre.dx - drip / 2,
                  top: centre.dy - drip * 0.62,
                  width: drip,
                  height: drip,
                  child: _drip(centre.dy + drip * 0.42),
                ),
                Positioned(
                  left: 28,
                  right: 28,
                  top: centre.dy + drip * 0.46,
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                  child: ExcludeSemantics(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(maxWidth: box.maxWidth - 56),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          _pop(
                              0.15,
                              Text(moment.title,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 46,
                                      height: 1.05,
                                      letterSpacing: -1.4,
                                      fontWeight: FontWeight.w700,
                                      color: ink))),
                          const SizedBox(height: 10),
                          _rise(
                              0.2,
                              Text(moment.subject,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w500,
                                      color: muted))),
                          const SizedBox(height: 18),
                          _pop(
                              0.25,
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 22, vertical: 12),
                                decoration: BoxDecoration(
                                    color: AppColors.lime,
                                    borderRadius: BorderRadius.circular(99)),
                                child: Text(moment.result,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 24,
                                        letterSpacing: -0.4,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink)),
                              )),
                          if (moment.detail != null) ...[
                            const SizedBox(height: 14),
                            _rise(
                                0.31,
                                Text(moment.detail!,
                                    textAlign: TextAlign.center,
                                    style:
                                        TextStyle(fontSize: 15, color: muted))),
                          ],
                        ]),
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  end: 16,
                  top: MediaQuery.paddingOf(context).top + 8,
                  child: IconButton(
                    key: const ValueKey('celebration-close'),
                    tooltip: 'Close',
                    onPressed: _leave,
                    icon: Icon(Icons.close_rounded, color: muted),
                  ),
                ),
              ]),
            );
          }),
        ),
      ),
    );
  }

  /// Drip falls from above, squashes on landing and springs back up.
  Widget _drip(double drop) {
    final fall = _part(0, _landing, Curves.easeInQuad);
    final after = _part(_landing, 0.3);
    final spring = _still || after == 0 || after == 1
        ? 0.0
        : math.cos(after * math.pi * 5) * math.pow(1 - after, 2.4) * 0.24;
    final stretch = _still ? 0.0 : (after == 0 ? 0.16 * fall : -spring);
    return Transform.translate(
      offset: Offset(0, -(1 - fall) * drop),
      child: Transform.scale(
        alignment: const Alignment(0, 0.9),
        scaleX: 1 - stretch * 0.8,
        scaleY: 1 + stretch,
        child: Image.asset(_picture,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true),
      ),
    );
  }

  Widget _pop(double at, Widget child) => Opacity(
      opacity: _part(at, at + 0.03),
      child: Transform.scale(
          scale: 0.6 + 0.4 * _part(at, at + 0.1, Curves.easeOutBack),
          child: child));

  Widget _rise(double at, Widget child) {
    final t = _part(at, at + 0.08, Curves.easeOutCubic);
    return Opacity(
        opacity: t,
        child:
            Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child));
  }
}

/// Slow light rays behind Drip, a soft glow, and ripples where Drip lands.
class _Stage extends CustomPainter {
  final Offset centre;
  final double reach, open, turn, ring;
  final bool dark;
  const _Stage(
      {required this.centre,
      required this.reach,
      required this.open,
      required this.turn,
      required this.ring,
      required this.dark});

  @override
  void paint(Canvas canvas, Size size) {
    final far = size.longestSide * open;
    if (far > 0) {
      final area = Rect.fromCircle(center: centre, radius: far);
      final rays = Path();
      const count = 12;
      for (var i = 0; i < count; i++) {
        final a = i * 2 * math.pi / count + turn * 0.7;
        const half = math.pi / count / 2;
        rays
          ..moveTo(centre.dx, centre.dy)
          ..lineTo(centre.dx + math.cos(a - half) * far,
              centre.dy + math.sin(a - half) * far)
          ..lineTo(centre.dx + math.cos(a + half) * far,
              centre.dy + math.sin(a + half) * far)
          ..close();
      }
      canvas.drawPath(
          rays,
          Paint()
            ..shader = RadialGradient(colors: [
              AppColors.lavender.withValues(alpha: dark ? 0.30 : 0.34),
              AppColors.lavender.withValues(alpha: 0),
            ], stops: const [
              0.1,
              0.75
            ]).createShader(area));
      final glow = Rect.fromCircle(center: centre, radius: reach * 0.95 * open);
      canvas.drawCircle(
          centre,
          reach * 0.95 * open,
          Paint()
            ..shader = RadialGradient(colors: [
              dark
                  ? AppColors.lavender.withValues(alpha: 0.42)
                  : Colors.white.withValues(alpha: 0.95),
              (dark ? AppColors.lavender : Colors.white).withValues(alpha: 0),
            ]).createShader(glow));
    }
    if (ring > 0 && ring < 1) {
      final ground = centre + Offset(0, reach * 0.36);
      for (var i = 0; i < 3; i++) {
        final t = ((ring - i * 0.16) / 0.68).clamp(0.0, 1.0);
        if (t == 0 || t == 1) continue;
        final w = reach * (0.5 + 2.1 * Curves.easeOutCubic.transform(t));
        canvas.drawOval(
            Rect.fromCenter(center: ground, width: w, height: w * 0.24),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5 * (1 - t) + 0.5
              ..color = AppColors.lavender.withValues(alpha: 0.8 * (1 - t)));
      }
    }
  }

  @override
  bool shouldRepaint(_Stage old) =>
      old.open != open ||
      old.turn != turn ||
      old.ring != ring ||
      old.centre != centre ||
      old.dark != dark;
}

/// Confetti and little water drops thrown up from the landing.
class _Burst extends CustomPainter {
  final Offset from;
  final double t;
  final Size size;
  const _Burst({required this.from, required this.t, required this.size});

  static const _colors = [
    AppColors.lavender,
    AppColors.lime,
    AppColors.coral,
    AppColors.lavender,
  ];

  @override
  void paint(Canvas canvas, Size _) {
    if (t <= 0 || t >= 1) return;
    final random = math.Random(7);
    final fade = t < 0.7 ? 1.0 : (1 - t) / 0.3;
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final side = (random.nextDouble() - 0.5) * 2;
      final up = 0.55 + random.nextDouble() * 0.75;
      final length = 6 + random.nextDouble() * 7;
      final spin = random.nextDouble() * 9;
      // Quick out, then gravity takes over.
      final out = 1 - math.pow(1 - t, 2.6);
      final at = from +
          Offset(side * size.width * 0.72 * out,
              size.height * (-up * 0.62 * out + 0.95 * t * t));
      paint.color = _colors[i % _colors.length].withValues(alpha: fade);
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(spin * (1 + t * 2));
      i % 3 == 0
          ? canvas.drawCircle(Offset.zero, length * 0.42, paint)
          : canvas.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromCenter(
                      center: Offset.zero,
                      width: length,
                      // Turns as it falls, like paper.
                      height: length * 0.6 * math.cos(t * 9 + i).abs() + 1),
                  const Radius.circular(2)),
              paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Burst old) => old.t != t || old.from != from;
}
