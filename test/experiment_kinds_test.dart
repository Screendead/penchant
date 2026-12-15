import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_copy.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/recovery.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

final DateTime _today = DateTime(2026, 11, 13);

ExperimentIdea _idea(
  ExperimentKind kind, {
  int fromMinutes = 14 * 60,
  double? limit = 2,
}) => ExperimentIdea(
  habitId: 'coffee',
  metricId: 'sleepDeep',
  lagDays: 1,
  kind: kind,
  fromMinutes: kind == ExperimentKind.none ? 18 * 60 : fromMinutes,
  limit: kind == ExperimentKind.less ? limit : null,
  effect: -12,
  low: -26,
  high: 2,
);

ExperimentPlan _plan(ExperimentKind kind, {int seed = 42, int weeks = 6}) =>
    ExperimentPlan.start(_idea(kind), today: _today, weeks: weeks, seed: seed);

double _normal(Random r) =>
    sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());

// A use that breaks [plan]'s rule on [day], and one that keeps it.
ExperimentUse _breaks(ExperimentPlan plan, DateTime day) =>
    plan.kind == ExperimentKind.less
    ? (at: day.add(const Duration(hours: 20)), amount: plan.limit! + 1)
    : (at: day.add(Duration(minutes: plan.fromMinutes + 30)), amount: 1);

ExperimentUse _keeps(ExperimentPlan plan, DateTime day) =>
    plan.kind == ExperimentKind.less
    ? (at: day.add(const Duration(hours: 20)), amount: plan.limit!)
    : (at: day.add(Duration(minutes: plan.fromMinutes - 60)), amount: 1);

// One simulated run: each test day kept with [adherence], the measure after
// a kept test day [effect] above its usual 60, spread 16.
ExperimentResult _run(
  ExperimentPlan plan,
  Random r, {
  double effect = 0,
  double adherence = 0.8,
}) {
  final List<ExperimentUse> uses = <ExperimentUse>[];
  final Map<DateTime, double> outcomes = <DateTime, double>{};
  for (final ({DateTime day, bool none}) d in plan.schedule) {
    final bool kept = d.none && r.nextDouble() < adherence;
    uses.add(kept ? _keeps(plan, d.day) : _breaks(plan, d.day));
    outcomes[addDays(d.day, 1)] = 60 + 16 * _normal(r) + (kept ? effect : 0);
  }
  return analyseExperiment(plan, outcomes: outcomes, uses: uses);
}

// The reader every build before the other kinds shipped, frozen: it reads
// each plan's fields by name and ignores the rest.
({String habitId, int fromHour})? _oldPlan(Object? json) {
  try {
    if (json is! Map<String, Object?>) return null;
    final List<DateTime> weeks = <DateTime>[
      for (final Object? d in json['weekStarts']! as List<Object?>)
        DateTime.parse(d! as String),
    ];
    final List<num> f = <num>[
      for (final Object? v in json['finding']! as List<Object?>) v! as num,
    ];
    if (weeks.isEmpty || f.length != 3) return null;
    json['metricId']! as String;
    json['lagDays']! as int;
    json['seed']! as int;
    json['notifyMinutes'] as int?;
    return (
      habitId: json['habitId']! as String,
      fromHour: json['fromHour']! as int,
    );
  } catch (_) {
    return null;
  }
}

({Object? active, List<Object> finished})? _oldStore(List<int> bytes) {
  try {
    final Object? json = jsonDecode(utf8.decode(bytes));
    if (json is! Map<String, Object?> || json['v'] != 1) return null;
    return (
      active: _oldPlan(json['active']),
      finished: <Object>[
        for (final Object? p in json['finished']! as List<Object?>)
          ?_oldPlan(p),
      ],
    );
  } catch (_) {
    return null;
  }
}

// [days] days before [_today] of a habit: [total] on each, its last use at
// [lastMinutes] (past 1440 after midnight).
List<HabitUse> _uses({
  int days = 60,
  double Function(int day)? total,
  int Function(int day)? lastMinutes,
  bool Function(int day)? used,
}) => <HabitUse>[
  for (int i = 1; i <= days; i++)
    if (used?.call(i) ?? true)
      HabitUse(
        habitId: 'coffee',
        at: addDays(
          _today,
          -i,
        ).add(Duration(minutes: lastMinutes?.call(i) ?? 9 * 60)),
        amount: total?.call(i) ?? 2,
      ),
];

HabitFinding _link(
  InsightKind kind, {
  double? cut,
  double effect = -12,
  double pValue = 0.01,
}) => HabitFinding(
  habitId: 'coffee',
  metricId: 'sleepDeep',
  lagDays: 1,
  usableDays: 60,
  exposedDays: 30,
  raw: null,
  kind: kind,
  cut: cut,
  step: switch (kind) {
    InsightKind.lastUse => 60,
    _ => 1,
  },
  effect: effect,
  interval: Interval(effect - 10, effect + 10),
  standardized: -0.3,
  pValue: pValue,
);

void main() {
  group('days', () {
    test('every kind draws the same days from a seed, half and half', () {
      for (int seed = 0; seed < 50; seed++) {
        final List<bool> none = _plan(
          ExperimentKind.none,
          seed: seed,
        ).schedule.map((d) => d.none).toList();
        for (final ExperimentKind kind in ExperimentKind.values) {
          final ExperimentPlan plan = _plan(kind, seed: seed);
          expect(plan.schedule.map((d) => d.none).toList(), none);
          expect(plan.noneDays, 21);
        }
      }
    });
  });

  group('adherence', () {
    test('a cut-off is broken by a use from its time to 05:00', () {
      final ExperimentPlan plan = _plan(ExperimentKind.cutoff);
      final DateTime day = plan.schedule.firstWhere((d) => d.none).day;
      bool broke(Duration at) =>
          brokeOn(plan, day, <ExperimentUse>[(at: day.add(at), amount: 1)]);
      expect(broke(const Duration(hours: 13, minutes: 59)), isFalse);
      expect(broke(const Duration(hours: 14)), isTrue);
      expect(broke(const Duration(hours: 28)), isTrue);
      expect(broke(const Duration(hours: 29)), isFalse);
    });

    test('a cut-off past midnight covers only the hours after it', () {
      final ExperimentPlan plan = ExperimentPlan.start(
        _idea(ExperimentKind.cutoff, fromMinutes: 25 * 60),
        today: _today,
        weeks: 2,
        seed: 1,
      );
      final DateTime day = plan.start;
      bool broke(Duration at) =>
          brokeOn(plan, day, <ExperimentUse>[(at: day.add(at), amount: 1)]);
      expect(broke(const Duration(hours: 23)), isFalse);
      expect(broke(const Duration(hours: 25, minutes: 30)), isTrue);
    });

    test('"less" is broken by the day\'s total over its limit', () {
      final ExperimentPlan plan = _plan(ExperimentKind.less);
      final DateTime day = plan.start;
      ExperimentUse at(int hours, double amount) =>
          (at: day.add(Duration(hours: hours)), amount: amount);
      expect(brokeOn(plan, day, <ExperimentUse>[at(9, 1), at(20, 1)]), isFalse);
      // A use at 01:00 counts on the evening before.
      expect(
        brokeOn(plan, day, <ExperimentUse>[at(9, 1), at(20, 1), at(25, 1)]),
        isTrue,
      );
      expect(brokeOn(plan, day, <ExperimentUse>[at(9, 2), at(30, 5)]), isFalse);
    });

    test('a broken test day is reported and still counted as a test day', () {
      for (final ExperimentKind kind in ExperimentKind.values) {
        final ExperimentPlan plan = _plan(kind);
        final List<({DateTime day, bool none})> test =
            <({DateTime day, bool none})>[
              ...plan.schedule.where((d) => d.none),
            ];
        final ExperimentResult r = analyseExperiment(
          plan,
          outcomes: <DateTime, double>{
            for (final d in plan.schedule)
              addDays(d.day, 1): d.none ? 70.0 : 60.0,
          },
          uses: <ExperimentUse>[
            _breaks(plan, test[0].day),
            _breaks(plan, test[1].day),
            _keeps(plan, test[2].day),
          ],
        );
        expect(r.missed, 2, reason: kind.name);
        expect(r.noneValues, 21);
        expect(r.difference, 10);
      }
    });
  });

  group('simulation', () {
    for (final ExperimentKind kind in ExperimentKind.values) {
      test('${kind.name}: no effect leaves out zero about 5% of the time', () {
        final Random random = Random(kind.index + 300);
        const int runs = 2000;
        int clear = 0;
        for (int i = 0; i < runs; i++) {
          if (_run(_plan(kind, seed: i), random).clear) clear++;
        }
        // ignore: avoid_print
        print('null ${kind.name}: ${clear / runs}');
        expect(clear / runs, closeTo(0.05, 0.015));
      });

      test('${kind.name}: a planted effect on kept days is found', () {
        final Random random = Random(kind.index + 700);
        const int runs = 1000;
        // 80% of test days kept: the comparison of every planned day finds
        // 80% of the effect.
        const double itt = 14 * 0.8;
        int clear = 0;
        double sum = 0;
        for (int i = 0; i < runs; i++) {
          final ExperimentResult r = _run(
            _plan(kind, seed: i),
            random,
            effect: 14,
          );
          sum += r.difference;
          if (r.clear && r.difference > 0) clear++;
        }
        // ignore: avoid_print
        print(
          'planted ${kind.name}: found ${clear / runs}, mean ${sum / runs}',
        );
        expect(sum / runs, closeTo(itt, 0.6));
        expect(clear / runs, closeTo(expectedPower(itt, 16, 6), 0.05));
      });
    }
  });

  group('the rule from the person\'s own days', () {
    test('a with-and-without link: none from 18:00, on the evenings used', () {
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(
        _uses(lastMinutes: (int i) => i.isEven ? 20 * 60 : 9 * 60),
      );
      final ExperimentIdea idea = experimentIdea(
        _link(InsightKind.use),
        habits,
        today: _today,
      )!;
      expect(idea.kind, ExperimentKind.none);
      expect(idea.fromMinutes, 18 * 60);
      expect(idea.share, closeTo(0.5, 0.01));
      // 12 on half the days, kept on 80% of them.
      expect(idea.expected, closeTo(4.8, 0.1));
    });

    test('a time line: a cut-off at its cut', () {
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(
        _uses(lastMinutes: (int i) => (12 + i % 6) * 60),
      );
      final ExperimentIdea idea = experimentIdea(
        _link(InsightKind.lastUseLine, cut: 15 * 60),
        habits,
        today: _today,
      )!;
      expect(idea.kind, ExperimentKind.cutoff);
      expect(idea.fromMinutes, 15 * 60);
      expect(idea.share, closeTo(0.5, 0.01));
      expect(idea.effect, -12);
    });

    test('a time slope: a cut-off at the median last use, on the hour', () {
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(
        _uses(lastMinutes: (int i) => 13 * 60 + 30 + (i % 3) * 60),
      );
      final ExperimentIdea idea = experimentIdea(
        _link(InsightKind.lastUse),
        habits,
        today: _today,
      )!;
      expect(idea.fromMinutes, 14 * 60);
      // Two days in three run on past 14:00, by 30 or 90 minutes: an hour
      // on average, so the effect per hour as it stands.
      expect(idea.share, closeTo(2 / 3, 0.02));
      expect(idea.effect, closeTo(-12, 0.5));
    });

    test('an amount line: at most half the usual, under the cut', () {
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(
        _uses(total: (int i) => i.isEven ? 5 : 4),
      );
      final ExperimentIdea idea = experimentIdea(
        _link(InsightKind.doseLine, cut: 5),
        habits,
        today: _today,
      )!;
      expect(idea.kind, ExperimentKind.less);
      expect(idea.limit, 2);
      // Only the days at the cut cross it.
      expect(idea.share, closeTo(0.5, 0.01));
      final ExperimentIdea under = experimentIdea(
        _link(InsightKind.doseLine, cut: 2),
        habits,
        today: _today,
      )!;
      expect(under.limit, 1);
    });

    test('a daily habit takes a cut-off or "less"', () {
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(
        _uses(
          total: (int i) => 3 + (i % 3).toDouble(),
          lastMinutes: (int i) => (14 + i % 4) * 60,
        ),
      );
      expect(
        experimentIdea(_link(InsightKind.dose), habits, today: _today)?.kind,
        ExperimentKind.less,
      );
      expect(
        experimentIdea(
          _link(InsightKind.lastUseLine, cut: 16 * 60),
          habits,
          today: _today,
        )?.kind,
        ExperimentKind.cutoff,
      );
    });

    test('no plan when half the usual is none, or the rule binds no day', () {
      final DailyHabitSeries ones = DailyHabitSeries.fromUses(
        _uses(total: (int _) => 1),
      );
      expect(
        experimentIdea(_link(InsightKind.dose), ones, today: _today),
        isNull,
      );
      final DailyHabitSeries mornings = DailyHabitSeries.fromUses(_uses());
      expect(
        experimentIdea(_link(InsightKind.use), mornings, today: _today),
        isNull,
      );
      final DailyHabitSeries rare = DailyHabitSeries.fromUses(
        _uses(used: (int i) => i % 10 == 0),
      );
      expect(
        experimentIdea(_link(InsightKind.dose), rare, today: _today),
        isNull,
      );
    });

    test('no plan for a habit given up a month ago', () {
      final DailyHabitSeries stopped = DailyHabitSeries.fromUses(
        _uses(
          days: 90,
          used: (int i) => i > experimentRecentDays,
          lastMinutes: (int _) => 20 * 60,
          total: (int _) => 4,
        ),
      );
      for (final InsightKind kind in <InsightKind>[
        InsightKind.use,
        InsightKind.lastUse,
        InsightKind.dose,
      ]) {
        expect(
          experimentIdea(_link(kind), stopped, today: _today),
          isNull,
          reason: kind.name,
        );
      }
    });
  });

  group('honest chances', () {
    test('"none from 18:00" moves only a day with no earlier use', () {
      // An evening use every day, and on even days a morning one as well,
      // which keeps the day a day with the habit under the rule.
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(<HabitUse>[
        ..._uses(lastMinutes: (int i) => 20 * 60),
        ..._uses(used: (int i) => i.isEven),
      ]);
      final ExperimentIdea idea = experimentIdea(
        _link(InsightKind.use),
        habits,
        today: _today,
      )!;
      expect(idea.share, closeTo(0.5, 0.01));
      // Every evening after a morning use: the rule moves no day.
      expect(
        experimentIdea(
          _link(InsightKind.use),
          DailyHabitSeries.fromUses(<HabitUse>[
            ..._uses(lastMinutes: (int i) => 20 * 60),
            ..._uses(),
          ]),
          today: _today,
        ),
        isNull,
      );
    });

    test('the difference to expect allows for chance, share and keeping', () {
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(
        _uses(lastMinutes: (int i) => i.isEven ? 20 * 60 : 9 * 60),
      );
      final HabitFinding finding = _link(InsightKind.use);
      final ExperimentIdea idea = experimentIdea(
        finding,
        habits,
        today: _today,
        cutoff: 0.02,
        adherence: 0.7,
      )!;
      expect(idea.shrink, selectionShrink(finding, cutoff: 0.02));
      expect(idea.adherence, 0.7);
      expect(idea.expected, closeTo(12 * idea.shrink * idea.share * 0.7, 1e-9));
      // An estimate no test picked stands as it is.
      expect(experimentIdea(finding, habits, today: _today)!.shrink, 1);
    });

    test('a shown estimate is shrunk, most near the line it cleared', () {
      final double near = selectionShrink(
        _link(InsightKind.use, pValue: 0.009),
        cutoff: 0.01,
      );
      final double clear = selectionShrink(
        _link(InsightKind.use, pValue: 0.0001),
        cutoff: 0.01,
      );
      final double far = selectionShrink(
        _link(InsightKind.use, pValue: 1e-12),
        cutoff: 0.01,
      );
      expect(near, inExclusiveRange(0, 0.5));
      expect(clear, inExclusiveRange(near, far));
      expect(far, greaterThan(0.9));
      expect(far, lessThanOrEqualTo(1));
      // A stricter line, the same p-value: more of the estimate is selection.
      expect(
        selectionShrink(_link(InsightKind.use, pValue: 0.0001), cutoff: 0.001),
        lessThan(clear),
      );
    });

    test('test days kept: 80% with no plan behind, then the person\'s own', () {
      expect(
        experimentAdherence(const <ExperimentResult>[]),
        experimentAdherencePrior,
      );
      ExperimentResult past({
        required int tests,
        required int missed,
        required int usual,
        required int usualBroken,
      }) => ExperimentResult(
        difference: 0,
        interval: null,
        noneValues: 0,
        usualValues: 0,
        missing: 0,
        days: <ExperimentDay>[
          for (int i = 0; i < tests; i++)
            i < missed ? ExperimentDay.missed : ExperimentDay.none,
          for (int i = 0; i < usual; i++) ExperimentDay.usual,
        ],
        usualBroken: usualBroken,
      );
      // The rule binds every day; 19 of 21 test days kept.
      expect(
        experimentAdherence(<ExperimentResult>[
          past(tests: 21, missed: 2, usual: 21, usualBroken: 21),
        ]),
        closeTo((19 + 8) / (21 + 10), 1e-9),
      );
      // It binds half the days, so 5 missed of about 10 it bound.
      expect(
        experimentAdherence(<ExperimentResult>[
          past(tests: 20, missed: 5, usual: 20, usualBroken: 10),
        ]),
        closeTo((5 + 8) / (10 + 10), 1e-9),
      );
    });
  });

  group('the suggestion draws only on findings shown', () {
    final DailyHabitSeries habits = DailyHabitSeries.fromUses(
      _uses(
        lastMinutes: (int i) => (12 + i % 6) * 60,
        total: (int i) => 1 + (i % 4).toDouble(),
      ),
    );
    final HabitFinding line = _link(InsightKind.lastUseLine, cut: 14 * 60);
    const HabitRefusal refused = HabitRefusal(
      habitId: 'coffee',
      metricId: 'sleepCore',
      lagDays: 1,
      usableDays: 60,
      exposedDays: 30,
      raw: null,
      kind: InsightKind.lastUseLine,
      cut: 14 * 60,
      reason: RefusalReason.withinNoise,
      effect: -20,
      interval: Interval(-40, 1),
      pValue: 0.06,
    );

    test('a finding shown gives a plan, its estimate shrunk', () {
      final List<ExperimentIdea> ideas = experimentIdeas(
        InsightsReport(
          findings: <HabitFinding>[line],
          refused: const <HabitRefusal>[refused],
          findingCutoff: 0.02,
        ),
        habits,
        today: _today,
        live: const <String>{'coffee'},
      );
      expect(ideas.single.source, same(line));
      expect(ideas.single.kind, ExperimentKind.cutoff);
      expect(ideas.single.shrink, lessThan(1));
    });

    test('a refusal, a habit not live or a line with its recovery: none', () {
      expect(
        experimentIdeas(
          const InsightsReport(
            findings: <HabitFinding>[],
            refused: <HabitRefusal>[refused],
          ),
          habits,
          today: _today,
          live: const <String>{'coffee'},
        ),
        isEmpty,
      );
      expect(
        experimentIdeas(
          InsightsReport(
            findings: <HabitFinding>[line],
            refused: const <HabitRefusal>[],
            findingCutoff: 0.02,
          ),
          habits,
          today: _today,
          live: const <String>{},
        ),
        isEmpty,
      );
      final HabitFinding amount = _link(InsightKind.doseLine, cut: 3);
      InsightsReport withRecovery(List<Recovery> recovery) => InsightsReport(
        findings: <HabitFinding>[amount],
        refused: const <HabitRefusal>[],
        findingCutoff: 0.02,
        recovery: recovery,
      );
      expect(
        experimentIdeas(
          withRecovery(const <Recovery>[]),
          habits,
          today: _today,
          live: const <String>{'coffee'},
        ).single.kind,
        ExperimentKind.less,
      );
      expect(
        experimentIdeas(
          withRecovery(const <Recovery>[
            Recovery(
              habitId: 'coffee',
              metricId: 'sleepDeep',
              usableDays: 60,
              heavyDays: 20,
              cut: 3,
            ),
          ]),
          habits,
          today: _today,
          live: const <String>{'coffee'},
        ),
        isEmpty,
      );
    });
  });

  group('coverage', () {
    test('a measure no longer recorded covers none of the next weeks', () {
      final Map<DateTime, double> stopped = <DateTime, double>{
        for (int i = 90; i > experimentRecentDays; i--) addDays(_today, -i): 70,
      };
      expect(experimentCoverage(stopped, _today), 0);
      expect(
        rankExperimentIdeas(
          <ExperimentIdea>[_idea(ExperimentKind.cutoff)],
          spreadOf: (String _) => 16,
          coverageOf: (String _) => experimentCoverage(stopped, _today),
        ),
        isEmpty,
      );
    });

    test('a measure begun lately counts from its first value', () {
      final Map<DateTime, double> fresh = <DateTime, double>{
        for (int i = 10; i >= 1; i--)
          if (i != 5) addDays(_today, -i): 70,
      };
      expect(experimentCoverage(fresh, _today), closeTo(0.9, 1e-9));
    });
  });

  group('ranking', () {
    // Kept on 80% of test days, so each effect is 1.25 times what a plan
    // expects.
    ExperimentIdea idea(
      String habit,
      double effect, {
      double share = 1,
      String metric = 'sleepDeep',
    }) => ExperimentIdea(
      habitId: habit,
      metricId: metric,
      lagDays: 1,
      kind: ExperimentKind.none,
      effect: effect,
      low: effect - 20,
      high: effect + 20,
      share: share,
    );

    List<String> order(
      List<ExperimentIdea> ideas, {
      Map<String, double> coverage = const <String, double>{},
      Map<String, double?> spread = const <String, double?>{},
    }) => <String>[
      for (final ExperimentSuggestion s in rankExperimentIdeas(
        ideas,
        spreadOf: (String m) => spread.containsKey(m) ? spread[m] : 16,
        coverageOf: (String m) => coverage[m] ?? 1,
      ))
        '${s.idea.habitId}:${s.weeks}',
    ];

    test('the surest first, a rarely changed day counting for less', () {
      expect(
        order(<ExperimentIdea>[
          idea('wine', -12.5),
          idea('coffee', -25),
          idea('beer', -25, share: 0.4),
        ]),
        <String>['coffee:4', 'wine:8', 'beer:8'],
      );
    });

    test('a measure with more nights first', () {
      expect(
        order(
          <ExperimentIdea>[
            idea('wine', -17.5, metric: 'sleepDeep'),
            idea('coffee', -17.5, metric: 'sleepCore'),
          ],
          coverage: <String, double>{'sleepDeep': 0.5},
        ),
        <String>['coffee:6', 'wine:8'],
      );
    });

    test('none without a spread, or too unlikely to tell', () {
      expect(order(<ExperimentIdea>[idea('wine', -2)]), isEmpty);
      expect(
        order(
          <ExperimentIdea>[idea('wine', -20)],
          spread: <String, double?>{'sleepDeep': null},
        ),
        isEmpty,
      );
    });

    test('a tie goes to the key', () {
      expect(
        order(<ExperimentIdea>[idea('wine', -17.5), idea('beer', -17.5)]),
        <String>['beer:6', 'wine:6'],
      );
    });
    test('past 8 weeks, the shortest length that clears the bar', () {
      // Under the bar at 8 weeks and over it at 12, then only at 16.
      expect(
        order(<ExperimentIdea>[idea('wine', -7.5), idea('beer', -6.2)]),
        <String>['wine:12', 'beer:16'],
      );
      for (final String s in order(<ExperimentIdea>[
        idea('wine', -7.5),
        idea('beer', -6.2),
      ])) {
        final int weeks = int.parse(s.split(':').last);
        expect(
          expectedPower(
            (s.startsWith('wine') ? 7.5 : 6.2) * experimentAdherencePrior,
            16,
            weeks,
          ),
          greaterThanOrEqualTo(experimentSuggestMinPower),
        );
      }
    });
  });

  group('not now', () {
    test('puts a suggestion off for 30 days and keeps the plans', () {
      final ExperimentPlan plan = _plan(ExperimentKind.cutoff);
      final ExperimentStore store = ExperimentStore(
        active: plan,
      ).dismiss('coffee/sleepDeep/cutoff', _today);
      expect(store.putOff('coffee/sleepDeep/cutoff', _today), isTrue);
      expect(store.putOff('coffee/sleepDeep/less', _today), isFalse);
      expect(
        store.putOff('coffee/sleepDeep/cutoff', addDays(_today, 29)),
        isTrue,
      );
      expect(
        store.putOff('coffee/sleepDeep/cutoff', addDays(_today, 30)),
        isFalse,
      );
      expect(store.running(null).dismissed, store.dismissed);
      expect(store.settled(addDays(_today, 30)).dismissed, isEmpty);
      final ExperimentStore back = ExperimentStore.decode(store.encode());
      expect(back.dismissed, store.dismissed);
      expect(back.active!.toJson(), plan.toJson());
      expect(ExperimentStore.empty.dismiss('a', _today).isEmpty, isFalse);
    });
  });

  group('the plan file', () {
    test('a "none" plan is written as before', () {
      final Map<String, Object?> json = _plan(ExperimentKind.none).toJson();
      expect(json.keys, <String>[
        'habitId',
        'metricId',
        'lagDays',
        'seed',
        'weekStarts',
        'fromHour',
        'notifyMinutes',
        'finding',
      ]);
      expect(json['fromHour'], 18);
      expect(_oldPlan(json)?.fromHour, 18);
    });

    test('each kind round trips with this build', () {
      for (final ExperimentKind kind in ExperimentKind.values) {
        final ExperimentPlan plan = _plan(
          kind,
        ).copyWith(notifyMinutes: () => 600);
        final ExperimentPlan back = ExperimentPlan.fromJson(
          jsonDecode(jsonEncode(plan.toJson())),
        )!;
        expect(back.kind, kind);
        expect(back.rule, plan.rule);
        expect(back.toJson(), plan.toJson());
      }
    });

    test('a 12- or 16-week plan, run on twice, reads in this build and an '
        'older one', () {
      for (final int weeks in <int>[12, 16]) {
        ExperimentPlan plan = _plan(ExperimentKind.none, weeks: weeks);
        for (int i = 0; i < 2; i++) {
          plan = plan.extended(
            experimentExtendWeeks,
            today: plan.lastOutcomeDay,
          );
        }
        final Object? json = jsonDecode(jsonEncode(plan.toJson()));
        final ExperimentPlan back = ExperimentPlan.fromJson(json)!;
        expect(back.weeks, weeks + 2 * experimentExtendWeeks);
        expect(back.lookDays, plan.lookDays);
        expect(back.toJson(), plan.toJson());
        expect(_oldPlan(json)?.fromHour, 18);
        final ({Object? active, List<Object> finished}) old = _oldStore(
          ExperimentStore(active: plan).encode(),
        )!;
        expect(old.active, isNotNull);
      }
    });

    test('an older build reads another kind as no plan, never as "none"', () {
      final List<int> bytes = ExperimentStore(
        active: _plan(ExperimentKind.cutoff),
        finished: <ExperimentPlan>[
          _plan(ExperimentKind.less),
          _plan(ExperimentKind.none),
        ],
      ).dismiss('coffee/sleepDeep/less', _today).encode();
      final ({Object? active, List<Object> finished}) old = _oldStore(bytes)!;
      expect(old.active, isNull);
      expect(old.finished, hasLength(1));
    });

    test(
      'a plan an older build wrote reads as "none"; an unknown kind not',
      () {
        final Map<String, Object?> json = _plan(ExperimentKind.none).toJson();
        expect(ExperimentPlan.fromJson(json)!.kind, ExperimentKind.none);
        expect(ExperimentPlan.fromJson(json)!.fromMinutes, 18 * 60);
        final Map<String, Object?> later = <String, Object?>{
          ..._plan(ExperimentKind.cutoff).toJson(),
          'kind': 'swap',
        };
        expect(ExperimentPlan.fromJson(later), isNull);
        final Map<String, Object?> noParam = <String, Object?>{
          ..._plan(ExperimentKind.less).toJson(),
        }..remove('param');
        expect(ExperimentPlan.fromJson(noParam), isNull);
      },
    );
  });

  group('words', () {
    const UnitWords cups = UnitWords(Unit.drink, 'cups', 'cup');

    test('notifications name no habit and no amount', () {
      for (final ExperimentKind kind in ExperimentKind.values) {
        final ExperimentPlan plan = _plan(
          kind,
        ).copyWith(notifyMinutes: () => 8 * 60);
        for (final ExperimentNotice n in experimentNotices(
          plan,
          DateTime(2026, 11, 13, 12),
        )) {
          final String text = '${n.title} ${n.body}';
          expect(text, isNot(contains('coffee')));
          expect(text, isNot(contains('cup')));
          if (kind != ExperimentKind.none && plan.noneOn(n.at)!) {
            expect(n.body, ExperimentCopy.noticeTest);
          }
        }
      }
    });

    test('the notification comes before the rule starts', () {
      int at(ExperimentKind kind, int fromMinutes) => experimentNotifyDefault((
        kind: kind,
        fromMinutes: fromMinutes,
        limit: 1,
      ));
      expect(at(ExperimentKind.none, 18 * 60), 17 * 60 + 30);
      expect(at(ExperimentKind.cutoff, 14 * 60), 13 * 60 + 30);
      expect(at(ExperimentKind.cutoff, 25 * 60), 17 * 60 + 30);
      expect(at(ExperimentKind.less, 18 * 60), 7 * 60);
    });

    test('a range across zero says both ends\' directions', () {
      expect(
        ExperimentWords('sleepDeep', 'en').before(_plan(ExperimentKind.cutoff)),
        startsWith(
          'Before the experiment your journal pointed to 12 min more (2 min '
          'less to 26 min more).',
        ),
      );
    });

    test('each kind\'s rule, strip and legend', () {
      expect(
        ExperimentWords.rule('Coffee', _plan(ExperimentKind.cutoff).rule, cups),
        'no Coffee after 14:00',
      );
      expect(
        ExperimentWords.rule('Coffee', _plan(ExperimentKind.less).rule, cups),
        'at most 2 cups of Coffee',
      );
      final ExperimentWords words = ExperimentWords('sleepDeep', 'en');
      expect(
        words.stripTitle('Coffee', true, _plan(ExperimentKind.less).rule, cups),
        'At most 2 cups of Coffee today',
      );
      expect(
        ExperimentWords.testLegend(_plan(ExperimentKind.less).rule, cups),
        'at most 2 cups',
      );
      expect(
        words.suggestionTitle(
          'Coffee',
          _plan(ExperimentKind.cutoff).rule,
          cups,
          6,
        ),
        'No Coffee after 14:00 on 21 of the next 42 days',
      );
    });
  });
}
