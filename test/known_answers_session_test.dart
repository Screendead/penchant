// Writes the session engine's and the foods' known-answer vectors from the
// real Dart code: each step's kind and bounds, the player's steps over the
// programme's sessions, the bounds watch fed scripted readings and sets, the
// device's own answer to a breach; and a saved food's figures per 100, the
// check on them, the saved foods list at its limits, an amount of a food,
// a day's totals and the meal guide. Skipped unless a directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_session_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// Every input is recorded beside its output as plain JSON, and nothing draws
// from Random or the clock. test/known_answers_reverse_test.dart makes these
// sets again in memory and compares them with the committed files.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/bounds_watch.dart';
import 'package:tracker/train/coach/actions.dart' show SaveFood;
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/player/breach_flow.dart' show BreachBook;
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/programme.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _generator = 'test/known_answers_session_test.dart';

Map<String, Object?> _set(String pins, List<Map<String, Object?>> cases) =>
    <String, Object?>{'generator': _generator, 'pins': pins, 'cases': cases};

// --- Session --------------------------------------------------------------

// A block as these cases give it: only the fields the bounds read.
Map<String, Object?> _blockJson(Block b) => <String, Object?>{
  'name': b.name,
  'seconds': ?b.duration?.inSeconds,
  'sets': ?b.sets,
  'reps': ?b.reps,
  'restSeconds': ?b.restSeconds,
  'kg': ?b.kg,
  'variant': ?b.variant,
  'target': <String, Object?>{
    'type': b.target.type.name,
    'low': b.target.low,
    'high': b.target.high,
  },
  'bounds': ?b.bounds?.toJson(),
};

Block _timed(String name, int seconds, [Target target = const Target.none()]) =>
    Block(
      name: name,
      duration: Duration(seconds: seconds),
      target: target,
    );

Block _lift(String name, {String? reps, double? kg, StepBounds? bounds}) =>
    Block(name: name, sets: 3, reps: reps, kg: kg, bounds: bounds);

final List<Block> _kindBlocks = <Block>[
  _timed('No target', 300),
  _timed('Light heart', 300, const Target(TargetType.hrPctMax, 0.6, 0.7)),
  _timed('Moderate heart', 300, const Target(TargetType.hrPctMax, 0.64, 0.75)),
  _timed(
    'Hair under moderate',
    300,
    const Target(TargetType.hrPctMax, 0.6399999999995, 0.75),
  ),
  _timed('Vigorous heart', 300, const Target(TargetType.hrPctMax, 0.77, 0.87)),
  _timed(
    'Just under vigorous',
    300,
    const Target(TargetType.hrPctMax, 0.7699, 0.87),
  ),
  _timed('Light effort', 300, const Target(TargetType.rpe, 11, 12)),
  _timed('Moderate effort', 300, const Target(TargetType.rpe, 12, 13)),
  _timed('Vigorous effort', 300, const Target(TargetType.rpe, 14, 16)),
  _timed('Reps in reserve', 300, const Target(TargetType.rir, 1, 2)),
  _lift('Goblet squat', reps: '8–12'),
];

Map<String, Object?> _stepKinds() {
  final List<Map<String, Object?>> cases = <Map<String, Object?>>[];
  for (final SessionKind session in <SessionKind>[
    SessionKind.walk,
    SessionKind.easy,
    SessionKind.intervals,
    SessionKind.strength,
  ]) {
    for (final StepPlace place in StepPlace.values) {
      for (final Block b in _kindBlocks) {
        for (final bool first in <bool>[true, false]) {
          if (!first &&
              (session != SessionKind.intervals || place != StepPlace.main)) {
            continue;
          }
          cases.add(<String, Object?>{
            'name': '${session.name}-${place.name}-${b.name}-first-$first',
            'session': session.name,
            'place': place.name,
            'first': first,
            'block': _blockJson(b),
            'kind': stepKind(
              session: session,
              place: place,
              block: b,
              first: first,
            ).name,
          });
        }
      }
    }
  }
  return _set('stepKind over each session kind, place and target', cases);
}

Map<String, Object?> _defaultBounds() {
  final List<Map<String, Object?>> cases = <Map<String, Object?>>[];
  void add(
    String name,
    Block b,
    StepKind kind, {
    bool cardio = true,
    bool pregnant = false,
    bool hrMeds = false,
  }) => cases.add(<String, Object?>{
    'name': name,
    'block': _blockJson(b),
    'kind': kind.name,
    'cardio': cardio,
    'pregnant': pregnant,
    'hrMeds': hrMeds,
    'bounds': defaultBounds(
      b,
      kind,
      cardio: cardio,
      pregnant: pregnant,
      hrMeds: hrMeds,
    )?.toJson(),
  });

  final Block plain = _timed('Walk', 600);
  for (final StepKind k in StepKind.values) {
    add('${k.name}-cardio', plain, k);
    add('${k.name}-not-cardio', plain, k, cardio: false);
    add('${k.name}-pregnant', plain, k, pregnant: true);
    add('${k.name}-hr-meds', plain, k, hrMeds: true);
  }
  add(
    'own-heart-target',
    _timed('Easy', 600, const Target(TargetType.hrPctMax, 0.6, 0.7)),
    StepKind.easy,
  );
  add(
    'own-heart-target-rounds',
    _timed('Easy', 600, const Target(TargetType.hrPctMax, 0.605, 0.6949)),
    StepKind.easy,
  );
  add(
    'own-heart-target-low-over-high',
    _timed('Odd', 600, const Target(TargetType.hrPctMax, 0.8, 0.7)),
    StepKind.steady,
  );
  add(
    'own-heart-target-not-cardio',
    _timed('Stretch', 600, const Target(TargetType.hrPctMax, 0.5, 0.6)),
    StepKind.easy,
    cardio: false,
  );
  add(
    'effort-target-takes-the-row',
    _timed('Tempo', 600, const Target(TargetType.rpe, 14, 16)),
    StepKind.tempo,
  );
  for (final (String name, String? reps, double? kg)
      in <(String, String?, double?)>[
        ('range-en-dash', '8–12', null),
        ('range-hyphen', '8-12', null),
        ('single', '10', null),
        ('each-side', '10 each side', null),
        ('range-each-side', '8–10 each side', null),
        ('amrap', 'AMRAP', null),
        ('hold', '30–45 s', null),
        ('one', '1', null),
        ('clamped-high', '99–120', null),
        ('four-digits', '1000', null),
        ('spaced', ' 8–12', null),
        ('no-reps', null, null),
        ('load', '8–12', 20),
        ('load-hundredths', '6', 22.5),
        ('load-rounds', '5', 33.3),
        ('load-zero', '5', 0),
        ('load-without-reps', null, 12.5),
      ]) {
    add('strength-$name', _lift('Lift', reps: reps, kg: kg), StepKind.strength);
  }
  add(
    'strength-pregnant-keeps-reps',
    _lift('Lift', reps: '8–12', kg: 20),
    StepKind.strength,
    pregnant: true,
  );
  return _set('defaultBounds over each kind, target, rep text and load', cases);
}

Map<String, Object?> _liveRange(Range? r) =>
    r == null ? <String, Object?>{} : r.toJson();

Map<String, Object?> _live(LiveBounds b) => <String, Object?>{
  'kind': b.kind.name,
  'hr': ?(b.hr == null ? null : _liveRange(b.hr)),
  'kg': ?(b.kg == null ? null : _liveRange(b.kg)),
  'reps': ?(b.reps == null ? null : _liveRange(b.reps)),
};

Map<String, Object?> _liveBounds() {
  final List<Map<String, Object?>> cases = <Map<String, Object?>>[];
  void add(
    String name,
    Block b,
    StepKind kind,
    int? hrMax, {
    bool cardio = true,
    bool pregnant = false,
    bool hrMeds = false,
  }) => cases.add(<String, Object?>{
    'name': name,
    'block': _blockJson(b),
    'kind': kind.name,
    'hrMax': hrMax,
    'cardio': cardio,
    'pregnant': pregnant,
    'hrMeds': hrMeds,
    'live': _live(
      liveBounds(
        b,
        kind,
        hrMax: hrMax,
        cardio: cardio,
        pregnant: pregnant,
        hrMeds: hrMeds,
      ),
    ),
  });

  for (final int? hrMax in <int?>[190, 171, 203, null]) {
    for (final StepKind k in StepKind.values) {
      add('${k.name}-max-$hrMax', _timed('Walk', 600), k, hrMax);
    }
  }
  add(
    'own-target-max-185',
    _timed('Easy', 600, const Target(TargetType.hrPctMax, 0.6, 0.7)),
    StepKind.easy,
    185,
  );
  add(
    'coach-heart',
    Block(
      name: 'Easy',
      duration: const Duration(minutes: 10),
      bounds: const StepBounds(hr: Range(low: 60, high: 75)),
    ),
    StepKind.easy,
    187,
  );
  add(
    'coach-heart-high-only',
    Block(
      name: 'Easy',
      duration: const Duration(minutes: 10),
      bounds: const StepBounds(hr: Range(high: 105)),
    ),
    StepKind.easy,
    195,
  );
  add(
    'coach-heart-no-max',
    Block(
      name: 'Easy',
      duration: const Duration(minutes: 10),
      bounds: const StepBounds(hr: Range(low: 60, high: 75)),
    ),
    StepKind.easy,
    null,
  );
  add(
    'coach-load-only-replaces-defaults',
    _lift(
      'Lift',
      reps: '8–12',
      kg: 20,
      bounds: const StepBounds(kg: Range(low: 17.5)),
    ),
    StepKind.strength,
    190,
  );
  add(
    'coach-reps-on-pregnant',
    _lift(
      'Lift',
      reps: '8–12',
      bounds: const StepBounds(reps: Range(high: 12)),
    ),
    StepKind.strength,
    190,
    pregnant: true,
  );
  add(
    'coach-heart-on-hr-meds',
    Block(
      name: 'Easy',
      duration: const Duration(minutes: 10),
      bounds: const StepBounds(hr: Range(low: 55, high: 70)),
    ),
    StepKind.easy,
    170,
    hrMeds: true,
  );
  add(
    'default-lift',
    _lift('Lift', reps: '8–12', kg: 22.5),
    StepKind.strength,
    190,
  );
  add(
    'stretch-warmup',
    _timed('Stretch', 300),
    StepKind.warmup,
    190,
    cardio: false,
  );
  return _set(
    'liveBounds: the coach\'s bounds or the defaults, heart rate in bpm',
    cases,
  );
}

Map<String, Object?> _stops() {
  final List<Map<String, Object?>> cases = <Map<String, Object?>>[];
  for (final int? coach in <int?>[null, 85, 115]) {
    for (final (bool pregnant, bool hrMeds) in <(bool, bool)>[
      (false, false),
      (true, false),
      (false, true),
      (true, true),
    ]) {
      for (final int hrMax in <int>[190, 171, 203]) {
        final SessionPlan plan = SessionPlan(
          key: 'stop',
          kind: SessionKind.easy,
          title: 'Stop',
          minutes: 20,
          hrStop: coach,
        );
        cases.add(<String, Object?>{
          'name': 'coach-$coach-pregnant-$pregnant-meds-$hrMeds-max-$hrMax',
          'hrStop': coach,
          'pregnant': pregnant,
          'hrMeds': hrMeds,
          'hrMax': hrMax,
          'pct': hrStopPct(coach, pregnant: pregnant, hrMeds: hrMeds),
          'bpm': stopBpmOf(plan, hrMax, pregnant: pregnant, hrMeds: hrMeds),
        });
      }
    }
  }
  for (final (num pct, int hrMax) in <(num, int)>[
    (105, 190),
    (50, 171),
    (64, 199),
    (77, 185),
    (95, 201),
  ]) {
    cases.add(<String, Object?>{
      'name': 'bpm-of-$pct-of-$hrMax',
      'pct': pct,
      'hrMax': hrMax,
      'bpm': bpmOfPct(pct, hrMax),
    });
  }
  return _set('hrStopPct, stopBpmOf and bpmOfPct', cases);
}

Map<String, Object?> _playerSteps() {
  const int hrMax = 190;
  final Map<String, Map<String, Object?>> byKey =
      <String, Map<String, Object?>>{};
  for (final (String kit, Set<Equipment> equipment, CardioActivity cardio)
      in <(String, Set<Equipment>, CardioActivity)>[
        ('no-kit-walking', const <Equipment>{}, CardioActivity.walking),
        (
          'dumbbells-running',
          const <Equipment>{Equipment.dumbbells},
          CardioActivity.running,
        ),
      ]) {
    for (final int week in <int>[1, 8, programmeWeeks()]) {
      for (final SessionPlan p in weekSessions(
        week,
        equipment: equipment,
        cardio: cardio,
      )) {
        if (byKey.containsKey('$kit/${p.key}')) continue;
        byKey['$kit/${p.key}'] = <String, Object?>{
          'name': '$kit-${p.key}',
          'week': week,
          'equipment': <String>[for (final Equipment e in equipment) e.name],
          'cardio': cardio.name,
          'key': p.key,
          'hrMax': hrMax,
          'stopBpm': stopBpmOf(p, hrMax),
          'steps': <Map<String, Object?>>[
            for (final PlayerStep s in playerSteps(p))
              <String, Object?>{
                'kind': s.kind.name,
                'section': s.section,
                'seconds': ?s.duration?.inSeconds,
                'set': ?s.set,
                'sets': ?s.sets,
                'side': ?s.side,
                'stepIndex': ?s.stepIndex,
                'slot': s.slot,
                'part': s.part,
                'round': s.round,
                'place': s.place.name,
                'boundsKind': s.boundsKind.name,
                'cardio': s.cardio,
                'live': _live(
                  liveBounds(
                    s.block,
                    s.boundsKind,
                    hrMax: hrMax,
                    cardio: s.cardio,
                  ),
                ),
              },
          ],
        };
      }
    }
  }
  return _set(
    'playerSteps over each distinct session of programme weeks 1, 8 and the '
    'last, with each step\'s live bounds at a maximum of 190',
    byKey.values.toList(),
  );
}

// --- The bounds watch -----------------------------------------------------

// One scripted event: what is done, at a millisecond offset from the start.
typedef _Event = Map<String, Object?>;

_Event _enter(
  int at,
  int step,
  StepKind kind, {
  Map<String, num>? hr,
  Map<String, num>? kg,
  Map<String, num>? reps,
  int round = 1,
  bool leadIn = false,
}) => <String, Object?>{
  'op': 'enter',
  'atMs': at,
  'step': step,
  'bounds': <String, Object?>{
    'kind': kind.name,
    'hr': ?hr,
    'kg': ?kg,
    'reps': ?reps,
  },
  'round': round,
  'leadIn': leadIn,
};

_Event _op(String op, int at) => <String, Object?>{'op': op, 'atMs': at};

List<_Event> _readings(int from, int to, int every, int bpm) => <_Event>[
  for (int t = from; t <= to; t += every)
    <String, Object?>{'op': 'reading', 'atMs': t, 'bpm': bpm},
];

_Event _set1(int at, {int? reps, double? kg}) => <String, Object?>{
  'op': 'setDone',
  'atMs': at,
  'reps': ?reps,
  'kg': ?kg,
};

Range? _rangeOf(Object? json) {
  if (json is! Map) return null;
  return Range(low: json['low'] as num?, high: json['high'] as num?);
}

LiveBounds _liveOf(Map<String, Object?> b) => LiveBounds(
  kind: StepKind.values.byName(b['kind']! as String),
  hr: _rangeOf(b['hr']),
  kg: _rangeOf(b['kg']),
  reps: _rangeOf(b['reps']),
);

Map<String, Object?>? _breachJson(Breach? b) => b == null
    ? null
    : <String, Object?>{
        'kind': b.kind.wire,
        'step': b.step,
        'value': b.value,
        'low': b.low,
        'high': b.high,
        'count': b.count,
        'outsideMs': b.outside?.inMilliseconds,
      };

Map<String, Object?> _script(
  String name,
  String what,
  int? stopBpm,
  List<_Event> events,
) {
  final DateTime start = DateTime.utc(2026, 1, 5, 18);
  DateTime now = start;
  final BoundsWatch w = BoundsWatch(now: () => now, stopBpm: stopBpm);
  final List<Breach> made = <Breach>[];
  final List<Map<String, Object?>> out = <Map<String, Object?>>[];
  for (final _Event e in events) {
    now = start.add(Duration(milliseconds: e['atMs']! as int));
    Breach? b;
    switch (e['op']) {
      case 'enter':
        w.enter(
          e['step']! as int,
          _liveOf(e['bounds']! as Map<String, Object?>),
          round: e['round']! as int,
          leadIn: e['leadIn']! as bool,
        );
      case 'began':
        w.began();
      case 'pause':
        w.pause();
      case 'resume':
        w.resume();
      case 'rangeMoved':
        w.rangeMoved(_liveOf(e['bounds']! as Map<String, Object?>));
      case 'reading':
        b = w.reading(e['bpm']! as int, now);
      case 'setDone':
        b = w.setDone(
          reps: e['reps'] as int?,
          kg: (e['kg'] as num?)?.toDouble(),
        );
      case 'setDoneAt':
        b = w.setDoneAt(
          e['step']! as int,
          _liveOf(e['bounds']! as Map<String, Object?>),
          reps: e['reps'] as int?,
          kg: (e['kg'] as num?)?.toDouble(),
        );
      case 'loosen':
        w.loosen(made[e['of']! as int]);
      case 'retract':
        w.retract(made[e['of']! as int]);
      case 'watchStop':
        final int? at = e['firedAtMs'] as int?;
        b = w.watchStop(
          e['bpm']! as int,
          at: at == null ? null : start.add(Duration(milliseconds: at)),
        );
      default:
        throw StateError('unknown op ${e['op']}');
    }
    if (b != null) made.add(b);
    out.add(<String, Object?>{
      ...e,
      'breach': _breachJson(b),
      'count': w.count,
    });
  }
  final LiveBounds? end = w.bounds;
  return <String, Object?>{
    'name': name,
    'what': what,
    'stopBpm': stopBpm,
    'events': out,
    'boundsAtEnd': end == null ? null : _live(end),
  };
}

Map<String, Object?> _watch() {
  const Map<String, num> steadyHr = <String, num>{'low': 122, 'high': 144};
  return _set(
    'BoundsWatch fed scripted steps, readings, sets and decisions: the breach '
    'after each event and the count so far; loosen and retract name a breach '
    'in `of` by its index among those made',
    <Map<String, Object?>>[
      _script('steady-above', 'every 5 s at 150 from the start', null, <_Event>[
        _enter(0, 0, StepKind.steady, hr: steadyHr),
        ..._readings(0, 150000, 5000, 150),
      ]),
      _script('easy-below', 'every 10 s at 100', null, <_Event>[
        _enter(0, 1, StepKind.easy, hr: <String, num>{'low': 108, 'high': 133}),
        ..._readings(0, 160000, 10000, 100),
      ]),
      _script(
        'interval-work-high-waits-longer',
        'work rep over its high end from 25 s; under its low end in another',
        null,
        <_Event>[
          _enter(
            0,
            2,
            StepKind.intervalWork,
            hr: <String, num>{'low': 152, 'high': 181},
          ),
          ..._readings(25000, 95000, 5000, 185),
          _enter(
            100000,
            3,
            StepKind.intervalWork,
            hr: <String, num>{'low': 152, 'high': 181},
          ),
          ..._readings(100000, 160000, 5000, 140),
        ],
      ),
      _script(
        'gap-starts-over',
        'a 25 s gap between readings outside the range',
        null,
        <_Event>[
          _enter(0, 0, StepKind.steady, hr: steadyHr),
          ..._readings(30000, 70000, 10000, 150),
          ..._readings(95000, 175000, 10000, 150),
        ],
      ),
      _script(
        'sensor-jump-dropped',
        'a jump of more than 30 bpm within 5 s is not taken',
        null,
        <_Event>[
          _enter(0, 0, StepKind.steady, hr: steadyHr),
          ..._readings(30000, 60000, 5000, 130),
          <String, Object?>{'op': 'reading', 'atMs': 63000, 'bpm': 170},
          <String, Object?>{'op': 'reading', 'atMs': 63000, 'bpm': 131},
          <String, Object?>{'op': 'reading', 'atMs': 62000, 'bpm': 131},
          ..._readings(70000, 160000, 5000, 160),
        ],
      ),
      _script(
        'side-flips-start-over',
        'above, then below, then above again',
        null,
        <_Event>[
          _enter(0, 0, StepKind.steady, hr: steadyHr),
          ..._readings(30000, 70000, 5000, 150),
          ..._readings(75000, 115000, 5000, 115),
          ..._readings(120000, 200000, 5000, 150),
        ],
      ),
      _script(
        'stop-and-rearm',
        'over the ceiling of 200, down to 190 and over again',
        200,
        <_Event>[
          _enter(
            0,
            0,
            StepKind.tempo,
            hr: <String, num>{'low': 146, 'high': 165},
          ),
          ..._readings(5000, 40000, 5000, 205),
          ..._readings(45000, 55000, 5000, 195),
          ..._readings(60000, 90000, 5000, 203),
          ..._readings(95000, 100000, 5000, 190),
          ..._readings(105000, 140000, 5000, 202),
        ],
      ),
      _script(
        'stop-needs-three-readings',
        'two readings 25 s apart at the ceiling, then a third',
        180,
        <_Event>[
          _enter(0, 0, StepKind.easy),
          <String, Object?>{'op': 'reading', 'atMs': 10000, 'bpm': 180},
          <String, Object?>{'op': 'reading', 'atMs': 29000, 'bpm': 181},
          <String, Object?>{'op': 'reading', 'atMs': 31000, 'bpm': 182},
        ],
      ),
      _script(
        'paused-judges-nothing',
        'above the range, paused for 2 minutes, then above again',
        200,
        <_Event>[
          _enter(0, 0, StepKind.steady, hr: steadyHr),
          ..._readings(5000, 50000, 5000, 150),
          _op('pause', 52000),
          ..._readings(55000, 170000, 5000, 205),
          _op('resume', 172000),
          ..._readings(175000, 300000, 5000, 150),
        ],
      ),
      _script(
        'paused-in-quiet-seconds',
        'paused 10 s into the step: the quiet seconds are counted from work',
        null,
        <_Event>[
          _enter(0, 0, StepKind.steady, hr: steadyHr),
          _op('pause', 10000),
          _op('resume', 70000),
          ..._readings(80000, 200000, 5000, 150),
        ],
      ),
      _script(
        'lead-in-then-began',
        'nothing judged in the lead-in; quiet seconds from when work began',
        null,
        <_Event>[
          _enter(0, 0, StepKind.steady, hr: steadyHr, leadIn: true),
          ..._readings(0, 60000, 5000, 150),
          _op('began', 63000),
          ..._readings(65000, 190000, 5000, 150),
        ],
      ),
      _script(
        'carry-on-widens',
        'above at 150, carry on, then 150 again and 155 in the same step',
        null,
        <_Event>[
          _enter(0, 0, StepKind.steady, hr: steadyHr),
          ..._readings(30000, 90000, 5000, 150),
          <String, Object?>{'op': 'loosen', 'atMs': 91000, 'of': 0},
          ..._readings(95000, 200000, 5000, 150),
          ..._readings(205000, 300000, 5000, 155),
        ],
      ),
      _script(
        'range-moved',
        'the coach moves the range under the step; quiet seconds stand',
        null,
        <_Event>[
          _enter(0, 0, StepKind.steady, hr: steadyHr),
          ..._readings(30000, 60000, 5000, 150),
          <String, Object?>{
            'op': 'rangeMoved',
            'atMs': 61000,
            'bounds': <String, Object?>{
              'kind': 'steady',
              'hr': <String, num>{'low': 110, 'high': 135},
            },
          },
          ..._readings(65000, 140000, 5000, 140),
        ],
      ),
      _script(
        'sets-load-before-reps',
        'a set heavy and short, again, then a corrected one, and a carry on',
        null,
        <_Event>[
          _enter(
            0,
            4,
            StepKind.strength,
            kg: <String, num>{'low': 18, 'high': 22},
            reps: <String, num>{'low': 6, 'high': 14},
          ),
          _set1(30000, reps: 4, kg: 24),
          _set1(90000, reps: 4, kg: 25),
          _set1(150000, reps: 4, kg: 20),
          _set1(160000, reps: 3, kg: 17.5),
          <String, Object?>{'op': 'loosen', 'atMs': 161000, 'of': 2},
          _set1(200000, reps: 5, kg: 17),
          _set1(210000, reps: 5, kg: 16.5),
          <String, Object?>{'op': 'retract', 'atMs': 211000, 'of': 0},
          _set1(220000, reps: 15, kg: 23),
          _set1(230000, reps: 20),
          _set1(240000),
        ],
      ),
      _script(
        'set-corrected-after-moving-on',
        'a set of an earlier step judged against that step\'s bounds',
        null,
        <_Event>[
          _enter(
            0,
            4,
            StepKind.strength,
            reps: <String, num>{'low': 6, 'high': 14},
          ),
          _set1(30000, reps: 3),
          _enter(
            60000,
            5,
            StepKind.strength,
            reps: <String, num>{'low': 8, 'high': 12},
          ),
          <String, Object?>{
            'op': 'setDoneAt',
            'atMs': 70000,
            'step': 4,
            'bounds': <String, Object?>{
              'kind': 'strength',
              'reps': <String, num>{'low': 6, 'high': 14},
            },
            'reps': 2,
          },
          <String, Object?>{
            'op': 'setDoneAt',
            'atMs': 71000,
            'step': 4,
            'bounds': <String, Object?>{
              'kind': 'strength',
              'reps': <String, num>{'low': 6, 'high': 14},
            },
            'reps': 16,
          },
          _set1(80000, reps: 20),
        ],
      ),
      _script(
        'strength-carries-on-across-sets',
        'one exercise\'s sets and rests are one stretch; the next round '
            'starts over',
        null,
        <_Event>[
          _enter(0, 6, StepKind.strength, hr: <String, num>{'high': 150}),
          ..._readings(35000, 60000, 5000, 160),
          _enter(62000, 6, StepKind.strength, hr: <String, num>{'high': 150}),
          ..._readings(65000, 100000, 5000, 160),
          _enter(
            110000,
            6,
            StepKind.strength,
            hr: <String, num>{'high': 150},
            round: 2,
          ),
          ..._readings(115000, 220000, 5000, 160),
        ],
      ),
      _script(
        'watch-stop',
        'the Watch says stop; again; after the ceiling re-arms, a late one '
            'and a fresh one',
        180,
        <_Event>[
          _enter(0, 0, StepKind.easy),
          <String, Object?>{
            'op': 'watchStop',
            'atMs': 10000,
            'bpm': 184,
            'firedAtMs': 9000,
          },
          <String, Object?>{
            'op': 'watchStop',
            'atMs': 12000,
            'bpm': 186,
            'firedAtMs': 11000,
          },
          ..._readings(20000, 60000, 5000, 185),
          <String, Object?>{'op': 'reading', 'atMs': 65000, 'bpm': 168},
          <String, Object?>{
            'op': 'watchStop',
            'atMs': 70000,
            'bpm': 183,
            'firedAtMs': 64000,
          },
          <String, Object?>{
            'op': 'watchStop',
            'atMs': 72000,
            'bpm': 183,
            'firedAtMs': 66000,
          },
          _op('pause', 80000),
          ..._readings(85000, 90000, 5000, 160),
          <String, Object?>{'op': 'watchStop', 'atMs': 95000, 'bpm': 190},
          _op('resume', 100000),
          <String, Object?>{'op': 'watchStop', 'atMs': 105000, 'bpm': 190},
        ],
      ),
      _script(
        'recovery-over-its-high-end',
        'a recovery step above its high end',
        null,
        <_Event>[
          _enter(0, 3, StepKind.recovery, hr: <String, num>{'high': 133}),
          ..._readings(0, 90000, 5000, 150),
        ],
      ),
      _script(
        'stop-at-step-zero-before-any-step',
        'readings over the ceiling before any step began',
        150,
        _readings(0, 30000, 5000, 160),
      ),
    ],
  );
}

Map<String, Object?> _deviceAnswers() {
  Map<String, Object?> run(String name, List<BreachKind> kinds) {
    final BreachBook book = BreachBook();
    return <String, Object?>{
      'name': name,
      'kinds': <String>[for (final BreachKind k in kinds) k.wire],
      'answers': <Map<String, Object?>>[
        for (final BreachKind k in kinds)
          () {
            final ({BreachVerdict verdict, int? restSec, String why}) a = book
                .answer(k);
            return <String, Object?>{
              'verdict': a.verdict.wire,
              'restSec': a.restSec,
              'why': a.why,
            };
          }(),
      ],
    };
  }

  return _set(
    'BreachBook.answer: the device\'s own answer to each breach of a session '
    'in turn',
    <Map<String, Object?>>[
      run('above-three-times', <BreachKind>[
        BreachKind.hrHigh,
        BreachKind.hrHigh,
        BreachKind.hrHigh,
      ]),
      run('stop-three-times', <BreachKind>[
        BreachKind.hrStop,
        BreachKind.hrStop,
        BreachKind.hrStop,
      ]),
      run('each-other-kind-twice', <BreachKind>[
        BreachKind.hrLow,
        BreachKind.kgHigh,
        BreachKind.kgLow,
        BreachKind.repsHigh,
        BreachKind.repsLow,
        BreachKind.hrLow,
        BreachKind.kgHigh,
        BreachKind.kgLow,
        BreachKind.repsHigh,
        BreachKind.repsLow,
      ]),
      run('above-and-stop-counted-apart', <BreachKind>[
        BreachKind.hrHigh,
        BreachKind.hrStop,
        BreachKind.hrLow,
        BreachKind.hrHigh,
        BreachKind.hrStop,
      ]),
    ],
  );
}

// Each part's cases, each marked with its part.
List<Map<String, Object?>> _parts(
  Map<String, Map<String, Object?> Function()> parts,
) => <Map<String, Object?>>[
  for (final MapEntry<String, Map<String, Object?> Function()> p
      in parts.entries)
    for (final Object? c in p.value()['cases']! as List<Object?>)
      <String, Object?>{'part': p.key, ...c! as Map<String, Object?>},
];

Map<String, Object?> sessionEngine() => _set(
  'The session engine: stepKind, defaultBounds, liveBounds, the stop '
  'ceiling, playerSteps, BoundsWatch and BreachBook.answer; each case names '
  'its part',
  _parts(<String, Map<String, Object?> Function()>{
    'stepKind': _stepKinds,
    'defaultBounds': _defaultBounds,
    'liveBounds': _liveBounds,
    'stop': _stops,
    'playerSteps': _playerSteps,
    'watch': _watch,
    'deviceAnswers': _deviceAnswers,
  }),
);

// --- Foods ----------------------------------------------------------------

Nutrients _n(Map<Nutrient, double> v) => Nutrients(v);

Map<String, Object?> _per100() {
  final List<(String, double, Map<String, Object?>)>
  inputs = <(String, double, Map<String, Object?>)>[
    (
      'per-100',
      100,
      <String, Object?>{
        'kcal': 412,
        'proteinG': 10.5,
        'carbG': 70,
        'fatG': 8.25,
      },
    ),
    (
      'serving-30',
      30,
      <String, Object?>{
        'kcal': 123,
        'proteinG': 7.1,
        'carbG': 14.3,
        'sugarG': 1.1,
        'fatG': 4.2,
        'saltG': 0.17,
      },
    ),
    (
      'serving-3',
      3,
      <String, Object?>{'kcal': 1, 'proteinG': 0.1, 'caffeineMg': 2},
    ),
    (
      'serving-7',
      7,
      <String, Object?>{'kcal': 23, 'proteinG': 0.9, 'fatG': 1.9},
    ),
    (
      'bottle-330',
      330,
      <String, Object?>{'kcal': 139, 'carbG': 35, 'sugarG': 35, 'vitCMg': 20},
    ),
    ('half-gram', 0.5, <String, Object?>{'kcal': 2, 'vitDUg': 0.25}),
    ('largest-basis', 2000, <String, Object?>{'kcal': 3333, 'proteinG': 77.7}),
    (
      'tie-at-five-figures',
      8,
      <String, Object?>{
        'kcal': 8.0001,
        'proteinG': 0.0800125,
        'carbG': 1.24999,
      },
    ),
    (
      'exact-ties',
      100,
      <String, Object?>{
        'proteinG': 10.0625,
        'fatG': 1.03125,
        'saltG': 0.0103125,
      },
    ),
    ('exact-tie-doubled', 50, <String, Object?>{'proteinG': 5.03125}),
    (
      'long-fraction',
      45,
      <String, Object?>{
        'kcal': 187,
        'proteinG': 3.3,
        'fatG': 11.1,
        'fibreG': 2.9,
        'ironMg': 1.7,
      },
    ),
  ];
  return _set(
    'SaveFood.per100: figures for a basis kept per 100',
    <Map<String, Object?>>[
      for (final (String name, double basis, Map<String, Object?> n) in inputs)
        () {
          final SaveFood s = SaveFood(
            name: 'Food',
            unit: FoodUnit.g,
            basis: basis,
            nutrients: Nutrients.read(n),
            source: FoodSource.label,
          );
          return <String, Object?>{
            'name': name,
            'basis': basis,
            'nutrients': n,
            'per100': s.per100?.toJson(),
          };
        }(),
    ],
  );
}

Map<String, Object?> _checks() {
  final List<(String, Map<String, Object?>)>
  inputs = <(String, Map<String, Object?>)>[
    (
      'fine',
      <String, Object?>{
        'kcal': 412,
        'proteinG': 10.5,
        'carbG': 70,
        'sugarG': 5,
        'fatG': 8.25,
        'satFatG': 1,
      },
    ),
    ('no-energy', <String, Object?>{'proteinG': 10, 'carbG': 20}),
    ('kcal-at-900', <String, Object?>{'kcal': 900, 'fatG': 100}),
    ('kcal-over-900', <String, Object?>{'kcal': 900.5}),
    ('grams-at-100', <String, Object?>{'carbG': 100}),
    ('grams-over-100', <String, Object?>{'proteinG': 100.01}),
    (
      'sum-at-105',
      <String, Object?>{'proteinG': 40, 'carbG': 40, 'fatG': 20, 'saltG': 5},
    ),
    (
      'sum-over-105',
      <String, Object?>{'proteinG': 40, 'carbG': 40, 'fatG': 20, 'fibreG': 5.5},
    ),
    ('sugar-half-over-carbs', <String, Object?>{'carbG': 10, 'sugarG': 10.5}),
    ('sugar-over-carbs', <String, Object?>{'carbG': 10, 'sugarG': 10.6}),
    ('sat-over-fat', <String, Object?>{'fatG': 2, 'satFatG': 3}),
    (
      'energy-off-by-50',
      <String, Object?>{'kcal': 130, 'proteinG': 10, 'carbG': 10, 'fatG': 0},
    ),
    (
      'energy-off-by-31-under-quarter',
      <String, Object?>{
        'kcal': 431,
        'proteinG': 25,
        'carbG': 50,
        'fatG': 11.11,
      },
    ),
    (
      'energy-off',
      <String, Object?>{'kcal': 100, 'proteinG': 20, 'carbG': 30, 'fatG': 10},
    ),
    (
      'energy-with-fibre-and-alcohol',
      <String, Object?>{
        'kcal': 250,
        'proteinG': 1,
        'carbG': 10,
        'fatG': 1,
        'fibreG': 4,
        'alcoholG': 25,
      },
    ),
    ('caffeine-high', <String, Object?>{'caffeineMg': 100000.5}),
    ('vitamin-high', <String, Object?>{'vitAUg': 1000001}),
  ];
  return _set(
    'checkNutrients(per100, weight: 100), as checkAction runs it for '
    'save_food',
    <Map<String, Object?>>[
      for (final (String name, Map<String, Object?> n) in inputs)
        <String, Object?>{
          'name': name,
          'per100': n,
          'refusal': checkNutrients(Nutrients.fromJson(n), weight: 100),
        },
    ],
  );
}

final DateTime _at = DateTime.utc(2026, 1, 5, 12);

Food _food(
  String name, {
  int minutes = 0,
  String? brand,
  Map<Nutrient, double>? per100,
  double? serving,
  double? pack,
  FoodUnit unit = FoodUnit.g,
}) => Food(
  name: name,
  brand: brand,
  unit: unit,
  per100: _n(
    per100 ?? <Nutrient, double>{Nutrient.kcal: 100, Nutrient.proteinG: 5},
  ),
  serving: serving,
  pack: pack,
  source: FoodSource.estimate,
  at: _at.add(Duration(minutes: minutes)),
);

Map<String, Object?> _lists() {
  Map<String, Object?> listCase(
    String name,
    String op,
    List<Food> foods,
    List<Food> got, {
    Food? food,
    String? named,
    String? replacing,
  }) => <String, Object?>{
    'name': name,
    'op': op,
    'foods': <Object?>[for (final Food f in foods) f.toJson()],
    'food': ?food?.toJson(),
    'named': ?named,
    'replacing': ?replacing,
    'kept': <String>[for (final Food f in got) f.name],
  };

  final List<Food> three = <Food>[
    _food('Oats', minutes: 1),
    _food('Skyr', minutes: 2, brand: 'Arla'),
    _food('Peanut butter', minutes: 3, serving: 15, pack: 340),
  ];
  final Food skyr = _food('SKYR', minutes: 10, serving: 150);
  final Food rye = _food('Rye bread', minutes: 11, serving: 40);
  final List<Food> full = <Food>[
    for (int i = 0; i < maxFoods; i++)
      _food('Food ${i.toString().padLeft(3, '0')}', minutes: i),
  ];
  final Map<Nutrient, double> everything = <Nutrient, double>{
    for (final (int i, Nutrient n) in Nutrient.values.indexed) n: 1.25 + i,
  };
  final List<Food> heavy = <Food>[
    for (int i = 0; i < 120; i++)
      _food(
        'Heavy food number ${i.toString().padLeft(3, '0')}'.padRight(60, '.'),
        minutes: i,
        brand: 'A brand name that runs to forty letters.',
        per100: everything,
        serving: 33.3,
        pack: 1234.5,
      ),
  ];
  final Food heavyNew = _food(
    'Heavy food new',
    minutes: 500,
    brand: 'A brand name that runs to forty letters.',
    per100: everything,
    serving: 33.3,
    pack: 1234.5,
  );
  return _set(
    'withFood, withoutFood and usedFood: the saved foods run least to most '
    'recently used; past 200 foods or 80 KB the least recently used go',
    <Map<String, Object?>>[
      listCase('add', 'with', three, withFood(three, rye), food: rye),
      listCase(
        'same-name-any-case-replaced',
        'with',
        three,
        withFood(three, skyr),
        food: skyr,
      ),
      listCase(
        'renamed',
        'with',
        three,
        withFood(three, rye, replacing: 'OATS'),
        food: rye,
        replacing: 'OATS',
      ),
      listCase(
        'without',
        'without',
        three,
        withoutFood(three, ' peanut BUTTER'),
        named: ' peanut BUTTER',
      ),
      listCase('used', 'used', three, usedFood(three, 'oats'), named: 'oats'),
      listCase(
        'used-unknown',
        'used',
        three,
        usedFood(three, 'Rice'),
        named: 'Rice',
      ),
      listCase('past-200', 'with', full, withFood(full, rye), food: rye),
      listCase(
        'past-80-kb',
        'with',
        heavy,
        withFood(heavy, heavyNew),
        food: heavyNew,
      ),
    ],
  );
}

Map<String, Object?> _amounts() {
  final List<Food> foods = <Food>[
    _food(
      'Granola',
      per100: <Nutrient, double>{
        Nutrient.kcal: 452,
        Nutrient.proteinG: 9.7,
        Nutrient.fatG: 17.3,
        Nutrient.saltG: 0.33,
      },
      serving: 45,
      pack: 500,
    ),
    _food(
      'Milk',
      unit: FoodUnit.ml,
      per100: <Nutrient, double>{
        Nutrient.kcal: 64,
        Nutrient.proteinG: 3.4,
        Nutrient.calciumMg: 124,
      },
      serving: 200,
    ),
    _food(
      'Bar',
      per100: <Nutrient, double>{Nutrient.kcal: 387, Nutrient.proteinG: 33.3},
      pack: 60,
    ),
  ];
  final List<(double, AmountUnit)> amounts = <(double, AmountUnit)>[
    (45, AmountUnit.g),
    (33.3, AmountUnit.g),
    (250, AmountUnit.ml),
    (1, AmountUnit.serving),
    (1.5, AmountUnit.serving),
    (0.33, AmountUnit.pack),
    (2, AmountUnit.pack),
  ];
  return _set(
    'Food.amountOf and nutrientsFor: an amount of a saved food in g, ml, '
    'servings or packs',
    <Map<String, Object?>>[
      for (final Food f in foods)
        for (final (double amount, AmountUnit unit) in amounts)
          <String, Object?>{
            'name': '${f.name}-$amount-${unit.name}',
            'food': f.toJson(),
            'amount': amount,
            'as': unit.name,
            'of': f.amountOf(amount, unit),
            'nutrients': f.nutrientsFor(amount, unit)?.toJson(),
          },
    ],
  );
}

Map<String, Object?> _meal(
  String day,
  int atMs,
  List<Map<String, Object?>> items, {
  String? time,
}) => <String, Object?>{
  'v': 1,
  'day': day,
  'time': ?time,
  'text': 'Meal',
  'items': items,
  'at': atMs,
};

Map<String, Object?> _item(Map<String, Object?> n, {bool est = false}) =>
    <String, Object?>{
      'name': 'Item',
      'amount': 1,
      'unit': 'serving',
      'est': est,
      'nutrients': n,
    };

Map<String, Object?> _dayTotals() {
  const int ms = 1767600000000;
  final List<(String, String, List<Map<String, Object?>>)>
  inputs = <(String, String, List<Map<String, Object?>>)>[
    ('nothing', '2026-01-05', <Map<String, Object?>>[]),
    (
      'one-item',
      '2026-01-05',
      <Map<String, Object?>>[
        _meal('2026-01-05', ms, <Map<String, Object?>>[
          _item(<String, Object?>{'kcal': 400, 'proteinG': 20}),
        ]),
      ],
    ),
    (
      'other-days-left-out',
      '2026-01-05',
      <Map<String, Object?>>[
        _meal('2026-01-04', ms - 3600000, <Map<String, Object?>>[
          _item(<String, Object?>{'kcal': 900, 'proteinG': 50}),
        ]),
        _meal('2026-01-05', ms, <Map<String, Object?>>[
          _item(<String, Object?>{'kcal': 300, 'proteinG': 0.1}),
          _item(<String, Object?>{'proteinG': 0.2}, est: true),
        ], time: '08:10'),
        _meal('2026-01-06', ms + 86400000, <Map<String, Object?>>[
          _item(<String, Object?>{'kcal': 100}),
        ]),
      ],
    ),
    (
      'no-kcal-anywhere',
      '2026-01-05',
      <Map<String, Object?>>[
        _meal('2026-01-05', ms, <Map<String, Object?>>[
          _item(<String, Object?>{'proteinG': 10}),
          _item(<String, Object?>{'proteinG': 5, 'fatG': 3}),
          _item(<String, Object?>{'carbG': 30}),
        ]),
      ],
    ),
    (
      'sums-rounded-once',
      '2026-01-05',
      <Map<String, Object?>>[
        for (int i = 0; i < 7; i++)
          _meal('2026-01-05', ms + i, <Map<String, Object?>>[
            _item(<String, Object?>{
              'kcal': 123.456,
              'proteinG': 0.1,
              'saltG': 0.0333,
              'vitDUg': 1.23456,
            }),
          ]),
      ],
    ),
    (
      'shares-by-energy',
      '2026-01-05',
      <Map<String, Object?>>[
        _meal('2026-01-05', ms, <Map<String, Object?>>[
          _item(<String, Object?>{'kcal': 600, 'proteinG': 30, 'fibreG': 4}),
          _item(<String, Object?>{'kcal': 200, 'carbG': 40}),
          _item(<String, Object?>{'fibreG': 2}),
        ]),
        _meal('2026-01-05', ms + 1, <Map<String, Object?>>[
          _item(<String, Object?>{'kcal': 100, 'proteinG': 2.5, 'ironMg': 3}),
        ]),
      ],
    ),
    (
      'exact-tie',
      '2026-01-05',
      <Map<String, Object?>>[
        _meal('2026-01-05', ms, <Map<String, Object?>>[
          _item(<String, Object?>{'kcal': 100, 'proteinG': 10}),
          _item(<String, Object?>{'kcal': 1, 'proteinG': 0.0625}),
        ]),
      ],
    ),
    (
      'big-day',
      '2026-01-05',
      <Map<String, Object?>>[
        _meal('2026-01-05', ms, <Map<String, Object?>>[
          _item(<String, Object?>{'kcal': 4321.5, 'sodiumMg': 1}),
          _item(<String, Object?>{'kcal': 5678.25, 'caffeineMg': 400}),
          _item(<String, Object?>{'kcal': 1.125}),
        ]),
      ],
    ),
  ];
  return _set(
    'dayTotals over stored meals: each nutrient someone gave, and the share '
    'of the energy whose items gave it',
    <Map<String, Object?>>[
      for (final (String name, String day, List<Map<String, Object?>> meals)
          in inputs)
        () {
          final DateTime d = DateTime.parse(day);
          final NutrientTotals t = dayTotals(<LoggedMeal>[
            for (final Map<String, Object?> m in meals)
              LoggedMeal(
                MealEntry.fromJson(m)!,
                createdAt: DateTime.fromMillisecondsSinceEpoch(m['at']! as int),
              ),
          ], d);
          return <String, Object?>{
            'name': name,
            'day': day,
            'meals': meals,
            'totals': t.sum.toJson(),
            'known': <String, Object?>{
              for (final Nutrient n in Nutrient.values)
                if (t.known[n] case final double v) n.name: numberOut(v),
            },
          };
        }(),
    ],
  );
}

Map<String, Object?> _guide() {
  final DateTime now = DateTime(2026, 1, 5, 12);
  final DateTime answeredAt = DateTime(2025, 11, 20, 9);
  IntakeAnswer choices(List<String> c) =>
      IntakeAnswer(at: answeredAt, choices: c);
  IntakeAnswer number(num n) => IntakeAnswer(at: answeredAt, number: n);

  Map<String, Object?> guideCase(
    String name,
    Map<String, IntakeAnswer> answers, {
    double? profileKg,
    int birthYear = 1990,
    bool strengthDay = false,
  }) {
    final IntakeState intake = IntakeState(answers: answers);
    final TrainingProfile profile = TrainingProfile(
      weekSetAt: DateTime(2025, 12, 1, 8),
      startedOn: DateTime(2025, 12, 1),
      birthYear: birthYear,
      bodyKg: profileKg,
    );
    final NutritionGuide g = nutritionFor(
      profile,
      strengthDay: strengthDay,
      intake: intake,
      now: now,
    );
    return <String, Object?>{
      'name': name,
      'intake': intake.toJson(),
      'profileKg': profileKg,
      'birthYear': birthYear,
      'strengthDay': strengthDay,
      'goal': g.goal.name,
      'proteinLowG': g.proteinLowG,
      'proteinAimLowG': g.proteinAimLowG,
      'proteinAimHighG': g.proteinAimHighG,
      'fatLowG': g.fatLowG,
      'fatHighG': g.fatHighG,
      'caveat': g.caveat,
      'items': <Map<String, Object?>>[
        for (final GuideItem i in g.items)
          <String, Object?>{
            'topic': i.topic.name,
            'what': i.what,
            'why': i.why,
            'does': i.does,
            'wont': i.wont,
            'evidence': i.evidence,
            'taken': i.taken?.name,
          },
      ],
    };
  }

  const String look = 'goals.look';
  return <String, Object?>{
    'generator': _generator,
    'pins':
        'nutritionFor over intakes at noon on 2026-01-05, Europe/London; '
        'every answer given on 2025-11-20',
    'cases': <Map<String, Object?>>[
      guideCase('nothing-known', const <String, IntakeAnswer>{}),
      guideCase('keep-80', <String, IntakeAnswer>{}, profileKg: 80),
      guideCase('lose-80', <String, IntakeAnswer>{
        look: choices(<String>['Lose fat']),
      }, profileKg: 80),
      guideCase('lose-and-stronger', <String, IntakeAnswer>{
        look: choices(<String>['Lose fat', 'Get stronger']),
      }, profileKg: 72.4),
      guideCase(
        'gain-50',
        <String, IntakeAnswer>{
          look: choices(<String>['Build muscle']),
        },
        profileKg: 50,
        strengthDay: true,
      ),
      guideCase('stronger-keep', <String, IntakeAnswer>{
        look: choices(<String>['Get stronger']),
        'diet.meals': number(1),
      }, profileKg: 91.3),
      guideCase('obese-lose', <String, IntakeAnswer>{
        look: choices(<String>['Lose fat', 'Build muscle']),
        'body.height': number(170),
        'diet.way': choices(<String>['Vegan']),
      }, profileKg: 95),
      guideCase(
        'older-keep',
        <String, IntakeAnswer>{
          'diet.meals': number(5),
          'diet.way': choices(<String>['Vegetarian']),
        },
        profileKg: 68,
        birthYear: 1955,
      ),
      guideCase('menopause', <String, IntakeAnswer>{
        'body.sex': choices(<String>['Female']),
        'body.menopause': choices(<String>['Going through it']),
        look: choices(<String>['Get stronger']),
      }, profileKg: 64),
      guideCase('pregnant-third', <String, IntakeAnswer>{
        'body.sex': choices(<String>['Female']),
        'body.pregnancy': choices(<String>['Pregnant: third trimester']),
      }, profileKg: 70),
      guideCase('pregnant-first', <String, IntakeAnswer>{
        'body.sex': choices(<String>['Female']),
        'body.pregnancy': choices(<String>['Pregnant: first trimester']),
        look: choices(<String>['Lose fat']),
      }, profileKg: 66),
      guideCase('feeding-only-young-baby', <String, IntakeAnswer>{
        'body.sex': choices(<String>['Female']),
        'body.pregnancy': choices(<String>['I had a baby in the last year']),
        'body.feeding': choices(<String>['Yes, only breast milk']),
        'body.babyMonths': number(1),
        look: choices(<String>['Lose fat']),
      }, profileKg: 70),
      guideCase('feeding-only-older-baby-dairy-free', <String, IntakeAnswer>{
        'body.sex': choices(<String>['Female']),
        'body.pregnancy': choices(<String>['I had a baby in the last year']),
        'body.feeding': choices(<String>['Yes, only breast milk']),
        'body.babyMonths': number(7),
        'body.dairyFree': choices(<String>['Yes']),
      }, profileKg: 62),
      guideCase('feeding-partly', <String, IntakeAnswer>{
        'body.sex': choices(<String>['Female']),
        'body.pregnancy': choices(<String>['I had a baby in the last year']),
        'body.feeding': choices(<String>[
          'Partly: breast milk and formula or food',
        ]),
        look: choices(<String>['Lose fat']),
      }, profileKg: 75),
      guideCase('baby-feeding-unanswered', <String, IntakeAnswer>{
        'body.sex': choices(<String>['Female']),
        'body.pregnancy': choices(<String>['I had a baby in the last year']),
      }, profileKg: 60),
      guideCase('male-pregnancy-ignored', <String, IntakeAnswer>{
        'body.sex': choices(<String>['Male']),
        'body.pregnancy': choices(<String>['Pregnant: second trimester']),
        look: choices(<String>['Build muscle']),
      }, profileKg: 82.5),
    ],
  };
}

Map<String, Object?> foods() => _set(
  'Foods: a saved food\'s figures per 100, the check on them, the saved '
  'foods list, an amount of a food, a day\'s totals and the meal guide; each '
  'case names its part',
  _parts(<String, Map<String, Object?> Function()>{
    'per100': _per100,
    'check': _checks,
    'lists': _lists,
    'amounts': _amounts,
    'dayTotals': _dayTotals,
    'guide': _guide,
  }),
);

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{
      '30-session-engine': sessionEngine,
      '31-foods': foods,
    };

void main() {
  test('writes the session and foods known-answer vectors', () async {
    for (final MapEntry<String, Map<String, Object?> Function()> s
        in sets.entries) {
      final File file = File('$_dir/${s.key}.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(s.value())}\n',
      );
    }
  }, skip: _dir.isEmpty ? 'Set --dart-define=KNOWN_ANSWERS_DIR' : false);
}
