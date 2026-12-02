import 'dart:async';

import 'package:flutter/material.dart';

import '../models/user_settings.dart';
import '../theme/app_theme.dart';

/// Reads a hold time as typed on the number pad: plain seconds ("45",
/// "90"), or minutes and seconds with a colon or a dot ("1:30", "1.30").
/// Empty means no time. Returns -1 for anything else.
int? parseHoldTime(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final parts = text.split(RegExp(r'[:.,\s]+'));
  final numbers = parts.map(int.tryParse).toList();
  if (numbers.any((n) => n == null || n < 0)) return -1;
  return switch (numbers.length) {
    1 => numbers[0]!,
    2 => numbers[0]! * 60 + numbers[1]!,
    3 => numbers[0]! * 3600 + numbers[1]! * 60 + numbers[2]!,
    _ => -1,
  };
}

/// A hold's time: type it, or tap the timer, hold, and tap again to stop.
/// Stopping logs the time held and calls [onStopped].
class HoldTimeInput extends StatefulWidget {
  final int? seconds;
  final ValueChanged<int?> onChanged;
  final ValueChanged<int> onStopped;
  final FocusNode? focusNode;
  final double fontSize;

  const HoldTimeInput({
    super.key,
    required this.seconds,
    required this.onChanged,
    required this.onStopped,
    this.focusNode,
    this.fontSize = 15,
  });

  /// The clock, replaceable in tests.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  @override
  State<HoldTimeInput> createState() => _HoldTimeInputState();
}

class _HoldTimeInputState extends State<HoldTimeInput> {
  late final TextEditingController _controller =
      TextEditingController(text: _format(widget.seconds));
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  DateTime? _startedAt;
  Timer? _tick;

  static String _format(int? seconds) => seconds == null || seconds <= 0
      ? ''
      : UserSettings.formatDuration(seconds);

  bool get _running => _startedAt != null;

  int get _held => _startedAt == null
      ? 0
      : HoldTimeInput.now().difference(_startedAt!).inSeconds;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) {
        // Tidy what was typed, e.g. "90" becomes "01:30".
        final text = _format(widget.seconds);
        if (_controller.text != text) _controller.text = text;
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_focus.hasFocus) {
          _controller.selection = TextSelection(
              baseOffset: 0, extentOffset: _controller.text.length);
        }
      });
    });
  }

  @override
  void didUpdateWidget(covariant HoldTimeInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_running || _focus.hasFocus) return;
    final text = _format(widget.seconds);
    if (_controller.text != text) _controller.text = text;
  }

  @override
  void dispose() {
    _tick?.cancel();
    _controller.dispose();
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_running) {
      final held = _held;
      _tick?.cancel();
      _tick = null;
      setState(() => _startedAt = null);
      if (held > 0) {
        _controller.text = _format(held);
        widget.onStopped(held);
      } else {
        _controller.text = _format(widget.seconds);
      }
      return;
    }
    _focus.unfocus();
    setState(() => _startedAt = HoldTimeInput.now());
    _controller.text = '00:00';
    var shown = 0;
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted) return;
      final held = _held;
      if (held == shown) return;
      shown = held;
      _controller.text = UserSettings.formatDuration(held);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: IntrinsicWidth(
          child: TextField(
            key: const ValueKey('hold-time-field'),
            controller: _controller,
            focusNode: _focus,
            readOnly: _running,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(
              fontSize: widget.fontSize,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: _running ? AppColors.coral : colors.onSurface,
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              hintText: '0:00',
              hintStyle: TextStyle(color: colors.onSurfaceVariant),
            ),
            onChanged: (value) {
              final seconds = parseHoldTime(value);
              if (seconds == -1) return;
              widget
                  .onChanged(seconds == null || seconds == 0 ? null : seconds);
            },
          ),
        ),
      ),
      const SizedBox(width: 4),
      Semantics(
        button: true,
        label: _running ? 'Stop hold timer' : 'Start hold timer',
        child: GestureDetector(
          key: const ValueKey('hold-timer'),
          behavior: HitTestBehavior.opaque,
          onTap: _toggle,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _running ? AppColors.coral : AppColors.paleLavender,
              shape: BoxShape.circle,
            ),
            child: Icon(
              _running ? Icons.stop_rounded : Icons.play_arrow_rounded,
              size: 18,
              color: _running ? Colors.white : const Color(0xFF6741B2),
            ),
          ),
        ),
      ),
    ]);
  }
}
