import 'package:flutter/foundation.dart';

/// Holds the app-wide bottom navigation index so that screens can
/// programmatically switch tabs (e.g. returning home from profile).
class TabNavigationNotifier extends ChangeNotifier {
  int _currentIndex = 0;

  int get currentIndex => _currentIndex;

  void goTo(int index) {
    if (index == _currentIndex) {
      return;
    }
    _currentIndex = index;
    notifyListeners();
  }

  void goHome() => goTo(0);

  /// Stats tab index.
  static const stats = 3;

  DateTime? _pendingWrap;

  /// A month whose wrap should open on Stats, e.g. from a notification.
  DateTime? get pendingWrap => _pendingWrap;

  /// Shows Stats and opens [month]'s wrap film there.
  void openWrap(DateTime month) {
    _pendingWrap = DateTime(month.year, month.month);
    _currentIndex = stats;
    notifyListeners();
  }

  /// Takes the pending wrap so it opens once.
  DateTime? takePendingWrap() {
    final month = _pendingWrap;
    _pendingWrap = null;
    return month;
  }
}
