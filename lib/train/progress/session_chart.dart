import 'dart:math' as math;

import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/ui/train_heart_chart.dart';
import 'package:tracker/train/ui/train_step_strip.dart';

// What a log and its Health workout hold, turned into what the heart-rate
// graph draws. Everything here is arithmetic on plain values.

/// The phase the step at [step] in `SessionSpec.steps` is drawn in. A step
/// of a group is a rest when it is the easier of two efforts the group
/// alternates (the recovery of an interval), as the player's ring has it.
TrainPhase phaseOfStep(SessionSpec spec, int step) {
  if (step < spec.warmup.length) return TrainPhase.warmUp;
  int at = spec.warmup.length;
  for (final GroupSpec g in spec.groups) {
    if (step < at + g.steps.length) {
      final Zone? zone = g.steps[step - at].zone;
      final bool recovery =
          g.steps.length > 1 &&
          zone != null &&
          zone.type != ZoneType.rir &&
          g.steps.any(
            (StepSpec s) =>
                s.zone != null &&
                s.zone!.type == zone.type &&
                s.zone!.high > zone.high,
          );
      return recovery ? TrainPhase.rest : TrainPhase.work;
    }
    at += g.steps.length;
  }
  return TrainPhase.coolDown;
}

/// The heart-rate range the step at [step] was held to, in beats a minute:
/// its bounds where the spec still carries them, else its heart-rate zone.
/// Null for a step with neither.
({double? low, double? high})? rangeOfStep(
  SessionSpec spec,
  int step,
  int hrMax,
) {
  final List<StepSpec> steps = spec.steps;
  if (step < 0 || step >= steps.length) return null;
  final StepSpec s = steps[step];
  if (s.bounds?.hr case final Range r) {
    return (
      low: r.low == null ? null : r.low! * hrMax / 100,
      high: r.high == null ? null : r.high! * hrMax / 100,
    );
  }
  if (s.zone case final Zone z when z.type == ZoneType.hr) {
    return (low: z.low * hrMax / 100, high: z.high * hrMax / 100);
  }
  return null;
}

/// One stretch of a logged session: the step it was on, whether it was the
/// rest after it, and what the graph shades.
class StepSpan {
  const StepSpan({required this.step, required this.rest, required this.span});

  final int step;
  final bool rest;
  final HeartSpan span;
}

/// A log's timeline as the graph's spans. Each mark runs to the next and the
/// last to [end], in the graph's seconds; [offset] is added to every mark,
/// for a graph whose origin is earlier than the timeline's. A
/// timeline cut off at its limit has no known last span, so that one is
/// left out. A rest carries no range.
List<StepSpan> spansFromTimeline({
  required List<StepMark> timeline,
  required SessionSpec spec,
  required int hrMax,
  required double end,
  double offset = 0,
}) {
  final List<StepMark> marks = <StepMark>[...timeline]
    ..sort((StepMark a, StepMark b) => a.atSec.compareTo(b.atSec));
  final int steps = spec.steps.length;
  final bool cut = marks.length >= maxTimelineMarks;
  final List<StepSpan> out = <StepSpan>[];
  for (int i = 0; i < marks.length; i++) {
    final StepMark m = marks[i];
    if (i + 1 == marks.length && cut) break;
    final double from = m.atSec + offset;
    final double to = math.min(
      end,
      i + 1 < marks.length ? marks[i + 1].atSec + offset : end,
    );
    if (m.step >= steps || to <= from) continue;
    final ({double? low, double? high})? range = m.rest
        ? null
        : rangeOfStep(spec, m.step, hrMax);
    out.add(
      StepSpan(
        step: m.step,
        rest: m.rest,
        span: HeartSpan(
          start: from,
          end: to,
          phase: m.rest ? TrainPhase.rest : phaseOfStep(spec, m.step),
          low: range?.low,
          high: range?.high,
        ),
      ),
    );
  }
  return out;
}

/// Health's series for a workout as the graph's readings: one at the middle
/// of each [bucket] that holds a reading, [offset] seconds after the graph's
/// origin. The bucket holding the workout's highest reading shows that
/// reading, so the graph's peak is the workout's; every other shows its mean.
List<HeartReading> readingsFromSeries(
  List<HeartBucket> series, {
  Duration bucket = const Duration(seconds: 10),
  double offset = 0,
}) {
  int? top;
  for (int i = 0; i < series.length; i++) {
    final double max = _max(series[i]);
    if (max > 0 && (top == null || max > _max(series[top]))) top = i;
  }
  final double width = bucket.inMilliseconds / 1000;
  return <HeartReading>[
    for (int i = 0; i < series.length; i++)
      if (series[i].mean.isFinite && series[i].mean > 0)
        HeartReading(
          offset + (i + 0.5) * width,
          i == top ? _max(series[i]) : series[i].mean,
        ),
  ];
}

double _max(HeartBucket b) {
  if (!b.mean.isFinite || b.mean <= 0) return 0;
  return b.max.isFinite && b.max > b.mean ? b.max : b.mean;
}

/// Readings further apart than this are not joined, for a series in
/// buckets of [bucket]: one empty bucket is a gap.
double gapFor(Duration bucket) => bucket.inMilliseconds / 1000 * 1.5;

/// Where on the line [breach] happened: the reading furthest past the bound
/// within the spans of its step (anywhere, for the session's ceiling). Null
/// for a bound that is not a heart rate, and when no reading in those spans
/// lies within 3 beats of what was measured, since the moment is then not
/// known.
HeartMark? markOf(
  BreachRecord breach,
  List<StepSpan> spans,
  List<HeartReading> readings,
) {
  if (!breach.kind.heart) return null;
  final bool low = breach.kind == BreachKind.hrLow;
  final bool anywhere = breach.kind == BreachKind.hrStop || spans.isEmpty;
  HeartReading? best;
  for (final HeartReading r in readings) {
    final bool inside =
        anywhere ||
        spans.any(
          (StepSpan s) =>
              s.step == breach.step &&
              !s.rest &&
              r.seconds >= s.span.start &&
              r.seconds <= s.span.end,
        );
    if (!inside) continue;
    if (best == null || (low ? r.bpm < best.bpm : r.bpm > best.bpm)) best = r;
  }
  if (best == null || (best.bpm - breach.value).abs() > 3) return null;
  return HeartMark(
    best.seconds,
    best.bpm,
    stop: breach.kind == BreachKind.hrStop,
  );
}

/// The stop ceiling the session was written with, in beats a minute; null
/// when its author set none.
double? authoredStopBpm(SessionSpec? spec, int hrMax) =>
    spec?.hrStop == null ? null : spec!.hrStop! * hrMax / 100;

/// The maximum heart rate a log's zones are cut from: the person's on the
/// day of the session.
int hrMaxFor(TrainingProfile profile, SessionLog log) =>
    hrMax(profile.birthYear, log.plannedFor);

/// How long a session took, in minutes: its Health workout's length when one
/// was matched, else from Start to when it was logged, else null (the plan's
/// length is then all there is). Null for a skipped session.
int? minutesOf(SessionLog log) {
  if (log.outcome == SessionOutcome.skipped) return null;
  if (log.heart case final SessionHeart h) return h.minutes;
  if (log.startedAt case final DateTime start) {
    if (log.loggedAt case final DateTime end when end.isAfter(start)) {
      final int minutes = (end.difference(start).inSeconds / 60).round();
      if (minutes >= 1 && minutes <= 600) return minutes;
    }
  }
  return null;
}

/// A session's steps as a strip: the warm-up, each round of each group with
/// the rests between sets, the cool-down. A step with no length of its own
/// (a strength set) counts 40 seconds, so the strip shows its shape.
List<TrainStepSegment> stripOf(SessionSpec spec) {
  const int setSeconds = 40;
  final List<TrainStepSegment> out = <TrainStepSegment>[];
  void add(TrainPhase phase, int seconds) {
    if (seconds <= 0) return;
    if (out.isNotEmpty &&
        out.last.phase == phase &&
        phase != TrainPhase.work &&
        phase != TrainPhase.rest) {
      out[out.length - 1] = TrainStepSegment(phase, out.last.seconds + seconds);
    } else {
      out.add(TrainStepSegment(phase, seconds.toDouble()));
    }
  }

  void step(StepSpec s, TrainPhase phase) {
    final int sets = s.seconds == null ? (s.sets ?? 1) : 1;
    for (int i = 0; i < sets; i++) {
      add(phase, s.seconds ?? setSeconds);
      if (s.restSec case final int rest when phase == TrainPhase.work) {
        add(TrainPhase.rest, rest);
      }
    }
  }

  int at = 0;
  for (final StepSpec s in spec.warmup) {
    step(s, TrainPhase.warmUp);
    at++;
  }
  for (final GroupSpec g in spec.groups) {
    for (int r = 0; r < g.rounds; r++) {
      for (int i = 0; i < g.steps.length; i++) {
        step(g.steps[i], phaseOfStep(spec, at + i));
      }
    }
    at += g.steps.length;
  }
  // The last set's rest leads nowhere.
  if (out.isNotEmpty && out.last.phase == TrainPhase.rest) out.removeLast();
  for (final StepSpec s in spec.cooldown) {
    step(s, TrainPhase.coolDown);
  }
  return out;
}

/// Everything the graph of one logged session is drawn from, on one clock:
/// seconds from [origin], the earlier of Start in the player and the start
/// of the Health workout.
class SessionGraph {
  const SessionGraph({
    required this.origin,
    required this.end,
    required this.readings,
    required this.spans,
    required this.gap,
    required this.hrMax,
    this.stopBpm,
  });

  final DateTime origin;
  final double end;
  final List<HeartReading> readings;
  final List<StepSpan> spans;
  final double gap;
  final int hrMax;
  final double? stopBpm;

  DateTime at(double seconds) =>
      origin.add(Duration(milliseconds: (seconds * 1000).round()));
}

/// [log]'s graph from its Health [workout] and that workout's [series] in
/// buckets of [bucket]. The log's timeline counts from Start in the player
/// and the series from the workout's start, so both are moved onto one
/// origin. With no timeline there are no spans, and the line is unshaded.
SessionGraph sessionGraph({
  required SessionLog log,
  required int hrMax,
  required WorkoutSpan workout,
  required List<HeartBucket> series,
  Duration bucket = const Duration(seconds: 10),
}) {
  final DateTime started = log.startedAt ?? workout.start;
  final DateTime origin = started.isBefore(workout.start)
      ? started
      : workout.start;
  double since(DateTime t) => t.difference(origin).inMilliseconds / 1000;
  final List<HeartReading> readings = readingsFromSeries(
    series,
    bucket: bucket,
    offset: since(workout.start),
  );
  final double end = math.max(
    since(workout.end),
    readings.isEmpty ? 0 : readings.last.seconds,
  );
  final SessionSpec? spec = log.served?.spec;
  return SessionGraph(
    origin: origin,
    end: end,
    readings: readings,
    spans: spec == null
        ? const <StepSpan>[]
        : spansFromTimeline(
            timeline: log.timeline,
            spec: spec,
            hrMax: hrMax,
            end: end,
            offset: since(started),
          ),
    gap: gapFor(bucket),
    hrMax: hrMax,
    stopBpm: authoredStopBpm(spec, hrMax),
  );
}
