import 'package:flutter/material.dart';

import 'drip.dart';

/// Drip keeps an empty screen company until there is something to show.
class DripEmpty extends StatelessWidget {
  final DripMood mood;
  final String title, text;
  const DripEmpty(
      {super.key,
      this.mood = DripMood.hello,
      required this.title,
      required this.text});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      ExcludeSemantics(child: Drip(mood: mood, size: 104)),
      const SizedBox(height: 12),
      Text(title,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: colors.onSurface)),
      const SizedBox(height: 6),
      Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 14, height: 1.4, color: colors.onSurfaceVariant)),
    ]);
  }
}
