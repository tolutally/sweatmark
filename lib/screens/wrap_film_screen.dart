import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/monthly_wrap.dart';
import '../services/wrap_video_encoder.dart';
import '../state/auth_notifier.dart';
import '../widgets/exercise_clip.dart';
import '../widgets/muscle_icon.dart';
import '../widgets/wrap_film.dart';
import 'film_player.dart';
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

class _WrapFilmScreenState extends State<WrapFilmScreen> {
  late final WrapFilmScript _script = WrapFilmScript.of(widget.wrap);

  /// The go-to exercise's demonstration, ready long before its scene plays.
  ExerciseClip? _clip, _cardioClip;
  late final Future<void> _clipReady = _loadClips();

  @override
  void initState() {
    super.initState();
    _clipReady.ignore();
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
  void dispose() {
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

  @override
  Widget build(BuildContext context) => FilmPlayer(
        frame: _frame,
        script: _script,
        cacheKey: () => _cacheKey,
        fileName:
            'sweatmark-wrap-${DateFormat('yyyy-MM').format(widget.wrap.month)}.mp4',
        shareTitle:
            'My ${DateFormat('MMMM yyyy').format(widget.wrap.month)} on SweatMark',
        onImage: () => showMonthlyWrap(context, widget.wrap,
            weightUnit: widget.weightUnit, miles: widget.miles),
        ready: _clipReady,
        preload: [
          for (final m in {...widget.wrap.topMuscles, 'cardio'})
            MuscleIcon(m, size: 16),
        ],
        fps: widget.fps,
        encoder: widget.encoder,
        folder: widget.folder,
        share: widget.share,
        prepareAfter: widget.prepareAfter,
      );
}
