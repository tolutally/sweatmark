import 'package:flutter/services.dart';

/// Writes frames into an H.264 MP4 using iOS's own encoder (AVAssetWriter
/// in AppDelegate.swift). Frames are raw RGBA, as Flutter's
/// `Image.toByteData(format: rawRgba)` returns them.
class WrapVideoEncoder {
  static const _channel = MethodChannel('sweatmark/wrap_video');

  const WrapVideoEncoder();

  Future<void> start(
          {required String path,
          required int width,
          required int height,
          required int fps}) =>
      _channel.invokeMethod<void>('start',
          {'path': path, 'width': width, 'height': height, 'fps': fps});

  /// Adds frame [index], shown at index / fps seconds.
  Future<void> addFrame(Uint8List rgba, int index) =>
      _channel.invokeMethod<void>('frame', {'bytes': rgba, 'index': index});

  /// Shows the last frame again for [count] more frames from [from], for
  /// stretches where nothing moves.
  Future<void> repeatLast(int from, int count) =>
      _channel.invokeMethod<void>('repeat', {'from': from, 'count': count});

  /// Finishes the file and returns its path.
  Future<String> finish() async =>
      (await _channel.invokeMethod<String>('finish'))!;

  /// Stops writing and deletes the partial file.
  Future<void> cancel() => _channel.invokeMethod<void>('cancel');
}
