import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sweatmark/services/gym_buddy.dart';
import 'package:sweatmark/theme/app_theme.dart';
import 'package:sweatmark/widgets/drip.dart';
import 'package:sweatmark/widgets/gym_buddy_card.dart';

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
  setUp(() => GymBuddy.choice.value = BuddyChoice.him);
  tearDown(() => GymBuddy.choice.value = BuddyChoice.surprise);

  test('both Drips have every picture, small enough to bundle', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final buddy in DripBuddy.values) {
      for (final mood in DripMood.values) {
        for (final big in [false, true]) {
          final still = await rootBundle
              .load(dripPicture(mood, buddy, big: big, still: true));
          expect(still.lengthInBytes, inInclusiveRange(1, 60 * 1024));
          final loop = await rootBundle
              .load(dripPicture(mood, buddy, big: big, still: false));
          expect(loop.lengthInBytes,
              inInclusiveRange(1, (big ? 1200 : 500) * 1024));
          final codec =
              await ui.instantiateImageCodec(loop.buffer.asUint8List());
          expect(codec.frameCount, greaterThan(1));
          expect(codec.repetitionCount, -1);
        }
      }
    }
  });

  testWidgets('Drip changes picture with the mood, moves, and has a label',
      (tester) async {
    final semantics = tester.ensureSemantics();
    String shown() =>
        (tester.widget<Image>(find.byType(Image)).image as AssetImage)
            .assetName;
    await tester.pumpWidget(const MaterialApp(home: Drip()));
    expect(shown(), 'assets/drip/man_welcome.webp');
    expect(find.bySemanticsLabel('Drip, your SweatMark guide'), findsOneWidget);
    await tester
        .pumpWidget(const MaterialApp(home: Drip(mood: DripMood.cheer)));
    expect(shown(), 'assets/drip/man_flex.webp');
    expect(tester.hasRunningAnimations, isTrue);
    // A new choice shows at once.
    GymBuddy.choice.value = BuddyChoice.her;
    await tester.pump();
    expect(shown(), 'assets/drip/woman_flex.webp');
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true), child: Drip())));
    expect(shown(), 'assets/drip/woman_welcome_still.webp');
    semantics.dispose();
  });

  test('"Surprise me" swaps Drips every day, and a choice is remembered',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    GymBuddy.choice.value = BuddyChoice.surprise;
    await GymBuddy.load();
    expect(GymBuddy.choice.value, BuddyChoice.surprise);
    // Over a clock change, a month's end and a new year.
    for (final from in [DateTime(2026, 3, 6), DateTime(2026, 12, 29)]) {
      for (var i = 0; i < 5; i++) {
        final day = DateTime(from.year, from.month, from.day + i);
        final late = DateTime(day.year, day.month, day.day, 23, 59);
        final next = DateTime(day.year, day.month, day.day + 1);
        expect(GymBuddy.today(late), GymBuddy.today(day));
        expect(GymBuddy.today(next), isNot(GymBuddy.today(day)));
      }
    }
    await GymBuddy.choose(BuddyChoice.her);
    GymBuddy.choice.value = BuddyChoice.surprise;
    await GymBuddy.load();
    expect(GymBuddy.choice.value, BuddyChoice.her);
    expect(GymBuddy.today(DateTime(2026, 5, 1)), DripBuddy.woman);
    expect(GymBuddy.today(DateTime(2026, 5, 2)), DripBuddy.woman);
  });

  for (final (dark, scale) in [(false, 1.0), (true, 1.0), (false, 2.0)]) {
    testWidgets(
        'Settings lets you pick a gym buddy, ${dark ? 'dark' : 'light'} x$scale',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
          theme: dark ? darkTheme : lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: const Scaffold(
              body: Padding(
                  padding: EdgeInsets.all(24), child: GymBuddyCard()))));
      expect(tester.takeException(), isNull);
      for (final choice in BuddyChoice.values.reversed) {
        await tester.tap(find.byKey(ValueKey('gym-buddy-${choice.name}')));
        await tester.pumpAndSettle();
        expect(GymBuddy.choice.value, choice);
        expect(
            tester.getSemantics(
                find.bySemanticsLabel('Gym buddy: ${choice.label}')),
            containsSemantics(isSelected: true, isButton: true));
      }
      semantics.dispose();
    });
  }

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
