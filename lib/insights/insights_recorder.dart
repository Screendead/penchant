import 'dart:async';

import 'package:tracker/insights/what_follows.dart';

/// One check a comparison met on its way to a result: [pass] null for a note
/// (a level, a widening, the covariates fitted) rather than a gate.
class TraceGate {
  const TraceGate(this.gate, this.pass, {this.value, this.limit});

  final String gate;
  final bool? pass;

  /// A number, a pair of numbers (an interval, two rates) or null.
  final Object? value;
  final Object? limit;
}

/// How long one stage of an engine run took.
typedef TraceStage = ({String stage, int micros});

/// What one family alongside the day-after comparisons brought to the
/// page's false-discovery step.
typedef TraceFamily = ({String family, int pValues});

/// What a traced engine run writes as it goes: each result's gates by the
/// result's identity, the stages' times and the page's false-discovery step.
/// Only ever written while [recordInsights] runs; the engine reads nothing
/// back from it, so a run with one computes what a run without does.
class InsightsRecorder {
  final Map<HabitInsight, List<TraceGate>> _gates =
      Map<HabitInsight, List<TraceGate>>.identity();
  final List<TraceStage> stages = <TraceStage>[];

  /// The day-after and hours-after comparisons in the report's family, in
  /// its order, before the false-discovery step.
  List<HabitInsight> considered = const <HabitInsight>[];

  /// [considered] after it, in the same order.
  List<HabitInsight> judged = const <HabitInsight>[];

  /// The other families' p-values, in the order the step took them.
  List<TraceFamily> alongside = const <TraceFamily>[];

  void attach(HabitInsight result, List<TraceGate> gates) =>
      _gates[result] = gates;

  List<TraceGate> gatesOf(HabitInsight result) =>
      _gates[result] ?? const <TraceGate>[];

  T stage<T>(String name, T Function() run) {
    final Stopwatch watch = Stopwatch()..start();
    try {
      return run();
    } finally {
      stages.add((stage: name, micros: watch.elapsedMicroseconds));
    }
  }
}

final Object _recorderKey = Object();

/// The recorder of the traced run under way; null outside one.
InsightsRecorder? get insightsRecorder =>
    Zone.current[_recorderKey] as InsightsRecorder?;

/// Runs [body] with [recorder] taking down what the engine does.
T recordInsights<T>(InsightsRecorder recorder, T Function() body) =>
    runZoned(body, zoneValues: <Object, Object>{_recorderKey: recorder});

/// [run], timed as [name] when a recorder is taking down this run.
T insightsStage<T>(String name, T Function() run) {
  final InsightsRecorder? recorder = insightsRecorder;
  return recorder == null ? run() : recorder.stage(name, run);
}
