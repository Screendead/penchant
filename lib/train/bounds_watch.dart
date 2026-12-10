// The session under way watched against its bounds
// (docs/fitness/coach-contract.md, "Bounds"): fed each heart reading and
// each confirmed set, it says when a bound is broken. Pure: the clock is
// handed in, and every heart-rate figure is beats per minute.

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/live/live_heart.dart';

/// The stop ceiling is broken by a heart rate at or over it for this long.
const Duration stopWindow = Duration(seconds: 20);

/// Readings a sustained stretch needs before it counts, for the stop
/// ceiling and a step's range alike.
const int sustainedReadings = 3;

/// Readings further apart than this are not one stretch: the Watch was out
/// of reach, and nothing says where the heart rate was meanwhile.
const Duration sustainedGap = Duration(seconds: 20);

/// How far under the ceiling a reading must be before the stop can fire
/// again.
const int stopSettleBpm = 10;

// A stretch of readings all on one side of a line.
class _Stretch {
  DateTime? from;
  DateTime? last;
  int n = 0;
  int sum = 0;

  void reset() {
    from = null;
    last = null;
    n = 0;
    sum = 0;
  }

  void add(int bpm, DateTime at) {
    if (last case final DateTime l when at.difference(l) > sustainedGap) {
      reset();
    }
    from ??= at;
    last = at;
    n++;
    sum += bpm;
  }

  Duration get length => from == null ? Duration.zero : last!.difference(from!);

  int get mean => (sum / n).round();
}

/// Watches one session. Tell it each step as it begins ([enter], and
/// [began] when a lead-in ends), each pause and resume, each heart reading
/// ([reading]) and each confirmed set ([setDone]); each answers with the
/// [Breach] it made, if any.
///
/// A step's heart-rate range is broken when every reading stayed outside it,
/// on one side, for its kind's window, not counting the step's first
/// [boundQuiet] ([boundQuietWorkHigh] for the high end of an interval's
/// work). Each step and kind breaks at most once a session. The stop
/// ceiling is broken by [stopWindow] at or over it, whatever the step, and
/// can break again once a reading is [stopSettleBpm] under it. Nothing is
/// judged while paused.
class BoundsWatch {
  BoundsWatch({required DateTime Function() now, this.stopBpm}) : _now = now;

  final DateTime Function() _now;

  /// The session's stop ceiling in beats per minute; null for none.
  final int? stopBpm;

  final HeartGate _gate = HeartGate();

  int? _step;
  int _round = 1;
  LiveBounds? _bounds;

  // When the step's work began; null in its lead-in.
  DateTime? _workFrom;
  DateTime? _pausedAt;

  final Set<(int, BreachKind)> _fired = <(int, BreachKind)>{};
  final Map<(int, BreachKind), num> _loose = <(int, BreachKind), num>{};
  int _count = 0;

  int _side = 0;
  final _Stretch _out = _Stretch();

  bool _armed = true;
  DateTime? _rearmedAt;
  final _Stretch _over = _Stretch();

  /// Breaches so far this session, not counting any taken back.
  int get count => _count;

  bool get paused => _pausedAt != null;

  /// The current step's bounds as they are judged now: those it entered
  /// with, widened by each [loosen].
  LiveBounds? get bounds {
    final LiveBounds? b = _bounds;
    final int? step = _step;
    return b == null || step == null ? b : _widened(step, b);
  }

  /// 1 while the heart rate is above the step's range, -1 below, 0 inside
  /// (or not judged), and for how long it has been.
  int get side => _side;
  Duration get outside => _out.length;

  LiveBounds _widened(int step, LiveBounds b) {
    Range? widen(Range? r, BreachKind over, BreachKind under) {
      if (r == null) return null;
      num? low = r.low;
      num? high = r.high;
      if (_loose[(step, over)] case final num v when high != null && v > high) {
        high = v;
      }
      if (_loose[(step, under)] case final num v when low != null && v < low) {
        low = v;
      }
      return Range(low: low, high: high);
    }

    return LiveBounds(
      kind: b.kind,
      hr: widen(b.hr, BreachKind.hrHigh, BreachKind.hrLow),
      kg: widen(b.kg, BreachKind.kgHigh, BreachKind.kgLow),
      reps: widen(b.reps, BreachKind.repsHigh, BreachKind.repsLow),
    );
  }

  void _resetRange() {
    _side = 0;
    _out.reset();
  }

  /// A step begins: [step] is its index in `SessionSpec.steps`, [round]
  /// tells one pass of a repeated group from the next, and [leadIn] says
  /// its work has not begun (then [began] says when it does). A strength
  /// exercise is one stretch across its sets and rests: entering the same
  /// step and round again does not start it over.
  void enter(
    int step,
    LiveBounds bounds, {
    int round = 1,
    bool leadIn = false,
  }) {
    final bool carriesOn =
        step == _step &&
        round == _round &&
        bounds.kind == StepKind.strength &&
        _bounds?.kind == StepKind.strength;
    _step = step;
    _round = round;
    _bounds = bounds;
    if (carriesOn) return;
    _workFrom = leadIn ? null : _now();
    _resetRange();
  }

  /// The step's lead-in is over.
  void began() {
    if (_workFrom != null) return;
    _workFrom = _now();
    _resetRange();
  }

  /// The current step's bounds changed under it (the coach's `adjust_dose`):
  /// the step's quiet seconds are not started over.
  void rangeMoved(LiveBounds bounds) {
    _bounds = bounds;
    _resetRange();
  }

  /// `carry_on`: the bound [breach] broke moves out to what was measured,
  /// for that step, for the rest of this session.
  void loosen(Breach breach) {
    if (breach.kind == BreachKind.hrStop) return;
    _loose[(breach.step, breach.kind)] = breach.value;
    _resetRange();
  }

  /// [breach] never happened (the number was entered wrong): its step and
  /// kind can break again, and it is not counted.
  void retract(Breach breach) {
    if (_fired.remove((breach.step, breach.kind)) && _count > 0) _count--;
  }

  void pause() => _pausedAt ??= _now();

  /// The time paused is not part of the step, and a sustained stretch
  /// starts again from here.
  void resume() {
    final DateTime? at = _pausedAt;
    if (at == null) return;
    _pausedAt = null;
    if (_workFrom case final DateTime from) {
      _workFrom = from.add(_now().difference(from.isAfter(at) ? from : at));
    }
    _resetRange();
    _over.reset();
  }

  /// A heart reading of [bpm], taken at [at].
  Breach? reading(int bpm, DateTime at) {
    if (!_gate.takes(bpm, at)) return null;
    return _stop(bpm, at) ?? _range(bpm, at);
  }

  Breach? _stop(int bpm, DateTime at) {
    final int? ceiling = stopBpm;
    if (ceiling == null) return null;
    if (bpm < ceiling) {
      _over.reset();
      if (!_armed && bpm <= ceiling - stopSettleBpm) {
        _armed = true;
        _rearmedAt = at;
      }
      return null;
    }
    if (paused) {
      _over.reset();
      return null;
    }
    _over.add(bpm, at);
    if (!_armed || _over.n < sustainedReadings || _over.length < stopWindow) {
      return null;
    }
    _armed = false;
    return _fire(
      BreachKind.hrStop,
      _step ?? 0,
      value: _over.mean,
      high: ceiling,
      outside: _over.length,
    );
  }

  Breach? _range(int bpm, DateTime at) {
    final LiveBounds? b = bounds;
    final Range? r = b?.hr;
    final DateTime? from = _workFrom;
    final int? step = _step;
    if (paused || b == null || r == null || from == null || step == null) {
      _resetRange();
      return null;
    }
    final int side = r.high != null && bpm > r.high!
        ? 1
        : r.low != null && bpm < r.low!
        ? -1
        : 0;
    final Duration quiet = side > 0 && b.kind == StepKind.intervalWork
        ? boundQuietWorkHigh
        : boundQuiet;
    if (side == 0 || at.isBefore(from.add(quiet))) {
      _resetRange();
      return null;
    }
    if (side != _side) _resetRange();
    _side = side;
    _out.add(bpm, at);
    final BreachKind kind = side > 0 ? BreachKind.hrHigh : BreachKind.hrLow;
    if (_out.n < sustainedReadings ||
        _out.length < b.kind.window ||
        _fired.contains((step, kind))) {
      return null;
    }
    return _fire(
      kind,
      step,
      value: _out.mean,
      low: r.low,
      high: r.high,
      outside: _out.length,
    );
  }

  /// A set of the current step was confirmed with [reps] at [kg]. A load
  /// outside its range is said before a rep count outside its own: the
  /// load is usually why.
  Breach? setDone({int? reps, double? kg}) {
    final int? step = _step;
    final LiveBounds? b = _bounds;
    if (step == null || b == null) return null;
    return setDoneAt(step, b, reps: reps, kg: kg);
  }

  /// As [setDone], for a set of [step] held to [bounds]: a set corrected
  /// after the session moved on.
  Breach? setDoneAt(int step, LiveBounds bounds, {int? reps, double? kg}) {
    final LiveBounds b = _widened(step, bounds);
    Breach? check(num? v, Range? r, BreachKind over, BreachKind under) {
      if (v == null || r == null) return null;
      final BreachKind? kind = r.high != null && v > r.high!
          ? over
          : r.low != null && v < r.low!
          ? under
          : null;
      if (kind == null || _fired.contains((step, kind))) return null;
      return _fire(kind, step, value: v, low: r.low, high: r.high);
    }

    return check(kg, b.kg, BreachKind.kgHigh, BreachKind.kgLow) ??
        check(reps, b.reps, BreachKind.repsHigh, BreachKind.repsLow);
  }

  /// The Watch's own check broke the stop ceiling at [bpm] (it runs with
  /// the phone asleep). The same stop as this side's: whichever says it
  /// first counts, and the other is dropped until the heart rate has
  /// settled and the check is armed again. [at] is when the Watch fired,
  /// so a report that arrives late, of a stop already answered here, is
  /// dropped too. Not taken while paused: this side's own check runs again
  /// on resume.
  Breach? watchStop(int bpm, {DateTime? at}) {
    if (paused || !_armed) return null;
    if (at != null && _rearmedAt != null && !at.isAfter(_rearmedAt!)) {
      return null;
    }
    _armed = false;
    _over.reset();
    return _fire(BreachKind.hrStop, _step ?? 0, value: bpm, high: stopBpm);
  }

  Breach _fire(
    BreachKind kind,
    int step, {
    required num value,
    num? low,
    num? high,
    Duration? outside,
  }) {
    if (kind != BreachKind.hrStop) _fired.add((step, kind));
    _count++;
    return Breach(
      kind: kind,
      step: step,
      value: value,
      low: low,
      high: high,
      count: _count,
      outside: outside,
    );
  }
}
