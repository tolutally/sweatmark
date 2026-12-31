import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/yearly_wrap.dart';
import '../services/wrap_video_encoder.dart';
import '../state/auth_notifier.dart';
import '../widgets/exercise_clip.dart';
import '../widgets/share_image_sheet.dart';
import '../widgets/year_film.dart';
import '../widgets/yearly_wrap_card.dart';
import 'film_player.dart';

String? _displayName(BuildContext context) {
  final name = context.read<AuthNotifier?>()?.user?.displayName?.trim();
  return name == null || name.isEmpty ? null : name;
}

/// Plays a year's wrap as a short film that can be shared as a video. The
/// still image is one tap away.
Future<void> showYearFilm(BuildContext context, YearlyWrap wrap,
    {String weightUnit = 'kg', bool miles = false}) {
  final name = _displayName(context);
  return Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => YearFilmScreen(
          wrap: wrap,
          weightUnit: weightUnit,
          miles: miles,
          displayName: name)));
}

/// Shares the year as one 1080 × 1920 picture.
Future<void> showYearlyWrap(BuildContext context, YearlyWrap wrap,
        {String weightUnit = 'kg', String? displayName}) =>
    showShareImage(
      context,
      title: '${wrap.year} wrap',
      shareTitle: 'My ${wrap.year} on SweatMark',
      fileName: 'sweatmark-wrap-${wrap.year}.png',
      previewKey: const ValueKey('yearly-wrap-card'),
      canvas: ShareCanvas.reel,
      card: YearlyWrapCard(
          wrap: wrap, weightUnit: weightUnit, displayName: displayName),
    );

class YearFilmScreen extends StatefulWidget {
  final YearlyWrap wrap;
  final String weightUnit;
  final bool miles;
  final String? displayName;

  /// See [FilmPlayer] for these; tests replace them.
  final int fps;
  final WrapVideoEncoder encoder;
  final Future<String> Function()? folder;
  final Future<void> Function(String path, Rect? origin)? share;
  final Duration? prepareAfter;

  const YearFilmScreen({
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
  State<YearFilmScreen> createState() => _YearFilmScreenState();
}

class _YearFilmScreenState extends State<YearFilmScreen> {
  late final YearFilmScript _script = YearFilmScript.of(widget.wrap);
  final _clips = <String, ExerciseClip>{};
  late final Future<void> _clipsReady = _loadClips();

  @override
  void initState() {
    super.initState();
    _clipsReady.ignore();
  }

  /// One at a time: the race is many seconds in, and decoding eight clips at
  /// once would make the opening stutter.
  Future<void> _loadClips() async {
    final wanted = {
      for (final e in widget.wrap.exercises) e.media,
      for (final j in widget.wrap.jumps) j.media,
      widget.wrap.topCardio?.media,
    }.whereType<String>();
    for (final media in wanted) {
      final clip = await ExerciseClip.load(media);
      if (clip == null) continue;
      if (!mounted) {
        clip.dispose();
        return;
      }
      _clips[media] = clip;
    }
  }

  @override
  void dispose() {
    for (final clip in _clips.values) {
      clip.dispose();
    }
    super.dispose();
  }

  Widget _frame(double t) => YearFilm(
      wrap: widget.wrap,
      t: t,
      weightUnit: widget.weightUnit,
      miles: widget.miles,
      displayName: widget.displayName,
      clips: _clips,
      script: _script);

  String get _cacheKey {
    final w = widget.wrap;
    return [
      'year-v4',
      w.year,
      w.started,
      w.months,
      w.totalSeconds,
      w.averageSeconds,
      w.sessions,
      w.hours,
      w.weekdays,
      w.trainedWeeks,
      w.longestBreak,
      w.parts,
      w.exercises,
      w.jumps,
      w.jumpsFromJanuary,
      w.volumeKg?.toStringAsFixed(1),
      w.sets,
      w.reps,
      w.cardioSeconds,
      w.movedKm?.toStringAsFixed(1),
      w.topCardio,
      w.steps,
      w.stepsPerDay?.round(),
      w.aheadOf,
      widget.miles,
      widget.weightUnit,
      widget.displayName,
      widget.fps,
    ].join('|');
  }

  @override
  Widget build(BuildContext context) => FilmPlayer(
        frame: _frame,
        script: _script,
        cacheKey: () => _cacheKey,
        fileName: 'sweatmark-wrap-${widget.wrap.year}.mp4',
        shareTitle: 'My ${widget.wrap.year} on SweatMark',
        onImage: () => showYearlyWrap(context, widget.wrap,
            weightUnit: widget.weightUnit, displayName: widget.displayName),
        ready: _clipsReady,
        fps: widget.fps,
        encoder: widget.encoder,
        folder: widget.folder,
        share: widget.share,
        prepareAfter: widget.prepareAfter,
      );
}
