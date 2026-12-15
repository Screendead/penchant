// How often the engine's own comparisons, through leaning links, the plan's
// rule and the ranking, end in a suggestion, and how often in any plan at
// all (the suggestion or "Test this" on a finding shown): for a daily habit
// whose late use costs deep sleep, and for one that costs nothing. Also how
// often a with-and-without comparison leans with no effect, at two spreads.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/what_follows.dart';

final DateTime _today = DateTime(2026, 11, 13);

double _normal(Random r) =>
    sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());

const List<
  List<HabitInsight> Function({
    required DailyHabitSeries habits,
    required OutcomeSeries outcomes,
    required String metricId,
    int lagDays,
    DateTime? from,
    DateTime? through,
    InsightGates gates,
    List<DayCondition> conditions,
  })
>
_comparisons = [
  whatFollows,
  doseFollows,
  lastUseFollows,
  doseLineFollows,
  lastUseLineFollows,
];

// Coffee every day for [days] days, the last cup between 12:00 and 19:00 at
// random; deep sleep 70 ± 16 min, [effect] less after a day whose last cup
// is from 16:00.
({ExperimentSuggestion? suggested, bool offered}) _run(
  int seed, {
  required double effect,
}) {
  const int days = 56;
  final Random r = Random(seed);
  final List<HabitUse> uses = <HabitUse>[];
  final List<DailyOutcome> outcomes = <DailyOutcome>[];
  for (int i = days; i >= 1; i--) {
    final DateTime day = addDays(_today, -i);
    final int hour = 12 + r.nextInt(8);
    uses
      ..add(
        HabitUse(
          habitId: 'coffee',
          at: day.add(const Duration(hours: 8)),
          amount: 1,
        ),
      )
      ..add(
        HabitUse(
          habitId: 'coffee',
          at: day.add(Duration(hours: hour)),
          amount: 1 + r.nextInt(2),
        ),
      );
    outcomes.add(
      DailyOutcome(
        date: addDays(day, 1),
        metricId: 'sleepDeep',
        value: 70 + 16 * _normal(r) - (hour >= 16 ? effect : 0),
      ),
    );
  }
  final DailyHabitSeries habits = DailyHabitSeries.fromUses(uses);
  final OutcomeSeries series = OutcomeSeries.fromOutcomes(outcomes);
  final List<HabitInsight> judged = controlFalseDiscoveries(<HabitInsight>[
    for (final c in _comparisons)
      ...c(habits: habits, outcomes: series, metricId: 'sleepDeep'),
  ]);
  final List<HabitFinding> shown = <HabitFinding>[
    ...judged.whereType<HabitFinding>(),
  ];
  final Map<DateTime, double> values = series.days('sleepDeep');
  final List<ExperimentSuggestion> ranked = rankExperimentIdeas(
    <ExperimentIdea>[
      for (final HabitRefusal link in leaningLinks(judged, shown: shown))
        ?experimentIdea(link, habits, today: _today),
    ],
    spreadOf: (_) => experimentSpread(values, _today),
    coverageOf: (_) => experimentCoverage(values, _today),
  );
  return (
    suggested: ranked.firstOrNull,
    offered:
        ranked.isNotEmpty ||
        shown.any(
          (HabitFinding f) =>
              canExperiment(f) &&
              experimentIdea(f, habits, today: _today) != null,
        ),
  );
}

double _leanRate(double spread, double effect, {int seeds = 400}) {
  int lean = 0;
  for (int seed = 0; seed < seeds; seed++) {
    final Random r = Random(seed);
    final List<HabitUse> uses = <HabitUse>[];
    final List<DailyOutcome> outcomes = <DailyOutcome>[];
    for (int i = 0; i < 35; i++) {
      final DateTime day = addDays(DateTime(2026, 9, 1), i);
      final bool used = i == 0 || i == 34 || r.nextBool();
      if (used) {
        uses.add(
          HabitUse(
            habitId: 'wine',
            at: day.add(const Duration(hours: 20)),
            amount: 2,
          ),
        );
      }
      outcomes.add(
        DailyOutcome(
          date: addDays(day, 1),
          metricId: 'sleepDeep',
          value: 70 + spread * _normal(r) - (used ? effect : 0),
        ),
      );
    }
    final List<HabitInsight> judged = controlFalseDiscoveries(
      whatFollows(
        habits: DailyHabitSeries.fromUses(uses),
        outcomes: OutcomeSeries.fromOutcomes(outcomes),
        metricId: 'sleepDeep',
      ),
    );
    lean += leaningLinks(judged, shown: const <HabitFinding>[]).length;
  }
  return lean / seeds;
}

void main() {
  test('a daily habit\'s late use: a plan offered, seldom with no effect', () {
    const int seeds = 150;
    int suggested = 0, offered = 0, nullSuggested = 0, nullOffered = 0;
    for (int seed = 0; seed < seeds; seed++) {
      final real = _run(seed, effect: 12);
      if (real.suggested != null) suggested++;
      if (real.offered) offered++;
      final none = _run(seed + 10000, effect: 0);
      if (none.suggested != null) nullSuggested++;
      if (none.offered) nullOffered++;
    }
    // ignore: avoid_print
    print(
      'daily habit, 8 weeks, 12 min effect: suggested ${suggested / seeds}, '
      'any plan ${offered / seeds}; no effect: suggested '
      '${nullSuggested / seeds}, any plan ${nullOffered / seeds}',
    );
    // The cut-off halves what a test day can show (half the days run late
    // anyway), so a lean seldom clears the ranking's bar; a finding shown
    // offers its own plan.
    expect(offered / seeds, greaterThan(0.4));
    // The suggestion shows about as often with no effect (6.5% of 3,000
    // runs) as with one (6.0%), so no order between them is asserted.
    // Mostly findings shown by chance in a family of five comparisons.
    expect(nullOffered / seeds, lessThan(0.15));
  });

  test('a with-and-without link leans seldom with no effect', () {
    final double tight = _leanRate(16, 0);
    final double loose = _leanRate(35, 0);
    // ignore: avoid_print
    print('no effect, 35 days: leaning $tight at spread 16, $loose at 35');
    expect(tight, lessThan(0.06));
    expect(loose, lessThan(0.4));
  });
}
