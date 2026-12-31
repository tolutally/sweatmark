import 'package:flutter/material.dart';

import '../services/gym_buddy.dart';
import '../theme/app_theme.dart';
import 'drip.dart';

/// Settings: pick which Drip cheers you on.
class GymBuddyCard extends StatelessWidget {
  const GymBuddyCard({super.key});

  Future<void> _choose(BuildContext context, BuddyChoice choice) async {
    try {
      await GymBuddy.choose(choice);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not save setting. Please try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: colors.surface, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Gym buddy',
            style: type.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text('Pick which Drip cheers you on.',
            style: type.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant, fontSize: 12)),
        const SizedBox(height: 12),
        ValueListenableBuilder(
          valueListenable: GymBuddy.choice,
          builder: (context, chosen, _) => IntrinsicHeight(
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final choice in BuddyChoice.values) ...[
                if (choice != BuddyChoice.values.first)
                  const SizedBox(width: 8),
                Expanded(child: _tile(context, choice, choice == chosen)),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _tile(BuildContext context, BuddyChoice choice, bool selected) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'Gym buddy: ${choice.label}',
      button: true,
      selected: selected,
      excludeSemantics: true,
      onTap: () => _choose(context, choice),
      child: Material(
        color: selected
            ? (dark ? colors.primaryContainer : AppColors.paleLavender)
            : (dark ? colors.surfaceContainer : AppColors.referencePanel),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
                width: 2,
                color: selected ? AppColors.lavender : Colors.transparent)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('gym-buddy-${choice.name}'),
          onTap: () => _choose(context, choice),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
            child: Column(children: [
              SizedBox(
                height: 72,
                child: FittedBox(
                  child: switch (choice) {
                    BuddyChoice.him => _still(DripBuddy.man),
                    BuddyChoice.her => _still(DripBuddy.woman),
                    BuddyChoice.surprise => SizedBox(
                        width: 118,
                        height: 72,
                        child: Stack(children: [
                          Positioned(right: 0, child: _still(DripBuddy.woman)),
                          Positioned(left: 0, child: _still(DripBuddy.man)),
                        ])),
                  },
                ),
              ),
              const SizedBox(height: 6),
              Text(choice.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _still(DripBuddy buddy) =>
      Image.asset(dripPicture(DripMood.hello, buddy, still: true),
          width: 72,
          height: 72,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true);
}
