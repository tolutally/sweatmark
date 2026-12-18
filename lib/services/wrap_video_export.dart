import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_theme.dart';
import '../widgets/wrap_film.dart';
import 'wrap_video_encoder.dart';

/// Draws widgets into images in a tree of its own, never on screen, so a
/// video can be made while the film keeps playing smoothly.
class OffscreenRenderer {
  final Size size;
  final double pixelRatio;

  /// Kept mounted (but not painted) for the renderer's life, so pictures
  /// such as SVG icons and the logo stay loaded and draw on the first try.
  final Widget preload;

  final _boundary = RenderRepaintBoundary();
  final _pipeline = PipelineOwner();
  final _focus = FocusManager();
  late final BuildOwner _build = BuildOwner(focusManager: _focus);
  late final RenderView _view;
  RenderObjectToWidgetElement<RenderBox>? _root;

  OffscreenRenderer(
      {required ui.FlutterView view,
      required this.size,
      required this.pixelRatio,
      this.preload = const SizedBox()}) {
    _view = RenderView(
      view: view,
      configuration: ViewConfiguration(
          logicalConstraints: BoxConstraints.tight(size),
          physicalConstraints: BoxConstraints.tight(size * pixelRatio),
          devicePixelRatio: pixelRatio),
      child: RenderPositionedBox(alignment: Alignment.center, child: _boundary),
    );
    _pipeline.rootNode = _view;
    _view.prepareInitialFrame();
  }

  Widget _host(Widget child) => MediaQuery(
        data: MediaQueryData(size: size, devicePixelRatio: pixelRatio),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(
            data: lightTheme,
            child: Material(
              type: MaterialType.transparency,
              child: Stack(fit: StackFit.expand, children: [
                Offstage(child: preload),
                child,
              ]),
            ),
          ),
        ),
      );

  void _layout(Widget child) {
    _root = RenderObjectToWidgetAdapter<RenderBox>(
            container: _boundary, child: _host(child))
        .attachToRenderTree(_build, _root);
    _build.buildScope(_root!);
    _build.finalizeTree();
    _pipeline.flushLayout();
    _pipeline.flushCompositingBits();
    _pipeline.flushPaint();
  }

  /// Mounts [child] once and waits for its pictures to load.
  Future<void> warmUp(Widget child,
      {Duration wait = const Duration(milliseconds: 300)}) async {
    _layout(child);
    await Future<void>.delayed(wait);
    _layout(child);
  }

  Future<ui.Image> capture(Widget child) {
    _layout(child);
    return _boundary.toImage(pixelRatio: pixelRatio);
  }

  void dispose() {
    if (_root != null) {
      RenderObjectToWidgetAdapter<RenderBox>(container: _boundary)
          .attachToRenderTree(_build, _root);
      _build.buildScope(_root!);
      _build.finalizeTree();
    }
    _focus.dispose();
  }
}

/// Makes a film's MP4 in the background, reports progress, and remembers
/// finished videos so sharing again is instant.
///
/// Smart about work: frames are drawn off screen; the next frame is drawn
/// while the last one encodes; and the still ending is written once and
/// repeated instead of being drawn frame by frame.
class WrapVideoExport extends ChangeNotifier {
  /// Draws the frame at a time in seconds.
  final Widget Function(double t) frame;
  final WrapFilmScript script;

  /// Where to write the video; asked once, just before the first frame.
  final Future<String> Function() path;
  final WrapVideoEncoder encoder;
  final int fps;
  final Size pixels;

  /// Draws a widget to an image; usually [OffscreenRenderer.capture].
  final Future<ui.Image> Function(Widget) capture;

  /// Runs once before the first frame, e.g. [OffscreenRenderer.warmUp].
  final Future<void> Function()? prepare;

  /// Identifies the film's content; a finished video with the same key is
  /// reused.
  final String cacheKey;

  WrapVideoExport({
    required this.frame,
    required this.script,
    required this.path,
    required this.capture,
    required this.cacheKey,
    this.prepare,
    this.encoder = const WrapVideoEncoder(),
    this.fps = 30,
    this.pixels = const Size(1080, 1920),
  }) {
    final done = _finished[cacheKey];
    if (done != null) {
      file = done;
      progress = 1;
    }
  }

  static final Map<String, String> _finished = {};

  /// Forgets finished videos (for tests).
  @visibleForTesting
  static void clearCache() => _finished.clear();

  double progress = 0;
  String? file;
  Object? error;
  Future<String>? _job;
  bool _cancelled = false;
  bool _disposed = false;

  bool get running => _job != null && file == null && error == null;
  bool get ready => file != null;

  int get frameCount => (script.seconds * fps).ceil();

  /// Starts making the video, or joins the run already going.
  Future<String> start() {
    if (file != null) return Future.value(file);
    if (error != null) {
      error = null;
      _job = null;
    }
    return _job ??= _run();
  }

  void cancel() => _cancelled = true;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<String> _run() async {
    _cancelled = false;
    progress = 0;
    _notify();
    var started = false;
    try {
      await prepare?.call();
      final out = await path();
      await encoder.start(
          path: out,
          width: pixels.width.round(),
          height: pixels.height.round(),
          fps: fps);
      started = true;
      final total = frameCount;
      final still = (script.stillFrom * fps).ceil().clamp(1, total);
      Future<void>? pending;
      for (var i = 0; i < total; i++) {
        if (_cancelled) throw const _Cancelled();
        if (i > still) {
          // Everything from here is the same still card.
          await pending;
          pending = null;
          await encoder.repeatLast(i, total - i);
          break;
        }
        final image = await capture(frame(i / fps));
        final ByteData? data;
        try {
          data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        } finally {
          image.dispose();
        }
        if (data == null) throw StateError('Could not read a frame.');
        // Draw the next frame while this one encodes.
        await pending;
        final encoding = encoder.addFrame(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), i);
        // Its error is picked up by the next await, not reported early.
        encoding.ignore();
        pending = encoding;
        progress = (i + 1) / total;
        _notify();
      }
      await pending;
      if (_cancelled) throw const _Cancelled();
      final done = await encoder.finish();
      started = false;
      file = done;
      progress = 1;
      _finished[cacheKey] = done;
      _notify();
      return done;
    } catch (e) {
      error = e;
      _job = null;
      if (started) {
        try {
          await encoder.cancel();
        } catch (_) {}
      }
      _notify();
      rethrow;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (file == null) cancel();
    super.dispose();
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
  @override
  String toString() => 'Cancelled';
}
