import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:sweatmark/services/apple_health_service.dart';

HealthDataPoint point(num value, DateTime at,
        {HealthDataType type = HealthDataType.WEIGHT}) =>
    HealthDataPoint(
      uuid: '$type-$at',
      value: NumericHealthValue(numericValue: value),
      type: type,
      unit: HealthDataUnit.KILOGRAM,
      dateFrom: at,
      dateTo: at,
      sourcePlatform: HealthPlatformType.appleHealth,
      sourceDeviceId: 'phone',
      sourceId: 'com.apple.Health',
      sourceName: 'Health',
    );

void main() {
  final now = DateTime(2026, 12, 17);

  test('converts height from meters to centimeters and rounds', () {
    final metrics = HealthBodyMetrics.fromReadings(
        weightKg: 72.456, heightMeters: 1.7834, now: now);
    expect(metrics?.bodyWeightKg, 72.5);
    expect(metrics?.heightCm, 178.3);
    expect(metrics?.birthYear, isNull);
    expect(metrics?.sex, isNull);
  });

  test('reads birth year in local time and maps biological sex codes', () {
    final birthday = DateTime(1990, 1, 1); // local midnight, as HealthKit gives
    final seconds = birthday.millisecondsSinceEpoch / 1000;
    expect(
        HealthBodyMetrics.fromReadings(birthSeconds: seconds, now: now)
            ?.birthYear,
        1990);
    expect(HealthBodyMetrics.fromReadings(sexCode: 1, now: now)?.sex, 'female');
    expect(HealthBodyMetrics.fromReadings(sexCode: 2, now: now)?.sex, 'male');
    expect(HealthBodyMetrics.fromReadings(sexCode: 3, now: now)?.sex, 'other');
  });

  test('null when nothing usable is found', () {
    expect(HealthBodyMetrics.fromReadings(now: now), isNull);
    // The plugin reports unset characteristics as 0.
    expect(
        HealthBodyMetrics.fromReadings(birthSeconds: 0, sexCode: 0, now: now),
        isNull);
    // Out of human range values are dropped.
    expect(
        HealthBodyMetrics.fromReadings(
            weightKg: 0, heightMeters: 0.1, now: now),
        isNull);
    expect(
        HealthBodyMetrics.fromReadings(
            weightKg: double.nan, heightMeters: double.infinity, now: now),
        isNull);
    // A birth date in the future is ignored.
    final future = DateTime(2030, 6, 1).millisecondsSinceEpoch / 1000;
    expect(
        HealthBodyMetrics.fromReadings(birthSeconds: future, now: now), isNull);
  });

  test('keeps what is known when other values are missing', () {
    final metrics = HealthBodyMetrics.fromReadings(weightKg: 80, now: now);
    expect(metrics, const HealthBodyMetrics(bodyWeightKg: 80));
  });

  test('latestValue picks the most recent sample', () {
    expect(HealthBodyMetrics.latestValue(const []), isNull);
    final points = [
      point(81, DateTime(2026, 3, 1)),
      point(78.5, DateTime(2026, 12, 1)),
      point(80, DateTime(2026, 6, 1)),
    ];
    expect(HealthBodyMetrics.latestValue(points), 78.5);
  });

  test('readBodyMetrics is null without a signed-in user', () async {
    expect(await AppleHealthService.instance.readBodyMetrics(null), isNull);
  });
}
