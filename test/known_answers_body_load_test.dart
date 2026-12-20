// Writes the body-load known-answer vectors from the real Dart code: each
// entry's dose (doseOf), the fast, middle and slow clearers' curves
// (LoadCurve), what is still to be absorbed (pending), the next bedtime
// (nextBed), the first clear minute (clearAfter) and the readout's rounding
// (BodyLoadCopy.amount). Skipped unless a directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_body_load_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// The Swift rebuild draws one band per substance over the 24 hours around
// now, so this generator joins a substance's habits into one dose list (in
// entry order, then the pretend doses) and reads one curve whose minute grid
// starts at the earliest dose; before that minute nothing is in the body.

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/body_load/body_load.dart';
import 'package:tracker/body_load/body_load_day.dart' show doseOf;
import 'package:tracker/body_load/body_load_line.dart' show BodyLoadCopy;
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/vice_activity.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');

String _two(int n) => n.toString().padLeft(2, '0');

String _local(DateTime t) => '${dayKey(t)}T${_two(t.hour)}:${_two(t.minute)}';

// Every case is in January 2026, so no window crosses a daylight-saving
// change.
DateTime _at(int day, int hour, int minute) =>
    DateTime(2026, 1, day, hour, minute);

typedef _Habit = ({String id, HabitStrength strength});

typedef _Entry = ({
  String habit,
  DateTime at,
  int quantity,
  double? amount,
  double? abv,
  double? caffeineMg,
});

_Entry _e(
  String habit,
  DateTime at, {
  int quantity = 1,
  double? amount,
  double? abv,
  double? caffeineMg,
}) => (
  habit: habit,
  at: at,
  quantity: quantity,
  amount: amount,
  abv: abv,
  caffeineMg: caffeineMg,
);

typedef _Pretend = ({LoadKind kind, DateTime at, double amount});

typedef _Case = ({
  String name,
  DateTime now,
  int bedMinute,
  List<_Habit> habits,
  List<_Entry> entries,
  List<_Pretend> pretend,
});

final List<_Habit> _mixedHabits = <_Habit>[
  (id: 'coffee', strength: const HabitStrength.caffeine(caffeineMg: 95)),
  (id: 'tea', strength: const HabitStrength.caffeine(caffeineMg: 40)),
  // A strength unit with no amount: its entries are not counted.
  (id: 'energy', strength: const HabitStrength.caffeine()),
  (
    id: 'beer',
    strength: const HabitStrength.alcohol(
      unit: StrengthUnit.ukUnit,
      servingMl: 568,
      abv: 4.5,
    ),
  ),
  // No usual strength: only entries carrying their own count.
  (
    id: 'wine',
    strength: const HabitStrength.alcohol(
      unit: StrengthUnit.grams,
      servingMl: 175,
    ),
  ),
  // No strength: a standard drink's grams count.
  (
    id: 'spirits',
    strength: const HabitStrength.alcohol(
      unit: StrengthUnit.standardDrink,
      servingMl: 25,
      drinkGrams: 10,
    ),
  ),
];

final List<_Entry> _mixedEntries = <_Entry>[
  _e('beer', _at(14, 19, 10), quantity: 2),
  _e('wine', _at(14, 21, 5), abv: 12.5),
  _e('wine', _at(14, 21, 50)),
  _e('spirits', _at(14, 22, 30)),
  _e('coffee', _at(15, 7, 45)),
  _e('tea', _at(15, 10, 20), quantity: 2),
  _e('coffee', _at(15, 12, 5), caffeineMg: 150),
  _e('energy', _at(15, 14, 30)),
  _e('coffee', _at(15, 15, 40), quantity: 1, amount: 0.5),
  _e('beer', _at(15, 16, 5)),
  _e('energy', _at(14, 16, 0)),
];

final List<_Case> _cases = <_Case>[
  (
    name: 'mixed-day',
    now: _at(15, 16, 40),
    bedMinute: 23 * 60,
    habits: _mixedHabits,
    entries: _mixedEntries,
    pretend: const <_Pretend>[],
  ),
  (
    name: 'what-if',
    now: _at(15, 16, 40),
    bedMinute: 23 * 60,
    habits: _mixedHabits,
    entries: _mixedEntries,
    pretend: <_Pretend>[
      (kind: LoadKind.caffeine, at: _at(15, 20, 0), amount: 95),
      (kind: LoadKind.alcohol, at: _at(15, 21, 15), amount: 16),
    ],
  ),
  // Bed has passed: the next one is tomorrow night, past the window.
  (
    name: 'after-bedtime',
    now: _at(20, 23, 50),
    bedMinute: 22 * 60 + 30,
    habits: _mixedHabits,
    entries: <_Entry>[
      _e('coffee', _at(20, 16, 0)),
      _e('beer', _at(20, 21, 0), quantity: 3),
      _e('wine', _at(20, 23, 40), abv: 13),
    ],
    pretend: const <_Pretend>[],
  ),
  // Bed after midnight.
  (
    name: 'bed-after-midnight',
    now: _at(22, 21, 15),
    bedMinute: 30,
    habits: _mixedHabits,
    entries: <_Entry>[
      _e('coffee', _at(22, 8, 0)),
      _e('coffee', _at(22, 17, 30), quantity: 2),
      _e('spirits', _at(22, 20, 45), quantity: 2),
    ],
    pretend: const <_Pretend>[],
  ),
  // Yesterday's only: long clear by now.
  (
    name: 'nothing-left',
    now: _at(27, 14, 0),
    bedMinute: 23 * 60,
    habits: _mixedHabits,
    entries: <_Entry>[_e('coffee', _at(26, 7, 30)), _e('beer', _at(26, 12, 0))],
    pretend: const <_Pretend>[],
  ),
  // Strengths set, nothing logged, and only a pretend coffee.
  (
    name: 'pretend-only',
    now: _at(29, 9, 0),
    bedMinute: 22 * 60,
    habits: _mixedHabits,
    entries: const <_Entry>[],
    pretend: <_Pretend>[
      (kind: LoadKind.caffeine, at: _at(29, 9, 30), amount: 95),
    ],
  ),
];

// The next bedtime after now. Not body_load_line.dart's nextBed: its
// addDays keeps only the date, so once bed has passed it gives midnight.
DateTime _nextBed(DateTime now, int bedMinute) {
  final DateTime tonight = DateTime(
    now.year,
    now.month,
    now.day,
    bedMinute ~/ 60,
    bedMinute % 60,
  );
  return tonight.isAfter(now)
      ? tonight
      : DateTime(
          now.year,
          now.month,
          now.day + 1,
          bedMinute ~/ 60,
          bedMinute % 60,
        );
}

Map<String, Object?> _strength(HabitStrength s) => <String, Object?>{
  'unit': s.unit.name,
  'servingMl': s.servingMl,
  'abv': s.abv,
  'drinkGrams': s.drinkGrams,
  'caffeineMg': s.caffeineMg,
};

Map<String, Object?> _point(LoadCurve? curve, DateTime t) {
  if (curve == null || t.isBefore(curve.from)) {
    return <String, Object?>{
      'at': _local(t),
      'low': 0.0,
      'middle': 0.0,
      'high': 0.0,
    };
  }
  final int i = t.difference(curve.from).inMinutes;
  final double pending = curve.kind == LoadKind.alcohol ? curve.pending(t) : 0;
  return <String, Object?>{
    'at': _local(t),
    'low': curve.fast[i] + pending,
    'middle': curve.middle[i] + pending,
    'high': curve.slow[i] + pending,
  };
}

Map<String, Object?> _substance(_Case c, LoadKind kind) {
  final Map<String, HabitStrength> strengths = <String, HabitStrength>{
    for (final _Habit h in c.habits)
      if (h.strength.unit.alcohol == (kind == LoadKind.alcohol))
        h.id: h.strength,
  };
  final List<Dose> doses = <Dose>[];
  int uncounted = 0;
  int n = 0;
  for (final _Entry e in c.entries) {
    final HabitStrength? strength = strengths[e.habit];
    if (strength == null) continue;
    final ViceActivity activity = ViceActivity(
      id: 'e${n++}',
      viceID: e.habit,
      quantity: e.quantity,
      amount: e.amount,
      ownerID: 'source-uid',
      createdAt: Timestamp.fromDate(e.at),
      abv: e.abv,
      caffeineMg: e.caffeineMg,
    );
    final double? amount = doseOf(strength, activity);
    if (amount == null) {
      if (activity.measure > 0) uncounted++;
    } else {
      doses.add((at: e.at, amount: amount));
    }
  }
  final List<Dose> real = List<Dose>.of(doses);
  for (final _Pretend p in c.pretend) {
    if (p.kind == kind) doses.add((at: p.at, amount: p.amount));
  }
  final DateTime windowStart = c.now.subtract(const Duration(hours: 12));
  final DateTime gridEnd = c.now.add(const Duration(hours: 24));
  final DateTime bed = _nextBed(c.now, c.bedMinute);
  LoadCurve? curve;
  if (doses.isNotEmpty) {
    final DateTime from = doses
        .map((Dose d) => d.at)
        .reduce((DateTime a, DateTime b) => a.isBefore(b) ? a : b);
    curve = LoadCurve.of(
      kind,
      doses,
      from,
      gridEnd.difference(from).inMinutes + 1,
    );
  }
  final DateTime? clear = curve == null || c.now.isBefore(curve.from)
      ? null
      : curve.clearAfter(c.now);
  return <String, Object?>{
    'doses': <Object?>[
      for (final Dose d in real)
        <String, Object?>{'at': _local(d.at), 'amount': d.amount},
    ],
    'uncounted': uncounted,
    'from': curve == null ? null : _local(curve.from),
    'bedtime': _local(bed),
    'atBedtime': curve == null ? null : _point(curve, bed),
    'clearAfter': clear == null ? null : _local(clear),
    'points': <Object?>[
      for (int m = 0; m <= 24 * 60; m += 15)
        _point(curve, windowStart.add(Duration(minutes: m))),
    ],
  };
}

// 33. The body load over fixed days.
Map<String, Object?> bodyLoad() => <String, Object?>{
  'generator': 'test/known_answers_body_load_test.dart',
  'zone': 'Europe/London; local times yyyy-MM-ddTHH:mm',
  'pins':
      'doseOf (an entry\'s mg or grams, its own strength else the '
      'habit\'s; uncounted: entries of a strength with no amount), '
      'LoadCurve.of over one substance\'s doses joined in entry order then '
      'the pretend ones, from the earliest dose to 24 hours after now: '
      'each point is fast, middle and slow plus, for alcohol, pending; '
      'nothing before the earliest dose. Points every 15 minutes from 12 '
      'hours before now to 12 after; atBedtime at the next bedtime after now (not '
      'nextBed, which gives midnight once bed has passed); '
      'clearAfter(now). amounts: BodyLoadCopy.amount. The sentence has no '
      'Dart counterpart',
  'model': <String, Object?>{
    'caffeineAbsorbPerHour': CaffeineModel.absorbPerHour,
    'caffeineHalfLives': <double>[
      CaffeineModel.fastHalfLife,
      CaffeineModel.middleHalfLife,
      CaffeineModel.slowHalfLife,
    ],
    'alcoholAbsorbMinutes': AlcoholModel.absorbMinutes,
    'alcoholGramsPerHour': <double>[
      AlcoholModel.fastGramsPerHour,
      AlcoholModel.middleGramsPerHour,
      AlcoholModel.slowGramsPerHour,
    ],
    'clearBelow': <String, double>{
      'caffeine': clearBelow(LoadKind.caffeine),
      'alcohol': clearBelow(LoadKind.alcohol),
    },
  },
  'cases': <Object?>[
    for (final _Case c in _cases)
      <String, Object?>{
        'name': c.name,
        'now': _local(c.now),
        'bedMinute': c.bedMinute,
        'habits': <Object?>[
          for (final _Habit h in c.habits)
            <String, Object?>{'id': h.id, 'strength': _strength(h.strength)},
        ],
        'entries': <Object?>[
          for (final _Entry e in c.entries)
            <String, Object?>{
              'habit': e.habit,
              'at': _local(e.at),
              'quantity': e.quantity,
              'amount': e.amount,
              'abv': e.abv,
              'caffeineMg': e.caffeineMg,
            },
        ],
        'pretend': <Object?>[
          for (final _Pretend p in c.pretend)
            <String, Object?>{
              'substance': p.kind.name,
              'at': _local(p.at),
              'amount': p.amount,
            },
        ],
        'caffeine': _substance(c, LoadKind.caffeine),
        'alcohol': _substance(c, LoadKind.alcohol),
      },
  ],
  'amounts': <Object?>[
    for (final LoadKind kind in LoadKind.values)
      for (final double v in <double>[
        0,
        0.4,
        2.4,
        2.5,
        7.49,
        7.5,
        12.5,
        47.4,
        47.5,
        49.99,
        50,
        54.9,
        55,
        64.99,
        65,
        144,
        995,
        1004,
      ])
        <String, Object?>{
          'substance': kind.name,
          'value': v,
          'text': BodyLoadCopy.amount(kind, v),
        },
  ],
};

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{'33-body-load': bodyLoad};

void main() {
  test('writes the body-load known-answer vectors', () async {
    expect(
      DateTime(2026, 7, 1).timeZoneName,
      'BST',
      reason: 'Run with TZ=Europe/London',
    );
    expect(startOfDay(_at(15, 16, 40)), DateTime(2026, 1, 15));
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
