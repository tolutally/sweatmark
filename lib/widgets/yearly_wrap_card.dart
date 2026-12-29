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
                    child: Text('You made\n${wrap.year}\ncount.',
                        style: filmBigStyle(43, AppColors.ink))),
                if (showDrip)
                  Positioned(
                      left: dripCenter.dx - dripSize / 2,
                      top: dripCenter.dy - dripSize / 2,
                      child: const DripFill(
                          size: dripSize,
                          level: 1,
                          dumbbell: 1,
                          pose: dripPose)),
                for (var row = 0; row < 2; row++) ...[
                  Positioned(
                      left: 18,
                      top: 292 + row * 86,
                      child: Container(
                          width: 324,
                          height: 8,
                          decoration: BoxDecoration(
                              color: AppColors.lavender,
                              borderRadius: BorderRadius.circular(9)))),
                  for (var i = 0; i < 6; i++) ...[
                    Positioned(
                      left: 24 + i * 53,
                      top: 239 + row * 86,
                      child: ExcludeSemantics(
                        child: DripFill(
                            size: 57,
                            level: wrap.monthLevel(row * 6 + i),
                            t: i * 1.3,
                            slosh: 1,
                            pose: wrap.months[row * 6 + i] == 0
                                ? dozing
                                : row * 6 + i == wrap.biggestMonth
                                    ? dripPose
                                    : DripPose.rest),
                      ),
                    ),
                    Positioned(
                      left: 24 + i * 53,
                      top: 304 + row * 86,
                      width: 57,
                      child: Text(monthNames[row * 6 + i],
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
