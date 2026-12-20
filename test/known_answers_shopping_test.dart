// Writes the shopping list's known-answer vectors from the real Dart code:
// shoppingList over a made-up plan and kitchens on days before, inside and
// after its week, with each line's words and tick amount; amountWords;
// shareText with and without ticks; kitchenWithPending and
// kitchenBeforeTicks; tickInto and untickedItem; and readReceipt over
// receipt lines. Skipped unless a directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_shopping_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// Numbers are formatted for en_GB. The clock is fixed, so every write's
// `at` is the same on every run. test/known_answers_reverse_test.dart makes
// the set again in memory and compares it with the committed file.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/spend/receipt_reading.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/shopping.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _generator = 'test/known_answers_shopping_test.dart';

final DateTime _now = DateTime(2026, 12, 16, 9, 30);

String _two(int n) => n.toString().padLeft(2, '0');

String _day(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}';

Map<String, Object?> _ingredient(String name, num amount, String unit) =>
    <String, Object?>{'name': name, 'amount': amount, 'unit': unit};

Map<String, Object?> _cooked(
  String name,
  List<Map<String, Object?>> ingredients,
) => <String, Object?>{
  'slot': 'dinner',
  'name': name,
  'servings': 2,
  'per': <String, Object?>{
    'kcal': 600,
    'proteinG': 40,
    'carbG': 50,
    'fatG': 20,
    'fibreG': 8,
  },
  'minutes': 30,
  'ingredients': ingredients,
  'steps': <String>['Prepare.', 'Cook.', 'Serve.'],
};

Map<String, Object?> _planDay(String day, List<Map<String, Object?>> meals) =>
    <String, Object?>{'day': day, 'meals': meals};

final Map<String, Object?> _plan = <String, Object?>{
  'v': 1,
  'weekStart': '2026-12-14',
  'kcal': 2200,
  'days': <Object?>[
    _planDay('2026-12-14', <Map<String, Object?>>[
      _cooked('Chilli', <Map<String, Object?>>[
        _ingredient('Onion', 1, 'item'),
        _ingredient('beef mince', 500, 'g'),
        _ingredient('Chilli powder', 2, 'tsp'),
      ]),
    ]),
    _planDay('2026-12-15', <Map<String, Object?>>[
      _cooked('Dal', <Map<String, Object?>>[
        _ingredient('Red lentils', 300, 'g'),
        _ingredient('onion', 0.5, 'item'),
      ]),
    ]),
    _planDay('2026-12-16', <Map<String, Object?>>[
      _cooked('Salmon traybake', <Map<String, Object?>>[
        _ingredient('Salmon fillets', 2, 'item'),
        _ingredient('Olive oil', 1, 'tbsp'),
        _ingredient('  Spinach ', 150, 'g'),
        _ingredient('Lemon', 0.5, 'item'),
      ]),
    ]),
    _planDay('2026-12-17', <Map<String, Object?>>[
      _cooked('Risotto', <Map<String, Object?>>[
        _ingredient('Arborio rice', 999.2, 'g'),
        _ingredient('Stock', 1200, 'ml'),
        _ingredient('olive oil', 2, 'tsp'),
        _ingredient('Parmesan', 40, 'g'),
        _ingredient('Thyme', 0.5, 'tsp'),
      ]),
    ]),
    _planDay('2026-12-18', <Map<String, Object?>>[
      <String, Object?>{
        'slot': 'dinner',
        'name': 'Risotto',
        'leftover': '2026-12-17',
      },
    ]),
    _planDay('2026-12-19', <Map<String, Object?>>[
      _cooked('Tacos', <Map<String, Object?>>[
        _ingredient('Tortillas', 8, 'item'),
        _ingredient('Milk', 300, 'ml'),
        _ingredient('Cumin', 3, 'tsp'),
        _ingredient('Garlic', 1.5, 'tbsp'),
        _ingredient('Spinach', 100, 'g'),
        _ingredient('Peppers', 2.5, 'item'),
      ]),
    ]),
    _planDay('2026-12-20', <Map<String, Object?>>[
      _cooked('Roast chicken', <Map<String, Object?>>[
        _ingredient('Whole chicken', 1, 'item'),
        _ingredient('Potatoes', 1500, 'g'),
        _ingredient('Salt', 4.5, 'tsp'),
      ]),
    ]),
  ],
  'prices': <Object?>[
    <String, Object?>{'name': 'arborio RICE', 'price': 1.8},
    <String, Object?>{'name': 'Salmon fillets', 'price': 4.5},
    <String, Object?>{'name': 'Olive oil', 'price': 3},
  ],
  'currency': 'GBP',
  'at': 1765800000000,
};

Map<String, Object?> _item(
  String id,
  String name,
  String place, {
  num? amount,
  String? unit,
}) => <String, Object?>{
  'id': id,
  'createdAt': 1765700000000,
  'item': <String, Object?>{
    'v': 1,
    'name': name,
    'place': place,
    'amount': ?amount,
    'unit': ?unit,
    'at': 1765700000000,
    'via': 'person',
  },
};

final List<Map<String, Object?>> _kitchen = <Map<String, Object?>>[
  _item('k1', 'Onion', 'cupboard', amount: 1, unit: 'item'),
  _item('k2', 'Red lentils', 'cupboard', amount: 300, unit: 'g'),
  _item('k3', 'Spinach', 'fridge', amount: 100, unit: 'g'),
  _item('k4', 'Olive oil', 'cupboard'),
  _item('k5', 'Stock', 'cupboard', amount: 2, unit: 'item'),
  _item('k6', 'Parmesan', 'fridge'),
  _item('k7', 'Milk', 'fridge', amount: 1000, unit: 'ml'),
  _item('k8', 'Salt', 'cupboard', amount: 500, unit: 'g'),
  _item('k9', 'potatoes', 'cupboard', amount: 1500, unit: 'g'),
  _item('k10', 'Peppers', 'fridge', amount: 1, unit: 'item'),
  _item('k11', 'Lemon', 'fridge', amount: 200, unit: 'g'),
  _item('k12', 'Lemon', 'fridge', amount: 0.25, unit: 'item'),
];

List<LoggedKitchenItem> _logged(
  List<Map<String, Object?>> rows,
) => <LoggedKitchenItem>[
  for (final Map<String, Object?> r in rows)
    LoggedKitchenItem(
      KitchenItem.fromJson(r['item'])!,
      id: r['id']! as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['createdAt']! as int),
    ),
];

Map<String, Object?> _loggedJson(LoggedKitchenItem k) => <String, Object?>{
  'id': k.id,
  'item': k.entry.toJson(),
};

final Map<String, Object?> _ticks = <String, Object?>{
  'v': 1,
  'planAt': 1765800000000,
  'lines': <String, Object?>{
    'onion|item': <String, Object?>{'item': 'k1', 'added': 1, 'unit': 'item'},
    'salmon fillets|item': <String, Object?>{
      'item': 'new1',
      'added': 2,
      'unit': 'item',
    },
    'thyme|spoon': <String, Object?>{'item': 'new2'},
  },
  'pending': <Object?>[
    <String, Object?>{
      'id': 'p1',
      'item': 'new1',
      'take': false,
      'name': 'Salmon fillets',
      'place': 'fridge',
      'added': 2,
      'unit': 'item',
    },
    <String, Object?>{
      'id': 'p2',
      'item': 'k3',
      'take': false,
      'name': 'Spinach',
      'place': 'fridge',
      'added': 50,
      'unit': 'g',
    },
    <String, Object?>{
      'id': 'p3',
      'item': 'k7',
      'take': true,
      'name': 'Milk',
      'place': 'fridge',
      'added': 1000,
      'unit': 'ml',
    },
    <String, Object?>{
      'id': 'p4',
      'item': 'k6',
      'take': true,
      'name': 'Parmesan',
      'place': 'fridge',
    },
  ],
};

Map<String, Object?> _lineJson(ShoppingLine l) => <String, Object?>{
  'name': l.name,
  'measure': l.measure.name,
  'need': l.need,
  'have': l.have,
  'held': l.held,
  'price': l.price,
  'key': l.key,
  'toBuy': l.toBuy,
  'tickAmount': l.tickAmount,
  'buyWords': l.buyWords,
  'needWords': l.needWords,
  'haveWords': l.haveWords,
  'shareWords': l.shareWords,
};

Map<String, Object?> _listJson(ShoppingList list, ShoppingTicks? ticks) =>
    <String, Object?>{
      'buy': <Object?>[for (final ShoppingLine l in list.buy) _lineJson(l)],
      'check': <Object?>[for (final ShoppingLine l in list.check) _lineJson(l)],
      'covered': list.covered,
      'from': _day(list.from),
      'to': _day(list.to),
      'currency': list.currency,
      'estimatedCost': list.estimatedCost,
      'shareText': list.shareText(),
      'shareTextTicked': ticks == null ? null : list.shareText(ticks),
    };

Map<String, Object?> _listCase(
  String name,
  String today,
  List<Map<String, Object?>> kitchen, {
  bool ticked = false,
}) {
  final MealPlan plan = MealPlan.fromJson(_plan)!;
  final ShoppingTicks? ticks = ticked ? ShoppingTicks.fromJson(_ticks) : null;
  List<LoggedKitchenItem> logged = _logged(kitchen);
  if (ticks != null) logged = kitchenWithPending(logged, ticks.pending);
  final List<KitchenItem> items = ticks == null
      ? <KitchenItem>[for (final LoggedKitchenItem k in logged) k.entry]
      : kitchenBeforeTicks(logged, ticks);
  return <String, Object?>{
    'part': 'list',
    'name': name,
    'today': today,
    'kitchen': kitchen,
    'ticks': ticked ? _ticks : null,
    'withPending': ticks == null
        ? null
        : <Object?>[for (final LoggedKitchenItem k in logged) _loggedJson(k)],
    'beforeTicks': ticks == null
        ? null
        : <Object?>[for (final KitchenItem k in items) k.toJson()],
    'list': _listJson(shoppingList(plan, items, DateTime.parse(today)), ticks),
  };
}

const List<(num, String)> _amounts = <(num, String)>[
  (0, 'g'),
  (0.2, 'g'),
  (999.2, 'g'),
  (999, 'g'),
  (1000, 'g'),
  (1234.5, 'g'),
  (12500, 'g'),
  (250, 'ml'),
  (1500, 'ml'),
  (1005, 'ml'),
  (0.2, 'item'),
  (0.5, 'item'),
  (1.25, 'item'),
  (3, 'item'),
  (1, 'spoon'),
  (1.5, 'spoon'),
  (2.25, 'spoon'),
  (3, 'spoon'),
  (4.5, 'spoon'),
  (6, 'spoon'),
];

Map<String, Object?> _tickCase(
  String name,
  String lineName,
  double? amount,
  String? unit,
) {
  final t = tickInto(
    _logged(_kitchen),
    name: lineName,
    amount: amount,
    unit: KitchenUnit.read(unit),
    newId: 'newId',
  );
  return <String, Object?>{
    'part': 'tick',
    'name': name,
    'line': lineName,
    'amount': amount,
    'unit': unit,
    'id': t.id,
    'creates': t.creates,
    'entry': t.entry.toJson(),
    'tick': t.tick.toJson(),
  };
}

Map<String, Object?> _untickCase(
  String name,
  String itemID,
  Map<String, Object?> tick,
) {
  final LoggedKitchenItem item = _logged(
    _kitchen,
  ).firstWhere((LoggedKitchenItem k) => k.id == itemID);
  final KitchenItem? left = untickedItem(item.entry, ShopTick.read(tick)!);
  return <String, Object?>{
    'part': 'untick',
    'name': name,
    'item': itemID,
    'tick': tick,
    'left': left?.toJson(),
    'unchanged': identical(left, item.entry),
  };
}

const List<(String, List<String>)> _receipts = <(String, List<String>)>[
  ('one-total', <String>['MILK 1.20', 'BREAD 1.45', 'TOTAL 2.65', 'CARD 2.65']),
  ('total-next-line', <String>['Bananas 0.95', 'TOTAL', '£0.95', 'VISA']),
  (
    'subtotal-and-savings',
    <String>['SUBTOTAL 30.00', 'Savings 2.50', 'Total to pay £27.50'],
  ),
  ('two-totals', <String>['TOTAL 12.40', 'Balance due 10.40']),
  ('same-twice', <String>['Total 8.99', 'Amount paid 8,99']),
  ('vat-line', <String>['VAT total 1.20', 'Grand total 7.20']),
  ('none', <String>['Thank you for shopping', 'Change 0.00']),
  ('out-of-bounds', <String>['TOTAL 123456.00', 'Total 0.00']),
  ('digits-glued', <String>['total 1234.567', 'TOTAL DUE 45.10']),
  ('currency-sign', <String>['Grand Total €19,05']),
];

Map<String, Object?> shopping() => withClock(Clock.fixed(_now), () {
  debugFormatLocales = const <Locale>[Locale('en', 'GB')];
  try {
    return <String, Object?>{
      'generator': _generator,
      'pins':
          'The shopping list: shoppingList over one plan (week from '
          '2026-12-14) and kitchens, each line with its key, amounts and '
          'words; amountWords; shareText with and without ticks; '
          'kitchenWithPending then kitchenBeforeTicks; tickInto and '
          'untickedItem; readReceipt. Numbers in en_GB; the clock fixed at '
          '${_now.toIso8601String()} local; each case names its part',
      'plan': _plan,
      'cases': <Map<String, Object?>>[
        _listCase('before-the-week', '2026-12-13', _kitchen),
        _listCase('mid-week', '2026-12-16', _kitchen),
        _listCase('sunday', '2026-12-20', _kitchen),
        _listCase('after-the-week', '2026-12-21', _kitchen),
        _listCase('empty-kitchen', '2026-12-14', <Map<String, Object?>>[]),
        _listCase('ticked', '2026-12-14', _kitchen, ticked: true),
        for (final (num v, String m) in _amounts)
          <String, Object?>{
            'part': 'amount',
            'value': v,
            'measure': m,
            'words': amountWords(v.toDouble(), ShopMeasure.values.byName(m)),
          },
        _tickCase('into-same-unit', 'onion', 2, 'item'),
        _tickCase('new-other-unit', 'Lemon', 300, 'ml'),
        _tickCase('unmeasured-new', 'Thyme', null, null),
        _tickCase('place-of-same-name', 'MILK', null, null),
        _tickCase('over-the-cap', 'Potatoes', 99000, 'g'),
        _tickCase('first-of-two', 'lemon', 0.5, 'item'),
        _untickCase('takes-off', 'k2', <String, Object?>{
          'item': 'k2',
          'added': 100,
          'unit': 'g',
        }),
        _untickCase('takes-all', 'k1', <String, Object?>{
          'item': 'k1',
          'added': 1,
          'unit': 'item',
        }),
        _untickCase('unit-changed', 'k3', <String, Object?>{
          'item': 'k3',
          'added': 1,
          'unit': 'item',
        }),
        _untickCase('unmeasured', 'k4', <String, Object?>{'item': 'k4'}),
        _untickCase('more-than-held', 'k10', <String, Object?>{
          'item': 'k10',
          'added': 2,
          'unit': 'item',
        }),
        for (final (String name, List<String> lines) in _receipts)
          () {
            final ReceiptReading r = readReceipt(lines);
            return <String, Object?>{
              'part': 'receipt',
              'name': name,
              'lines': lines,
              'choices': r.choices,
              'proposed': r.proposed,
            };
          }(),
      ],
    };
  } finally {
    debugFormatLocales = null;
  }
});

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{'36-shopping': shopping};

void main() {
  test('writes the shopping known-answer vectors', () async {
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
