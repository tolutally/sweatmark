import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/drip_coach_button.dart';

void main() {
  Future<List<String>> pump(WidgetTester tester, String? message) async {
    final calls = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: lightTheme,
      // Still Drip everywhere, sheets included, so the test can settle.
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomRight,
          child: DripCoachButton(
              message: message,
              onTap: () => calls.add('tap'),
              onYes: () => calls.add('yes'),
              onNotToday: () => calls.add('not today')),
        ),
      ),
    ));
    return calls;
  }

  final sheet = find.byKey(const ValueKey('drip-sheet'));
  final dot = find.byKey(const ValueKey('drip-dot'));
  final button = find.byKey(const ValueKey('drip-button'));

  testWidgets('a message slides up once; swiped away, a tap brings it back',
      (tester) async {
    final calls = await pump(tester, 'Missed a session?');
    expect(sheet, findsNothing);
    expect(dot, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    expect(find.text('Missed a session?'), findsOneWidget);

    // Dismissed without an answer: nothing recorded, the dot stays.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(dot, findsOneWidget, reason: 'stays until answered');
    expect(calls, isEmpty);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('drip-yes')));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(calls, ['yes']);
  });

  testWidgets('Not today answers from the sheet', (tester) async {
    final calls = await pump(tester, 'Missed a session?');
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('drip-not-today')));
    await tester.pumpAndSettle();
    expect(calls, ['not today']);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('with nothing to say, a tap asks for a workout', (tester) async {
    final calls = await pump(tester, null);
    await tester.pump(const Duration(seconds: 2));
    expect(sheet, findsNothing);
    expect(dot, findsNothing);
    await tester.tap(button);
    expect(calls, ['tap']);
  });
}
