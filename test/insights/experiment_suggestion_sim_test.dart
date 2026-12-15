// How often the engine's own comparisons, through the findings shown, the
// plan's rule and the ranking, end in a suggestion, and how often in any plan
// at all (the suggestion or "Test this" on a finding shown): for a daily
// habit whose late use costs deep sleep, and for one that costs nothing.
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
  final List<HabitInsight> all = <HabitInsight>[
    for (final c in _comparisons)
      ...c(habits: habits, outcomes: series, metricId: 'sleepDeep'),
  ];
  final InsightsReport report = InsightsReport(
    findings: shownFindings(controlFalseDiscoveries(all)),
    refused: const <HabitRefusal>[],
    findingCutoff: falseDiscoveryLine(all),
  );
  final List<ExperimentIdea> ideas = experimentIdeas(
    report,
    habits,
    today: _today,
    live: const <String>{'coffee'},
  );
  final Map<DateTime, double> values = series.days('sleepDeep');
  final List<ExperimentSuggestion> ranked = rankExperimentIdeas(
    ideas,
    spreadOf: (_) => experimentSpread(values, _today),
    coverageOf: (_) => experimentCoverage(values, _today),
  );
  return (suggested: ranked.firstOrNull, offered: ideas.isNotEmpty);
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
    expect(offered / seeds, greaterThan(0.4));
    // Only findings shown, so with no effect a plan is offered only for a
    // finding shown by chance in a family of five comparisons, and the
    // suggestion, its estimate shrunk for that, seldom shows.
    expect(nullOffered / seeds, lessThan(0.15));
    expect(nullSuggested / seeds, lessThan(0.05));
    expect(suggested, greaterThan(nullSuggested * 3));
  });
}
