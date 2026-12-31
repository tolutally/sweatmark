import 'package:flutter/foundation.dart';

/// What Drip in the tab bar says and does. Home fills it in from the
/// workout history; the bar shows the bubble only while Home is open.
@immutable
class DripPrompt {
  /// What Drip wants to say, or null for nothing.
  final String? message;
  final VoidCallback onTap;
  final VoidCallback onYes;
  final VoidCallback onNotToday;

  const DripPrompt(
      {required this.message,
      required this.onTap,
      required this.onYes,
      required this.onNotToday});
}

/// Home's latest [DripPrompt]; null until Home has loaded.
final dripPrompt = ValueNotifier<DripPrompt?>(null);
