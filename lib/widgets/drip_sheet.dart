import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/gym_buddy.dart';
import '../theme/app_theme.dart';
import 'drip.dart';
import 'drip_celebration.dart';

/// Drip rises over the lower half of the screen for an everyday moment; the
/// big ones get [showDripCelebration]. It leaves by itself, at a tap outside,
/// or with a swipe. With [stays] it waits for an answer instead of leaving.
/// True when [action] was tapped, false for [otherAction], null for neither.
Future<bool?> showDripSheet(BuildContext context, CelebrationMoment moment,
    {required String action,
    String? otherAction,
    bool stays = false,
    bool haptics = true}) {
  if (haptics) HapticFeedback.lightImpact();
  final dark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor:
        dark ? const Color(0xFF211D2B) : AppColors.referenceLavenderPanel,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    builder: (_) => DripSheet(moment,
        action: action, otherAction: otherAction, stays: stays),
  );
}

class DripSheet extends StatefulWidget {
  final CelebrationMoment moment;
  final String action;
  final String? otherAction;

  /// Asks something, so it never leaves by itself.
  final bool stays;
  const DripSheet(this.moment,
      {super.key, required this.action, this.otherAction, this.stays = false});

  /// How long it stays when nobody touches it.
  static const stay = Duration(seconds: 6);

  @override
  State<DripSheet> createState() => _DripSheetState();
}

class _DripSheetState extends State<DripSheet> {
  Timer? _leave;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    // Someone using a screen reader, or reduced motion, closes it themself.
    if (widget.stays ||
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      return;
    }
    _leave = Timer(DripSheet.stay, () {
      // Never close something that opened on top.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _leave?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : AppColors.ink;
    final muted = ink.withValues(alpha: 0.68);
    final moment = widget.moment;
    return Listener(
      // A touch means they are reading: it no longer leaves by itself.
      onPointerDown: (_) => _leave?.cancel(),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset(
                dripPicture(moment.mood, GymBuddy.today(),
                    big: true, still: MediaQuery.disableAnimationsOf(context)),
                width: 176,
                height: 176,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(moment.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 30,
                      height: 1.12,
                      letterSpacing: -0.8,
                      fontWeight: FontWeight.w700,
                      color: ink)),
            ),
            const SizedBox(height: 6),
            Text(moment.subject,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16.5, height: 1.3, color: muted)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                  color: AppColors.lime,
                  borderRadius: BorderRadius.circular(99)),
              child: Text(moment.result,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink)),
            ),
            if (moment.detail != null) ...[
              const SizedBox(height: 10),
              Text(moment.detail!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: muted)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('drip-sheet-action'),
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: const StadiumBorder()),
                child: Text(widget.action,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
            if (widget.otherAction != null) ...[
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  key: const ValueKey('drip-sheet-other'),
                  onPressed: () => Navigator.of(context).pop(false),
                  style: TextButton.styleFrom(
                      foregroundColor: ink,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: const StadiumBorder()),
                  child: Text(widget.otherAction!,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w500)),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// What Drip says after a workout. It changes from one to the next.
String wellDoneLine(int workoutNumber, String? name) {
  final who = name == null || name.isEmpty ? '' : ', $name';
  const lines = ['Nice work', 'You showed up', 'Strong finish'];
  return '${lines[workoutNumber % lines.length]}$who!';
}

/// Workouts that fill the screen: the 1st, 10th, 50th and every 100th.
bool isMilestone(int workoutNumber) =>
    const [1, 10, 50].contains(workoutNumber) ||
    (workoutNumber > 0 && workoutNumber % 100 == 0);

/// What Drip says at a milestone. [result] is the workout itself.
CelebrationMoment milestoneMoment(int workoutNumber,
        {required String result, String? weeklyGoal}) =>
    CelebrationMoment(
        title: workoutNumber == 1
            ? 'First workout done!'
            : '$workoutNumber workouts!',
        subject: switch (workoutNumber) {
          1 => 'That’s the hardest one. The rest start here.',
          10 => 'Ten times you showed up. Keep it going.',
          50 => 'Fifty times you showed up. This is who you are now.',
          _ => 'You built this one set at a time.',
        },
        result: result,
        detail: weeklyGoal);

/// Drip's question when the workout clock stopped by itself.
CelebrationMoment stillTrainingMoment(int elapsedSeconds, String? name) =>
    CelebrationMoment(
        mood: DripMood.stern,
        title: name == null || name.isEmpty
            ? 'Still training?'
            : 'Still training, $name?',
        subject: 'Nothing logged for 30 minutes, so I paused your timer.',
        result: elapsedSeconds < 60
            ? 'Timer paused'
            : '${elapsedSeconds ~/ 60} min so far',
        detail: 'The quiet time isn’t counted.');
