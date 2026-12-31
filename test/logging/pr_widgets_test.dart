import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/widgets/drip.dart';
import 'package:sweatmark/widgets/personal_records.dart';

void main() {
  testWidgets('celebration respects reduced motion and fits narrow screen',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
                body: RecordCelebration(
                    'New PR! Hip Abduction Machine · 65 kg × 8')))));
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(find.textContaining('New PR!'), findsOneWidget);
    expect(tester.widget<Drip>(find.byType(Drip)).mood, DripMood.cheer);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: RecordCelebration('New PR! Bench Press · 65 kg × 8'))));
    // Drip keeps cheering, so wait out the confetti instead of settling.
    await tester.pump(const Duration(milliseconds: 1200));
    expect(tester.widget<Drip>(find.byType(Drip)).mood, DripMood.cheer);
    expect(tester.takeException(), isNull);
  });
}
