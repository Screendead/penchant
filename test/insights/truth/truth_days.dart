import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/health_source.dart' show HealthMetric;
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';

import 'truth_person.dart';

// The streams as one value per node per day, read as plainly as they come:
// what the every-correlation engine tests, and what the harness measures a
// planted link's strength on once rendering has had its say.

/// Each node's value on each day it has one, as plainly as the streams give
/// it: a habit's day total (0 on a day without), the day's mood at drawn
/// moments, Health's values, the day's kcal, caffeine and alcohol, a
/// session's effort, the day's weigh-in and the day's mean check-in.
Map<String, Map<DateTime, double>> observedDays(InsightsInput input) {
  final InsightStreams streams = input.streams ?? const InsightStreams();
  final DailyHabitSeries habits = DailyHabitSeries.fromUses(input.uses);
  final OutcomeSeries outcomes = OutcomeSeries.fromOutcomes(input.outcomes);
  final List<DateTime> days = daysFrom(input.from, input.through).toList();
  final ({Map<DateTime, double> valence, Map<DateTime, double> energy}) mood =
      moodDays(drawnMoods(streams.moods, through: input.through));
  Map<DateTime, double> summed(
    Iterable<(DateTime, double?)> values, {
    bool average = false,
  }) {
    final Map<DateTime, List<double>> by = <DateTime, List<double>>{};
    for (final (DateTime day, double? v) in values) {
      if (v != null) by.putIfAbsent(startOfDay(day), () => <double>[]).add(v);
    }
    return <DateTime, double>{
      for (final MapEntry<DateTime, List<double>> e in by.entries)
        e.key: average ? mean(e.value) : e.value.fold(0, (a, b) => a + b),
    };
  }

  final Set<DateTime> fed = <DateTime>{
    for (final FoodItem f in streams.food) f.day,
  };
  return <String, Map<DateTime, double>>{
    for (final String id in habits.habitIds)
      TruthNode.habit(id): <DateTime, double>{
        for (final DateTime d in days) d: habits.lateDayTotal(id, d),
      },
    TruthNode.valence: mood.valence,
    TruthNode.energy: mood.energy,
    TruthNode.sleep: outcomes.days(HealthMetric.sleepAsleep.id),
    TruthNode.recovery: outcomes.days(HealthMetric.heartRateVariabilitySDNN.id),
    TruthNode.movement: outcomes.days(HealthMetric.stepCount.id),
    TruthNode.eating: summed(<(DateTime, double?)>[
      for (final FoodItem f in streams.food) (f.day, f.kcal),
    ]),
    TruthNode.caffeine: summed(<(DateTime, double?)>[
      for (final FoodItem f in streams.food) (f.day, f.caffeineMg ?? 0),
    ]),
    TruthNode.alcohol: <DateTime, double>{
      for (final DateTime d in fed) d: 0,
      ...summed(<(DateTime, double?)>[
        for (final FoodItem f in streams.food)
          if (f.countsAs.isEmpty) (f.day, f.alcoholG),
      ]),
    },
    TruthNode.training: summed(<(DateTime, double?)>[
      for (final SessionMoment s in streams.sessions)
        (s.day, s.effort?.toDouble() ?? 6),
    ], average: true),
    TruthNode.weight: summed(<(DateTime, double?)>[
      for (final WeightMoment w in streams.weighIns) (w.at, w.kg),
    ], average: true),
    TruthNode.urge: summed(<(DateTime, double?)>[
      for (final CheckInMoment c in streams.checkIns)
        (c.at, c.strength.toDouble()),
    ], average: true),
  };
}

/// How strong [link] reads in [person]'s rendered streams: the partial
/// correlation of the source's window with the target's day, both with the
/// target's day before held fixed. Null when under 20 days hold all three.
double? observedStrength(
  TruthPerson person,
  PlantedLink link, {
  Map<String, Map<DateTime, double>>? days,
}) {
  final Map<String, Map<DateTime, double>> table =
      days ?? observedDays(person.input);
  final Map<DateTime, double>? source = table[link.source];
  final Map<DateTime, double>? target = table[link.target];
  if (source == null || target == null) return null;
  double? windowAt(DateTime day) {
    final List<int> back = switch (link.lag) {
      TruthLag.sameDay => <int>[0],
      TruthLag.previousDay => <int>[1],
      TruthLag.threeDays => <int>[1, 2, 3],
      TruthLag.week => <int>[1, 2, 3, 4, 5, 6, 7],
    };
    final List<double> got = <double>[
      for (final int b in back) ?source[addDays(day, -b)],
    ];
    return got.isEmpty ? null : mean(got);
  }

  final List<double> y = <double>[], x = <double>[], held = <double>[];
  for (final MapEntry<DateTime, double> e in target.entries) {
    final double? before = target[addDays(e.key, -1)];
    final double? w = windowAt(e.key);
    if (before == null || w == null) continue;
    y.add(e.value);
    x.add(w);
    held.add(before);
  }
  if (y.length < 20) return null;
  List<double>? residual(List<double> v) {
    final LinearFit? fit = fitLeastSquares(<List<double>>[
      for (final double h in held) <double>[1, h],
    ], v);
    if (fit == null) return null;
    return <double>[
      for (int i = 0; i < v.length; i++)
        v[i] - fit.coefficients[0] - fit.coefficients[1] * held[i],
    ];
  }

  final List<double>? ry = residual(y), rx = residual(x);
  if (ry == null || rx == null) return null;
  final double r = correlation(rx, ry);
  return r.isNaN ? null : r * link.sign;
}
