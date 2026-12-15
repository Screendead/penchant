// With no effect, how often a 12- or 16-week plan comes out clear by its
// planned look and by each of two run-ons, nights independent and with
// lag-1 correlation 0.5. The figures in docs/architecture/insights.md are
// from 30,000 runs a cell:
//   flutter test test/insights/experiment_runon_sim_test.dart \
//     --dart-define=RUNON_SIM_RUNS=30000
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/experiment.dart';

const int _runs = int.fromEnvironment('RUNON_SIM_RUNS', defaultValue: 2000);

final ExperimentIdea _idea = ExperimentIdea(
  habitId: 'wine',
  metricId: 'sleepDeep',
  lagDays: 1,
  kind: ExperimentKind.none,
  effect: -14,
  low: -22,
  high: -6,
);

ExperimentPlan _runOn(ExperimentPlan plan, int times) {
  ExperimentPlan p = plan;
  for (int i = 0; i < times; i++) {
    p = p.extended(experimentExtendWeeks, today: p.lastOutcomeDay);
  }
  return p;
}

double _normal(Random r) =>
    sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());

// Cumulative shares clear by the planned look, the first run-on and the
// second.
List<double> _simulate(int weeks, double rho, int runs, Random random) {
  final List<int> clear = <int>[0, 0, 0];
  for (int i = 0; i < runs; i++) {
    final List<ExperimentPlan> looks = <ExperimentPlan>[
      for (int k = 0; k < 3; k++)
        _runOn(
          ExperimentPlan.start(
            _idea,
            today: DateTime(2026, 11, 13),
            weeks: weeks,
            seed: i,
          ),
          k,
        ),
    ];
    // Every night from the first measure to the last, gaps between looks
    // included, so the correlation runs across them.
    final Map<DateTime, double> outcomes = <DateTime, double>{};
    double x = _normal(random);
    for (
      DateTime d = addDays(looks[2].start, 1);
      !d.isAfter(looks[2].lastOutcomeDay);
      d = addDays(d, 1)
    ) {
      outcomes[d] = 60 + 16 * x;
      x = rho * x + sqrt(1 - rho * rho) * _normal(random);
    }
    bool seen = false;
    for (int k = 0; k < 3; k++) {
      seen =
          seen ||
          analyseExperiment(
            looks[k],
            outcomes: outcomes,
            uses: const <ExperimentUse>[],
          ).clear;
      if (seen) clear[k]++;
    }
  }
  return <double>[for (final int c in clear) c / runs];
}

void main() {
  for (final int weeks in <int>[12, 16]) {
    for (final double rho in <double>[0, 0.5]) {
      test('$weeks weeks, lag-1 correlation $rho: at most 5% clear with no '
          'effect across the planned look and two run-ons', () {
        final List<double> share = _simulate(
          weeks,
          rho,
          _runs,
          Random(weeks * 10 + (rho * 10).round()),
        );
        final double se = sqrt(0.05 * 0.95 / _runs);
        // ignore: avoid_print
        print(
          '$weeks weeks, rho $rho, $_runs runs: '
          '${share.map((double s) => (s * 100).toStringAsFixed(2)).join('%, ')}%'
          ' (±${(se * 100).toStringAsFixed(2)})',
        );
        expect(share.last, lessThan(0.05 + 2 * se));
        expect(share.first, lessThan(0.04 + 2 * se));
      });
    }
  }
}
