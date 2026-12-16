import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';

import 'truth_days.dart';
import 'truth_harness.dart';
import 'truth_person.dart';

// The engines the harness is proved on: stage 2's streams family as a stand-in
// for the engine to come, and two that are wrong on purpose. Stage 3's engine
// joins this list through the same TruthEngine shape.

/// The node a stage 2 link's subject stands for, by its test.
String? _stage2Node(Link l) => switch (l.test) {
  final String t when t.startsWith('mood.') => switch (l.subject) {
    'valence' => TruthNode.valence,
    'energy' => TruthNode.energy,
    _ => null,
  },
  'food.day.caffeine' => TruthNode.caffeine,
  'food.day.alcohol' => TruthNode.alcohol,
  'food.day.energy' || 'food.after.energy' => TruthNode.eating,
  // No node of the generator: a finding here is on no planted pair.
  'food.day.lastMeal' => 'eating.timing',
  final String t when t.startsWith('training.') => TruthNode.training,
  final String t when t.startsWith('weight.') => TruthNode.weight,
  'urge.before.day' ||
  'urge.entry.amount' ||
  'checkIn.before.use' => TruthNode.urge,
  _ => null,
};

// Read within the day before the use, not the day before it.
const Set<String> _sameDayBefore = <String>{
  'mood.before.moment',
  'checkIn.before.use',
};

/// A stage 2 link as the harness reads it: `afterHabit` runs from the habit,
/// `beforeHabit` to it, and `sameDay` has no order. `mood.at.entry` is
/// stored as `beforeHabit` but sets the feeling at the entry against
/// check-ins, which orders nothing, so it is read as undirected.
Finding? findingOfLink(Link l) {
  final String? node = _stage2Node(l);
  final double? effect = l.effect;
  if (node == null || effect == null) return null;
  final String habit = TruthNode.habit(l.habitId);
  final int sign = effect < 0 ? -1 : 1;
  if (l.direction == LinkDirection.sameDay || l.test == 'mood.at.entry') {
    return Finding(
      source: habit,
      target: node,
      lag: TruthLag.sameDay,
      sign: sign,
      directed: false,
    );
  }
  final TruthLag lag = _sameDayBefore.contains(l.test)
      ? TruthLag.sameDay
      : TruthLag.previousDay;
  return l.direction == LinkDirection.afterHabit
      ? Finding(source: habit, target: node, lag: lag, sign: sign)
      : Finding(source: node, target: habit, lag: lag, sign: sign);
}

const Set<String> _fromHabit = <String>{
  TruthNode.valence,
  TruthNode.energy,
  TruthNode.eating,
  TruthNode.training,
  TruthNode.weight,
};
const Set<String> _toHabit = <String>{
  TruthNode.valence,
  TruthNode.energy,
  TruthNode.urge,
};
const Set<String> _beside = <String>{
  TruthNode.valence,
  TruthNode.energy,
  TruthNode.caffeine,
  TruthNode.alcohol,
  TruthNode.eating,
  TruthNode.training,
  TruthNode.weight,
  TruthNode.urge,
};

/// Whether some stage 2 comparison sets [p]'s pair against each other the
/// right way round, or with no order.
bool stage2Reaches(PlantedLink p) {
  final bool fromHabit = TruthNode.isHabit(p.source);
  final bool toHabit = TruthNode.isHabit(p.target);
  if (fromHabit == toHabit) return false;
  final String other = fromHabit ? p.target : p.source;
  return _beside.contains(other) ||
      (fromHabit ? _fromHabit : _toHabit).contains(other);
}

final Expando<StreamsReport> _reports = Expando<StreamsReport>();

StreamsReport _stage2Report(InsightsInput input) =>
    _reports[input] ??= streamsReport(
      LinkContext(
        uses: input.uses,
        streams: input.streams ?? const InsightStreams(),
        outcomes: OutcomeSeries.fromOutcomes(input.outcomes),
        from: input.from,
        through: input.through,
        hasHealth: input.hasHealth,
        skip: input.archived,
        conditions: input.conditions,
      ),
    );

/// Stage 2's family on [input], as [InsightsInput] reaches the engine.
List<Finding> stage2Findings(InsightsInput input) => <Finding>[
  for (final Link l in _stage2Report(input).links)
    if (l.found) ?findingOfLink(l),
];

/// Each stage 2 comparison of [p]'s pair, with its verdict.
List<String> stage2WhyMissed(InsightsInput input, PlantedLink p) {
  final List<String> why = <String>[
    for (final Link l in _stage2Report(input).links)
      if (_stage2Node(l) case final String node
          when (p.source == TruthNode.habit(l.habitId) && p.target == node) ||
              (p.target == TruthNode.habit(l.habitId) && p.source == node))
        '${l.test} ${l.refusal?.name ?? 'found'}',
  ];
  return why.isEmpty ? const <String>['no comparison ran'] : why;
}

const TruthEngine stage2Engine = TruthEngine(
  name: 'Stage 2 family',
  run: stage2Findings,
  reaches: stage2Reaches,
  whyMissed: stage2WhyMissed,
);

/// Shows nothing, ever.
const TruthEngine nothingEngine = TruthEngine(
  name: 'Shows nothing',
  run: _nothing,
);

List<Finding> _nothing(InsightsInput input) => const <Finding>[];

/// Shows every pair of nodes whose plain correlation, the same day or a day
/// apart, has p under 0.05: nothing held fixed, no false-discovery step.
const TruthEngine everythingEngine = TruthEngine(
  name: 'Every correlation',
  run: _everything,
);

List<Finding> _everything(InsightsInput input) {
  final Map<String, Map<DateTime, double>> table = observedDays(input);
  final List<String> nodes = table.keys.toList()..sort();
  final List<Finding> out = <Finding>[];
  ({double r, double p})? correlate(
    Map<DateTime, double> a,
    Map<DateTime, double> b,
    int lag,
  ) {
    final List<double> xs = <double>[], ys = <double>[];
    for (final MapEntry<DateTime, double> e in b.entries) {
      final double? x = a[addDays(e.key, -lag)];
      if (x == null) continue;
      xs.add(x);
      ys.add(e.value);
    }
    if (xs.length < 10) return null;
    final double r = correlation(xs, ys);
    if (r.isNaN || r.abs() >= 1) return null;
    final double t = r * sqrt((xs.length - 2) / (1 - r * r));
    return (r: r, p: studentTTwoSided(t, xs.length - 2.0));
  }

  for (int i = 0; i < nodes.length; i++) {
    for (int j = 0; j < nodes.length; j++) {
      if (i == j) continue;
      if (i < j) {
        final ({double r, double p})? same = correlate(
          table[nodes[i]]!,
          table[nodes[j]]!,
          0,
        );
        if (same != null && same.p < 0.05) {
          out.add(
            Finding(
              source: nodes[i],
              target: nodes[j],
              lag: TruthLag.sameDay,
              sign: same.r < 0 ? -1 : 1,
              directed: false,
            ),
          );
        }
      }
      final ({double r, double p})? next = correlate(
        table[nodes[i]]!,
        table[nodes[j]]!,
        1,
      );
      if (next != null && next.p < 0.05) {
        out.add(
          Finding(
            source: nodes[i],
            target: nodes[j],
            lag: TruthLag.previousDay,
            sign: next.r < 0 ? -1 : 1,
          ),
        );
      }
    }
  }
  return out;
}
