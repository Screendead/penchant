// The ranges a session's steps are held to, what broke one, and what was
// decided (docs/fitness/coach-contract.md, "Bounds" and "A breach"): the
// shapes as the coach, the request and a log carry them, then the defaults
// for a step the coach gave none (`defaultBounds`) and a step's bounds as a
// session is held to them, in beats per minute (`LiveBounds`). The checker
// that watches a session against them is `BoundsWatch`
// (lib/train/bounds_watch.dart).

import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/intake.dart' show IntakeAnswer;
import 'package:tracker/train/model.dart';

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
    this.outside,
  });

  final BreachKind kind;

  /// The step's index in `SessionSpec.steps`.
  final int step;
  final num value;
  final num? low;
  final num? high;

  /// How many breaches this session has had, this one included.
  final int count;

  /// How long the heart rate had stayed outside when this fired; null for a
  /// load or a rep count. For the panel: never sent or stored.
  final Duration? outside;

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

/// What a step is, for the range it defaults to and how long its heart rate
/// must stay outside a range to break it (docs/fitness/evidence.md,
/// "Session bounds").
enum StepKind {
  warmup(90, low: 50, high: 70),
  easy(90, low: 57, high: 70),
  steady(60, low: 64, high: 76),
  tempo(60, low: 77, high: 87),
  intervalWork(20, low: 80, high: 95),
  recovery(30, high: 70),

  /// Sets, reps and holds: wrist heart rate is poor under load, so no
  /// default range. A range the coach sets is judged across the exercise's
  /// sets and rests alike, over the window given here.
  strength(60),
  cooldown(120, high: 65);

  const StepKind(this.windowSec, {this.low, this.high});

  /// Seconds every reading must stay outside a range to break it.
  final int windowSec;

  /// The default range's ends in whole percent of the maximum heart rate.
  final int? low;
  final int? high;

  Duration get window => Duration(seconds: windowSec);
}

/// Where a step sits in its session.
enum StepPlace { warmup, main, cooldown }

/// A step's range is not judged in its first seconds: heart rate lags the
/// effort.
const Duration boundQuiet = Duration(seconds: 30);

/// The high end of an interval's work rep waits longer.
const Duration boundQuietWorkHigh = Duration(seconds: 60);

/// The session's stop ceiling when the coach set none, in whole percent of
/// the maximum heart rate; [pregnantHrStopPct] in pregnancy.
const int defaultHrStopPct = 105;
const int pregnantHrStopPct = 90;

/// How far over or under its planned range a set's reps may be, and what
/// share of its planned load its load may be off by, before the default
/// bounds call it a breach.
const int defaultRepsSlack = 2;
const double defaultKgSlack = 0.1;

// How hard a target asks for, by where it starts: heart rate at 64 and 77
// percent of maximum (moderate and vigorous, ACSM 2018 via evidence.md),
// Borg at 12 and 14.
enum _Band { light, moderate, vigorous }

_Band? _band(Target t) {
  final (double moderate, double vigorous) = switch (t.type) {
    TargetType.hrPctMax => (0.64, 0.77),
    TargetType.rpe => (12, 14),
    TargetType.rir || TargetType.none => (double.nan, double.nan),
  };
  if (moderate.isNaN) return null;
  // A rounding hair under a boundary is on it.
  if (t.low + 1e-9 >= vigorous) return _Band.vigorous;
  if (t.low + 1e-9 >= moderate) return _Band.moderate;
  return _Band.light;
}

/// The kind of [block] in a [session], sitting at [place]. [first] says it
/// leads its group, which in an intervals session marks the work rep when
/// its steps carry no targets.
///
/// A set or a hold is strength wherever it sits; anything else in the
/// warm-up or the cool-down is that. In the main part of an intervals
/// session a step whose target starts in the vigorous band is interval
/// work and any other with a target is recovery. In any other session a
/// target starting in the moderate band makes it steady and in the vigorous
/// band tempo; the rest are easy.
StepKind stepKind({
  required SessionKind session,
  required StepPlace place,
  required Block block,
  bool first = true,
}) {
  if (block.duration == null) return StepKind.strength;
  if (place == StepPlace.warmup) return StepKind.warmup;
  if (place == StepPlace.cooldown) return StepKind.cooldown;
  final _Band? band = _band(block.target);
  if (session == SessionKind.intervals) {
    return switch (band) {
      _Band.vigorous => StepKind.intervalWork,
      _Band.moderate || _Band.light => StepKind.recovery,
      null => first ? StepKind.intervalWork : StepKind.recovery,
    };
  }
  return switch (band) {
    _Band.vigorous => StepKind.tempo,
    _Band.moderate => StepKind.steady,
    _Band.light || null => StepKind.easy,
  };
}

final RegExp _repRange = RegExp(r'^(\d{1,3})(?:[–-](\d{1,3}))?$');

/// The bounds of a step the coach gave none, heart rate in whole percent
/// of the maximum; null when nothing bounds it.
///
/// Heart rate: the step's own heart-rate target, else its [kind]'s row.
/// A step that is not cardio ([cardio] false: breathing, mobility,
/// stretching) has no range in the main part and only the row's high end
/// in a warm-up or cool-down, since nobody should be told to get their
/// heart rate up while stretching. Strength has none. With [pregnant] or
/// [hrMeds] (a medicine that holds the heart rate down) there are no
/// heart-rate ranges at all.
///
/// Strength: reps from [defaultRepsSlack] under the planned range to as
/// many over it (none for AMRAP or a hold), and with a planned load, a load
/// within [defaultKgSlack] of it.
StepBounds? defaultBounds(
  Block block,
  StepKind kind, {
  bool cardio = true,
  bool pregnant = false,
  bool hrMeds = false,
}) {
  Range? hr;
  if (!pregnant && !hrMeds && kind != StepKind.strength) {
    if (block.target.type == TargetType.hrPctMax) {
      final int low = (block.target.low * 100).round();
      final int high = (block.target.high * 100).round();
      if (low <= high) hr = Range(low: low, high: high);
    } else if (cardio) {
      hr = Range(low: kind.low, high: kind.high);
    } else if (kind == StepKind.warmup || kind == StepKind.cooldown) {
      hr = Range(high: kind.high);
    }
  }
  Range? reps;
  Range? kg;
  if (kind == StepKind.strength) {
    final RegExpMatch? m = _repRange.firstMatch(
      (block.reps ?? '').replaceFirst(' each side', ''),
    );
    if (m != null) {
      final int low = int.parse(m.group(1)!);
      final int high = int.parse(m.group(2) ?? m.group(1)!);
      reps = Range(
        low: (low - defaultRepsSlack).clamp(0, maxBoundReps),
        high: (high + defaultRepsSlack).clamp(0, maxBoundReps),
      );
    }
    if (block.kg case final double planned when planned > 0) {
      kg = Range(
        low: _out(planned * (1 - defaultKgSlack)),
        high: _out(planned * (1 + defaultKgSlack)),
      );
    }
  }
  if (hr == null && kg == null && reps == null) return null;
  return StepBounds(hr: hr, kg: kg, reps: reps);
}

/// The ceiling a session stops at, in whole percent of the maximum heart
/// rate: the coach's ([coach], `SessionPlan.hrStop`), else
/// [pregnantHrStopPct] with [pregnant], else none with [hrMeds] (a
/// predicted maximum means nothing on a medicine that holds the heart rate
/// down: the coach sets one from a peak reached on it), else
/// [defaultHrStopPct].
int? hrStopPct(int? coach, {bool pregnant = false, bool hrMeds = false}) {
  if (coach != null) return coach;
  if (pregnant) return pregnantHrStopPct;
  if (hrMeds) return null;
  return defaultHrStopPct;
}

/// [pct] percent of [hrMax] in beats per minute, rounded as
/// lib/train/heart.dart's `bpmFor` rounds a target.
int bpmOfPct(num pct, int hrMax) => (pct * hrMax / 100).round();

/// The two intake answers that change the default bounds, read from the
/// person's answers by question id (`IntakeState.answers`): pregnant when
/// `body.pregnancy` holds a choice that starts "Pregnant", on a medicine
/// that holds the heart rate down when `health.hrMeds` is yes. A skipped
/// answer says neither.
({bool pregnant, bool hrMeds}) boundsAnswers(
  Map<String, IntakeAnswer> answers,
) {
  IntakeAnswer? given(String id) {
    final IntakeAnswer? a = answers[id];
    return a == null || a.skipped ? null : a;
  }

  final String choice =
      given('body.pregnancy')?.choices?.firstOrNull?.toLowerCase() ?? '';
  return (
    pregnant: choice.startsWith('pregnant'),
    hrMeds: given('health.hrMeds')?.yes ?? false,
  );
}

/// [plan]'s stop ceiling in beats per minute; null when it has none.
int? stopBpmOf(
  SessionPlan plan,
  int hrMax, {
  bool pregnant = false,
  bool hrMeds = false,
}) {
  final int? pct = hrStopPct(plan.hrStop, pregnant: pregnant, hrMeds: hrMeds);
  return pct == null ? null : bpmOfPct(pct, hrMax);
}

/// What one step is held to while a session runs, at its edges: heart rate
/// in beats per minute, load in kilograms, reps as a count.
class LiveBounds {
  const LiveBounds({required this.kind, this.hr, this.kg, this.reps});

  final StepKind kind;

  /// Beats per minute.
  final Range? hr;
  final Range? kg;
  final Range? reps;

  @override
  bool operator ==(Object other) =>
      other is LiveBounds &&
      other.kind == kind &&
      other.hr == hr &&
      other.kg == kg &&
      other.reps == reps;

  @override
  int get hashCode => Object.hash(kind, hr, kg, reps);
}

/// The bounds [block] is held to: the coach's (`Block.bounds`) where it set
/// any, else [defaultBounds], heart rate turned into beats per minute with
/// [hrMax]. Without [hrMax] there is no heart-rate range.
LiveBounds liveBounds(
  Block block,
  StepKind kind, {
  required int? hrMax,
  bool cardio = true,
  bool pregnant = false,
  bool hrMeds = false,
}) {
  final StepBounds? b =
      block.bounds ??
      defaultBounds(
        block,
        kind,
        cardio: cardio,
        pregnant: pregnant,
        hrMeds: hrMeds,
      );
  final Range? pct = b?.hr;
  return LiveBounds(
    kind: kind,
    hr: pct == null || hrMax == null
        ? null
        : Range(
            low: pct.low == null ? null : bpmOfPct(pct.low!, hrMax),
            high: pct.high == null ? null : bpmOfPct(pct.high!, hrMax),
          ),
    kg: b?.kg,
    reps: b?.reps,
  );
}
