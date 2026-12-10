// What the coach is told of Health while the person shares it: weekly
// means and four-week medians, read on this device (docs/architecture/
// training.md).

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/model.dart';

/// What Health says while the person shares it with the coach: weekly means
/// (this week is the last 7 days) and the Watch's VO2max as 4-week medians,
/// never a single reading (evidence §8).
@immutable
class CoachHealth {
  const CoachHealth({
    this.hrvMs,
    this.hrvMsLastWeek,
    this.restingHr,
    this.restingHrLastWeek,
    this.sleepHours,
    this.sleepHoursLastWeek,
    this.vo2Max,
    this.vo2MaxBefore,
  });

  final double? hrvMs;
  final double? hrvMsLastWeek;
  final double? restingHr;
  final double? restingHrLastWeek;
  final double? sleepHours;
  final double? sleepHoursLastWeek;
  final double? vo2Max;
  final double? vo2MaxBefore;

  static String? _whole(double? v) =>
      v == null || !v.isFinite || v < 0 || v >= 10000 ? null : '${v.round()}';

  static String? _tenth(double? v) {
    if (v == null || !v.isFinite || v < 0 || v >= 10000) return null;
    final String s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'hrvMs': <String, Object?>{
      'thisWeek': _whole(hrvMs),
      'lastWeek': _whole(hrvMsLastWeek),
    },
    'restingHr': <String, Object?>{
      'thisWeek': _whole(restingHr),
      'lastWeek': _whole(restingHrLastWeek),
    },
    'sleepHours': <String, Object?>{
      'thisWeek': _tenth(sleepHours),
      'lastWeek': _tenth(sleepHoursLastWeek),
    },
    'vo2Max': <String, Object?>{
      'last4Weeks': _tenth(vo2Max),
      'previous4Weeks': _tenth(vo2MaxBefore),
    },
  };
}

/// [daily] values of each metric by local day, made into the coach's
/// summary for [today].
CoachHealth coachHealthFrom(
  Map<HealthMetric, Map<DateTime, double>> daily,
  DateTime today,
) {
  List<double> span(HealthMetric m, int fromBack, int toBack) => <double>[
    for (int d = fromBack; d >= toBack; d--)
      ?daily[m]?[startOfDay(addDays(today, -d))],
  ];
  double? mean(List<double> v) =>
      v.isEmpty ? null : v.reduce((double a, double b) => a + b) / v.length;
  double? median(List<double> v) {
    if (v.isEmpty) return null;
    final List<double> s = <double>[...v]..sort();
    final int mid = s.length ~/ 2;
    return s.length.isOdd ? s[mid] : (s[mid - 1] + s[mid]) / 2;
  }

  double? hours(double? minutes) => minutes == null ? null : minutes / 60;
  const HealthMetric hrv = HealthMetric.heartRateVariabilitySDNN;
  const HealthMetric rhr = HealthMetric.restingHeartRate;
  const HealthMetric sleep = HealthMetric.sleepAsleep;
  const HealthMetric vo2 = HealthMetric.vo2Max;
  return CoachHealth(
    hrvMs: mean(span(hrv, 6, 0)),
    hrvMsLastWeek: mean(span(hrv, 13, 7)),
    restingHr: mean(span(rhr, 6, 0)),
    restingHrLastWeek: mean(span(rhr, 13, 7)),
    sleepHours: hours(mean(span(sleep, 6, 0))),
    sleepHoursLastWeek: hours(mean(span(sleep, 13, 7))),
    vo2Max: median(span(vo2, 27, 0)),
    vo2MaxBefore: median(span(vo2, 55, 28)),
  );
}

/// The Health summary for a request, read only while the person shares it
/// with the coach; null on macOS, without Health, or with the switch off.
/// Each metric is read alone, so one never asked for (VO2max, for someone
/// who connected Health before it was read) costs only itself.
final coachHealthProvider = FutureProvider.autoDispose<CoachHealth?>((
  ref,
) async {
  if (defaultTargetPlatform == TargetPlatform.macOS) return null;
  final bool shares = ref.watch(
    trainingProfileProvider.select(
      (AsyncValue<TrainingProfile?> p) => p.value?.coachSeesHealth ?? false,
    ),
  );
  if (!shares) return null;
  final DateTime today = ref.watch(todayProvider);
  final HealthSource source = ref.watch(healthSourceProvider);
  try {
    if (!await ref.watch(healthConnectedProvider.future) ||
        !await source.isAvailable()) {
      return null;
    }
  } catch (_) {
    return null;
  }
  final Map<HealthMetric, Map<DateTime, double>> daily =
      <HealthMetric, Map<DateTime, double>>{};
  for (final HealthMetric m in const <HealthMetric>[
    HealthMetric.heartRateVariabilitySDNN,
    HealthMetric.restingHeartRate,
    HealthMetric.sleepAsleep,
    HealthMetric.vo2Max,
  ]) {
    try {
      final HealthRead read = await source.dailyValues(
        <HealthMetric>{m},
        addDays(today, -55),
        addDays(today, 1),
      );
      if (read is HealthValues) {
        daily[m] = <DateTime, double>{
          for (final DailyOutcome v in read.values)
            if (v.metricId == m.id) startOfDay(v.date): v.value,
        };
      }
    } catch (_) {
      // That metric goes as unknown.
    }
  }
  return coachHealthFrom(daily, today);
});
