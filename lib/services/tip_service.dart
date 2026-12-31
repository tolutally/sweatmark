import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ids of the micro tips, in the order they appear.
abstract final class Tips {
  static const setTick = 'set_tick';
  static const setSwipe = 'set_swipe';
  static const superset = 'superset';
  static const restTimer = 'rest_timer';
  static const cardioTime = 'cardio_time';
  static const cardioPace = 'cardio_pace';
  static const dripButton = 'drip_button';
}

/// Micro tips: small one-off hints next to things that aren't obvious.
/// Each shows once; only one is on screen at a time, the first one built
/// (the top of the screen) going first.
class TipService extends ChangeNotifier {
  TipService._();
  static final TipService instance = TipService._();

  static const prefsKey = 'micro_tips_seen_v1';

  final Set<String> _seen = {};
  bool _loaded = false;
  Object? _owner;

  /// Tips stay hidden until the seen list is read, so a tip someone
  /// already closed never flashes up.
  bool get loaded => _loaded;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _seen
        ..clear()
        ..addAll(prefs.getStringList(prefsKey) ?? const []);
    } catch (_) {
      // Without storage the tips may show again; that's harmless.
    }
    _loaded = true;
    notifyListeners();
  }

  @visibleForTesting
  void loadForTest([Iterable<String> seen = const []]) {
    _seen
      ..clear()
      ..addAll(seen);
    _owner = null;
    _loaded = true;
    notifyListeners();
  }

  @visibleForTesting
  void unloadForTest() {
    _seen.clear();
    _owner = null;
    _loaded = false;
  }

  bool isSeen(String id) => _seen.contains(id);

  /// Whether [owner]'s tip [id] may show: not seen, the tips it comes
  /// after are seen, and no other tip is on screen.
  bool canShow(String id, Object owner, {List<String> after = const []}) =>
      _loaded &&
      !_seen.contains(id) &&
      after.every(_seen.contains) &&
      (_owner == null || identical(_owner, owner));

  bool isShowing(Object owner) => identical(_owner, owner);

  /// Takes the one tip spot; false if another tip has it.
  bool claim(Object owner) {
    if (_owner != null) return identical(_owner, owner);
    _owner = owner;
    notifyListeners();
    return true;
  }

  void release(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    // Called while widgets are being taken down: tell the rest after.
    Future.microtask(notifyListeners);
  }

  /// Closed with ×, or the person did the thing the tip explains.
  void dismiss(String id) {
    if (!_seen.add(id)) return;
    _owner = null;
    notifyListeners();
    _save();
  }

  /// "Show tips again" in Settings.
  Future<void> reset() async {
    _seen.clear();
    _owner = null;
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(prefsKey, _seen.toList()..sort());
    } catch (_) {}
  }
}
