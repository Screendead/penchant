// What one applied change to the plan changed, as three short pieces of
// text the device shows beside the coach's words: the thing, its value
// before, its value after. Made when the action is applied, where both
// values are in hand, and kept on the coach message's outcome
// (`ActionOutcome.what`, `was`, `now`). Never sent.

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart' show kgPerPound;

class OutcomeChange {
  const OutcomeChange({required this.what, this.was, required this.now});

  final String what;

  /// Null when there was nothing before (a week written for the first time).
  final String? was;
  final String now;
}

/// A load as the person reads it: kilograms to two places, or pounds to the
/// half, without a trailing zero.
String loadWords(double kg, {bool inPounds = false}) {
  final double shown = inPounds
      ? (kg / kgPerPound * 2).round() / 2
      : (kg * 100).round() / 100;
  final String number = shown == shown.roundToDouble()
      ? '${shown.round()}'
      : '$shown';
  return '$number ${inPounds ? 'lb' : 'kg'}';
}

/// A rest between sets, in seconds as a session lists it: "90 s". From five
/// minutes, as [secondsWords].
String restWords(int seconds) =>
    seconds < 300 ? '$seconds s' : secondsWords(seconds);

/// A step's reps as shown: a range with a dash, "8–12", not the hyphen it is
/// stored with.
String repsWords(String reps) => reps.replaceAll('-', '–');

/// "45 s", "20 min", "1 min 30 s".
String secondsWords(int seconds) {
  final int minutes = seconds ~/ 60;
  final int rest = seconds % 60;
  if (minutes == 0) return '$rest s';
  return rest == 0 ? '$minutes min' : '$minutes min $rest s';
}

String _span(num? low, num? high, String Function(num value) word) =>
    low != null && high != null
    ? (low == high ? word(low) : '${_bare(low)}–${word(high)}')
    : low != null
    ? 'from ${word(low)}'
    : 'to ${word(high!)}';

String _bare(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

String _zoneWords(Zone z) {
  final String span = z.low == z.high ? '${z.low}' : '${z.low}–${z.high}';
  return switch (z.type) {
    ZoneType.hr => '$span% of max',
    ZoneType.rpe => 'effort $span',
    ZoneType.rir => '$span in reserve',
  };
}

String _boundsWords(StepBounds? b, bool inPounds) {
  if (b == null) return 'None';
  return <String>[
    if (b.hr case final Range r)
      '${_span(r.low, r.high, (num v) => '${_bare(v)}%')} of max',
    if (b.kg case final Range r)
      _span(
        r.low == null
            ? null
            : inPounds
            ? (r.low! / kgPerPound * 2).round() / 2
            : r.low,
        r.high == null
            ? null
            : inPounds
            ? (r.high! / kgPerPound * 2).round() / 2
            : r.high,
        (num v) => '${_bare(v)} ${inPounds ? 'lb' : 'kg'}',
      ),
    if (b.reps case final Range r)
      _span(r.low, r.high, (num v) => '${_bare(v)} reps'),
  ].join(' · ');
}

String _key(Object? json) => '$json';

/// What turning step [was] into [now] changed; null when nothing a person
/// would see did. [name] is the step's name; [roundsWas] and [roundsNow]
/// its group's rounds.
OutcomeChange? doseChange(
  StepSpec was,
  StepSpec now, {
  required String name,
  int? roundsWas,
  int? roundsNow,
  bool inPounds = false,
}) {
  final List<(String, String)> parts = <(String, String)>[];
  String dose(StepSpec x) => x.sets == null
      ? (x.reps == null ? 'None' : repsWords(x.reps!))
      : x.reps == null
      ? '${x.sets} sets'
      : '${x.sets} × ${repsWords(x.reps!)}';
  if (was.sets != now.sets || was.reps != now.reps) {
    parts.add((dose(was), dose(now)));
  }
  if (was.kg != now.kg) {
    parts.add((
      was.kg == null ? 'No load' : loadWords(was.kg!, inPounds: inPounds),
      now.kg == null ? 'No load' : loadWords(now.kg!, inPounds: inPounds),
    ));
  }
  if (was.seconds != now.seconds) {
    parts.add((
      was.seconds == null ? 'None' : secondsWords(was.seconds!),
      now.seconds == null ? 'None' : secondsWords(now.seconds!),
    ));
  }
  if (_key(was.zone?.toJson()) != _key(now.zone?.toJson())) {
    parts.add((
      was.zone == null ? 'None' : _zoneWords(was.zone!),
      now.zone == null ? 'None' : _zoneWords(now.zone!),
    ));
  }
  if (roundsWas != roundsNow && roundsWas != null && roundsNow != null) {
    parts.add(('$roundsWas rounds', '$roundsNow rounds'));
  }
  final bool rest = was.restSec != now.restSec;
  final bool bounds = _key(was.bounds?.toJson()) != _key(now.bounds?.toJson());
  if (parts.isEmpty && rest) {
    return OutcomeChange(
      what: '$name, rest',
      was: was.restSec == null ? 'None' : restWords(was.restSec!),
      now: now.restSec == null ? 'None' : restWords(now.restSec!),
    );
  }
  if (parts.isEmpty && bounds) {
    return OutcomeChange(
      what: '$name, range',
      was: _boundsWords(was.bounds, inPounds),
      now: _boundsWords(now.bounds, inPounds),
    );
  }
  if (parts.isEmpty) return null;
  if (rest) {
    parts.add((
      was.restSec == null ? 'no rest' : '${restWords(was.restSec!)} rest',
      now.restSec == null ? 'no rest' : '${restWords(now.restSec!)} rest',
    ));
  }
  return OutcomeChange(
    what: name,
    was: <String>[for (final (String a, _) in parts) a].join(' · '),
    now: <String>[for (final (_, String b) in parts) b].join(' · '),
  );
}
