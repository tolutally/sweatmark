import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:provider/provider.dart';
import '../screens/home_screen.dart';
import '../screens/stats_screen.dart';
import '../screens/library_screen.dart';
import '../screens/workout_history_screen.dart';
import '../screens/active_workout_screen.dart';
import '../state/workout_notifier.dart';
import '../state/navigation/tab_navigation_notifier.dart';
import '../state/drip_prompt.dart';
import '../theme/app_theme.dart';
import 'drip_coach_button.dart';
import 'glass_surface.dart';
import 'goal_setup_host.dart';
import 'wrap_launcher.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    final navigation = context.watch<TabNavigationNotifier>();
    final workout = context.watch<WorkoutNotifier>();
    final colors = Theme.of(context).colorScheme;
    Future<void> openWorkout() async {
      await workout.resumeOrStart();
      if (!context.mounted) return;
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => const ActiveWorkoutScreen()));
    }

    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return WrapLauncher(
        child: GoalSetupHost(
            child: Scaffold(
      body: Stack(children: [
        // Pages run behind the glass bar; their bottom padding makes room
        // to scroll the last item clear of it.
        Builder(builder: (context) {
          final media = MediaQuery.of(context);
          final room = AppNavigationDock.reservedHeight(bottomInset);
          return MediaQuery(
            data: media.copyWith(
                padding: media.padding.copyWith(bottom: room),
                viewPadding: media.viewPadding.copyWith(bottom: room)),
            child: IndexedStack(
              index: navigation.currentIndex.clamp(0, 3),
              children: [
                for (final (i, screen) in const [
                  HomeScreen(),
                  LibraryScreen(),
                  WorkoutHistoryScreen(),
                  StatsScreen()
                ].indexed)
                  // Hidden tabs keep their state but stop moving.
                  TickerMode(
                      enabled: i == navigation.currentIndex, child: screen)
              ],
            ),
          );
        }),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (workout.isWorkoutActive && navigation.currentIndex != 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Material(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(24),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: Icon(PhosphorIconsFill.play,
                        color: colors.onPrimaryContainer),
                    textColor: colors.onPrimaryContainer,
                    title: Text(
                        'Resume ${workout.currentWorkout?.workoutName ?? 'workout'}'),
                    onTap: openWorkout,
                  ),
                ),
              ),
            AppNavigationDock(
              selectedIndex: navigation.currentIndex,
              onSelected: navigation.goTo,
              onWorkoutPressed: openWorkout,
              isWorkoutActive: workout.isWorkoutActive,
              showWorkoutButton: navigation.currentIndex == 0,
              trailing: ValueListenableBuilder<DripPrompt?>(
                valueListenable: dripPrompt,
                builder: (context, prompt, _) => DripCoachButton(
                  // Drip speaks up on Home; elsewhere it just listens.
                  message:
                      navigation.currentIndex == 0 ? prompt?.message : null,
                  onTap: prompt?.onTap ?? () => navigation.goTo(0),
                  onYes: prompt?.onYes ?? () {},
                  onNotToday: prompt?.onNotToday ?? () {},
                ),
              ),
            ),
          ]),
        ),
      ]),
    )));
  }
}

/// The tab bar: a floating frosted-glass pill with Home, History, Stats
/// and Browse, [trailing] (Drip) in its own glass circle on the right, and
/// the workout button floating above it.
class AppNavigationDock extends StatelessWidget {
  const AppNavigationDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.onWorkoutPressed,
    this.isWorkoutActive = false,
    this.showWorkoutButton = true,
    this.trailing,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onWorkoutPressed;
  final bool isWorkoutActive;

  /// The floating play button shows on Home only; other pages have their
  /// own ways to start, and a running workout has the Resume banner.
  final bool showWorkoutButton;
  final Widget? trailing;

  static const double barHeight = 68, _play = 62, _playGap = 14;

  static double _bottomGap(double inset) => inset > 0 ? inset - 8 : 14;

  /// The room pages leave at the bottom to scroll clear of the bar.
  static double reservedHeight(double bottomInset) =>
      barHeight + _bottomGap(bottomInset) + 12;

  Widget _destination(BuildContext context, int index, String label,
      IconData icon, IconData activeIcon) {
    final selected = selectedIndex == index;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: GestureDetector(
            key: ValueKey('navigation-${label.toLowerCase()}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelected(index),
            child: SizedBox(
              height: barHeight,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: selected
                        ? (dark
                            ? Colors.white.withValues(alpha: .14)
                            : Colors.white.withValues(alpha: .85))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(barHeight / 2),
                    boxShadow: selected && !dark
                        ? [
                            BoxShadow(
                                color: AppColors.ink.withValues(alpha: .08),
                                blurRadius: 10,
                                offset: const Offset(0, 3)),
                          ]
                        : null,
                  ),
                  child: ExcludeSemantics(
                    child: Icon(selected ? activeIcon : icon,
                        size: 25,
                        color: selected
                            ? (dark ? Colors.white : AppColors.ink)
                            : (dark
                                ? Colors.white.withValues(alpha: .6)
                                : AppColors.referenceMuted)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _workoutButton() {
    final action = isWorkoutActive ? 'Resume workout' : 'Start workout';
    return Tooltip(
      message: action,
      child: Semantics(
        button: true,
        label: action,
        child: Material(
          key: const ValueKey('navigation-workout-action'),
          color: AppColors.lavender,
          shape: const CircleBorder(),
          elevation: 8,
          shadowColor: AppColors.lavender.withValues(alpha: .6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onWorkoutPressed,
            child: const SizedBox.square(
              dimension: _play,
              child: ExcludeSemantics(
                child: Padding(
                  // Nudged right: a play triangle looks off-centre otherwise.
                  padding: EdgeInsets.only(left: 3),
                  child: Icon(PhosphorIconsFill.play,
                      size: 26, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final bar = GlassSurface(
      key: const ValueKey('navigation-surface'),
      radius: barHeight / 2,
      child: SizedBox(
        height: barHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(children: [
            _destination(context, 0, 'Home', PhosphorIconsRegular.house,
                PhosphorIconsFill.house),
            _destination(
                context,
                2,
                'History',
                PhosphorIconsRegular.clipboardText,
                PhosphorIconsFill.clipboardText),
            _destination(context, 3, 'Stats', PhosphorIconsRegular.chartBar,
                PhosphorIconsFill.chartBar),
            _destination(
                context,
                1,
                'Browse',
                PhosphorIconsRegular.folderSimple,
                PhosphorIconsFill.folderSimple),
          ]),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, _bottomGap(bottomInset)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, a) => FadeTransition(
                opacity: a, child: ScaleTransition(scale: a, child: child)),
            layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.bottomRight,
                children: [...previous, if (current != null) current]),
            child: showWorkoutButton
                ? Padding(
                    key: const ValueKey('workout-button-shown'),
                    padding: EdgeInsets.only(
                        right: trailing == null ? 0 : (barHeight - _play) / 2,
                        bottom: _playGap),
                    child: _workoutButton(),
                  )
                : const SizedBox.shrink(),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: bar),
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          ]),
        ],
      ),
    );
  }
}
