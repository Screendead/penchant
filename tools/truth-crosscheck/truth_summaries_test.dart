// The Dart side of the made-up-journal cross-check (`fixtures/truth/README.md`). It runs only from a `master`
// checkout, beside the generator it reads:
//
//     cp tools/truth-crosscheck/truth_summaries_test.dart <master>/test/insights/truth/
//     cd <master> && TZ=UTC flutter test test/insights/truth/truth_summaries_test.dart \
//       --dart-define=TRUTH_SUMMARIES_OUT=<rebuild>/fixtures/truth/dart-summaries.json
//
// Each figure here has a twin in `Packages/Engine/Tests/EngineTests/Insights/Model/TruthGeneratorCrossCheckTests.swift`;
// change both together.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/urge.dart' show UrgeOutcome;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/health_source.dart' show HealthMetric;
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

import 'truth_person.dart';

const String _out = String.fromEnvironment('TRUTH_SUMMARIES_OUT');
const int _people = 100;
const int _days = 180;

final Map<String, TruthSpec> _cases = <String, TruthSpec>{
  'noLinks': const TruthSpec(days: _days),
  'wide': const TruthSpec(days: _days, links: TruthLinks.wide),
  'ci': const TruthSpec(days: _days, links: TruthLinks.ci),
  'wideWithDriver': const TruthSpec(
    days: _days,
    links: TruthLinks.wide,
    hiddenDriver: true,
  ),
  'missedWhenLowNoHealth': const TruthSpec(
    days: _days,
    missWhenLow: 0.5,
    hasHealth: false,
  ),
};

int _index(DateTime t) => DateTime.utc(
  t.year,
  t.month,
  t.day,
).difference(DateTime.utc(2026, 1, 5)).inDays;

double? _mean(List<double> v) =>
    v.isEmpty ? null : v.reduce((double a, double b) => a + b) / v.length;

double? _variance(List<double> v) {
  final double? m = _mean(v);
  if (m == null) return null;
  return v.map((double x) => (x - m) * (x - m)).reduce((a, b) => a + b) /
      v.length;
}

/// Pearson's r of `a` `lag` days back with `b`, over days where both exist.
double? _corr(List<double?> a, List<double?> b, int lag) {
  final List<double> xs = <double>[];
  final List<double> ys = <double>[];
  for (int d = lag; d < b.length; d++) {
    final double? x = a[d - lag];
    final double? y = b[d];
    if (x == null || y == null) continue;
    xs.add(x);
    ys.add(y);
  }
  if (xs.length < 10) return null;
  final double mx = _mean(xs)!;
  final double my = _mean(ys)!;
  double sxy = 0, sxx = 0, syy = 0;
  for (int i = 0; i < xs.length; i++) {
    sxy += (xs[i] - mx) * (ys[i] - my);
    sxx += (xs[i] - mx) * (xs[i] - mx);
    syy += (ys[i] - my) * (ys[i] - my);
  }
  if (sxx == 0 || syy == 0) return null;
  return sxy / sqrt(sxx * syy);
}

List<double?> _dailyMean(int days, Iterable<(int, double)> values) {
  final List<double> sum = List<double>.filled(days, 0);
  final List<int> n = List<int>.filled(days, 0);
  for (final (int d, double v) in values) {
    sum[d] += v;
    n[d]++;
  }
  return <double?>[for (int d = 0; d < days; d++) n[d] == 0 ? null : sum[d] / n[d]];
}

Map<String, double> _figures(TruthPerson p) {
  final int days = p.days;
  final Map<String, double> f = <String, double>{};
  void put(String key, double? v) {
    if (v != null && v.isFinite) f[key] = v;
  }

  final Map<String, List<double>> counts = <String, List<double>>{
    for (final String h in <String>['wine', 'coffee', 'snack'])
      h: List<double>.filled(days, 0),
  };
  for (final HabitUse u in p.input.uses) {
    // A late glass on the last evening falls past the journal's end.
    final int d = _index(u.at);
    if (d < days) counts[u.habitId]![d] += u.amount;
  }
  for (final MapEntry<String, List<double>> e in counts.entries) {
    put('${e.key}.mean', _mean(e.value));
    put('${e.key}.var', _variance(e.value));
    put('${e.key}.share', e.value.where((double c) => c > 0).length / days);
    put('${e.key}.lag1', _corr(e.value, e.value, 1));
  }

  final InsightStreams s = p.input.streams!;
  final List<MoodMoment> drawn = s.moods
      .where((MoodMoment m) => m.source == MoodSource.checkIn)
      .toList();
  put('moods.drawn', drawn.length / days);
  put('moods.self', (s.moods.length - drawn.length) / days);
  put('moods.pleasantness', _mean([for (final m in s.moods) m.valence]));
  put('moods.energy', _mean([for (final m in s.moods) m.energy]));
  final List<double?> pleasant = _dailyMean(days, [
    for (final m in drawn) (_index(m.day), m.valence),
  ]);
  final List<double?> energy = _dailyMean(days, [
    for (final m in drawn) (_index(m.day), m.energy),
  ]);

  put('checkIns.perDay', s.checkIns.length / days);
  put('checkIns.urge', _mean([for (final c in s.checkIns) c.strength.toDouble()]));
  final List<double?> urge = _dailyMean(days, [
    for (final c in s.checkIns) (_index(c.at), c.strength.toDouble()),
  ]);

  put('urges.perDay', s.urges.length / days);
  put('urges.strength', _mean([for (final u in s.urges) u.strength.toDouble()]));
  put(
    'urges.hadOne',
    s.urges.isEmpty
        ? null
        : s.urges.where((u) => u.outcome == UrgeOutcome.hadOne).length /
              s.urges.length,
  );

  final List<double?> kcal = List<double?>.filled(days, null);
  final List<double?> caffeine = List<double?>.filled(days, null);
  final List<bool> alcohol = List<bool>.filled(days, false);
  for (final FoodItem m in s.food) {
    final int d = _index(m.day);
    kcal[d] = (kcal[d] ?? 0) + (m.kcal ?? 0);
    caffeine[d] = (caffeine[d] ?? 0) + (m.caffeineMg ?? 0);
    if (m.alcoholG != null) alcohol[d] = true;
  }
  final List<double> mealDays = kcal.whereType<double>().toList();
  put('meals.share', mealDays.length / days);
  put('meals.kcal', _mean(mealDays));
  put('meals.kcalVar', _variance(mealDays));
  put('meals.caffeine', _mean(caffeine.whereType<double>().toList()));
  put(
    'meals.alcoholShare',
    mealDays.isEmpty
        ? null
        : [for (int d = 0; d < days; d++) if (kcal[d] != null && alcohol[d]) d].length /
              mealDays.length,
  );

  final List<double> kg = [for (final w in s.weighIns) w.kg];
  put('weights.share', kg.length / days);
  put('weights.kg', _mean(kg));
  put('weights.kgVar', _variance(kg));

  List<double?> health(HealthMetric m) {
    final List<double?> v = List<double?>.filled(days, null);
    for (final DailyOutcome o in p.input.outcomes) {
      if (o.metricId == m.id) v[_index(o.date)] = o.value;
    }
    return v;
  }

  final List<double?> sleep = health(HealthMetric.sleepAsleep);
  final List<double?> hrv = health(HealthMetric.heartRateVariabilitySDNN);
  final List<double?> rhr = health(HealthMetric.restingHeartRate);
  final List<double?> steps = health(HealthMetric.stepCount);
  final List<double> sleepDays = sleep.whereType<double>().toList();
  if (sleepDays.isNotEmpty) {
    put('health.share', sleepDays.length / days);
    put('health.sleep', _mean(sleepDays));
    put('health.sleepVar', _variance(sleepDays));
    put('health.hrv', _mean(hrv.whereType<double>().toList()));
    put('health.restingHeartRate', _mean(rhr.whereType<double>().toList()));
    put('health.steps', _mean(steps.whereType<double>().toList()));
  }

  put('sessions.perDay', s.sessions.length / days);
  put(
    'sessions.done',
    s.sessions.isEmpty
        ? null
        : s.sessions.where((x) => x.outcome == SessionOutcome.done).length /
              s.sessions.length,
  );
  put('sessions.effort', _mean([
    for (final x in s.sessions)
      if (x.effort != null) x.effort!.toDouble(),
  ]));

  final List<double> wine = counts['wine']!;
  put('link.winePleasantnessNextDay', _corr(wine, pleasant, 1));
  put('link.wineKcalNextDay', _corr(wine, kcal, 1));
  put('link.coffeeEnergySameDay', _corr(counts['coffee']!, energy, 0));
  put('link.urgeSnackNextDay', _corr(urge, counts['snack']!, 1));
  if (sleepDays.isNotEmpty) {
    put('link.sleepEnergySameDay', _corr(sleep, energy, 0));
    put('link.wineSleepSameDay', _corr(wine, sleep, 0));
    put('link.stepsPleasantnessNextDay', _corr(steps, pleasant, 1));
  }
  return f;
}

Map<String, Object> _summary(List<Map<String, double>> people) {
  final Set<String> keys = <String>{for (final p in people) ...p.keys};
  return <String, Object>{
    for (final String k in (keys.toList()..sort()))
      k: () {
        final List<double> v = [for (final p in people) if (p[k] != null) p[k]!];
        return <String, Object>{
          'mean': _mean(v)!,
          'sd': sqrt(_variance(v)! * v.length / max(1, v.length - 1)),
          'n': v.length,
        };
      }(),
  };
}

List<Object> _links(List<PlantedLink> links) => [
  for (final l in links) [l.source, l.target, l.lag.name, l.strength, l.sign],
];

void main() {
  test('writes the summary figures of the made-up journals', () {
    expect(DateTime(2026, 6, 1).timeZoneOffset, Duration.zero, reason: 'run with TZ=UTC');
    final Map<String, Object> cases = <String, Object>{
      for (final MapEntry<String, TruthSpec> c in _cases.entries)
        c.key: _summary([
          for (int seed = 1; seed <= _people; seed++)
            _figures(truthPerson(seed, c.value)),
        ]),
    };
    final Map<String, Object> out = <String, Object>{
      'people': _people,
      'days': _days,
      'constants': <String, Object>{
        'nodes': TruthNode.all,
        'phases': {for (final n in TruthNode.all) n: TruthNode.phase(n)},
        'carry': defaultCarry,
        'driven': defaultDriven,
        'ci': _links(TruthLinks.ci),
        'wide': _links(TruthLinks.wide),
      },
      'cases': cases,
    };
    if (_out.isEmpty) return;
    File(_out).writeAsStringSync(
      '${const JsonEncoder.withIndent(' ').convert(out)}\n',
    );
  });
}
