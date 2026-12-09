// The ranges a session's steps are held to, what broke one, and what was
// decided (docs/fitness/coach-contract.md, "Bounds" and "A breach"). This
// file holds the shapes as the coach, the request and a log carry them; the
// checker that watches a session against them (`BoundsWatch`) and the
// defaults for a step the coach gave none (`defaultBounds`) belong here too.

import 'package:tracker/train/coach/read.dart';

/// A number as JSON carries it: whole when it is, else to 0.01.
num _out(num v) {
  final double r = (v * 100).round() / 100;
  return r == r.roundToDouble() ? r.round() : r;
}

/// A low end, a high end or both.
class Range {
  const Range({this.low, this.high}) : assert(low != null || high != null);

  final num? low;
  final num? high;

  bool holds(num value) =>
      (low == null || value >= low!) && (high == null || value <= high!);

  Map<String, Object?> toJson() => <String, Object?>{
    if (low case final num l) 'low': _out(l),
    if (high case final num h) 'high': _out(h),
  };

  /// Null unless it has an end, each end given is a number from [min] to
  /// [max] (a whole one when [whole]) and low is no greater than high.
  static Range? fromJson(
    Object? json, {
    required num min,
    required num max,
    bool whole = false,
  }) {
    if (json is! Map) return null;
    num? end(Object? v) {
      if (v is! num || !v.isFinite || v < min || v > max) return null;
      if (whole) return v is int ? v : null;
      return _out(v);
    }

    final Object? rawLow = json['low'];
    final Object? rawHigh = json['high'];
    final num? low = end(rawLow);
    final num? high = end(rawHigh);
    if ((rawLow != null && low == null) || (rawHigh != null && high == null)) {
      return null;
    }
    if (low == null && high == null) return null;
    if (low != null && high != null && low > high) return null;
    return Range(low: low, high: high);
  }

  @override
  bool operator ==(Object other) =>
      other is Range && other.low == low && other.high == high;

  @override
  int get hashCode => Object.hash(low, high);
}

/// Heart-rate bounds are whole percent of the person's maximum; above 100
/// is allowed because a predicted maximum is an estimate.
const int minBoundHrPct = 40;
const int maxBoundHrPct = 110;
const int maxBoundKg = 500;
const int maxBoundReps = 100;

/// The session-wide ceiling, whole percent of the person's maximum.
const int minHrStopPct = 60;
const int maxHrStopPct = 115;

/// What one step is held to: heart rate in whole percent of the person's
/// maximum, and on a strength step the load of one implement in kilograms
/// and the reps of a set.
class StepBounds {
  const StepBounds({this.hr, this.kg, this.reps})
    : assert(hr != null || kg != null || reps != null);

  final Range? hr;
  final Range? kg;
  final Range? reps;

  /// These without the load's range, for a step whose exercise changed;
  /// null when nothing is left.
  StepBounds? get withoutKg =>
      hr == null && reps == null ? null : StepBounds(hr: hr, reps: reps);

  Map<String, Object?> toJson() => <String, Object?>{
    'hr': ?hr?.toJson(),
    'kg': ?kg?.toJson(),
    'reps': ?reps?.toJson(),
  };

  /// Null unless at least one range is given and every one given reads.
  static StepBounds? fromJson(Object? json) {
    if (json is! Map) return null;
    final Range? hr = Range.fromJson(
      json['hr'],
      min: minBoundHrPct,
      max: maxBoundHrPct,
      whole: true,
    );
    final Range? kg = Range.fromJson(json['kg'], min: 0, max: maxBoundKg);
    final Range? reps = Range.fromJson(
      json['reps'],
      min: 0,
      max: maxBoundReps,
      whole: true,
    );
    if ((json['hr'] != null && hr == null) ||
        (json['kg'] != null && kg == null) ||
        (json['reps'] != null && reps == null)) {
      return null;
    }
    if (hr == null && kg == null && reps == null) return null;
    return StepBounds(hr: hr, kg: kg, reps: reps);
  }

  @override
  bool operator ==(Object other) =>
      other is StepBounds &&
      other.hr == hr &&
      other.kg == kg &&
      other.reps == reps;

  @override
  int get hashCode => Object.hash(hr, kg, reps);
}

/// Which bound broke, and on which side.
enum BreachKind {
  hrHigh('hr_high'),
  hrLow('hr_low'),

  /// The session's ceiling (`SessionSpec.hrStop`), whatever the step.
  hrStop('hr_stop'),
  kgHigh('kg_high'),
  kgLow('kg_low'),
  repsHigh('reps_high'),
  repsLow('reps_low');

  const BreachKind(this.wire);

  /// The name the request and a log carry.
  final String wire;

  /// Whether the measured value is a heart rate, which leaves the device
  /// only while Health is shared under the words that name it.
  bool get heart => this == hrHigh || this == hrLow || this == hrStop;

  static BreachKind? read(Object? value) =>
      values.where((BreachKind k) => k.wire == value).firstOrNull;
}

/// What is done about a breach: the coach's `decide`, or the device's own
/// default for the kind.
enum BreachVerdict {
  carryOn('carry_on'),
  rest('rest'),
  ease('ease'),
  push('push'),
  skip('skip'),
  cooldown('cooldown'),
  end('end');

  const BreachVerdict(this.wire);

  final String wire;

  static BreachVerdict? read(Object? value) =>
      values.where((BreachVerdict v) => v.wire == value).firstOrNull;
}

/// Who decided.
enum BreachBy { coach, device }

/// Most steps a session lists, so the highest step index is one less
/// (`maxSessionSteps` in lib/train/coach/session_spec.dart).
const int _maxStep = 19;

/// Most breaches a session counts for the coach.
const int maxBreachCount = 20;

/// A breach under way, as the request's `live.breach` carries it: the
/// measured value and the range it broke, in beats per minute for a
/// heart-rate kind, kilograms for a load and reps for a rep count.
class Breach {
  const Breach({
    required this.kind,
    required this.step,
    required this.value,
    required this.count,
    this.low,
    this.high,
  });

  final BreachKind kind;

  /// The step's index in `SessionSpec.steps`.
  final int step;
  final num value;
  final num? low;
  final num? high;

  /// How many breaches this session has had, this one included.
  final int count;

  // Held to the bounds functions/coach_talk.js takes: one figure out of
  // them would refuse the whole turn.
  static num _held(num v) => _out(v.isFinite ? v.clamp(0, 1000) : 0);

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.wire,
    'step': step.clamp(0, _maxStep),
    'value': _held(value),
    if (low case final num l) 'low': _held(l),
    if (high case final num h) 'high': _held(h),
    'count': count.clamp(1, maxBreachCount),
  };
}

/// Most breaches a log keeps.
const int maxLogBreaches = 8;

/// A breach as a log keeps it and the coach is later told of it.
class BreachRecord {
  const BreachRecord({
    required this.kind,
    required this.step,
    required this.value,
    required this.verdict,
    required this.by,
  });

  final BreachKind kind;
  final int step;

  /// As [Breach.value].
  final num value;
  final BreachVerdict verdict;
  final BreachBy by;

  /// [value] false leaves the measured value out: a heart rate goes to the
  /// coach only while Health is shared under the words that name it.
  Map<String, Object?> toJson({bool value = true}) => <String, Object?>{
    'kind': kind.wire,
    'step': step,
    if (value) 'value': _out(this.value),
    'verdict': verdict.wire,
    'by': by.name,
  };

  /// Never throws; null for anything that will not read.
  static BreachRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final BreachKind? kind = BreachKind.read(m['kind']);
    final int? step = intIn(m['step'], 0, _maxStep);
    final Object? value = m['value'];
    final BreachVerdict? verdict = BreachVerdict.read(m['verdict']);
    final BreachBy? by = byName(BreachBy.values, m['by']);
    if (kind == null || step == null || verdict == null || by == null) {
      return null;
    }
    if (value is! num || !value.isFinite || value < 0 || value > 1000) {
      return null;
    }
    return BreachRecord(
      kind: kind,
      step: step,
      value: _out(value),
      verdict: verdict,
      by: by,
    );
  }
}
