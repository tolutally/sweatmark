import 'dart:async';

import 'package:flutter/material.dart';

import '../services/tip_service.dart';
import '../theme/app_theme.dart';
import 'drip.dart';
import 'micro_tip.dart';

/// Drip in the tab bar: tap for a workout suggestion. When Drip has
/// something to say, its message slides up from the bottom once, after the
/// page settles; a dot stays on Drip until it's answered, and a tap on Drip
/// brings it back.
class DripCoachButton extends StatefulWidget {
  /// What Drip wants to say, or null for nothing.
  final String? message;
  final VoidCallback onTap;
  final VoidCallback onYes;
  final VoidCallback onNotToday;

  const DripCoachButton(
      {super.key,
      required this.message,
      required this.onTap,
      required this.onYes,
      required this.onNotToday});

  @override
  State<DripCoachButton> createState() => _DripCoachButtonState();
}

class _DripCoachButtonState extends State<DripCoachButton> {
  // The one-off tip floats over the page from here, so it takes no room
  // beside Drip.
  final _link = LayerLink();
  final _layer = OverlayPortalController();
  bool _open = false;
  String? _shown;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _layer.show();
    _maybePop();
  }

  @override
  void didUpdateWidget(DripCoachButton old) {
    super.didUpdateWidget(old);
    // Gone (answered, or Home reloading): a message that comes back later
    // slides up again.
    if (widget.message == null) _shown = null;
    _maybePop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Slides a new message up once, after the page has settled.
  void _maybePop() {
    final message = widget.message;
    if (message == null || message == _shown) return;
    _shown = message;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 900), () {
      // Not over another screen or sheet.
      if (mounted && ModalRoute.of(context)?.isCurrent != false) _show();
    });
  }

  Future<void> _show() async {
    final message = widget.message;
    if (!mounted || message == null || _open) return;
    setState(() => _open = true);
    final answer = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF2B2638)
          : Colors.white,
      builder: (context) => DripMessageSheet(message: message),
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (answer == true) widget.onYes();
    if (answer == false) widget.onNotToday();
  }

  void _tapDrip() {
    TipService.instance.dismiss(Tips.dripButton);
    if (widget.message != null) {
      _show();
    } else {
      widget.onTap();
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final drip = Semantics(
      button: true,
      label: message != null
          ? 'Drip has something to say'
          : 'Ask Drip for a workout',
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('drip-button'),
        onTap: _tapDrip,
        child: Stack(clipBehavior: Clip.none, children: [
          const DripOrb(size: 68),
          if (message != null && !_open)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                key: const ValueKey('drip-dot'),
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5)),
              ),
            ),
        ]),
      ),
    );
    return OverlayPortal(
      controller: _layer,
      overlayChildBuilder: (context) => Align(
        alignment: Alignment.topLeft,
        child: CompositedTransformFollower(
          link: _link,
          targetAnchor: Alignment.topRight,
          followerAnchor: Alignment.bottomRight,
          // Above the play button that floats over Drip.
          offset: const Offset(0, -84),
          // Once, so people know what Drip is for.
          child: const SizedBox(
            width: 250,
            child: MicroTip(
                id: Tips.dripButton,
                text: 'Tap Drip for a workout made for today.',
                pointUp: false,
                align: TipAlign.end,
                inset: 16,
                padding: EdgeInsets.only(bottom: 6)),
          ),
        ),
      ),
      child: CompositedTransformTarget(link: _link, child: drip),
    );
  }
}

/// Drip's circle: solid lavender with a glassy sheen and a bright edge, so
/// it stands apart from the frosted tab bar. Drip stays still here.
class DripOrb extends StatelessWidget {
  final double size;
  const DripOrb({super.key, this.size = 68});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFC6B8F7), AppColors.lavender, Color(0xFF9580E6)],
          ),
          border: Border.all(
              color: Colors.white.withValues(alpha: .75), width: 1.5),
          boxShadow: [
            BoxShadow(
                color: AppColors.lavender.withValues(alpha: .45),
                blurRadius: 20,
                offset: const Offset(0, 8)),
          ],
        ),
        child: ClipOval(
          child: Stack(fit: StackFit.expand, children: [
            // The sheen across the top that makes it read as glass.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [Color(0x73FFFFFF), Color(0x00FFFFFF)],
                ),
              ),
            ),
            Center(
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: Drip(size: size * .85, mood: DripMood.happy),
              ),
            ),
          ]),
        ),
      );
}

/// What slides up when Drip speaks: Drip, the message, Not today and Yes.
/// Pops true for Yes, false for Not today, null when swiped away.
class DripMessageSheet extends StatelessWidget {
  final String message;
  const DripMessageSheet({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      key: const ValueKey('drip-sheet'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            const Drip(size: 84, mood: DripMood.hello),
            const SizedBox(width: 14),
            Expanded(
              child: Text(message,
                  style: TextStyle(
                      fontSize: 17,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface)),
            ),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: TextButton(
                key: const ValueKey('drip-not-today'),
                onPressed: () => Navigator.pop(context, false),
                style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder()),
                child: Text('Not today',
                    style: TextStyle(
                        fontSize: 15, color: colors.onSurfaceVariant)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                key: const ValueKey('drip-yes'),
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.lavender,
                    foregroundColor: AppColors.ink,
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder()),
                child: const Text('Yes',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
