import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'exercise_media.dart';

/// An exercise demonstration as separate frames, so a film can show the exact
/// frame for a moment instead of an animation running on its own clock. The
/// exported video then matches what plays in the app.
class ExerciseClip {
  final List<ui.Image> frames;

  /// When each frame ends, in seconds from the start of the loop.
  final List<double> _ends;

  ExerciseClip._(this.frames, this._ends);

  /// The library's clips rest a full second on each pose; in a short film
  /// that looks stuck, so no frame is held longer than this.
  static const longestHold = .7;

  /// The longest rest for a cardio clip.
  static const cardioHold = .3;

  /// Most clips are still poses with see-through blends between them. The
  /// blends go by quickly, so it reads as a lift and not as ghosting.
  static const blend = .06;

  /// Seconds for one loop, usually one rep.
  double get loop => _ends.last;

  /// The bundled clip for a library exercise, or null when there isn't one.
  /// Only bundled clips are used: a picture someone added to their own
  /// exercise must never end up in a video they share.
  ///
  /// [hold] is the longest any pose rests; cardio wants less, to keep moving.
  static Future<ExerciseClip?> load(String? url,
      {AssetBundle? bundle, double hold = longestHold}) async {
    final asset = url == null ? null : ExerciseMedia.assetFor(url.trim());
    if (asset == null) return null;
    final frames = <ui.Image>[];
    ui.Codec? codec;
    try {
      final data = await (bundle ?? rootBundle).load(asset);
      codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      final holds = <double>[];
      for (var i = 0; i < codec.frameCount; i++) {
        final frame = await codec.getNextFrame();
        frames.add(frame.image);
        final shown = frame.duration.inMicroseconds / 1e6;
        holds.add(shown <= 0 ? .1 : shown);
      }
      final posed = holds.where((shown) => shown > longestHold).length > 1;
      final ends = <double>[];
      var at = 0.0;
      for (final shown in holds) {
        at += shown > longestHold
            ? hold
            : posed
                ? math.min(shown, blend)
                : shown;
        ends.add(at);
      }
      return ends.isEmpty ? null : ExerciseClip._(frames, ends);
    } catch (error) {
      debugPrint('Could not load exercise clip: $error');
      for (final frame in frames) {
        frame.dispose();
      }
      return null;
    } finally {
      codec?.dispose();
    }
  }

  /// The frame showing at [seconds], looping.
  ui.Image frameAt(double seconds) {
    final at = seconds <= 0 ? 0.0 : seconds % loop;
    final index = _ends.indexWhere((end) => at < end);
    return frames[index < 0 ? frames.length - 1 : index];
  }

  void dispose() {
    for (final frame in frames) {
      frame.dispose();
    }
  }
}
