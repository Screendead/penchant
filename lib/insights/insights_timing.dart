import 'package:flutter/foundation.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';

/// Where each stage's duration goes: the device log. Only the stage's name,
/// its duration and counts, never a value read.
void Function(String line) insightsTimingLog = debugPrint;

Future<T> timedInsightsStage<T>(String stage, Future<T> Function() run) async {
  final Stopwatch watch = Stopwatch()..start();
  bool ok = false;
  try {
    final T result = await run();
    ok = true;
    return result;
  } finally {
    insightsTimingLog('Insights $stage: ${watch.elapsedMilliseconds} ms');
    diag.event(DiagCode.insightsStage, <String, Object>{
      // Each stage's name is a literal of a few words, at most with a count.
      'stage': DiagReason(
        stage
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
            .replaceAll(RegExp(r'^-|-$'), ''),
      ),
      'ms': watch.elapsed,
      'ok': ok,
    });
  }
}
