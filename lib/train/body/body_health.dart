// Health's body mass and body fat for Train's weight page, read on the device
// and shown there; the coach's weekly weight and body fat go through its
// Health switch (lib/train/coach/shares.dart).

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/body/body_fat.dart';

/// Years of Health the weight page reads back.
const int bodyHealthYears = 5;

class BodyHealth {
  const BodyHealth({required this.kg, required this.fatPct});

  /// Each day's mean body mass in kg.
  final Map<DateTime, double> kg;

  /// Each day's mean body fat in percent (0 to 100).
  final Map<DateTime, double> fatPct;

  static const BodyHealth none = BodyHealth(
    kg: <DateTime, double>{},
    fatPct: <DateTime, double>{},
  );

  BodyFatEstimate? get latestFat {
    if (fatPct.isEmpty) return null;
    final DateTime day = fatPct.keys.reduce((a, b) => a.isAfter(b) ? a : b);
    return BodyFatEstimate(
      pct: fatPct[day]!,
      at: DateTime(day.year, day.month, day.day, 12),
      method: BodyFatMethod.scale,
    );
  }
}

/// Empty on macOS, and where Health is not connected or cannot be read.
final bodyHealthProvider = FutureProvider.autoDispose<BodyHealth>((ref) async {
  if (defaultTargetPlatform == TargetPlatform.macOS) return BodyHealth.none;
  final DateTime today = ref.watch(todayProvider);
  final HealthSource source = ref.watch(healthSourceProvider);
  try {
    if (!await ref.watch(healthConnectedProvider.future) ||
        !await source.isAvailable()) {
      return BodyHealth.none;
    }
    final HealthRead read = await source.dailyValues(
      <HealthMetric>{HealthMetric.bodyMass, HealthMetric.bodyFatPercentage},
      DateTime(today.year - bodyHealthYears, today.month, today.day),
      addDays(today, 1),
    );
    if (read is! HealthValues) return BodyHealth.none;
    return BodyHealth(
      kg: <DateTime, double>{
        for (final DailyOutcome v in read.values)
          if (v.metricId == HealthMetric.bodyMass.id) v.date: v.value,
      },
      fatPct: <DateTime, double>{
        for (final DailyOutcome v in read.values)
          if (v.metricId == HealthMetric.bodyFatPercentage.id &&
              v.value >= 0.02 &&
              v.value <= 0.6)
            v.date: v.value * 100,
      },
    );
  } catch (_) {
    return BodyHealth.none;
  }
});
