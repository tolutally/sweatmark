import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/wrap_video_encoder.dart';
import '../services/wrap_video_export.dart';
import '../theme/app_theme.dart';
import '../widgets/drip_fill.dart';
import '../widgets/film_kit.dart';
import 'monthly_wrap_screen.dart' show MonthlyWrapCard;

/// Plays a wrap film, full screen, and shares it as a 1080 × 1920 MP4. Used
/// for both the monthly and the yearly wrap.
class FilmPlayer extends StatefulWidget {
  /// Draws the film at a time in seconds, on a 360 × 640 canvas.
  final Widget Function(double t) frame;
  final FilmTimeline script;

  /// What the film shows; a finished video for the same content is reused.
  final String Function() cacheKey;

  /// The video's name without its folder, and its title when shared.
  final String fileName, shareTitle;

  /// Opens the still image.
  final Future<void> Function() onImage;

  /// Exercise clips and the like; the video waits for them, so it always
  /// matches what plays here.
  final Future<void>? ready;

  /// Pictures the film draws beyond Drip and the logo, kept loaded while the
  /// video is made.
  final List<Widget> preload;

  /// Frames per second of the exported video.
  final int fps;
  final WrapVideoEncoder encoder;

  /// Where the video is written; the temporary folder by default.
  final Future<String> Function()? folder;

  /// Shares the finished file; the system share sheet by default.
  final Future<void> Function(String path, Rect? origin)? share;

  /// Start making the video in the background soon after opening, so
  /// Share is usually instant.
  final Duration? prepareAfter;

  const FilmPlayer({
    super.key,
    required this.frame,
    required this.script,
    required this.cacheKey,
    required this.fileName,
    required this.shareTitle,
    required this.onImage,
    this.ready,
    this.preload = const [],
    this.fps = 30,
    this.encoder = const WrapVideoEncoder(),
    this.folder,
    this.share,
    this.prepareAfter = const Duration(milliseconds: 1200),
  });

  @override
  State<FilmPlayer> createState() => _FilmPlayerState();
}

class _FilmPlayerState extends State<FilmPlayer>
    with SingleTickerProviderStateMixin {
  FilmTimeline get _script => widget.script;
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _t = 0;
  bool _paused = false;

  WrapVideoExport? _export;
  OffscreenRenderer? _renderer;
  Timer? _prepareTimer;
  bool _waitingToShare = false;
  String? _error;
  Rect? _shareOrigin;

  @override
  void initState() {
    super.initState();
    _ticker.start();
    final after = widget.prepareAfter;
    if (after != null) {
      _prepareTimer = Timer(after, () {
        if (mounted) _ensureExport().start().ignore();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final picture in [
      ...DripFill.pictures,
      'assets/icon-foreground.png'
    ]) {
      precacheImage(AssetImage(picture), context, onError: (_, __) {});
    }
  }

  @override
  void dispose() {
    _prepareTimer?.cancel();
    _export?.removeListener(_onExport);
    _export?.dispose();
    _renderer?.dispose();
    _ticker.dispose();
    super.dispose();
  }

  WrapVideoExport _ensureExport() {
    final existing = _export;
    if (existing != null) return existing;
    final renderer = _renderer = OffscreenRenderer(
      view: View.of(context),
      size: const Size(360, 640),
      pixelRatio: 3,
      // Icons and the logo the film draws, kept loaded for every frame.
      preload: Column(children: [
        MonthlyWrapCard.logo(16),
        for (final picture in DripFill.pictures)
          Image.asset(picture, width: 16, height: 16),
        ...widget.preload,
      ]),
    );
    final export = _export = WrapVideoExport(
      frame: (t) => widget.frame(t),
      script: _script,
      cacheKey: widget.cacheKey(),
      encoder: widget.encoder,
      fps: widget.fps,
      capture: renderer.capture,
      prepare: () async {
        // The video must have the same exercise the player shows.
        await widget.ready;
        await renderer.warmUp(widget.frame(_script.seconds));
      },
      path: () async {
        final folder = widget.folder != null
            ? await widget.folder!()
            : (await getTemporaryDirectory()).path;
        return '$folder/${widget.fileName}';
      },
    );
    export.addListener(_onExport);
    return export;
  }

  void _onExport() {
    if (!mounted) return;
    final export = _export!;
    setState(() {});
    if (_waitingToShare && export.ready) {
      _waitingToShare = false;
      _shareFile(export.file!);
    } else if (_waitingToShare && export.error != null) {
      _waitingToShare = false;
      _error = 'Could not make the video. Please try again.';
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (_paused) return;
    final end = _script.seconds;
    setState(() => _t = (_t + dt).clamp(0.0, end));
    // Nothing moves once the film ends, so stop drawing frames.
    if (_t >= end) _ticker.stop();
  }

  void _play() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  bool get _ended => _t >= _script.seconds;

  void _jump(int delta) {
    final at = _script.at(_t);
    final index = (at.index + delta).clamp(0, _script.lengths.length - 1);
    // Going back after a scene's first moment restarts that scene.
    final target = delta < 0 && at.local > .6 ? at.index : index;
    setState(() => _t = _script.startOf(target));
    _play();
  }

  void _replay() {
    setState(() {
      _t = 0;
      _paused = false;
    });
    _play();
  }

  Future<void> _shareFile(String file) async {
    final share = widget.share ??
        (String file, Rect? origin) => SharePlus.instance.share(ShareParams(
              title: widget.shareTitle,
              files: [XFile(file, mimeType: 'video/mp4')],
              sharePositionOrigin: origin,
            ));
    try {
      await share(file, _shareOrigin);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not share the video.');
    }
  }

  void _shareVideo(BuildContext buttonContext) {
    final button = buttonContext.findRenderObject() as RenderBox?;
    _shareOrigin =
        button == null ? null : button.localToGlobal(Offset.zero) & button.size;
    _prepareTimer?.cancel();
    final export = _ensureExport();
    setState(() => _error = null);
    if (export.ready) {
      _shareFile(export.file!);
      return;
    }
    setState(() => _waitingToShare = true);
    export.start().ignore();
  }

  Future<void> _shareImage() async {
    setState(() => _paused = true);
    await widget.onImage();
    if (mounted) setState(() => _paused = false);
  }

  @override
  Widget build(BuildContext context) {
    final at = _script.at(_t);
    final export = _export;
    final ready = export?.ready ?? false;
    final progress = export?.progress ?? 0;
    final making = export?.running ?? false;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F4FC),
      body: SafeArea(
        child: Column(children: [
          // Story-style progress, one segment per scene.
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
            child: Row(children: [
              for (final (i, length) in _script.lengths.indexed)
                Expanded(
                  child: Container(
                    height: 4,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                        color: AppColors.ink.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(2)),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: i < at.index
                          ? 1
                          : i > at.index
                              ? 0
                              : (at.local / length).clamp(0.0, 1.0),
                      child: Container(
                          decoration: BoxDecoration(
                              color: AppColors.ink,
                              borderRadius: BorderRadius.circular(2))),
                    ),
                  ),
                ),
              IconButton(
                key: const ValueKey('wrap-film-close'),
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: AppColors.ink),
              ),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: GestureDetector(
                    onTapUp: (details) {
                      final box = context.findRenderObject() as RenderBox?;
                      final left = details.globalPosition.dx <
                          (box?.size.width ?? 0) / 3;
                      if (_ended && !left) return _replay();
                      _jump(left ? -1 : 1);
                    },
                    onLongPressStart: (_) => setState(() => _paused = true),
                    onLongPressEnd: (_) => setState(() => _paused = false),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                                color:
                                    AppColors.lavender.withValues(alpha: .14),
                                blurRadius: 30,
                                offset: const Offset(0, 12)),
                          ]),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Stack(fit: StackFit.expand, children: [
                          FittedBox(
                            child: KeyedSubtree(
                                key: const ValueKey('wrap-film'),
                                child: widget.frame(_t)),
                          ),
                          if (_ended && !_waitingToShare)
                            Positioned(
                              right: 14,
                              top: 64,
                              child: IconButton.filled(
                                key: const ValueKey('wrap-film-replay'),
                                tooltip: 'Replay',
                                style: IconButton.styleFrom(
                                    backgroundColor: AppColors.ink,
                                    foregroundColor: Colors.white),
                                onPressed: _replay,
                                icon: const Icon(Icons.replay_rounded),
                              ),
                            ),
                          if (_waitingToShare)
                            _ExportOverlay(progress: progress),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.referenceMuted, fontSize: 13)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(children: [
              Expanded(
                child: _waitingToShare
                    ? OutlinedButton(
                        key: const ValueKey('wrap-film-cancel'),
                        // The video keeps preparing; only the wait stops.
                        onPressed: () =>
                            setState(() => _waitingToShare = false),
                        style: _outlined,
                        child: const Text('Not now'),
                      )
                    : OutlinedButton.icon(
                        key: const ValueKey('wrap-film-image'),
                        onPressed: _shareImage,
                        style: _outlined,
                        icon: const Icon(Icons.image_outlined, size: 20),
                        label: const Text('Image'),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: Builder(
                  builder: (buttonContext) => FilledButton.icon(
                    key: const ValueKey('wrap-film-share'),
                    onPressed: _waitingToShare
                        ? null
                        : () => _shareVideo(buttonContext),
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.lavender,
                        foregroundColor: AppColors.ink,
                        disabledBackgroundColor: AppColors.paleLavender,
                        disabledForegroundColor:
                            AppColors.ink.withValues(alpha: .7),
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(99))),
                    icon: ready
                        ? const Icon(Icons.ios_share_rounded, size: 20)
                        : SizedBox(
                            width: 20,
                            height: 20,
                            child: making
                                ? CircularProgressIndicator(
                                    value: progress,
                                    strokeWidth: 2.5,
                                    color: AppColors.ink,
                                    backgroundColor: Colors.white54)
                                : const Icon(Icons.movie_creation_outlined,
                                    size: 20)),
                    label: Text(
                        _waitingToShare ? 'Making video…' : 'Share video',
                        style: const TextStyle(
                            fontSize: 15.5, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  static final _outlined = OutlinedButton.styleFrom(
      foregroundColor: AppColors.ink,
      backgroundColor: Colors.white,
      side: BorderSide.none,
      minimumSize: const Size.fromHeight(52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)));
}

class _ExportOverlay extends StatelessWidget {
  final double progress;
  const _ExportOverlay({required this.progress});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.white.withValues(alpha: .82),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 72,
              height: 72,
              child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 6,
                  strokeCap: StrokeCap.round,
                  color: AppColors.lavender,
                  backgroundColor: AppColors.paleLavender),
            ),
            const SizedBox(height: 14),
            Text('Making your video… ${(progress * 100).round()}%',
                key: const ValueKey('wrap-film-progress'),
                style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}
