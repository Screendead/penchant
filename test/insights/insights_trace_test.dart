import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_sections.dart';
import 'package:tracker/diagnostics/insights_trace_section.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/day_tags.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_file.dart';
import 'package:tracker/insights/health_source.dart'
    show HealthMetric, HealthSample;
import 'package:tracker/insights/health_source.dart' as hs show DailyOutcome;
import 'package:tracker/insights/insights_recorder.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/insights_trace.dart';
import 'package:tracker/insights/report_codec.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/vice_list_provider.dart';

import '../fake_sealer.dart';
import '../fakes.dart';
import '../insights_harness.dart';
import 'hours_after_synthetic.dart';

// 120 days with hours-after samples (Coffee raises heart rate an hour or two
// later) and daily habits built to reach most of the engine's verdicts: Wine
// in amounts of 1 to 5 whose amount costs sleep and whose 3 or more costs deep
// sleep (slopes and lines), Snack a steady 1 a day, Rare on five days, and
// Walk on a coin's days nudging HRV by a little (often chance). A day-note
// tag of free text rides along.
InsightsInput mixed(int seed) {
  final Synthetic s = synthetic(
    seed,
    effect: (h, m) => h == 'Coffee' && m >= 60 && m < 120 ? 6 : 0,
  );
  final Random r = Random(seed + 1000);
  double noise(double sd) =>
      sd * sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());
  final List<HabitUse> uses = <HabitUse>[...s.uses];
  final List<DailyOutcome> outcomes = <DailyOutcome>[];
  final List<DayTags> tags = <DayTags>[];
  for (int i = 0; i < 120; i++) {
    final DateTime day = addDays(syntheticStart, i);
    final int wine = r.nextDouble() < 0.6 ? 1 + r.nextInt(5) : 0;
    if (wine > 0) {
      uses.add(
        HabitUse(
          habitId: 'Wine',
          at: day.add(Duration(minutes: 19 * 60 + r.nextInt(200))),
          amount: wine,
        ),
      );
    }
    uses.add(
      HabitUse(
        habitId: 'Snack',
        at: day.add(const Duration(hours: 15)),
        amount: 1,
      ),
    );
    if (i % 24 == 3) {
      uses.add(
        HabitUse(
          habitId: 'Rare',
          at: day.add(const Duration(hours: 12)),
          amount: 1,
        ),
      );
    }
    final bool walk = r.nextBool();
    if (walk) {
      uses.add(
        HabitUse(
          habitId: 'Walk',
          at: day.add(const Duration(hours: 8)),
          amount: 1,
        ),
      );
    }
    if (i % 3 == 0) {
      tags.add((
        day: day,
        triggers: <String>[i % 2 == 0 ? 'secret words' : 'other words'],
      ));
    }
    final DateTime next = addDays(day, 1);
    outcomes
      ..add(
        DailyOutcome(
          date: next,
          metricId: HealthMetric.sleepAsleep.id,
          value: 430 - 12 * wine + noise(20),
        ),
      )
      ..add(
        DailyOutcome(
          date: next,
          metricId: HealthMetric.sleepDeep.id,
          value: 70 - (wine >= 3 ? 12 : 0) + noise(8),
        ),
      )
      ..add(
        DailyOutcome(
          date: next,
          metricId: HealthMetric.heartRateVariabilitySDNN.id,
          value: 50 + (walk ? 2.5 : 0) + noise(8),
        ),
      )
      ..add(
        DailyOutcome(
          date: next,
          metricId: HealthMetric.restingHeartRate.id,
          value: 58 + noise(2),
        ),
      );
  }
  return InsightsInput(
    uses: uses,
    outcomes: outcomes,
    from: syntheticStart,
    through: s.through,
    samples: s.samples,
    dayTags: tags,
  );
}

Uint8List bytes(InsightsReport report) => encodeInsightsView((
  health: const HealthReady(<hs.DailyOutcome>[]),
  result: InsightsComputed(report),
  hoursPending: false,
  updating: false,
))!;

final TraceNames stateNames = TraceNames(
  habitOrder: <String>['Coffee', 'Wine', 'Snack', 'Rare', 'Walk'],
);

void main() {
  final List<int> seeds = <int>[1, 2, 3];
  final Map<int, InsightsInput> inputs = <int, InsightsInput>{
    for (final int seed in seeds) seed: mixed(seed),
  };
  final Map<int, InsightsTrace> traces = <int, InsightsTrace>{
    for (final int seed in seeds) seed: traceInsights(inputs[seed]!),
  };

  test('a traced run gives the report an untraced run does, byte for byte', () {
    for (final int seed in seeds) {
      expect(
        bytes(traces[seed]!.report),
        bytes(computeInsights(inputs[seed]!)),
        reason: 'seed $seed',
      );
    }
  });

  test('outside a traced run nothing is recorded', () {
    expect(insightsRecorder, isNull);
    final InsightsRecorder recorder = InsightsRecorder();
    recordInsights(recorder, () => computeInsights(inputs[1]!));
    expect(recorder.considered, isNotEmpty);
    expect(insightsRecorder, isNull);
  });

  test('the synthetic journal reaches the verdicts the trace must explain', () {
    final Set<String> statuses = <String>{};
    final Set<String> reasons = <String>{};
    final Set<InsightKind> kinds = <InsightKind>{};
    for (final InsightsTrace t in traces.values) {
      for (final ComparisonTrace c in t.comparisons) {
        statuses.add(c.status);
        if (c.reason case final String r) reasons.add(r);
        if (c.status == 'shown') kinds.add(c.result.kind);
      }
    }
    expect(
      statuses,
      containsAll(<String>[
        'shown',
        'refused',
        'chance',
        'hiddenBySlopeOrLine',
      ]),
    );
    expect(
      reasons,
      containsAll(<String>['tooFewDays', 'withinNoise', 'steadyAmount']),
    );
    expect(kinds, contains(InsightKind.hoursAfter));
    expect(
      kinds.intersection(<InsightKind>{
        InsightKind.doseLine,
        InsightKind.dose,
        InsightKind.lastUse,
        InsightKind.lastUseLine,
      }),
      isNotEmpty,
    );
  });

  test('every finding shown is one row, and every refusal the page gives is '
      'one row', () {
    for (final InsightsTrace t in traces.values) {
      final List<int> shown = <int>[
        for (final ComparisonTrace c in t.comparisons) ?c.shownIndex,
      ]..sort();
      expect(shown, <int>[
        for (int i = 0; i < t.report.findings.length; i++) i,
      ]);
      expect(
        t.comparisons.where((ComparisonTrace c) => c.pageRefusal).length,
        t.report.refused.length,
      );
    }
  });

  test('a refusal names the gate that stopped it, among its last checks; '
      'a finding fails none', () {
    for (final InsightsTrace t in traces.values) {
      for (final ComparisonTrace c in t.comparisons) {
        final List<TraceGate> checks = <TraceGate>[
          for (final TraceGate g in c.gates)
            if (g.pass != null) g,
        ];
        expect(checks, isNotEmpty);
        switch (c.result) {
          case HabitFinding():
            expect(checks.every((TraceGate g) => g.pass!), isTrue);
            expect(c.stoppedAt, isNull);
          case HabitRefusal(:final RefusalReason reason):
            expect(c.stoppedAt, isNotNull, reason: reason.name);
            // Nothing past a failure but the checks made with it: the days
            // and the days on each side.
            final int first = checks.indexWhere((TraceGate g) => !g.pass!);
            expect(checks.length - first, lessThanOrEqualTo(3));
            expect(
              c.gates
                  .skip(c.gates.indexOf(checks[first]))
                  .every((TraceGate g) => g.pass != null),
              isTrue,
              reason: reason.name,
            );
        }
      }
    }
  });

  test('State only names habits and tags by alias; full shows them', () {
    final InsightsTrace t = traces[1]!;
    final String state = jsonEncode(insightsTraceJson(t, names: stateNames));
    expect(state, isNot(contains('secret words')));
    expect(state, isNot(contains('"habitNames"')));
    expect(state, contains('"habit 2"'));
    final Map<String, Object?> json = jsonDecode(state) as Map<String, Object?>;
    expect(
      (json['families'] as List<Object?>).any(
        (Object? f) => (f! as Map<String, Object?>)['family'] == 'dayTags',
      ),
      isTrue,
    );
    final String full = jsonEncode(
      insightsTraceJson(
        t,
        names: TraceNames(
          habitOrder: const <String>['Coffee', 'Wine'],
          habitNames: const <String, String>{'Wine': 'Red wine'},
          showTags: true,
        ),
        full: true,
      ),
    );
    expect(full, contains('secret words'));
    expect(full, contains('Red wine'));
  });

  test('the console tables are flat and cover every comparison and gate', () {
    final InsightsTrace t = traces[2]!;
    final Map<String, Object?> json = insightsTraceJson(t, names: stateNames);
    final Map<String, List<Map<String, Object?>>> tables = insightsTraceTables(
      json,
    );
    expect(tables['insights_comparisons'], hasLength(t.comparisons.length));
    expect(
      tables['insights_gates'],
      hasLength(
        t.comparisons.fold<int>(
          0,
          (int n, ComparisonTrace c) => n + c.gates.length,
        ),
      ),
    );
    for (final List<Map<String, Object?>> table in tables.values) {
      for (final Map<String, Object?> row in table) {
        for (final Object? cell in row.values) {
          expect(
            cell == null || cell is num || cell is bool || cell is String,
            isTrue,
          );
        }
      }
    }
    expect(
      tables['insights_stages']!.map((r) => r['stage']),
      contains('total'),
    );
  });

  test('experiment eligibility follows the card: no key stops every plan a '
      'kind of plan could test', () {
    final InsightsTrace t = traces[1]!;
    final InsightsInput input = inputs[1]!;
    final DailyHabitSeries habits = DailyHabitSeries.fromUses(input.uses);
    ExperimentTrace eligibility({required bool hasKey}) => experimentTrace(
      t.report,
      habits,
      today: addDays(input.through, 1),
      live: const <String>{'Coffee', 'Wine', 'Snack', 'Rare', 'Walk'},
      adherence: experimentAdherencePrior,
      hasKey: hasKey,
      store: ExperimentStore.empty,
      spreadOf: (_) => 20,
      coverageOf: (_) => 1,
    );
    List<Map<String, Object?>> shown(ExperimentTrace e) =>
        <Map<String, Object?>>[
          for (final Object? c
              in insightsTraceJson(
                    t,
                    names: stateNames,
                    experiments: e,
                  )['comparisons']
                  as List<Object?>)
            if ((c! as Map<String, Object?>)['status'] == 'shown')
              (c as Map<String, Object?>)['experiment'] as Map<String, Object?>,
        ];
    final List<Map<String, Object?>> locked = shown(eligibility(hasKey: false));
    final List<Map<String, Object?>> open = shown(eligibility(hasKey: true));
    expect(locked, isNotEmpty);
    for (int i = 0; i < locked.length; i++) {
      if (open[i]['block'] == 'sameDay' ||
          open[i]['block'] == 'otherMeasure' ||
          open[i]['block'] == 'inWords') {
        expect(locked[i]['block'], open[i]['block']);
      } else {
        expect(locked[i]['block'], 'noKey');
        expect(open[i]['eligible'] == true, open[i]['plan'] != null);
      }
    }
    expect(open.any((Map<String, Object?> e) => e['eligible'] == true), isTrue);
    final List<Map<String, Object?>> explained = explainExperiments(
      insightsTraceJson(
        t,
        names: stateNames,
        experiments: eligibility(hasKey: true),
      ),
    );
    expect(explained.first['row'], 'top');
    expect(explained.length - 1, open.length);
  });

  group('the bundle section', () {
    final ({List<ViceActivity> activities, List<hs.DailyOutcome> health})
    journal = insightsJournal();
    // In the evening, so a "none from 18:00" plan has days to change.
    final List<ViceActivity> evening = <ViceActivity>[
      for (final ViceActivity a in journal.activities)
        fakeActivity(
          a.viceID,
          a.measure.toInt(),
          a.createdAt.toDate().add(const Duration(hours: 11)),
        ),
    ];
    final EngineInputs engine = EngineInputs(
      activities: evening,
      health: journal.health,
      samples: const <String, List<HealthSample>>{},
      today: insightsToday,
      archived: '',
      events: const [],
    );

    Future<Map<String, Object?>> collect(
      DiagScope scope, {
      bool ran = true,
      ExperimentStore store = ExperimentStore.empty,
      bool hasKey = false,
    }) async {
      final InsightsSession session = InsightsSession('uid');
      if (ran) {
        session.keepResult(
          engine,
          InsightsComputed(computeInsights(engineInput(engine))),
        );
      }
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          insightsSessionProvider.overrideWithValue(session),
          insightsProvider.overrideWith(
            (Ref ref) => AsyncData<InsightsView>((
              health: HealthReady(journal.health),
              result: ran ? session.resultFor(engine) : null,
              hoursPending: false,
              updating: false,
            )),
          ),
          viceListProvider.overrideWithValue(AsyncData(insightsVices)),
          experimentProvider.overrideWith(() => _Plans(store)),
          experimentFileProvider.overrideWithValue(
            hasKey
                ? ExperimentFile(
                    DeviceFiles(
                      caches: () async => Directory.systemTemp,
                      support: () async => Directory.systemTemp,
                    ).keptForUser('trace', FakeFileSealer()),
                  )
                : null,
          ),
          insightsTraceRunnerProvider.overrideWithValue(
            (InsightsInput input) async => traceInsights(input),
          ),
        ],
      );
      addTearDown(container.dispose);
      return insightsTraceOf(
        DiagContext(container, scope: scope, now: insightsToday),
      );
    }

    test('traces what the page last ran on and matches its report', () async {
      final Map<String, Object?> state = await collect(DiagScope.state);
      expect(state['status'], 'traced');
      expect(state['sameAsShown'], isTrue);
      final String text = jsonEncode(state);
      expect(text, isNot(contains('Coffee')));
      expect(text, contains('"habit 1"'));
      expect(
        (state['experiments'] as Map<String, Object?>)['block'],
        ExperimentBlock.noKey.name,
      );
      final Map<String, Object?> full = await collect(DiagScope.full);
      expect(jsonEncode(full), contains('Coffee'));
    });

    test('a plan is worked out with the adherence of the plans finished, '
        'from the same reads', () async {
      // Coffee on a coin's days: as-usual days broke a "none" rule about
      // half the time, far from the prior's 80% kept.
      final ExperimentPlan done = ExperimentPlan(
        habitId: 'coffee',
        metricId: HealthMetric.sleepDeep.id,
        lagDays: 1,
        seed: 7,
        weekStarts: <DateTime>[
          for (int w = 0; w < 6; w++) addDays(insightsToday, -100 + 7 * w),
        ],
        finding: (effect: -18, low: -25, high: -11),
        fromMinutes: 6 * 60,
      );
      final double expected = experimentAdherence(<ExperimentResult>[
        for (final ExperimentCard card in experimentCards(
          <ExperimentPlan>[done],
          health: journal.health,
          journal: evening,
        ))
          card.result,
      ]);
      expect(expected, isNot(experimentAdherencePrior));
      final Map<String, Object?> state = await collect(
        DiagScope.state,
        store: ExperimentStore(finished: <ExperimentPlan>[done]),
        hasKey: true,
      );
      final List<double> adherence = <double>[
        for (final Object? c in state['comparisons']! as List<Object?>)
          if (((c! as Map<String, Object?>)['experiment']
                  as Map<String, Object?>)['plan']
              case final Map<String, Object?> plan)
            plan['adherence']! as double,
      ];
      expect(adherence, isNotEmpty);
      expect(adherence, everyElement(closeTo(expected, 1e-12)));
    });

    test('runs the traced engine in another isolate', () async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final InsightsTrace t = await container.read(insightsTraceRunnerProvider)(
        engineInput(engine),
      );
      expect(bytes(t.report), bytes(computeInsights(engineInput(engine))));
      expect(t.comparisons, isNotEmpty);
    });

    test('says why when Insights has not run', () async {
      final Map<String, Object?> none = await collect(
        DiagScope.state,
        ran: false,
      );
      expect(none['status'], 'notRun');
    });

    test('is registered', () {
      expect(diagSections.map((DiagSection s) => s.id), contains('insights'));
    });
  });
}

class _Plans extends Experiments {
  _Plans(this.store);

  final ExperimentStore store;

  @override
  Future<ExperimentStore> build() async => store;
}
