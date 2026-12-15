// The Insights engine trace as a bundle section and as the console's data
// (docs/architecture/diagnostics.md, Insights trace).

import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_sections.dart';
import 'package:tracker/insights/daily_series.dart' show DailyHabitSeries;
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/from_journal.dart';
import 'package:tracker/insights/health_source.dart'
    show DailyOutcome, HealthSample;
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/insights_trace.dart';
import 'package:tracker/insights/report_codec.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/vice_list_provider.dart';

final DiagSection insightsTraceSection = DiagSection(
  id: 'insights',
  collect: insightsTraceOf,
  wait: insightsTraceBudget + const Duration(seconds: 5),
);

typedef InsightsTraceRunner = Future<InsightsTrace> Function(InsightsInput);

/// Where a traced run goes: another isolate, as the page's own run does.
/// Tests run it in place.
final insightsTraceRunnerProvider = Provider<InsightsTraceRunner>(
  (ref) => _inAnotherIsolate,
);

// Top level, so the closure sent to the isolate holds the input alone.
Future<InsightsTrace> _inAnotherIsolate(InsightsInput input) =>
    Isolate.run(() => traceInsights(input));

// Insights' view once it is not showing an earlier one while it reads again.
final _settledViewProvider = Provider.autoDispose<AsyncValue<InsightsView>>((
  ref,
) {
  final AsyncValue<InsightsView> view = ref.watch(insightsProvider);
  return switch (view) {
    AsyncData(:final InsightsView value) when value.updating =>
      const AsyncLoading<InsightsView>(),
    _ => view,
  };
});

/// How long a bundle waits for Insights to settle before tracing what it
/// last ran on.
const Duration insightsTraceWait = Duration(seconds: 20);

/// How long the whole section may take, the wait and the traced run: a run
/// still going then is left to finish unread, and `status` says so.
const Duration insightsTraceBudget = Duration(seconds: 90);

Uint8List? _bytes(InsightsReport report) => encodeInsightsView((
  health: const HealthReady(<DailyOutcome>[]),
  result: InsightsComputed(report),
  hoursPending: false,
  updating: false,
));

/// The engine run again, traced, on what the page last ran it on
/// ([InsightsSession.lastInputs]), as JSON ([insightsTraceJson]); habits by
/// alias, and their names and tags as written only in a full bundle. Opens
/// Insights' reads when this launch has not yet, waiting up to
/// [insightsTraceWait]. `status` says why there is no trace.
Future<Map<String, Object?>> insightsTraceOf(DiagContext c) async {
  final Stopwatch watch = Stopwatch()..start();
  final InsightsSession? session = c.read(insightsSessionProvider);
  if (session == null) return <String, Object?>{'status': 'signedOut'};
  final InsightsView? view = await c.value(
    _settledViewProvider,
    wait: insightsTraceWait,
  );
  final EngineInputs? inputs = session.lastInputs;
  if (inputs == null) {
    return <String, Object?>{
      'status': view == null ? 'notLoaded' : 'notRun',
      'health': view?.health.runtimeType.toString(),
    };
  }
  final InsightsTrace trace;
  try {
    trace = await c
        .read(insightsTraceRunnerProvider)(engineInput(inputs))
        .timeout(insightsTraceBudget - watch.elapsed);
  } on TimeoutException {
    return <String, Object?>{
      'status': 'traceTimedOut',
      'waitedMs': watch.elapsedMilliseconds,
      'entries': inputs.activities.length,
      'healthValues': inputs.health.length,
      'samples': inputs.samples.values.fold<int>(
        0,
        (int n, List<HealthSample> s) => n + s.length,
      ),
    };
  }
  final InsightsResult? kept = session.resultFor(inputs);
  final bool full = c.scope.includes(DiagScope.full);
  final List<Vice>? vices = await c.value(viceListProvider);
  final ExperimentStore? store = await c.value(experimentProvider);
  ExperimentTrace? experiments;
  if (vices != null && store != null) {
    final DateTime today = startOfDay(inputs.today);
    final Map<String, Map<DateTime, double>> outcomes =
        <String, Map<DateTime, double>>{};
    Map<DateTime, double> of(String metricId) => outcomes.putIfAbsent(
      metricId,
      () => experimentOutcomes(inputs.health, metricId),
    );
    experiments = experimentTrace(
      trace.report,
      DailyHabitSeries.fromUses(habitUsesFrom(inputs.activities).toList()),
      today: today,
      live: <String>{
        for (final Vice v in vices)
          if (!v.archived) v.id,
      },
      // From the same reads as the trace, as experimentAdherenceProvider
      // works it out.
      adherence: experimentAdherence(<ExperimentResult>[
        for (final ExperimentCard card in experimentCards(
          store.finished,
          health: inputs.health,
          journal: inputs.activities,
        ))
          card.result,
      ]),
      hasKey: c.read(experimentFileProvider) != null,
      store: store,
      spreadOf: (String metricId) => experimentSpread(of(metricId), today),
      coverageOf: (String metricId) => experimentCoverage(of(metricId), today),
    );
  }
  return <String, Object?>{
    'status': 'traced',
    'withHoursAfter': inputs.samples.isNotEmpty,
    'hoursPending': view?.hoursPending,
    // The page's report from the same inputs, byte for byte; null when the
    // session no longer holds it.
    'sameAsShown': kept is InsightsComputed
        ? listEquals(_bytes(kept.report), _bytes(trace.report))
        : null,
    ...insightsTraceJson(
      trace,
      names: TraceNames(
        habitOrder: <String>[
          for (final Vice v in vices ?? const <Vice>[]) v.id,
        ],
        habitNames: full
            ? <String, String>{
                for (final Vice v in vices ?? const <Vice>[]) v.id: v.name,
              }
            : const <String, String>{},
        showTags: full,
      ),
      full: full,
      experiments: experiments,
    ),
  };
}
