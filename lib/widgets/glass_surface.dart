import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Frosted glass: blurs what's behind, with a soft tint and a bright edge.
class GlassSurface extends StatelessWidget {
  final double radius;
  final Widget child;
  final BoxShape shape;

  const GlassSurface(
      {super.key,
      required this.child,
      this.radius = 34,
      this.shape = BoxShape.rectangle});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final border =
        shape == BoxShape.circle ? null : BorderRadius.circular(radius);
    final glass = BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: shape,
          borderRadius: border,
          color: dark
              ? const Color(0xFF26232E).withValues(alpha: .62)
              : Colors.white.withValues(alpha: .58),
          border: Border.all(
              color: dark
                  ? Colors.white.withValues(alpha: .12)
                  : Colors.white.withValues(alpha: .9),
              width: 1),
        ),
        child: child,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: border,
        boxShadow: [
          BoxShadow(
              color: (dark ? Colors.black : AppColors.ink)
                  .withValues(alpha: dark ? .35 : .12),
              blurRadius: 24,
              offset: const Offset(0, 8)),
        ],
      ),
      child: shape == BoxShape.circle
          ? ClipOval(child: glass)
          : ClipRRect(borderRadius: border!, child: glass),
    );
  }
}
