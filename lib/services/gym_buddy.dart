import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The two Drips.
enum DripBuddy { man, woman }

/// Who someone wants to see.
enum BuddyChoice {
  him('Him'),
  her('Her'),
  surprise('Surprise me');

  const BuddyChoice(this.label);
  final String label;
}

/// Which Drip shows up, remembered on this device. "Surprise me" swaps them
/// every day, so nobody changes halfway through a conversation.
abstract final class GymBuddy {
  static const _store = 'gym_buddy';
  static final choice = ValueNotifier(BuddyChoice.surprise);

  static Future<void> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_store);
      choice.value = BuddyChoice.values.asNameMap()[saved] ?? choice.value;
    } catch (e) {
      debugPrint('Could not load the gym buddy: $e');
    }
  }

  static Future<void> choose(BuddyChoice next) async {
    choice.value = next;
    await (await SharedPreferences.getInstance()).setString(_store, next.name);
  }

  static DripBuddy today([DateTime? at]) {
    final now = at ?? DateTime.now();
    return switch (choice.value) {
      BuddyChoice.him => DripBuddy.man,
      BuddyChoice.her => DripBuddy.woman,
      // UTC days are all 24 hours long, so a clock change can't skip one.
      BuddyChoice.surprise => DateTime.utc(now.year, now.month, now.day)
              .difference(DateTime.utc(2026))
              .inDays
              .isEven
          ? DripBuddy.man
          : DripBuddy.woman,
    };
  }
}
