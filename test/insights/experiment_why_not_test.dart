import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_copy.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/recovery.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

final DateTime _today = DateTime(2026, 11, 13);

HabitFinding _link(
  InsightKind kind, {
  String metricId = 'sleepDeep',
  int lagDays = 1,
  double? cut,
}) => HabitFinding(
  habitId: 'coffee',
  metricId: metricId,
  lagDays: lagDays,
  usableDays: 60,
  exposedDays: 30,
  raw: null,
  kind: kind,
  cut: cut,
  step: kind == InsightKind.lastUse ? 60 : 1,
  effect: -12,
  interval: const Interval(-22, -2),
  standardized: -0.3,
  pValue: 0.01,
);

// Coffee on the days [on] picks among the 90 before [_today], [amount] at
// [minutes] after midnight.
DailyHabitSeries _habits({
  required bool Function(int daysAgo) on,
  int minutes = 20 * 60,
  double amount = 2,
}) => DailyHabitSeries.fromUses(<HabitUse>[
  for (int i = 1; i <= experimentWindowDays; i++)
    if (on(i))
      HabitUse(
        habitId: 'coffee',
        at: addDays(_today, -i).add(Duration(minutes: minutes)),
        amount: amount,
      ),
]);

ExperimentOffer _offer(HabitFinding f, DailyHabitSeries habits) =>
    experimentOffer(f, habits, today: _today);

ExperimentIdea _idea(String habit, double effect, {double share = 1}) =>
    ExperimentIdea(
      habitId: habit,
      metricId: 'sleepDeep',
      lagDays: 1,
      kind: ExperimentKind.none,
      effect: effect,
      low: effect - 10,
      high: effect + 10,
      share: share,
    );

typedef _Offered = ({HabitFinding finding, ExperimentOffer offer});

_Offered _has(ExperimentIdea idea) =>
    (finding: _link(InsightKind.use), offer: (idea: idea, block: null));

_Offered _not(ExperimentBlock block) =>
    (finding: _link(InsightKind.use), offer: (idea: null, block: block));

ExperimentOutlook _outlook(
  List<_Offered> offers, {
  bool hasKey = true,
  ExperimentStore store = ExperimentStore.empty,
  double? spread = 16,
  double coverage = 1,
}) => experimentOutlook(
  offers,
  hasKey: hasKey,
  store: store,
  today: _today,
  spreadOf: (String _) => spread,
  coverageOf: (String _) => coverage,
);

String? _top(ExperimentOutlook o) => ExperimentWhyNot.top(
  o,
  nameOf: (String id) => '${id[0].toUpperCase()}${id.substring(1)}',
  locale: 'en',
);

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  group('the kind of link', () {
    test('the same day or the hours after', () {
      expect(
        experimentKindBlock(_link(InsightKind.use, lagDays: 0)),
        ExperimentBlock.sameDay,
      );
      expect(
        experimentKindBlock(
          _link(InsightKind.hoursAfter, metricId: 'heartRate', lagDays: 0),
        ),
        ExperimentBlock.sameDay,
      );
    });

    test('a measure outside sleep, heart and activity, or in words', () {
      expect(
        experimentKindBlock(
          _link(InsightKind.use, metricId: 'respiratoryRate'),
        ),
        ExperimentBlock.otherMeasure,
      );
      expect(
        experimentKindBlock(_link(InsightKind.use, metricId: 'moodValence')),
        ExperimentBlock.inWords,
      );
      expect(
        experimentKindBlock(_link(InsightKind.use, metricId: 'stepCount')),
        isNull,
      );
    });

    test('every sleep, heart and activity measure has a unit to state a '
        'plan in', () {
      const Set<MetricFamily> testable = <MetricFamily>{
        MetricFamily.sleep,
        MetricFamily.heart,
        MetricFamily.activity,
      };
      for (final MapEntry<
            String,
            ({double floor, MetricFamily family, FloorRule rule})
          >
          m
          in metricFloors.entries) {
        if (!testable.contains(m.value.family)) continue;
        expect(experimentMeasure(m.key), isTrue, reason: m.key);
        expect(metricCopy(m.key)!.unit, isNotEmpty, reason: m.key);
      }
    });

    test('blocked exactly when no kind of plan tests it', () {
      for (final String metric in <String>[
        'sleepDeep',
        'restingHeartRate',
        'activeEnergyBurned',
        'stepCount',
        'moodValence',
        'respiratoryRate',
        'remindersMissed',
      ]) {
        for (final InsightKind kind in InsightKind.values) {
          for (final int lag in <int>[0, 1]) {
            final HabitFinding f = _link(kind, metricId: metric, lagDays: lag);
            expect(
              experimentKindBlock(f) == null,
              experimentKindFor(f) != null,
              reason: '$metric $kind $lag',
            );
          }
        }
      }
    });
  });

  group('the card', () {
    final HabitFinding testable = _link(InsightKind.use);
    ExperimentBlock? gate(
      HabitFinding f, {
      bool withRecovery = false,
      bool hasKey = true,
      bool running = false,
    }) => experimentCardBlock(
      f,
      withRecovery: withRecovery,
      hasKey: hasKey,
      running: running,
    );

    test('each gate in order, the kind of link first', () {
      expect(
        gate(
          _link(InsightKind.use, lagDays: 0),
          withRecovery: true,
          hasKey: false,
          running: true,
        ),
        ExperimentBlock.sameDay,
      );
      expect(
        gate(testable, withRecovery: true, hasKey: false, running: true),
        ExperimentBlock.withRecovery,
      );
      expect(
        gate(testable, hasKey: false, running: true),
        ExperimentBlock.noKey,
      );
      expect(gate(testable, running: true), ExperimentBlock.running);
      expect(gate(testable), isNull);
    });
  });

  group('the plan from the journal', () {
    test('too few days with the habit', () {
      expect(
        _offer(_link(InsightKind.use), _habits(on: (int i) => i <= 5)).block,
        ExperimentBlock.tooFewDays,
      );
    });

    test('a cut-off at 05:00 or later', () {
      expect(
        _offer(
          _link(
            InsightKind.lastUseLine,
            cut: (Duration.minutesPerDay + lateUseCutoffHour * 60).toDouble(),
          ),
          _habits(on: (int i) => i.isEven),
        ).block,
        ExperimentBlock.tooLate,
      );
    });

    test('half a usual day rounding down to none', () {
      expect(
        _offer(
          _link(InsightKind.dose),
          _habits(on: (int i) => i.isEven, amount: 1),
        ).block,
        ExperimentBlock.tooLittle,
      );
    });

    test('"none from 18:00" on a habit always had earlier', () {
      expect(
        _offer(
          _link(InsightKind.use),
          _habits(on: (int i) => i.isEven, minutes: 9 * 60),
        ).block,
        ExperimentBlock.changesNothing,
      );
    });

    test('a rule that changed no day of the last four weeks', () {
      expect(
        _offer(
          _link(InsightKind.use),
          _habits(on: (int i) => i > 40 && i.isEven),
        ).block,
        ExperimentBlock.notLately,
      );
    });

    test('a plan, and the same plan as experimentIdea', () {
      final DailyHabitSeries habits = _habits(on: (int i) => i.isEven);
      final ExperimentOffer offer = _offer(_link(InsightKind.use), habits);
      expect(offer.block, isNull);
      expect(offer.idea!.kind, ExperimentKind.none);
      expect(
        experimentIdea(_link(InsightKind.use), habits, today: _today)!.key,
        offer.idea!.key,
      );
    });

    test('a line shown with its recovery, among the findings shown', () {
      final List<_Offered> offers = experimentOffers(
        InsightsReport(
          findings: <HabitFinding>[
            _link(InsightKind.use, lagDays: 0),
            _link(InsightKind.doseLine, cut: 3),
          ],
          refused: const <HabitRefusal>[],
          recovery: const <Recovery>[
            Recovery(
              habitId: 'coffee',
              metricId: 'sleepDeep',
              usableDays: 60,
              heavyDays: 20,
              cut: 3,
            ),
          ],
        ),
        _habits(on: (int i) => i.isEven),
        today: _today,
        live: const <String>{'coffee'},
      );
      expect(offers.map((o) => o.offer.block), <ExperimentBlock>[
        ExperimentBlock.sameDay,
        ExperimentBlock.withRecovery,
      ]);
    });
  });

  group('the top of Insights', () {
    test('no key, or a plan running, stops every plan', () {
      final List<_Offered> offers = <_Offered>[_has(_idea('coffee', -25))];
      expect(_outlook(offers, hasKey: false).block, ExperimentBlock.noKey);
      final ExperimentPlan plan = ExperimentPlan.start(
        _idea('coffee', -25),
        today: _today,
        weeks: 6,
        seed: 1,
      );
      final ExperimentOutlook running = _outlook(
        offers,
        store: ExperimentStore(active: plan),
      );
      expect(running.block, ExperimentBlock.running);
      expect(running.suggestion, isNull);
      expect(_top(running), 'No new experiment while one is running.');
      expect(
        _top(_outlook(offers, hasKey: false)),
        'No experiment yet: experiments need the journal key on this phone.',
      );
    });

    test('no findings', () {
      final ExperimentOutlook o = _outlook(const <_Offered>[]);
      expect(o.findings, 0);
      expect(_top(o), 'No findings to test yet.');
      expect(ExperimentWhyNot.count(o), '0 findings shown · 0 could be tested');
    });

    test('none testable, for one reason or several', () {
      final ExperimentOutlook same = _outlook(<_Offered>[
        _not(ExperimentBlock.sameDay),
        _not(ExperimentBlock.sameDay),
      ]);
      expect(same.block, ExperimentBlock.sameDay);
      expect(
        _top(same),
        'None of your findings can be tested yet: each is about the same day.',
      );
      final ExperimentOutlook mixed = _outlook(<_Offered>[
        _not(ExperimentBlock.sameDay),
        _not(ExperimentBlock.tooFewDays),
      ]);
      expect(mixed.block, isNull);
      expect(
        _top(mixed),
        'None of your findings can be tested yet; each card says why.',
      );
      expect(
        ExperimentWhyNot.count(mixed),
        '2 findings shown · 0 could be tested',
      );
    });

    test('a suggestion says nothing more than the count', () {
      final ExperimentOutlook o = _outlook(<_Offered>[
        _has(_idea('coffee', -25)),
        _not(ExperimentBlock.sameDay),
      ]);
      expect(o.suggestion!.idea.habitId, 'coffee');
      expect(_top(o), isNull);
      expect(ExperimentWhyNot.count(o), '2 findings shown · 1 could be tested');
    });

    test('a plan put off, and the day it may show again', () {
      final ExperimentStore store = ExperimentStore.empty.dismiss(
        _idea('coffee', -25).key,
        _today,
      );
      final ExperimentOutlook alone = _outlook(<_Offered>[
        _has(_idea('coffee', -25)),
      ], store: store);
      expect(alone.block, ExperimentBlock.putOff);
      expect(alone.until, addDays(_today, experimentDismissDays));
      expect(
        _top(alone),
        'The experiment you put off can be suggested again on Dec 13.',
      );
      // A weaker plan left open is no lead while a better one is put off.
      expect(
        _outlook(<_Offered>[
          _has(_idea('coffee', -25)),
          _has(_idea('wine', -1)),
        ], store: store).block,
        ExperimentBlock.putOff,
      );
      // A plan put off that would not clear the bar either is no reason.
      expect(
        _outlook(<_Offered>[
          _has(_idea('coffee', -1)),
          _has(_idea('wine', -2)),
        ], store: store).lead!.idea.habitId,
        'wine',
      );
    });

    test('a measure with too few values, or none lately', () {
      final List<_Offered> offers = <_Offered>[_has(_idea('coffee', -25))];
      final ExperimentOutlook few = _outlook(offers, spread: null);
      expect(few.block, ExperimentBlock.tooFewValues);
      expect(_top(few), contains('under $experimentSpreadMinValues values'));
      final ExperimentOutlook none = _outlook(offers, coverage: 0);
      expect(none.block, ExperimentBlock.notRecorded);
      expect(_top(none), contains('was recorded in the last 4 weeks'));
    });

    test('the strongest lead and the weeks it would need', () {
      final ExperimentOutlook o = _outlook(<_Offered>[
        _has(_idea('coffee', -4)),
        _has(_idea('wine', -6, share: 0.5)),
        _has(_idea('beer', -5)),
      ]);
      expect(o.block, ExperimentBlock.tooWeak);
      expect(o.lead!.idea.habitId, 'beer');
      final int weeks = o.lead!.weeks!;
      expect(weeks, greaterThan(experimentLengths.last));
      double power(int w) => expectedPower(o.lead!.idea.expected, 16, w);
      expect(power(weeks), greaterThanOrEqualTo(experimentSuggestMinPower));
      expect(power(weeks - 1), lessThan(experimentSuggestMinPower));
      expect(
        _top(o),
        'No experiment worth running yet: your strongest lead, Beer and '
        'deep sleep, would need about $weeks weeks for even a 30% chance of '
        'a clear answer.',
      );
      final ExperimentOutlook never = _outlook(<_Offered>[
        _has(_idea('wine', -0.05)),
      ]);
      expect(never.lead!.weeks, isNull);
      expect(_top(never), contains('more than 3 years'));
    });

    test('to clear the bar at 16 weeks a plan must expect about 0.29 of the '
        'measure\'s spread', () {
      expect(
        expectedPower(0.29 * 16, 16, experimentLengths.last),
        closeTo(experimentSuggestMinPower, 0.02),
      );
    });
  });

  group('the words', () {
    test('every reason has a card line', () {
      for (final ExperimentBlock block in ExperimentBlock.values) {
        final String line = ExperimentWhyNot.card(block, 'Coffee', 'sleepDeep');
        expect(line, startsWith('Can’t be tested'), reason: '$block');
        expect(line, isNot(contains('null')), reason: '$block');
        expect(line.length, lessThan(110), reason: line);
      }
    });

    test('the lines named in the brief', () {
      String card(ExperimentBlock b, {String metric = 'sleepDeep'}) =>
          ExperimentWhyNot.card(b, 'Coffee', metric);
      expect(
        card(ExperimentBlock.sameDay),
        'Can’t be tested: it’s about the same day',
      );
      expect(
        card(ExperimentBlock.inWords),
        'Can’t be tested: it’s about a measure shown in words',
      );
      expect(
        card(ExperimentBlock.otherMeasure, metric: 'respiratoryRate'),
        'Can’t be tested: experiments measure sleep, heart and activity, not '
        'breathing rate',
      );
      expect(
        card(ExperimentBlock.running),
        'Can’t be tested now: an experiment is already running',
      );
      expect(
        card(ExperimentBlock.noKey),
        'Can’t be tested: experiments need the journal key on this phone',
      );
      expect(
        card(ExperimentBlock.tooFewDays),
        'Can’t be tested: Coffee was on under 7 of the last 90 days, too few '
        'to draw test days from',
      );
      expect(
        card(ExperimentBlock.changesNothing),
        'Can’t be tested: the rule would change none of the last 90 days',
      );
      expect(
        ExperimentWhyNot.card(
          ExperimentBlock.changesNothing,
          'Coffee',
          'sleepDeep',
          kind: ExperimentKind.none,
        ),
        'Can’t be tested: none of the last 90 days had Coffee only from '
        '18:00, so “none from 18:00” would change none',
      );
      expect(
        ExperimentWhyNot.card(
          ExperimentBlock.notLately,
          'Coffee',
          'sleepDeep',
          kind: ExperimentKind.none,
        ),
        'Can’t be tested: none of the last 4 weeks had Coffee only from 18:00',
      );
    });

    test('every reason shared by all findings has a top line', () {
      for (final ExperimentBlock block in ExperimentBlock.values) {
        final String? line = _top(
          ExperimentOutlook(findings: 2, testable: 0, block: block),
        );
        expect(line, isNotNull);
        expect(line, isNot(contains('null')), reason: '$block');
      }
      expect(
        ExperimentWhyNot.count(
          const ExperimentOutlook(findings: 1, testable: 1),
        ),
        '1 finding shown · 1 could be tested',
      );
    });
  });
}
