import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/drip.dart';

const _capture = bool.fromEnvironment('CAPTURE_DESIGN');

Future<void> _fonts() async {
  final font = FontLoader('General Sans');
  for (final style in ['Regular', 'Medium', 'Semibold', 'Bold']) {
    font.addFont(
        rootBundle.load('assets/fonts/general_sans/GeneralSans-$style.otf'));
  }
  await font.load();
}

void main() {
  test('every mood has a small bundled picture', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final mood in DripMood.values) {
      final data = await rootBundle.load('assets/drip/${mood.name}.webp');
      expect(data.lengthInBytes, inInclusiveRange(1, 40 * 1024));
      final loop = await rootBundle.load('assets/drip/${mood.name}_loop.webp');
      expect(loop.lengthInBytes, inInclusiveRange(1, 900 * 1024));
      final codec = await ui.instantiateImageCodec(loop.buffer.asUint8List());
      expect(codec.frameCount, greaterThan(1));
      expect(codec.repetitionCount, -1);
    }
  });

  testWidgets('Drip changes picture with the mood, moves, and has a label',
      (tester) async {
    final semantics = tester.ensureSemantics();
    String shown() =>
        (tester.widget<Image>(find.byType(Image)).image as AssetImage)
            .assetName;
    await tester.pumpWidget(const MaterialApp(home: Drip()));
    expect(shown(), 'assets/drip/hello_loop.webp');
    expect(find.bySemanticsLabel('Drip, your SweatMark guide'), findsOneWidget);
    await tester
        .pumpWidget(const MaterialApp(home: Drip(mood: DripMood.cheer)));
    expect(shown(), 'assets/drip/cheer_loop.webp');
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true), child: Drip())));
    expect(shown(), 'assets/drip/hello.webp');
    semantics.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets(
        'Drip shows every mood and stays still with reduced motion, '
        '${dark ? 'dark' : 'light'}', (tester) async {
      if (_capture) await tester.runAsync(_fonts);
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        theme: dark ? darkTheme : lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            backgroundColor:
                (dark ? darkTheme : lightTheme).scaffoldBackgroundColor,
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: Container(
                  color:
                      (dark ? darkTheme : lightTheme).scaffoldBackgroundColor,
                  padding: const EdgeInsets.all(16),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      for (final mood in DripMood.values)
                        Padding(
                            padding: const EdgeInsets.all(6),
                            child: Drip(mood: mood, size: 64)),
                    ]),
                    const SizedBox(height: 12),
                    const SizedBox(
                        width: 320,
                        child:
                            DripBubble('Hey Toni! What are we training for?')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.runAsync(() async {
        for (final element in find.byType(Image).evaluate()) {
          await precacheImage((element.widget as Image).image, element);
        }
      });
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(Drip), findsNWidgets(DripMood.values.length));
      expect(find.text('Hey Toni! What are we training for?'), findsWidgets);
      expect(tester.hasRunningAnimations, isFalse);
      if (_capture) {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 3);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('${Directory.systemTemp.path}/drip_moods_${dark ? 'dark' : 'light'}.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
    });
  }
}
