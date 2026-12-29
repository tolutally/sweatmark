import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/monthly_wrap.dart';
import '../services/wrap_video_encoder.dart';
import '../services/wrap_video_export.dart';
import '../state/auth_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/drip_fill.dart';
import '../widgets/exercise_clip.dart';
import '../widgets/muscle_icon.dart';
import '../widgets/wrap_film.dart';
import 'monthly_wrap_screen.dart';

/// Plays a month's wrap as a short film and shares it as a 1080 × 1920 MP4.
/// The still image wrap stays one tap away.
Future<void> showWrapFilm(BuildContext context, MonthlyWrap wrap,
    {String weightUnit = 'kg', bool miles = false}) {
  final name = context.read<AuthNotifier?>()?.user?.displayName?.trim();
  return Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => WrapFilmScreen(
          wrap: wrap,
          weightUnit: weightUnit,
          miles: miles,
          displayName: name == null || name.isEmpty ? null : name)));
}

class WrapFilmScreen extends StatefulWidget {
  final MonthlyWrap wrap;
  final String weightUnit;
  final bool miles;
  final String? displayName;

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

  const WrapFilmScreen({
    super.key,
    required this.wrap,
    this.weightUnit = 'kg',
    this.miles = false,
    this.displayName,
    this.fps = 30,
    this.encoder = const WrapVideoEncoder(),
    this.folder,
    this.share,
    this.prepareAfter = const Duration(milliseconds: 1200),
  });

  @override
  State<WrapFilmScreen> createState() => _WrapFilmScreenState();
}

class _WrapFilmScreenState extends State<WrapFilmScreen>
    with SingleTickerProviderStateMixin {
  late final WrapFilmScript _script = WrapFilmScript.of(widget.wrap);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _t = 0;
  bool _paused = false;

  WrapVideoExport? _export;
  OffscreenRenderer? _renderer;

  /// The go-to exercise's demonstration, ready long before its scene plays.
  ExerciseClip? _clip, _cardioClip;
  late final Future<void> _clipReady = _loadClips();
  Timer? _prepareTimer;
  bool _waitingToShare = false;
  String? _error;
  Rect? _shareOrigin;

  @override
  void initState() {
    super.initState();
    _ticker.start();
    _clipReady.ignore();
    final after = widget.prepareAfter;
    if (after != null) {
      _prepareTimer = Timer(after, () {
        if (mounted) _ensureExport().start().ignore();
      });
    }
  }

  Future<void> _loadClips() async {
    final (clip, cardio) = await (
      ExerciseClip.load(widget.wrap.topExercise?.media),
      ExerciseClip.load(widget.wrap.topCardio?.media,
          hold: ExerciseClip.cardioHold),
    ).wait;
    if (!mounted) {
      clip?.dispose();
      cardio?.dispose();
      return;
    }
    setState(() {
      _clip = clip;
      _cardioClip = cardio;
    });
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
    _clip?.dispose();
    _cardioClip?.dispose();
    super.dispose();
  }

  Widget _frame(double t) => WrapFilm(
      wrap: widget.wrap,
      t: t,
      weightUnit: widget.weightUnit,
      miles: widget.miles,
      displayName: widget.displayName,
      clip: _clip,
      cardioClip: _cardioClip,
      script: _script);

  /// What the film shows; a finished video for the same content is reused.
  String get _cacheKey {
    final w = widget.wrap;
    return [
      'film-v7',
      w.month.toIso8601String(),
      w.workouts,
      w.activeDays,
      w.longestStreak,
      w.totalSeconds,
      w.volumeKg?.toStringAsFixed(1),
      w.topExercise,
      [for (final r in w.records) '${r.exerciseName}:${r.label('kg')}'],
      w.cardioSessions,
      w.cardioSeconds,
      w.movedKm?.toStringAsFixed(2),
      w.health?.steps,
      w.stepsPerDay?.round(),
      w.topMuscles,
      w.trainedDays,
      w.workoutChange,
      w.timeChange?.toStringAsFixed(2),
      w.volumeChange?.toStringAsFixed(2),
      w.topCardio,
      widget.weightUnit,
      widget.miles,
      widget.displayName,
      widget.fps,
    ].join('|');
  }

  WrapVideoExport _ensureExport() {
    final existing = _export;
    if (existing != null) return existing;
    final renderer = _renderer = OffscreenRenderer(
      view: View.of(context),
      size: WrapFilm.size,
      pixelRatio: 3,
      // Icons and the logo the film draws, kept loaded for every frame.
      preload: Column(children: [
        MonthlyWrapCard.logo(16),
        for (final picture in DripFill.pictures)
          Image.asset(picture, width: 16, height: 16),
        for (final m in {...widget.wrap.topMuscles, 'cardio'})
          MuscleIcon(m, size: 16),
      ]),
    );
    final month = DateFormat('yyyy-MM').format(widget.wrap.month);
    final export = _export = WrapVideoExport(
      frame: _frame,
      script: _script,
      cacheKey: _cacheKey,
      encoder: widget.encoder,
      fps: widget.fps,
      capture: renderer.capture,
      prepare: () async {
        // The video must have the same exercise the player shows.
        await _clipReady;
        await renderer.warmUp(_frame(_script.seconds));
      },
      path: () async {
        final folder = widget.folder != null
            ? await widget.folder!()
            : (await getTemporaryDirectory()).path;
        return '$folder/sweatmark-wrap-$month.mp4';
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
    final index = (at.index + delta).clamp(0, _script.scenes.length - 1);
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
              title:
                  'My ${DateFormat('MMMM yyyy').format(widget.wrap.month)} on SweatMark',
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
    await showMonthlyWrap(context, widget.wrap,
        weightUnit: widget.weightUnit, miles: widget.miles);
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
              for (final (i, scene) in _script.scenes.indexed)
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
                              : (at.local / scene.seconds).clamp(0.0, 1.0),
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
                                child: _frame(_t)),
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
