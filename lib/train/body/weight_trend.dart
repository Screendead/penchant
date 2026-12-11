// What the weight graph and the coach read from the weigh-ins and Health's
// body mass: one series, its smoothed trend and weekly means. Pure.

import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/coach/actions.dart' show mondayOf;

/// One point of weight: a weigh-in, or a day's mean of Health's body mass.
class WeightPoint {
  const WeightPoint(this.at, this.kg, {required this.health, this.id});

  final DateTime at;
  final double kg;

  /// From Health, not a weigh-in made here.
  final bool health;

  /// The weigh-in's document, for the editor.
  final String? id;
}

/// The weigh-ins and Health's days, oldest first. A Health day with a
/// weigh-in on it is left out: the app writes nothing to Health, so that day's
/// reading is another scale's or the same one entered twice, and the
/// weigh-in stands for the day.
List<WeightPoint> weightSeries(
  List<LoggedWeighIn> weighIns,
  Map<DateTime, double> healthDays,
) {
  final Set<DateTime> weighed = <DateTime>{
    for (final LoggedWeighIn w in weighIns) startOfDay(w.at),
  };
  return <WeightPoint>[
    for (final LoggedWeighIn w in weighIns)
      WeightPoint(w.at, w.kg, health: false, id: w.id),
    for (final MapEntry<DateTime, double>(:key, :value) in healthDays.entries)
      if (!weighed.contains(startOfDay(key)))
        if (boundedKg(value) case final double kg)
          WeightPoint(_noon(key), kg, health: true),
  ]..sort((WeightPoint a, WeightPoint b) => a.at.compareTo(b.at));
}

// A day's mean sits at its middle.
DateTime _noon(DateTime day) => DateTime(day.year, day.month, day.day, 12);

/// How quickly the trend follows a change: a reading's weight in it halves
/// every [trendHalfLife], about the 10 % a day of Walker's "Hacker's Diet"
/// moving average (judgement, docs/fitness/evidence.md §8.1).
const Duration trendHalfLife = Duration(days: 7);

/// An exponentially weighted mean of [series] (oldest first) at each of its
/// points, weighted by the time between them, so a fortnight's gap moves it
/// further than a day's. Taken over the whole history before any range is
/// cut from it, so a range's first point carries what came before.
List<double> weightTrend(List<WeightPoint> series) {
  final List<double> out = <double>[];
  final double tau = trendHalfLife.inMinutes / math.ln2;
  for (final (int i, WeightPoint p) in series.indexed) {
    if (i == 0) {
      out.add(p.kg);
      continue;
    }
    final double minutes = p.at
        .difference(series[i - 1].at)
        .inMinutes
        .toDouble()
        .clamp(0, double.infinity);
    final double alpha = 1 - math.exp(-minutes / tau);
    out.add(out.last + alpha * (p.kg - out.last));
  }
  return out;
}

/// The mean of each week's weigh-ins, by its Monday, oldest first: the
/// [weeks] weeks to the one holding [today], a week with none left out.
List<({DateTime weekStart, double meanKg, int count})> weeklyMeans(
  List<LoggedWeighIn> weighIns, {
  required DateTime today,
  int weeks = 12,
}) {
  final DateTime first = addDays(mondayOf(today), -7 * (weeks - 1));
  final Map<DateTime, List<double>> byWeek = <DateTime, List<double>>{};
  for (final LoggedWeighIn w in weighIns) {
    final DateTime monday = mondayOf(startOfDay(w.at));
    if (monday.isBefore(first) || monday.isAfter(mondayOf(today))) continue;
    (byWeek[monday] ??= <double>[]).add(w.kg);
  }
  return <({DateTime weekStart, double meanKg, int count})>[
    for (final DateTime m in byWeek.keys.toList()..sort())
      (
        weekStart: m,
        meanKg:
            byWeek[m]!.reduce((double a, double b) => a + b) /
            byWeek[m]!.length,
        count: byWeek[m]!.length,
      ),
  ];
}
