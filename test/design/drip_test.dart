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
  testWidgets('Drip draws every mood and stays still with reduced motion',
      (tester) async {
    if (_capture) await tester.runAsync(_fonts);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: lightTheme,
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(
          backgroundColor: AppColors.referenceLavenderPanel,
          body: Center(
            child: RepaintBoundary(
              key: key,
              child: Container(
                color: AppColors.referenceLavenderPanel,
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
                      child: DripBubble('Hey Toni! What are we training for?')),
                ]),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(Drip), findsNWidgets(DripMood.values.length));
    expect(find.text('Hey Toni! What are we training for?'), findsWidgets);
    expect(tester.hasRunningAnimations, isFalse);
    if (_capture) {
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 3);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${Directory.systemTemp.path}/drip_moods.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
  });
}
