import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../state/auth_notifier.dart';
import '../theme/app_theme.dart';

/// The profile photo in a circle, or initials on pale lavender when there
/// is none. Shows a spinner while a new photo uploads.
class ProfilePhoto extends StatelessWidget {
  final String? url;
  final String initials;
  final double size;
  final bool saving;

  /// Adds a small camera badge, for places where tapping changes it.
  final bool editable;

  const ProfilePhoto({
    super.key,
    required this.url,
    required this.initials,
    this.size = 56,
    this.saving = false,
    this.editable = false,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      alignment: Alignment.center,
      color: AppColors.paleLavender,
      child: Text(initials,
          style: TextStyle(
              fontSize: size * .32,
              fontWeight: FontWeight.w600,
              color: AppColors.ink)),
    );
    final photo = ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: Stack(fit: StackFit.expand, children: [
          url == null
              ? fallback
              : CachedNetworkImage(
                  imageUrl: url!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => fallback,
                  errorWidget: (_, __, ___) => fallback),
          if (saving)
            Container(
              color: Colors.white.withValues(alpha: .6),
              alignment: Alignment.center,
              child: SizedBox.square(
                  dimension: size * .34,
                  child: const CircularProgressIndicator(
                      strokeWidth: 2.5, color: AppColors.ink)),
            ),
        ]),
      ),
    );
    if (!editable) return photo;
    final badge = (size * .36).clamp(20.0, 30.0);
    return SizedBox.square(
      dimension: size,
      child: Stack(clipBehavior: Clip.none, children: [
        photo,
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            width: badge,
            height: badge,
            decoration: BoxDecoration(
                color: AppColors.lavender,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2)),
            child: Icon(Icons.photo_camera_rounded,
                size: badge * .52, color: AppColors.ink),
          ),
        ),
      ]),
    );
  }
}

/// A square JPEG of [bytes], cropped from the middle and at most [size]
/// pixels across, with no metadata: the location and camera details a
/// phone photo carries are dropped before it leaves the phone.
Uint8List? squarePhoto(Uint8List bytes, {int size = 512}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final upright = img.bakeOrientation(decoded);
  final side = upright.width < upright.height ? upright.width : upright.height;
  final square =
      img.copyResizeCropSquare(upright, size: side < size ? side : size);
  square.exif = img.ExifData();
  return img.encodeJpg(square, quality: 85);
}

/// What the person picked in the photo sheet.
enum _PhotoChoice { library, camera, remove }

/// Lets the person choose, take or remove their profile photo.
Future<void> changeProfilePhoto(BuildContext context,
    {ImagePicker? picker}) async {
  final auth = context.read<AuthNotifier>();
  final messenger = ScaffoldMessenger.of(context);
  final hasPhoto = auth.user?.photoURL != null;
  final choice = await showModalBottomSheet<_PhotoChoice>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('Profile photo',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink)),
          ),
          Material(
            color: AppColors.referenceLavenderPanel,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              _option(context, 'photo-library', Icons.photo_library_outlined,
                  AppColors.lavender, 'Choose a photo', _PhotoChoice.library),
              _option(context, 'photo-camera', Icons.photo_camera_outlined,
                  AppColors.lime, 'Take a photo', _PhotoChoice.camera),
            ]),
          ),
          if (hasPhoto)
            TextButton(
              key: const ValueKey('photo-remove'),
              onPressed: () => Navigator.pop(context, _PhotoChoice.remove),
              child: const Text('Remove photo',
                  style: TextStyle(fontSize: 13, color: AppColors.error)),
            ),
        ]),
      ),
    ),
  );
  if (choice == null) return;
  try {
    if (choice == _PhotoChoice.remove) {
      await auth.removePhoto();
      return;
    }
    final file = await (picker ?? ImagePicker()).pickImage(
      source: choice == _PhotoChoice.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (file == null) return;
    final square = await compute(squarePhoto, await file.readAsBytes());
    if (square == null) throw StateError('Not an image');
    final dir = await getTemporaryDirectory();
    final out = File(
        '${dir.path}/profile_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await out.writeAsBytes(square);
    await auth.updatePhoto(out);
    messenger
        .showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Couldn’t update your photo. Please try again.')));
  }
}

Widget _option(BuildContext context, String key, IconData icon, Color circle,
        String title, _PhotoChoice choice) =>
    ListTile(
      key: ValueKey(key),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: circle, shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: AppColors.ink),
      ),
      title: Text(title,
          style: const TextStyle(fontSize: 15, color: AppColors.ink)),
      onTap: () => Navigator.pop(context, choice),
    );
