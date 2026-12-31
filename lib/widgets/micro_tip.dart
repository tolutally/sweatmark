import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/tip_service.dart';
import '../theme/app_theme.dart';

/// Which side of the pill the pointer sits on, and where the pill lines up.
enum TipAlign { start, center, end }

/// A one-off micro tip: a slim lavender pill with a lime sparkle, a few
/// words and a tiny ×, pointing at what it explains. Takes no room once
/// it has been seen.
class MicroTip extends StatefulWidget {
  final String id;
  final String text;

  /// Tips that have to be seen first, so they come one after another.
  final List<String> after;

  /// Points up at something above it (the default) or down at something
  /// below.
  final bool pointUp;
  final TipAlign align;

  /// Moves the pointer in from the aligned edge, to sit under its target.
  final double inset;
  final EdgeInsetsGeometry padding;

  const MicroTip({
    super.key,
    required this.id,
    required this.text,
    this.after = const [],
    this.pointUp = true,
    this.align = TipAlign.start,
    this.inset = 0,
    this.padding = const EdgeInsets.only(top: 2, bottom: 8),
  });

  static const purple = AppColors.lavender;

  @override
  State<MicroTip> createState() => _MicroTipState();
}

class _MicroTipState extends State<MicroTip> {
  final _tips = TipService.instance;
  bool _claimPending = false;

  @override
  void initState() {
    super.initState();
    _tips.addListener(_changed);
  }

  @override
  void dispose() {
    _tips.removeListener(_changed);
    _tips.release(this);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  bool get _wanted => _tips.canShow(widget.id, this, after: widget.after);

  void _claimSoon() {
    if (_claimPending) return;
    _claimPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _claimPending = false;
      if (!mounted || !_wanted) return;
      if (_tips.claim(this)) HapticFeedback.selectionClick();
    });
  }

  @override
  Widget build(BuildContext context) {
    final wanted = _wanted;
    if (!wanted) {
      _tips.release(this);
    } else if (!_tips.isShowing(this)) {
      _claimSoon();
    }
    final show = wanted && _tips.isShowing(this);
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: show ? _appear(_tip()) : const SizedBox(width: double.infinity),
    );
  }

  Widget _appear(Widget child) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        builder: (_, t, child) => Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
              offset: Offset(0, (1 - t) * (widget.pointUp ? -6 : 6)),
              child: child),
        ),
        child: child,
      );

  Widget _tip() {
    final alignment = switch (widget.align) {
      TipAlign.start => AlignmentDirectional.centerStart,
      TipAlign.center => AlignmentDirectional.center,
      TipAlign.end => AlignmentDirectional.centerEnd,
    };
    final pointer = Padding(
      padding: EdgeInsetsDirectional.only(
          start: widget.align == TipAlign.start ? 12 : 0,
          end: widget.align == TipAlign.end ? 12 : 0),
      child: CustomPaint(
          size: const Size(12, 6),
          painter: _Pointer(up: widget.pointUp, color: MicroTip.purple)),
    );
    final pill = Container(
      padding: const EdgeInsetsDirectional.fromSTEB(5, 5, 4, 5),
      decoration: BoxDecoration(
        color: MicroTip.purple,
        borderRadius: BorderRadius.circular(99),
        boxShadow: [
          BoxShadow(
              color: MicroTip.purple.withValues(alpha: 0.22),
              blurRadius: 10,
              offset: const Offset(0, 3)),
        ],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 16,
          height: 16,
          decoration: const BoxDecoration(
              color: AppColors.lime, shape: BoxShape.circle),
          child: const Icon(Icons.auto_awesome_rounded,
              size: 10, color: AppColors.ink),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(widget.text,
              key: ValueKey('tip-${widget.id}'),
              style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.25,
                  fontWeight: FontWeight.w500,
                  color: AppColors.ink)),
        ),
        const SizedBox(width: 2),
        Semantics(
          button: true,
          label: 'Close tip',
          excludeSemantics: true,
          child: GestureDetector(
            key: ValueKey('tip-close-${widget.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _tips.dismiss(widget.id),
            // A bigger target than the 16pt dot it shows.
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.12),
                    shape: BoxShape.circle),
                child: const Icon(Icons.close_rounded,
                    size: 10, color: AppColors.ink),
              ),
            ),
          ),
        ),
      ]),
    );
    final crossAxis = switch (widget.align) {
      TipAlign.start => CrossAxisAlignment.start,
      TipAlign.center => CrossAxisAlignment.center,
      TipAlign.end => CrossAxisAlignment.end,
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: widget.padding,
        child: Align(
          alignment: alignment,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
                start: widget.align == TipAlign.start ? widget.inset : 0,
                end: widget.align == TipAlign.end ? widget.inset : 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: crossAxis,
              children: widget.pointUp ? [pointer, pill] : [pill, pointer],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pointer extends CustomPainter {
  final bool up;
  final Color color;
  const _Pointer({required this.up, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path();
    if (up) {
      path
        ..moveTo(0, h)
        ..quadraticBezierTo(w * 0.38, h * 0.1, w / 2, 0)
        ..quadraticBezierTo(w * 0.62, h * 0.1, w, h);
    } else {
      path
        ..moveTo(0, 0)
        ..quadraticBezierTo(w * 0.38, h * 0.9, w / 2, h)
        ..quadraticBezierTo(w * 0.62, h * 0.9, w, 0);
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Pointer old) => old.up != up || old.color != color;
}
