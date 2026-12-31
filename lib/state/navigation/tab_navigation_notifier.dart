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
    // December's wrap is the whole year's.
    if (month.month == DateTime.december) return openYearWrap(month.year);
    _pendingWrap = DateTime(month.year, month.month);
    _currentIndex = stats;
    notifyListeners();
  }

  int? _pendingYear;

  /// A year whose wrap should open on Stats.
  int? get pendingYear => _pendingYear;

  /// Shows Stats and opens [year]'s wrap film there.
  void openYearWrap(int year) {
    _pendingYear = year;
    _currentIndex = stats;
    notifyListeners();
  }

  /// Takes the pending year so it opens once.
  int? takePendingYear() {
    final year = _pendingYear;
    _pendingYear = null;
    return year;
  }

  /// Takes the pending wrap so it opens once.
  DateTime? takePendingWrap() {
    final month = _pendingWrap;
    _pendingWrap = null;
    return month;
  }
}
