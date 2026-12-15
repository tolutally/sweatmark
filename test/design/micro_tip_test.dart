import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sweatmark/services/tip_service.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/micro_tip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final tips = TipService.instance;

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(tips.unloadForTest);

  Future<void> pump(WidgetTester tester, List<Widget> children,
      {GlobalKey? key}) async {
    await tester.pumpWidget(MaterialApp(
      theme: lightTheme,
      home: Scaffold(
        backgroundColor: const Color(0xFFF1EEFB),
        body: Center(
          child: RepaintBoundary(
            key: key,
            child: Container(
              width: 360,
              color: const Color(0xFFF1EEFB),
              padding: const EdgeInsets.all(12),
              child: Column(mainAxisSize: MainAxisSize.min, children: children),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('nothing shows until the seen list is read', (tester) async {
    await pump(tester,
        [const MicroTip(id: Tips.setTick, text: 'Tick a set when done.')]);
    expect(find.text('Tick a set when done.'), findsNothing);
  });

  testWidgets('one tip at a time, in order, each only once', (tester) async {
    tips.loadForTest();
    await pump(tester, const [
      MicroTip(id: Tips.setTick, text: 'First'),
      MicroTip(id: Tips.restTimer, text: 'Other'),
      MicroTip(id: Tips.setSwipe, text: 'Second', after: [Tips.setTick]),
    ]);
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Other'), findsNothing, reason: 'one at a time');
    expect(find.text('Second'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tip-close-set_tick')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('First'), findsNothing);
    expect(find.text('Other'), findsOneWidget, reason: 'next one from the top');
    expect(tips.isSeen(Tips.setTick), isTrue);

    tips.dismiss(Tips.restTimer);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Second'), findsOneWidget);
    expect(
        (await SharedPreferences.getInstance())
            .getStringList(TipService.prefsKey),
        containsAll([Tips.setTick, Tips.restTimer]));
  });

  testWidgets('two copies of one tip show it once', (tester) async {
    tips.loadForTest();
    await pump(tester, const [
      MicroTip(id: Tips.setTick, text: 'Same'),
      MicroTip(id: Tips.setTick, text: 'Same'),
    ]);
    expect(find.text('Same'), findsOneWidget);
  });

  test('seen tips are remembered, and Settings can bring them back',
      () async {
    SharedPreferences.setMockInitialValues({
      TipService.prefsKey: [Tips.setTick]
    });
    await tips.load();
    expect(tips.isSeen(Tips.setTick), isTrue);
    await tips.reset();
    expect(tips.isSeen(Tips.setTick), isFalse);
    expect(
        (await SharedPreferences.getInstance())
            .getStringList(TipService.prefsKey),
        isEmpty);
  });

  testWidgets('looks right', (tester) async {
    if (!const bool.fromEnvironment('CAPTURE_DESIGN')) return;
    final fonts = FontLoader('General Sans');
    for (final style in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      fonts.addFont(
          rootBundle.load('assets/fonts/general_sans/GeneralSans-$style.otf'));
    }
    final key = GlobalKey();
    await tester.runAsync(() async {
      await fonts.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    tips.loadForTest();
    Widget row(String set) => Container(
          height: 52,
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Text(set, style: const TextStyle(color: Color(0xFF6B6880))),
            const Spacer(),
            const Text('60 kg   ×   10    ',
                style: TextStyle(fontWeight: FontWeight.w500)),
            Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFD8D3EC)),
                    borderRadius: BorderRadius.circular(22))),
          ]),
        );
    await pump(tester, [
      row('1'),
      row('2'),
      const MicroTip(
          id: Tips.setTick,
          text: 'Tick a set when it\'s done. Rest starts.',
          align: TipAlign.end,
          inset: 6),
      const SizedBox(height: 40),
    ], key: key);
    await tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('${Directory.systemTemp.path}/micro-tip.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    });
  });
}
