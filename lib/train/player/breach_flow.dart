// One broken bound from start to finish (docs/fitness/coach-contract.md,
// "A breach"), as a small state machine the breach panel draws: a few
// seconds to say a load or rep count was entered wrong, then the coach is
// asked when it may be, then the verdict (the coach's, or the device's own
// with its one-line reason), then doing it. Pure: every wait is an end time
// on the injected clock, checked on each tick as the run's timers are.

import 'package:flutter/foundation.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart' show Decide;
import 'package:tracker/train/coach/talk.dart' show coachBreachTimeout;
import 'package:tracker/train/live/live_heart.dart' show heartZone;
import 'package:tracker/train/model.dart' show kgPerPound;

/// Most breaches a session sends to the coach; past them the device
/// answers itself.
const int maxBreachAsks = 6;

/// How long "Wrong number? Fix it" waits before the breach goes on.
const Duration breachFixWindow = Duration(seconds: 8);

/// The rest the device gives a heart rate above its range.
const int deviceRestSec = 60;

/// What the coach decided on a breach turn: its `decide`, its message, and
/// whether a change to the session came with it and was made.
typedef CoachAnswer = ({Decide decide, String? message, bool edited});

/// Asks the coach about [breach]; null for no decision the device accepts.
typedef AskCoach = Future<CoachAnswer?> Function(Breach breach);

enum BreachStage {
  /// A load or rep count: a few seconds to say the number was wrong.
  fixing,

  /// Waiting on the coach, at most [coachBreachTimeout].
  asking,

  /// The verdict is in and waits for its one button.
  verdict,

  /// A rest counting down; the session resumes at its end.
  resting,

  /// The session was ended; the panel stays until its button.
  ended,
}

/// Why the device answered a breach itself.
enum NoCoach {
  /// The coach cannot be called from here, or did not answer in time.
  unreachable('Your coach couldn’t be reached'),

  /// A heart-rate breach while Health is not shared under the words that
  /// name the heart rate during a session.
  notShared('Your coach isn’t sent your heart rate'),

  /// Past [maxBreachAsks] this session.
  tooMany('Your coach has answered six times this session');

  const NoCoach(this.words);

  /// The line the panel shows above the device's own reason.
  final String words;
}

/// Where a verdict to go to the cool-down leads from here.
enum CoolNext {
  /// A cool-down is ahead: the session jumps to it.
  cooldown,

  /// Already in the cool-down: it carries on.
  carryOn,

  /// The session has no cool-down: it ends.
  end,
}

/// What a session does about a breach: the run's operations, which the
/// flow calls as its stages are reached.
abstract interface class BreachDoer {
  CoolNext get coolNext;

  /// The number was entered wrong: the breach is void and the set is to be
  /// corrected.
  void fix(Breach breach);

  /// Resume; with [loosen] the bound moves out to what was measured.
  void carryOn(Breach breach, {required bool loosen});
  void skip(Breach breach);
  void cooldown(Breach breach);

  /// End the session as ended early.
  void end(Breach breach);
}

/// What a whole session's breaches share: how many went to the coach, how
/// often the device has answered each heart-rate kind, and what was
/// decided each time, for the log.
class BreachBook {
  /// Breaches sent to the coach so far.
  int asked = 0;
  int _high = 0;
  int _stop = 0;

  /// Oldest first; a log keeps the first `maxLogBreaches`.
  final List<BreachRecord> records = <BreachRecord>[];

  bool get canAsk => asked < maxBreachAsks;

  /// The device's own answer to a breach of [kind], counting it: a heart
  /// rate above its range rests [deviceRestSec] and the second time goes
  /// to the cool-down; over the stop ceiling goes to the cool-down and the
  /// second time ends the session; anything else carries on.
  ({BreachVerdict verdict, int? restSec, String why}) answer(BreachKind kind) {
    switch (kind) {
      case BreachKind.hrHigh:
        _high++;
        return _high == 1
            ? (
                verdict: BreachVerdict.rest,
                restSec: deviceRestSec,
                why:
                    'Your heart rate stayed above this step’s range. Rest '
                    'a minute, then go on a little easier.',
              )
            : (
                verdict: BreachVerdict.cooldown,
                restSec: null,
                why:
                    'Above your range twice this session. That’s the hard '
                    'work done for today.',
              );
      case BreachKind.hrStop:
        _stop++;
        return _stop == 1
            ? (
                verdict: BreachVerdict.cooldown,
                restSec: null,
                why:
                    'Your heart rate held over your limit for the session. '
                    'Easy from here.',
              )
            : (
                verdict: BreachVerdict.end,
                restSec: null,
                why:
                    'Over your limit a second time. That’s enough for '
                    'today.',
              );
      case BreachKind.hrLow:
        return (
          verdict: BreachVerdict.carryOn,
          restSec: null,
          why:
              'Under this step’s range. Pick it up if it feels easy; if '
              'it already feels right, carry on.',
        );
      case BreachKind.kgHigh:
        return (
          verdict: BreachVerdict.carryOn,
          restSec: null,
          why:
              'Heavier than planned. Carry on if the set felt right; your '
              'coach sees the load afterwards.',
        );
      case BreachKind.kgLow:
        return (
          verdict: BreachVerdict.carryOn,
          restSec: null,
          why:
              'Lighter than planned. Carry on; your coach sees the load '
              'afterwards.',
        );
      case BreachKind.repsHigh:
        return (
          verdict: BreachVerdict.carryOn,
          restSec: null,
          why:
              'More reps than planned. Carry on; your coach sees the '
              'count afterwards.',
        );
      case BreachKind.repsLow:
        return (
          verdict: BreachVerdict.carryOn,
          restSec: null,
          why:
              'Fewer reps than planned. Take the whole rest before the '
              'next set.',
        );
    }
  }
}

/// Everything the breach panel shows, as it is now.
@immutable
class BreachPanel {
  const BreachPanel({
    required this.kind,
    required this.value,
    required this.unit,
    required this.stage,
    this.low,
    this.high,
    this.outside,
    this.stopBpm,
    this.hrMax,
    this.left,
    this.of,
    this.verdict,
    this.by,
    this.why,
    this.message,
    this.noCoach,
    this.edited = false,
    this.button,
    this.coolNext = CoolNext.cooldown,
  });

  final BreachKind kind;

  /// What was measured and the range it broke, in [unit]: beats per
  /// minute, the person's unit of load, or reps. Over the stop ceiling,
  /// [high] is the ceiling and [low] is absent.
  final num value;
  final num? low;
  final num? high;

  /// "bpm", "kg", "lb" or "reps".
  final String unit;

  /// How long the heart rate had stayed outside; null for a set.
  final Duration? outside;

  /// The session's stop ceiling in beats per minute, when it has one.
  final int? stopBpm;

  /// The maximum heart rate the session's zones are shares of, when known.
  final int? hrMax;

  /// The heart-rate zone, 1 to 5, of [value] for a heart-rate kind; null
  /// for a set or without [hrMax].
  int? get zone => kind.heart && hrMax != null && hrMax! > 0
      ? heartZone(value.round(), hrMax!)
      : null;

  final BreachStage stage;

  /// Time left of [of], while fixing, asking or resting.
  final Duration? left;
  final Duration? of;

  /// Set from the verdict stage on.
  final BreachVerdict? verdict;
  final BreachBy? by;

  /// The coach's reason, or the device's own one line.
  final String? why;

  /// The coach's message.
  final String? message;

  /// Why the device answered, when it did.
  final NoCoach? noCoach;

  /// The coach changed the steps ahead with its verdict.
  final bool edited;

  /// The one button's label; null while asking, which has none.
  final String? button;

  /// Where a cool-down verdict leads.
  final CoolNext coolNext;

  /// "Heart rate above your range".
  String get headline => switch (kind) {
    BreachKind.hrHigh => 'Heart rate above your range',
    BreachKind.hrLow => 'Heart rate below your range',
    BreachKind.hrStop => 'Heart rate over your limit',
    BreachKind.kgHigh => 'Heavier than planned',
    BreachKind.kgLow => 'Lighter than planned',
    BreachKind.repsHigh => 'More reps than planned',
    BreachKind.repsLow => 'Fewer reps than planned',
  };

  static String _n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  /// "168 bpm", "17.5 kg", "5 reps".
  String get valueWords => '${_n(value)} $unit';

  /// "120–140 bpm", "up to 140 bpm", "at least 6 reps"; over the stop
  /// ceiling "limit 196 bpm".
  String get rangeWords {
    if (kind == BreachKind.hrStop) return 'limit ${_n(high ?? value)} $unit';
    return switch ((low, high)) {
      (final num l, final num h) => '${_n(l)}–${_n(h)} $unit',
      (null, final num h) => 'up to ${_n(h)} $unit',
      (final num l, null) => 'at least ${_n(l)} $unit',
      (null, null) => '',
    };
  }

  /// "Carry on", "Rest", "Skip this exercise": the verdict in words; null
  /// before there is one.
  String? get verdictWords => switch (verdict) {
    null => null,
    BreachVerdict.carryOn => 'Carry on',
    BreachVerdict.rest => 'Rest',
    BreachVerdict.ease => 'Ease off',
    BreachVerdict.push => 'Pick it up',
    BreachVerdict.skip => 'Skip this exercise',
    BreachVerdict.cooldown => switch (coolNext) {
      CoolNext.cooldown => 'Go to the cool-down',
      CoolNext.carryOn => 'Finish the cool-down',
      CoolNext.end => 'End the session',
    },
    BreachVerdict.end => 'End the session',
  };
}

/// One breach, from the panel opening to its closing. Make it, then
/// [start] it; [tick] it with the run; draw [panel]; its buttons call
/// [act], [fix], [keep] and [end]. Once [over] the panel closes.
class BreachFlow {
  BreachFlow({
    required this.breach,
    required BreachBook book,
    required BreachDoer doer,
    required DateTime Function() now,
    AskCoach? ask,
    this.heartShared = false,
    this.inPounds = false,
    this.stopBpm,
    this.hrMax,
    this.fixable = true,
    this.onChange,
  }) : _book = book,
       _doer = doer,
       _now = now,
       _ask = ask;

  static const String fixLabel = 'Wrong number? Fix it';
  static const String keepLabel = 'It’s right';
  static const String endLabel = 'End session';
  static const String carryOnLabel = 'Carry on';
  static const String skipLabel = 'Skip this exercise';
  static const String cooldownLabel = 'Go to cool-down';
  static const String resumeLabel = 'Resume now';
  static const String closeLabel = 'Done';
  static const String askingLine = 'Asking your coach';

  final Breach breach;
  final BreachBook _book;
  final BreachDoer _doer;
  final DateTime Function() _now;
  final AskCoach? _ask;

  /// Whether Health is shared under the words that name the heart rate
  /// during a session: without it a heart-rate breach is never sent.
  final bool heartShared;

  /// Loads shown in pounds.
  final bool inPounds;
  final int? stopBpm;

  /// The maximum heart rate the zones are shares of, for the panel.
  final int? hrMax;

  /// Whether a load or rep count gets its "Wrong number? Fix it" seconds:
  /// false for a set already corrected once.
  final bool fixable;

  /// Called after each change of [panel] that no call of the caller's own
  /// made: the coach's answer arriving.
  final VoidCallback? onChange;

  BreachStage _stage = BreachStage.asking;
  DateTime? _until;
  Duration? _of;
  bool _started = false;
  bool _over = false;
  int _turn = 0;

  BreachVerdict? _verdict;
  BreachBy? _by;
  String? _why;
  String? _message;
  NoCoach? _noCoach;
  bool _edited = false;

  /// The panel has closed: the breach is dealt with.
  bool get over => _over;

  /// Waiting on the coach: only now is a `decide` taken.
  bool get asking => _started && !_over && _stage == BreachStage.asking;

  /// The verdict, once there is one.
  BreachVerdict? get verdict => _verdict;

  /// Whether a Resume or Done tapped on the Watch stands in for the one
  /// button: once a verdict waits on it, and during a rest. The Watch has
  /// no panel, and the verdict leaves nothing else to choose but ending.
  bool get wristActs =>
      _started &&
      !_over &&
      (_stage == BreachStage.resting || _stage == BreachStage.verdict);

  /// When the wait under way ends; null when nothing counts.
  DateTime? get until => _over ? null : _until;

  void start() {
    if (_started) return;
    _started = true;
    if (fixable && !breach.kind.heart) {
      _stage = BreachStage.fixing;
      _wait(breachFixWindow);
    } else {
      _toCoach();
    }
  }

  /// Ends whatever wait has run out: the fixing seconds, the coach's 30,
  /// a rest. True when that moved the flow on.
  bool tick() {
    final DateTime? until = _until;
    if (!_started || _over || until == null || _now().isBefore(until)) {
      return false;
    }
    switch (_stage) {
      case BreachStage.fixing:
        _toCoach();
      case BreachStage.asking:
        _turn++;
        _device(NoCoach.unreachable);
      case BreachStage.resting:
        _close(() => _doer.carryOn(breach, loosen: false));
      case BreachStage.verdict || BreachStage.ended:
        return false;
    }
    return true;
  }

  /// "Wrong number? Fix it": the breach is void and the set is corrected.
  void fix() {
    if (!_started || _over || _stage != BreachStage.fixing) return;
    _close(() => _doer.fix(breach));
  }

  /// "It’s right": no need to wait out the fixing seconds.
  void keep() {
    if (!_started || _over || _stage != BreachStage.fixing) return;
    _toCoach();
  }

  /// The one button.
  void act() {
    if (!_started || _over) return;
    switch (_stage) {
      case BreachStage.fixing:
        fix();
      case BreachStage.asking:
        break;
      case BreachStage.verdict:
        _close(switch (_verdict!) {
          BreachVerdict.carryOn => () => _doer.carryOn(breach, loosen: true),
          // The coach's change ahead is what moves the range; with none
          // this is a carry on.
          BreachVerdict.ease ||
          BreachVerdict.push => () => _doer.carryOn(breach, loosen: !_edited),
          BreachVerdict.skip => () => _doer.skip(breach),
          BreachVerdict.cooldown => () => _doer.cooldown(breach),
          // Neither waits in this stage: a rest counts down and an end is
          // done as it is decided.
          BreachVerdict.rest ||
          BreachVerdict.end => () => _doer.carryOn(breach, loosen: false),
        });
      case BreachStage.resting:
        _close(() => _doer.carryOn(breach, loosen: false));
      case BreachStage.ended:
        _close(() {});
    }
  }

  /// The person ends the session, at any stage.
  void end() {
    if (!_started || _over) return;
    if (_stage == BreachStage.ended) {
      _close(() {});
      return;
    }
    _turn++;
    // Nobody had decided yet: the log still says how the breach ended.
    if (_verdict == null) {
      _record(BreachVerdict.end, BreachBy.device);
    }
    _close(() => _doer.end(breach));
  }

  BreachPanel get panel {
    final bool load =
        breach.kind == BreachKind.kgHigh || breach.kind == BreachKind.kgLow;
    num shown(num v) => load && inPounds
        ? (v / kgPerPound * 2).round() / 2
        : load
        ? (v * 100).round() / 100
        : v;
    final DateTime? until = _over ? null : _until;
    final Duration? left = until?.difference(_now());
    final CoolNext cool = _doer.coolNext;
    return BreachPanel(
      kind: breach.kind,
      value: shown(breach.value),
      low: breach.low == null ? null : shown(breach.low!),
      high: breach.high == null ? null : shown(breach.high!),
      unit: breach.kind.heart
          ? 'bpm'
          : load
          ? (inPounds ? 'lb' : 'kg')
          : 'reps',
      outside: breach.outside,
      stopBpm: stopBpm,
      hrMax: hrMax,
      stage: _stage,
      left: left == null
          ? null
          : left.isNegative
          ? Duration.zero
          : left,
      of: until == null ? null : _of,
      verdict: _verdict,
      by: _by,
      why: _why,
      message: _message,
      noCoach: _noCoach,
      edited: _edited,
      coolNext: cool,
      button: switch (_stage) {
        BreachStage.fixing => fixLabel,
        BreachStage.asking => null,
        BreachStage.resting => resumeLabel,
        BreachStage.ended => closeLabel,
        BreachStage.verdict => switch (_verdict!) {
          BreachVerdict.skip => skipLabel,
          BreachVerdict.cooldown => switch (cool) {
            CoolNext.cooldown => cooldownLabel,
            CoolNext.carryOn => carryOnLabel,
            CoolNext.end => endLabel,
          },
          _ => carryOnLabel,
        },
      },
    );
  }

  void _wait(Duration d) {
    _of = d;
    _until = _now().add(d);
  }

  void _toCoach() {
    final AskCoach? ask = _ask;
    final NoCoach? no = ask == null
        ? NoCoach.unreachable
        : breach.kind.heart && !heartShared
        ? NoCoach.notShared
        : !_book.canAsk
        ? NoCoach.tooMany
        : null;
    if (no != null) {
      _device(no);
      return;
    }
    _book.asked++;
    _stage = BreachStage.asking;
    _wait(coachBreachTimeout);
    final int turn = ++_turn;
    Future<CoachAnswer?>.sync(() => ask!(breach)).then(
      (CoachAnswer? a) => _answered(turn, a),
      onError: (Object _) => _answered(turn, null),
    );
  }

  // The coach's answer, unless the device has answered meanwhile.
  void _answered(int turn, CoachAnswer? answer) {
    if (_over || _stage != BreachStage.asking || turn != _turn) return;
    if (answer == null) {
      _device(NoCoach.unreachable);
    } else {
      _edited = answer.edited;
      _message = answer.message;
      _decided(
        answer.decide.verdict,
        BreachBy.coach,
        why: answer.decide.why,
        restSec: answer.decide.restSec,
      );
    }
    onChange?.call();
  }

  void _device(NoCoach why) {
    final ({BreachVerdict verdict, int? restSec, String why}) own = _book
        .answer(breach.kind);
    _noCoach = why;
    _decided(own.verdict, BreachBy.device, why: own.why, restSec: own.restSec);
  }

  void _record(BreachVerdict verdict, BreachBy by) => _book.records.add(
    BreachRecord(
      kind: breach.kind,
      step: breach.step,
      value: breach.value,
      verdict: verdict,
      by: by,
    ),
  );

  void _decided(
    BreachVerdict verdict,
    BreachBy by, {
    required String why,
    int? restSec,
  }) {
    _verdict = verdict;
    _by = by;
    _why = why;
    _record(verdict, by);
    switch (verdict) {
      case BreachVerdict.rest:
        _stage = BreachStage.resting;
        _wait(Duration(seconds: restSec ?? deviceRestSec));
      case BreachVerdict.end:
        _stage = BreachStage.ended;
        _until = null;
        _doer.end(breach);
      case BreachVerdict.carryOn ||
          BreachVerdict.ease ||
          BreachVerdict.push ||
          BreachVerdict.skip ||
          BreachVerdict.cooldown:
        _stage = BreachStage.verdict;
        _until = null;
    }
  }

  void _close(void Function() then) {
    _over = true;
    _until = null;
    then();
  }
}
