import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sweatmark/widgets/profile_photo.dart';

void main() {
  Widget host(Widget child) =>
      MaterialApp(home: Scaffold(body: Center(child: child)));

  testWidgets('no photo shows initials; saving shows a spinner',
      (tester) async {
    await tester.pumpWidget(
        host(const ProfilePhoto(url: null, initials: 'TT', editable: true)));
    expect(find.text('TT'), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(
        host(const ProfilePhoto(url: null, initials: 'TT', saving: true)));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_rounded), findsNothing);
  });

  test('photos are cropped square, shrunk and lose their location', () {
    final wide = img.Image(width: 1200, height: 800);
    wide.exif.gpsIfd['GPSLatitude'] = img.IfdValueRational(51, 1);
    final out = squarePhoto(img.encodeJpg(wide))!;
    final back = img.decodeJpg(out)!;
    expect(back.width, 512);
    expect(back.height, 512);
    expect(back.exif.gpsIfd.isEmpty, isTrue);
    expect(squarePhoto(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
