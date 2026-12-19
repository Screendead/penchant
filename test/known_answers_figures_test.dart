// Writes the figure registry's known-answer vectors from the real Dart code:
// for each habit and range, the range total, daily average and peak day, the
// total in the habit's strength units, the spend, the hour profile, the
// weekday grid and the trigger shares; each category's totals; and the
// comparison line's two numbers (this week's total and the usual, the mean of
// the four weeks before, from buildWeeklyReview). Skipped unless a directory
// is given:
//
//   TZ=Europe/London flutter test test/known_answers_figures_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// No Random: every input is recorded beside its output, so the set is remade
// in memory by test/known_answers_reverse_test.dart and compared whole.

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/trend_breakdowns.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/usage_series.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/links/streams_from.dart' show habitSubstances;
import 'package:tracker/insights/weekly_review.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _owner = 'source-uid';

String _two(int n) => n.toString().padLeft(2, '0');

String _local(DateTime t) => '${dayKey(t)}T${_two(t.hour)}:${_two(t.minute)}';

// Today is a Friday in February, and 90 days back is in November, so no
// range crosses a daylight-saving change.
final DateTime _today = DateTime(2026, 2, 20);

DateTime _d(int daysBack, int hour, [int minute = 0]) {
  final DateTime day = addDays(_today, -daysBack);
  return DateTime(day.year, day.month, day.day, hour, minute);
}

typedef _Entry = ({
  String habit,
  DateTime at,
  int quantity,
  double? amount,
  List<String> triggers,
});

_Entry _e(
  String habit,
  DateTime at, {
  int quantity = 1,
  double? amount,
  List<String> triggers = const <String>[],
}) => (
  habit: habit,
  at: at,
  quantity: quantity,
  amount: amount,
  triggers: triggers,
);

final Timestamp _longAgo = Timestamp.fromDate(DateTime(2025, 9, 1));

Vice _vice(
  String id,
  ViceCategory category, {
  double? costPerUnit,
  String? currency,
  HabitStrength? strength,
  Timestamp? createdAt,
}) => Vice(
  id: id,
  name: id,
  unit: Unit.item,
  ownerID: _owner,
  createdAt: createdAt ?? _longAgo,
  archived: false,
  category: category,
  costPerUnit: costPerUnit,
  currency: currency,
  strength: strength,
);

typedef _Journal = ({
  String name,
  String pins,
  List<Vice> habits,
  List<_Entry> entries,
});

List<_Journal> _journals() => <_Journal>[
  (
    name: 'wine, beer and coffee',
    pins:
        'two alcohol habits with prices and strengths (one in UK units, one '
        'in grams), a caffeine habit with no price, entries most evenings '
        'for 70 days, a measure set by amount, and triggers on some',
    habits: <Vice>[
      _vice(
        'wine',
        ViceCategory.alcohol,
        costPerUnit: 6.5,
        currency: 'GBP',
        strength: const HabitStrength.alcohol(
          unit: StrengthUnit.ukUnit,
          servingMl: 175,
          abv: 12.5,
        ),
      ),
      _vice(
        'beer',
        ViceCategory.alcohol,
        costPerUnit: 4.25,
        currency: 'GBP',
        strength: const HabitStrength.alcohol(
          unit: StrengthUnit.grams,
          servingMl: 568,
          abv: 4.2,
        ),
      ),
      _vice(
        'coffee',
        ViceCategory.caffeine,
        strength: const HabitStrength.caffeine(caffeineMg: 95),
      ),
    ],
    entries: <_Entry>[
      for (int back = 0; back < 70; back++) ...<_Entry>[
        if (back % 3 != 1)
          _e(
            'wine',
            _d(back, 20, 30),
            quantity: back % 7 == 1 ? 3 : 1,
            triggers: back.isEven ? const <String>['social/friends'] : const [],
          ),
        if (back % 4 == 0)
          _e(
            'beer',
            _d(back, 18),
            quantity: 2,
            triggers: const <String>['work'],
          ),
        _e('coffee', _d(back, 8), quantity: back % 5 == 0 ? 2 : 1),
        if (back % 9 == 0) _e('coffee', _d(back, 15), amount: 1.5),
      ],
    ],
  ),
  (
    name: 'a quiet week after a busy month',
    pins:
        'a vaping habit with a price, heavy for the four weeks before the '
        'reviewed week and light in it, entries past midnight, and a habit '
        'created ten days ago with no usual',
    habits: <Vice>[
      _vice('vape', ViceCategory.nicotine, costPerUnit: 0.3, currency: 'EUR'),
      _vice(
        'sweets',
        ViceCategory.food,
        createdAt: Timestamp.fromDate(_d(10, 12)),
      ),
    ],
    entries: <_Entry>[
      for (int back = 0; back < 40; back++)
        _e(
          'vape',
          _d(back, back.isEven ? 1 : 22, 15),
          quantity: back < 7 ? 2 : 6,
          triggers: back % 3 == 0 ? const <String>['craving'] : const [],
        ),
      for (int back = 0; back < 10; back += 2) _e('sweets', _d(back, 16)),
    ],
  ),
];

Map<String, Object?> _figures(_Journal j) {
  final List<ViceActivity> all = <ViceActivity>[
    for (final (int i, _Entry e) in j.entries.indexed)
      ViceActivity(
        id: 'entry-$i',
        viceID: e.habit,
        quantity: e.quantity,
        amount: e.amount,
        ownerID: _owner,
        createdAt: Timestamp.fromDate(e.at),
        triggers: e.triggers,
      ),
  ];
  Iterable<ViceActivity> of(String id) =>
      all.where((ViceActivity a) => a.viceID == id);

  final List<Map<String, Object?>> ranges = <Map<String, Object?>>[];
  for (final (int days, int step) in <(int, int)>[(7, 1), (30, 1), (90, 7)]) {
    final UsageRange range = usageRange(_today, days, step);
    final Map<String, List<double>> totalsOf = <String, List<double>>{
      for (final Vice v in j.habits) v.id: bucketTotals(range, of(v.id)),
    };
    ranges.add(<String, Object?>{
      'rangeDays': days,
      'stepDays': step,
      'start': dayKey(range.start),
      'bucketCount': range.bucketCount,
      'habits': <String, Object?>{
        for (final Vice v in j.habits)
          v.id: () {
            final List<double> totals = totalsOf[v.id]!;
            final UsageStats stats = usageStats(range, totals);
            final double? week = lastSevenDaysTotal(range, totals);
            final UnitTotals? units = v.strength == null
                ? null
                : bucketUnits(range, of(v.id), v.strength!);
            final HourProfile hp = hourProfile(range, of(v.id));
            final WeekdayHours wh = weekdayHours(range, of(v.id));
            final TriggerShares ts = triggerShares(range, of(v.id));
            return <String, Object?>{
              'bucketTotals': totals,
              'rangeTotal': stats.total,
              'average': stats.average,
              'peakIndex': stats.peakIndex,
              'lastSevenDaysTotal': week,
              'units': switch (units) {
                null => null,
                final UnitTotals u => <String, Object?>{
                  'unit': v.strength!.unit.name,
                  'bucketTotals': u.totals,
                  'without': u.without,
                  'lastSevenDaysTotal': lastSevenDaysTotal(range, u.totals),
                },
              },
              'spend': v.costPerUnit == null
                  ? null
                  : <String, Object?>{
                      'costPerUnit': v.costPerUnit,
                      'currency': v.currency,
                      'range': v.spendOf(stats.total),
                      'lastSevenDays': week == null ? null : v.spendOf(week),
                    },
              'hourProfile': <String, Object?>{
                'hours': hp.hours,
                'total': hp.total,
                'busiestStart': hp.busiestStart,
                'beforeNoonPercent': hp.beforeNoonPercent,
              },
              'weekdayGrid': <String, Object?>{
                'cells': wh.cells,
                'days': wh.days,
                'total': wh.total,
                'busiestDay': wh.busiestDay,
              },
              'triggerShares': <String, Object?>{
                'areas': ts.areas,
                'tagged': ts.tagged,
                'shares': ts.shares,
                'overall': ts.overall,
              },
            };
          }(),
      },
      'groups': <String, Object?>{
        for (final ViceCategory c in ViceCategory.values)
          if (j.habits.any((Vice v) => v.category == c))
            c.name: () {
              final List<String> ids = <String>[
                for (final Vice v in j.habits)
                  if (v.category == c) v.id,
              ];
              final List<double> sum = List<double>.filled(
                range.bucketCount,
                0,
              );
              for (final String id in ids) {
                for (int i = 0; i < sum.length; i++) {
                  sum[i] += totalsOf[id]![i];
                }
              }
              return <String, Object?>{
                'habits': ids,
                'bucketTotals': sum,
                'rangeTotal': usageStats(range, sum).total,
              };
            }(),
      },
    });
  }

  final ({List<String> alcohol, List<String> caffeine}) substances =
      habitSubstances(j.habits);
  final ReviewWeek week = reviewWeek(_today);
  final WeeklyReview review = buildWeeklyReview(
    week: week,
    vices: j.habits,
    activities: all,
  );
  return <String, Object?>{
    'name': j.name,
    'pins': j.pins,
    'today': dayKey(_today),
    'habits': <Object?>[
      for (final Vice v in j.habits)
        <String, Object?>{
          'id': v.id,
          'createdAt': _local(v.createdAt.toDate()),
          'category': v.category.name,
          'costPerUnit': ?v.costPerUnit,
          'currency': ?v.currency,
          'strength': ?v.strength?.content,
        },
    ],
    'entries': <Object?>[
      for (final _Entry e in j.entries)
        <String, Object?>{
          'habit': e.habit,
          'at': _local(e.at),
          'quantity': e.quantity,
          'amount': ?e.amount,
          if (e.triggers.isNotEmpty) 'triggers': e.triggers,
        },
    ],
    'measures': <Object?>[for (final ViceActivity a in all) a.measure],
    'ranges': ranges,
    'substances': <String, Object?>{
      'alcohol': substances.alcohol,
      'caffeine': substances.caffeine,
    },
    'comparison': <String, Object?>{
      'start': dayKey(week.start),
      'end': dayKey(week.end),
      'habits': <Object?>[
        for (final HabitWeek h in review.habits)
          <String, Object?>{
            'id': h.vice.id,
            'total': h.total,
            'weeks': h.weeks,
            'usual': h.usual,
          },
      ],
    },
  };
}

// 29. The figure registry over fixed synthetic journals.
Map<String, Object?> figureRegistry() => <String, Object?>{
  'generator': 'test/known_answers_figures_test.dart',
  'zone': 'Europe/London; days yyyy-MM-dd, local times yyyy-MM-ddTHH:mm',
  'pins':
      'the figure registry\'s Dart counterparts: usageStats (range total, '
      'average per day or week, peak bucket), bucketUnits (total in the '
      'strength unit and entries without one), spendOf over the range and '
      'the last 7 days, hourProfile, weekdayHours (the weekday grid), '
      'triggerShares, category totals (the generator sums bucketTotals per '
      'ViceCategory; Dart has no category function beyond habitSubstances, '
      'also recorded), and the comparison line\'s two numbers from '
      'buildWeeklyReview: the reviewed week\'s total and its usual. The '
      'usual by now and the comparison band have no Dart counterpart',
  'cases': <Map<String, Object?>>[
    for (final _Journal j in _journals()) _figures(j),
  ],
};

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{
      '29-figure-registry': figureRegistry,
    };

void main() {
  test('writes the figure registry\'s known-answer vectors', () async {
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
