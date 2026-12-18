import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/hold_time_input.dart';

void main() {
  test('hold times read the way people type them on the number pad', () {
    expect(parseHoldTime('45'), 45, reason: 'plain seconds');
    expect(parseHoldTime('90'), 90);
    expect(parseHoldTime('1:30'), 90);
    expect(parseHoldTime('1.30'), 90, reason: 'the number pad has a dot');
    expect(parseHoldTime('01:05'), 65);
    expect(parseHoldTime('1:02:03'), 3723);
    expect(parseHoldTime(''), isNull, reason: 'cleared');
    expect(parseHoldTime('  '), isNull);
    expect(parseHoldTime('1:'), -1, reason: 'half typed: ignored');
    expect(parseHoldTime('abc'), -1);
  });

  Future<(List<int?>, List<int>)> pump(WidgetTester tester,
      {int? seconds}) async {
    final changed = <int?>[];
    final stopped = <int>[];
    await tester.pumpWidget(MaterialApp(
      theme: lightTheme,
      home: Scaffold(
        body: Center(
          child: HoldTimeInput(
              seconds: seconds,
              onChanged: changed.add,
              onStopped: stopped.add),
        ),
      ),
    ));
    return (changed, stopped);
  }

  testWidgets('typing 45 logs a 45 second hang', (tester) async {
    final (changed, _) = await pump(tester);
    await tester.enterText(find.byKey(const ValueKey('hold-time-field')), '45');
    expect(changed, [45]);
    await tester.enterText(find.byKey(const ValueKey('hold-time-field')), '');
    expect(changed, [45, null], reason: 'clearing removes the time');
  });

  testWidgets('the hold timer counts while hanging and logs on stop',
      (tester) async {
    var now = DateTime(2026, 12, 2, 7);
    HoldTimeInput.now = () => now;
    addTearDown(() => HoldTimeInput.now = DateTime.now);
    final (_, stopped) = await pump(tester);

    await tester.tap(find.byKey(const ValueKey('hold-timer')));
    await tester.pump();
    expect(find.bySemanticsLabel('Stop hold timer'), findsOneWidget);
    now = now.add(const Duration(seconds: 42));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('00:42'), findsOneWidget, reason: 'live while hanging');

    now = now.add(const Duration(seconds: 3));
    await tester.tap(find.byKey(const ValueKey('hold-timer')));
    await tester.pump();
    expect(stopped, [45]);
    expect(find.text('00:45'), findsOneWidget);
    expect(find.bySemanticsLabel('Start hold timer'), findsOneWidget);
  });

  testWidgets('stopping straight away logs nothing', (tester) async {
    final (_, stopped) = await pump(tester, seconds: 30);
    await tester.tap(find.byKey(const ValueKey('hold-timer')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('hold-timer')));
    await tester.pump();
    expect(stopped, isEmpty);
    expect(find.text('00:30'), findsOneWidget, reason: 'the old time stays');
  });
}
