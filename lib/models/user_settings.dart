import 'user_goals.dart';

/// User preference settings for units and display
class UserSettings {
  final Map<String, int> weeklyGoals;
  final DistanceUnit distanceUnit;
  final WeightUnit weightUnit;

  /// Where cardio in Stats comes from when Apple Health is on.
  final CardioSource cardioSource;

  /// Goals and body numbers from goal setup; all optional.
  final UserGoals goals;

  const UserSettings({
    this.weeklyGoals = const {},
    this.distanceUnit = DistanceUnit.miles,
    this.weightUnit = WeightUnit.lb,
    this.cardioSource = CardioSource.both,
    this.goals = const UserGoals(),
  });

  factory UserSettings.fromJson(Map<String, dynamic> json) {
    return UserSettings(
      weeklyGoals: (json['weeklyGoals'] as Map? ?? {}).map(
          (k, v) => MapEntry(k.toString(), (v as num).toInt().clamp(1, 14))),
      distanceUnit: DistanceUnit.values.firstWhere(
        (e) => e.name == json['distanceUnit'],
        orElse: () => DistanceUnit.miles,
      ),
      weightUnit: WeightUnit.values.firstWhere(
        (e) => e.name == json['weightUnit'],
        orElse: () => WeightUnit.lb,
      ),
      cardioSource: CardioSource.values.firstWhere(
        (e) => e.name == json['cardioSource'],
        orElse: () => CardioSource.both,
      ),
      goals: json['goals'] is Map
          ? UserGoals.fromJson(json['goals'] as Map)
          : const UserGoals(),
    );
  }

  Map<String, dynamic> toJson() => {
        'weeklyGoals': weeklyGoals,
        'distanceUnit': distanceUnit.name,
        'weightUnit': weightUnit.name,
        'cardioSource': cardioSource.name,
        'goals': goals.toJson(),
      };

  UserSettings copyWith({
    Map<String, int>? weeklyGoals,
    DistanceUnit? distanceUnit,
    WeightUnit? weightUnit,
    CardioSource? cardioSource,
    UserGoals? goals,
  }) {
    return UserSettings(
      weeklyGoals: weeklyGoals ?? this.weeklyGoals,
      distanceUnit: distanceUnit ?? this.distanceUnit,
      weightUnit: weightUnit ?? this.weightUnit,
      cardioSource: cardioSource ?? this.cardioSource,
      goals: goals ?? this.goals,
    );
  }

  /// Format distance with unit suffix
  String formatDistance(double? distance) {
    if (distance == null) return '--';
    final suffix = distanceUnit == DistanceUnit.miles ? 'mi' : 'km';
    return '${distance.toStringAsFixed(2)} $suffix';
  }

  /// Format weight with unit suffix
  String formatWeight(double? weight) {
    if (weight == null) return '--';
    final suffix = weightUnit == WeightUnit.lb ? 'lb' : 'kg';
    return '${weight.toStringAsFixed(1)} $suffix';
  }

  /// Format pace as min:sec per unit (e.g., "8:30/mi")
  String formatPace(int? durationSeconds, double? distance) {
    if (durationSeconds == null || distance == null || distance == 0) {
      return '--';
    }

    // Calculate pace in seconds per unit
    final paceSeconds = durationSeconds / distance;
    final minutes = (paceSeconds / 60).floor();
    final seconds = (paceSeconds % 60).round();

    final suffix = distanceUnit == DistanceUnit.miles ? '/mi' : '/km';
    return '$minutes:${seconds.toString().padLeft(2, '0')}$suffix';
  }

  /// Format duration as mm:ss or h:mm:ss
  static String formatDuration(int? seconds) {
    if (seconds == null) return '--';

    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;

    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  /// Parse duration string (mm:ss or h:mm:ss) to seconds
  static int? parseDuration(String input) {
    final parts = input.split(':').map((p) => int.tryParse(p)).toList();

    if (parts.any((p) => p == null)) return null;

    if (parts.length == 2) {
      // mm:ss
      return parts[0]! * 60 + parts[1]!;
    } else if (parts.length == 3) {
      // h:mm:ss
      return parts[0]! * 3600 + parts[1]! * 60 + parts[2]!;
    }

    return null;
  }
}

enum DistanceUnit {
  miles,
  kilometers,
}

enum WeightUnit {
  lb,
  kg,
}

/// Cardio in Stats: logged cardio exercises, Apple Health movement, or both.
enum CardioSource {
  both,
  logs,
  health;

  bool get usesLogs => this != CardioSource.health;
  bool get usesHealth => this != CardioSource.logs;
}
