import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/yearly_wrap.dart';
import '../screens/monthly_wrap_screen.dart' show MonthlyWrapCard;
import '../theme/app_theme.dart';
import 'drip_fill.dart';
import 'film_kit.dart';

/// "4.3M", "215k" or "8,240".
String compactNumber(double value) => value >= 1e6
    ? '${(value / 1e6).toStringAsFixed(1).replaceFirst('.0', '')}M'
    : value >= 1e4
        ? '${(value / 1e3).round()}k'
        : NumberFormat.decimalPattern().format(value.round());

const lbPerKg = 2.2046226218;

/// The logo on the left and the year on the right, on every page.
class YearHeader extends StatelessWidget {
  final int year;
  const YearHeader(this.year, {super.key});

  @override
  Widget build(BuildContext context) => Row(children: [
        MonthlyWrapCard.logo(26),
        const SizedBox(width: 8),
        const Text('SweatMark',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -.3)),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(99)),
          child: Text('$year',
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
        ),
      ]);
}

/// The year on one 9:16 picture: twelve little Drips, each as full as its
/// month, and the totals. The film ends on it and it can be shared by itself.
class YearlyWrapCard extends StatelessWidget {
  final YearlyWrap wrap;
  final String weightUnit;
  final String? displayName;

  /// The film draws these itself while Drip flies in.
  final bool showDrip, showHeader;
  const YearlyWrapCard(
      {super.key,
      required this.wrap,
      this.weightUnit = 'kg',
      this.displayName,
      this.showDrip = true,
      this.showHeader = true});

  static const size = Size(360, 640);
  static const background = Color(0xFFF0EBFE);
  static const dripSize = 146.0;
  static const dripCenter = Offset(279, 137);
  static const dripPose = DripPose(leftArm: 1, rightArm: 1, lids: 1, lean: .05);

  static const monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  /// An untrained month is an empty, dozing Drip.
  static const dozing = DripPose(mood: .15, lids: .6);

  /// The months' Drips on two shelves, or on one with bigger Drips when they
  /// started in the second half of the year.
  List<({double top, double size, double Function(int) left, List<int> months})>
      get _shelves {
    final months = [for (var m = wrap.firstMonth; m < 12; m++) m];
    ({
      double top,
      double size,
      double Function(int) left,
      List<int> months
    }) shelf(double top, double size, double step, List<int> months) => (
          top: top,
          size: size,
          left: (i) => 180 + (i - (months.length - 1) / 2) * step - size / 2,
          months: months
        );
    if (months.length > 6) {
      final first = months.length - months.length ~/ 2;
      final step = months.length == 12 ? 53.0 : 318 / first;
      return [
        shelf(292, 57, step, months.sublist(0, first)),
        shelf(378, 57, step, months.sublist(first)),
      ];
    }
    final step = 318 / months.length;
    return [shelf(364, step.clamp(57, 112), step, months)];
  }

  List<(String, String)> get _totals {
    final number = NumberFormat.decimalPattern();
    final minutes = ((wrap.totalSeconds ?? 0) / 60).round();
    final volume = (wrap.volumeKg ?? 0) * (weightUnit == 'lb' ? lbPerKg : 1);
    String s(int n) => n == 1 ? '' : 's';
    return [
      (number.format(wrap.workouts), 'workout${s(wrap.workouts)}'),
      if (minutes >= 60)
        (
          number.format((minutes / 60).round()),
          'hour${s((minutes / 60).round())}'
        )
      else if (minutes > 0)
        ('$minutes', 'minute${s(minutes)}'),
      if (wrap.weekStreak > 1) ('${wrap.weekStreak}', 'week streak'),
      if (volume >= 1) (compactNumber(volume), '$weightUnit lifted'),
      if (wrap.sets > 0) (number.format(wrap.sets), 'set${s(wrap.sets)}'),
      if (wrap.reps > 0) (number.format(wrap.reps), 'rep${s(wrap.reps)}'),
    ];
  }

  Widget _tile(String value, String label, bool first) => Container(
        width: 104,
        height: 75,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        decoration: BoxDecoration(
            color: first ? AppColors.lime : Colors.white,
            borderRadius: BorderRadius.circular(22)),
        child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: filmBigStyle(25, AppColors.ink))),
              const SizedBox(height: 3),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: first ? AppColors.ink : AppColors.referenceMuted)),
            ]),
      );

  @override
  Widget build(BuildContext context) {
    final name = displayName;
    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(
            fontFamily: 'General Sans', color: AppColors.ink, height: 1.1),
        child: SizedBox.fromSize(
          size: size,
          child: ClipRect(
            child: ColoredBox(
              color: background,
              child: Stack(children: [
                Positioned(
                    left: 120,
                    top: 66,
                    child: filmCircle(330, Colors.white.withValues(alpha: .4))),
                if (showHeader)
                  Positioned(
                      left: 20,
                      right: 20,
                      top: 22,
                      child: YearHeader(wrap.year)),
                if (name != null)
                  Positioned(
                    left: 24,
                    top: 62,
                    width: 170,
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.referenceMuted)),
                  ),
                Positioned(
                    left: 24,
                    top: 82,
                    child: Text(
                        wrap.started == null
                            ? 'You made\n${wrap.year}\ncount.'
                            : 'You started\nsomething\nin ${wrap.year}.',
                        style: filmBigStyle(
                            wrap.started == null ? 43 : 35, AppColors.ink))),
                if (showDrip)
                  Positioned(
                      left: dripCenter.dx - dripSize / 2,
                      top: dripCenter.dy - dripSize / 2,
                      child: const DripFill(
                          size: dripSize,
                          level: 1,
                          dumbbell: 1,
                          pose: dripPose)),
                for (final shelf in _shelves) ...[
                  Positioned(
                      left: 18,
                      top: shelf.top,
                      child: Container(
                          width: 324,
                          height: 8,
                          decoration: BoxDecoration(
                              color: AppColors.lavender,
                              borderRadius: BorderRadius.circular(9)))),
                  for (final (i, month) in shelf.months.indexed) ...[
                    Positioned(
                      left: shelf.left(i),
                      top: shelf.top + 4 - shelf.size,
                      child: ExcludeSemantics(
                        child: DripFill(
                            size: shelf.size,
                            level: wrap.monthLevel(month),
                            t: i * 1.3,
                            slosh: 1,
                            pose: wrap.months[month] == 0
                                ? dozing
                                : month == wrap.biggestMonth
                                    ? dripPose
                                    : DripPose.rest),
                      ),
                    ),
                    Positioned(
                      left: shelf.left(i),
                      top: shelf.top + 12,
                      width: shelf.size,
                      child: Text(monthNames[month],
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: AppColors.referenceMuted)),
                    ),
                  ],
                ],
                for (final (i, (value, label)) in _totals.indexed)
                  Positioned(
                      left: 18 + (i % 3) * 110,
                      top: 422 + (i ~/ 3) * 82,
                      child: _tile(value, label, i == 0)),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 600,
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Tracked with',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.referenceMuted)),
                        const SizedBox(width: 6),
                        MonthlyWrapCard.logo(15),
                        const SizedBox(width: 5),
                        const Text('SweatMark',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                      ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
