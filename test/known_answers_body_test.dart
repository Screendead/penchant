// Writes the eating-clock and weight known-answer vectors from the real Dart
// code: the circular statistics, EatingClock.of over synthetic food logs,
// navyBodyFat, weightSeries and weightTrend. Skipped unless a directory is
// given:
//
//   TZ=Europe/London flutter test test/known_answers_body_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// The rebuild puts a meal before 05:00 on the evening before; this app uses
// 04:00. No meal here falls from 04:00 to 04:59, so both rules give the same
// days. The weekend interval comes from Random(34), which only Dart can
// replay: the rebuild pins its value and its counts, and the interval only by
// its properties.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/body/body_fat.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weight_trend.dart';
import 'package:tracker/train/food/clock/eating_clock.dart';
import 'package:tracker/train/food/meal.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');

String _two(int n) => n.toString().padLeft(2, '0');

String _local(DateTime t) => '${dayKey(t)}T${_two(t.hour)}:${_two(t.minute)}';

String _hm(int minute) => '${_two(minute ~/ 60)}:${_two(minute % 60)}';

typedef _Meal = ({DateTime day, int minute, bool timed, bool settled});

// A meal on [day] at [minute] past its midnight; a minute past 1440 is after
// midnight, written on the next calendar day as the person would.
_Meal _m(DateTime day, int minute, {bool timed = true, bool settled = false}) {
  assert(minute % 1440 < 240 || minute % 1440 >= 300, 'no meal 04:00-04:59');
  return (day: day, minute: minute, timed: timed, settled: settled);
}

LoggedMeal _logged(_Meal m) {
  final DateTime calendar = addDays(m.day, m.minute ~/ 1440);
  final int clock = m.minute % 1440;
  final DateTime at = DateTime(
    calendar.year,
    calendar.month,
    calendar.day,
    clock ~/ 60,
    clock % 60,
  );
  return LoggedMeal(
    MealEntry(
      day: calendar,
      time: m.timed ? _hm(clock) : null,
      text: 'meal',
      items: const <MealItem>[],
      at: at,
      via: m.settled ? MealVia.tap : null,
    ),
    createdAt: at,
  );
}

// A deterministic wobble in [-span, span] minutes.
int _wobble(int i, int span) => ((i * 37 + 11) % (2 * span + 1)) - span;

typedef _ClockCase = ({String name, DateTime today, List<_Meal> meals});

List<_Meal> _steadyDays({
  required DateTime from,
  required int days,
  required int breakfast,
  required int dinner,
  int weekendLater = 0,
  int span = 20,
  int skipEvery = 0,
}) => <_Meal>[
  for (int i = 0; i < days; i++)
    if (skipEvery == 0 || i % skipEvery != skipEvery - 1)
      ...() {
        final DateTime day = addDays(from, i);
        final int shift = isWeekend(day) ? weekendLater : 0;
        return <_Meal>[
          _m(day, breakfast + shift + _wobble(i, span)),
          _m(day, (breakfast + dinner) ~/ 2 + shift + _wobble(i + 3, span)),
          _m(day, dinner + shift + _wobble(i + 7, span)),
        ];
      }(),
];

final List<_ClockCase> _clockCases = <_ClockCase>[
  (
    name: 'nine-counted-days',
    today: DateTime(2026, 1, 20),
    meals: _steadyDays(
      from: DateTime(2026, 1, 11),
      days: 9,
      breakfast: 8 * 60,
      dinner: 19 * 60,
    ),
  ),
  (
    name: 'ten-counted-days-and-today',
    today: DateTime(2026, 1, 21),
    meals: <_Meal>[
      ..._steadyDays(
        from: DateTime(2026, 1, 11),
        days: 10,
        breakfast: 7 * 60 + 30,
        dinner: 18 * 60 + 45,
      ),
      // Today's meals are listed but not counted.
      _m(DateTime(2026, 1, 21), 6 * 60),
      _m(DateTime(2026, 1, 21), 12 * 60),
    ],
  ),
  (
    name: 'five-weeks-weekends-later',
    today: DateTime(2026, 2, 16),
    meals: _steadyDays(
      from: DateTime(2026, 1, 12),
      days: 35,
      breakfast: 7 * 60 + 40,
      dinner: 19 * 60,
      weekendLater: 100,
    ),
  ),
  (
    name: 'five-weeks-weekends-the-same',
    today: DateTime(2026, 2, 16),
    meals: _steadyDays(
      from: DateTime(2026, 1, 12),
      days: 35,
      breakfast: 8 * 60,
      dinner: 20 * 60,
      span: 45,
    ),
  ),
  (
    name: 'late-nights-gaps-and-one-meal-days',
    today: DateTime(2026, 2, 10),
    meals: <_Meal>[
      ..._steadyDays(
        from: DateTime(2026, 1, 5),
        days: 30,
        breakfast: 9 * 60,
        dinner: 21 * 60 + 30,
        span: 30,
        skipEvery: 6,
      ),
      // After midnight: the evening before.
      _m(DateTime(2026, 1, 8), 24 * 60 + 30),
      _m(DateTime(2026, 1, 15), 25 * 60 + 15),
      _m(DateTime(2026, 1, 22), 23 * 60 + 5),
      _m(DateTime(2026, 1, 29), 27 * 60 + 50),
      // A day with one meal, and a meal with no time written.
      _m(DateTime(2026, 2, 7), 13 * 60),
      _m(DateTime(2026, 2, 8), 10 * 60, timed: false),
      _m(DateTime(2026, 2, 8), 18 * 60, timed: false),
      // A tap that says no food: not counted.
      _m(DateTime(2026, 2, 9), 23 * 60, settled: true),
      _m(DateTime(2026, 2, 9), 8 * 60),
    ],
  ),
  (
    name: 'night-shifts-across-midnight',
    today: DateTime(2026, 2, 20),
    meals: <_Meal>[
      for (int i = 0; i < 20; i++) ...<_Meal>[
        _m(addDays(DateTime(2026, 1, 30), i), 14 * 60 + _wobble(i, 40)),
        _m(addDays(DateTime(2026, 1, 30), i), 20 * 60 + _wobble(i + 1, 40)),
        _m(
          addDays(DateTime(2026, 1, 30), i),
          i.isEven ? 26 * 60 + _wobble(i + 2, 30) : 23 * 60 + 40,
        ),
      ],
    ],
  ),
  (
    name: 'nine-weeks-compared',
    today: DateTime(2026, 3, 20),
    meals: <_Meal>[
      ..._steadyDays(
        from: DateTime(2026, 1, 9),
        days: 35,
        breakfast: 7 * 60,
        dinner: 18 * 60 + 30,
        weekendLater: 60,
      ),
      ..._steadyDays(
        from: DateTime(2026, 2, 13),
        days: 35,
        breakfast: 8 * 60 + 15,
        dinner: 20 * 60,
        weekendLater: 60,
      ),
    ],
  ),
];

Map<String, Object?>? _spread(Spread? s) => s == null
    ? null
    : <String, Object?>{'value': s.value, 'low': s.low, 'high': s.high};

Map<String, Object?> _clock(_ClockCase c) {
  final List<LoggedMeal> log = <LoggedMeal>[
    for (final _Meal m in c.meals) _logged(m),
  ];
  final EatingClock clock = EatingClock.of(log, c.today);
  final Usual? u = clock.usual;
  return <String, Object?>{
    'part': 'clock',
    'name': c.name,
    'today': dayKey(c.today),
    'meals': <Map<String, Object?>>[
      for (final LoggedMeal m in log)
        <String, Object?>{
          'day': dayKey(m.entry.day),
          'time': m.entry.time,
          'atMs': m.entry.at.millisecondsSinceEpoch,
          'atLocal': _local(m.entry.at),
          if (m.entry.via case final MealVia via) 'via': via.name,
          'items': m.entry.items.length,
        },
    ],
    'days': <Map<String, Object?>>[
      for (final ClockDay d in clock.days)
        <String, Object?>{
          'day': dayKey(d.day),
          'minutes': <int>[for (final ClockMeal m in d.meals) m.minute],
          'counted': d.counted,
        },
    ],
    'countedDays': clock.countedDays,
    'usual': u == null
        ? null
        : <String, Object?>{
            'first': u.first,
            'last': u.last,
            'window': u.window,
            'moves': u.moves,
          },
    'changes': <String, Object?>{
      'first': _spread(clock.changes.first),
      'last': _spread(clock.changes.last),
      'window': _spread(clock.changes.window),
      'moves': _spread(clock.changes.moves),
    },
    'weekend': _spread(clock.weekend),
    'weekendClear': clock.weekend?.clear,
    'weekendDays': clock.weekendDays,
    'weekdays': clock.weekdays,
  };
}

final List<List<double>> _circularInputs = <List<double>>[
  <double>[480, 500, 520],
  <double>[1430, 10, 20],
  <double>[1380, 1410, 30, 60],
  <double>[0, 720],
  <double>[600],
  <double>[300, 1700, 1739],
  <double>[100, 200, 300, 400, 500, 600, 700],
];

Map<String, Object?> eatingClock() => <String, Object?>{
  'dayStartsAt': dayStartsAt,
  'rebuildDayStartsAt': 300,
  'cases': <Map<String, Object?>>[
    for (final List<double> xs in _circularInputs)
      <String, Object?>{
        'part': 'circular',
        'minutes': xs,
        'mean': circularMean(xs),
        'median': circularMean(xs) == null ? null : circularMedian(xs),
        'sd': circularSd(xs),
      },
    for (final double m in <double>[
      0,
      719,
      720,
      721,
      1440,
      -1,
      -720,
      -721,
      2000,
    ])
      <String, Object?>{
        'part': 'wrap',
        'minutes': m,
        'wrapped': wrapMinutes(m),
      },
    for (final _ClockCase c in _clockCases) _clock(c),
  ],
};

typedef _Navy = ({
  String name,
  NavySex sex,
  double heightCm,
  double? waistCm,
  double? neckCm,
  double? hipsCm,
});

final List<_Navy> _navy = <_Navy>[
  (
    name: 'man',
    sex: NavySex.male,
    heightCm: 180,
    waistCm: 90,
    neckCm: 38,
    hipsCm: null,
  ),
  (
    name: 'man-lean',
    sex: NavySex.male,
    heightCm: 175,
    waistCm: 76,
    neckCm: 39,
    hipsCm: 95,
  ),
  (
    name: 'man-no-neck',
    sex: NavySex.male,
    heightCm: 180,
    waistCm: 90,
    neckCm: null,
    hipsCm: null,
  ),
  (
    name: 'man-waist-under-neck',
    sex: NavySex.male,
    heightCm: 180,
    waistCm: 40,
    neckCm: 45,
    hipsCm: null,
  ),
  (
    name: 'man-under-two',
    sex: NavySex.male,
    heightCm: 200,
    waistCm: 60,
    neckCm: 45,
    hipsCm: null,
  ),
  (
    name: 'man-over-sixty',
    sex: NavySex.male,
    heightCm: 150,
    waistCm: 200,
    neckCm: 30,
    hipsCm: null,
  ),
  (
    name: 'woman',
    sex: NavySex.female,
    heightCm: 165,
    waistCm: 72,
    neckCm: 32,
    hipsCm: 98,
  ),
  (
    name: 'woman-no-hips',
    sex: NavySex.female,
    heightCm: 165,
    waistCm: 72,
    neckCm: 32,
    hipsCm: null,
  ),
  (
    name: 'woman-tall',
    sex: NavySex.female,
    heightCm: 185,
    waistCm: 80,
    neckCm: 34,
    hipsCm: 104,
  ),
  (
    name: 'no-height',
    sex: NavySex.male,
    heightCm: 0,
    waistCm: 90,
    neckCm: 38,
    hipsCm: null,
  ),
];

typedef _SeriesCase = ({
  String name,
  List<({DateTime at, double kg})> weighIns,
  List<({DateTime day, double kg})> health,
});

final List<_SeriesCase> _series = <_SeriesCase>[
  (
    name: 'weigh-ins-only',
    weighIns: <({DateTime at, double kg})>[
      (at: DateTime(2026, 1, 5, 7, 30), kg: 82.4),
      (at: DateTime(2026, 1, 12, 7, 45), kg: 82),
      (at: DateTime(2026, 1, 13, 21, 10), kg: 83.1),
      (at: DateTime(2026, 2, 2, 7, 5), kg: 81.25),
    ],
    health: <({DateTime day, double kg})>[],
  ),
  (
    name: 'health-days-joined',
    weighIns: <({DateTime at, double kg})>[
      (at: DateTime(2026, 1, 5, 7, 30), kg: 82.4),
      (at: DateTime(2026, 1, 9, 18, 0), kg: 81.9),
    ],
    health: <({DateTime day, double kg})>[
      (day: DateTime(2026, 1, 3), kg: 82.9),
      // A weigh-in that day: the weigh-in stands.
      (day: DateTime(2026, 1, 5), kg: 79),
      (day: DateTime(2026, 1, 7), kg: 82.456),
      // Out of bounds: left out.
      (day: DateTime(2026, 1, 8), kg: 19.99),
      (day: DateTime(2026, 1, 10), kg: 400.01),
      (day: DateTime(2026, 1, 11), kg: 400.004),
    ],
  ),
  (
    name: 'across-the-clock-change',
    weighIns: <({DateTime at, double kg})>[
      (at: DateTime(2026, 3, 28, 8, 0), kg: 70),
      (at: DateTime(2026, 3, 30, 8, 0), kg: 71),
      (at: DateTime(2026, 10, 24, 8, 0), kg: 69.5),
      (at: DateTime(2026, 10, 26, 8, 0), kg: 69),
    ],
    health: <({DateTime day, double kg})>[
      (day: DateTime(2026, 3, 29), kg: 70.4),
      (day: DateTime(2026, 10, 25), kg: 69.2),
    ],
  ),
  (
    name: 'health-only-a-fortnight-apart',
    weighIns: <({DateTime at, double kg})>[],
    health: <({DateTime day, double kg})>[
      (day: DateTime(2026, 4, 1), kg: 90),
      (day: DateTime(2026, 4, 15), kg: 88),
      (day: DateTime(2026, 4, 16), kg: 88.5),
    ],
  ),
];

Map<String, Object?> _seriesCase(_SeriesCase c) {
  final List<LoggedWeighIn> weighIns = <LoggedWeighIn>[
    for (final (int i, ({DateTime at, double kg}) w) in c.weighIns.indexed)
      LoggedWeighIn(
        WeighIn(at: w.at, kg: w.kg),
        id: 'w$i',
        createdAt: w.at,
      ),
  ];
  final Map<DateTime, double> health = <DateTime, double>{
    for (final ({DateTime day, double kg}) h in c.health) h.day: h.kg,
  };
  final List<WeightPoint> series = weightSeries(weighIns, health);
  return <String, Object?>{
    'part': 'series',
    'name': c.name,
    'weighIns': <Map<String, Object?>>[
      for (final LoggedWeighIn w in weighIns)
        <String, Object?>{
          'atMs': w.at.millisecondsSinceEpoch,
          'atLocal': _local(w.at),
          'kg': w.kg,
        },
    ],
    'healthDays': <Map<String, Object?>>[
      for (final ({DateTime day, double kg}) h in c.health)
        <String, Object?>{'day': dayKey(h.day), 'kg': h.kg},
    ],
    'series': <Map<String, Object?>>[
      for (final WeightPoint p in series)
        <String, Object?>{
          'atMs': p.at.millisecondsSinceEpoch,
          'atLocal': _local(p.at),
          'kg': p.kg,
          'health': p.health,
        },
    ],
    'trend': weightTrend(series),
  };
}

Map<String, Object?> weightTrendSet() => <String, Object?>{
  'cases': <Map<String, Object?>>[
    for (final _Navy n in _navy)
      <String, Object?>{
        'part': 'navy',
        'name': n.name,
        'sex': n.sex.name,
        'heightCm': n.heightCm,
        'waistCm': n.waistCm,
        'neckCm': n.neckCm,
        'hipsCm': n.hipsCm,
        'pct': navyBodyFat(
          sex: n.sex,
          heightCm: n.heightCm,
          waistCm: n.waistCm,
          neckCm: n.neckCm,
          hipsCm: n.hipsCm,
        ),
      },
    for (final _SeriesCase c in _series) _seriesCase(c),
  ],
};

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{
      '34-eating-clock': eatingClock,
      '35-weight-trend': weightTrendSet,
    };

void main() {
  test('writes the eating-clock and weight known-answer vectors', () async {
    expect(
      DateTime(2026, 7, 1).timeZoneName,
      'BST',
      reason: 'Run with TZ=Europe/London',
    );
    for (final MapEntry<String, Map<String, Object?> Function()> e
        in sets.entries) {
      final File file = File('$_dir/${e.key}.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(e.value())}\n',
      );
    }
  }, skip: _dir.isEmpty ? 'Set --dart-define=KNOWN_ANSWERS_DIR' : false);
}
