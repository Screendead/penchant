// The shopping list is arithmetic over stored plans and the kitchen: what
// the remaining meals need less what is held, by name and unit.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/shopping.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';

Map<String, Object?> _meal(String name, List<(String, num, String)> uses) =>
    <String, Object?>{
      'slot': 'dinner',
      'name': name,
      'servings': 2,
      'per': <String, Object?>{
        'kcal': 600,
        'proteinG': 40,
        'carbG': 60,
        'fatG': 20,
        'fibreG': 8,
      },
      'minutes': 20,
      'ingredients': <Object?>[
        for (final (String n, num a, String u) in uses)
          <String, Object?>{'name': n, 'amount': a, 'unit': u},
      ],
      'steps': <String>['One.', 'Two.', 'Three.'],
    };

final MealPlan _plan = MealPlan.read(<String, Object?>{
  'weekStart': '2026-12-07',
  'kcal': 2300,
  'days': <Object?>[
    // Before today: never counted.
    <String, Object?>{
      'day': '2026-12-08',
      'meals': <Object?>[
        _meal('Past', <(String, num, String)>[('Saffron', 1, 'g')]),
      ],
    },
    <String, Object?>{
      'day': '2026-12-09',
      'meals': <Object?>[
        _meal('Chilli', <(String, num, String)>[
          ('Beef mince', 500, 'g'),
          ('Onions', 1, 'item'),
          ('Cumin', 1, 'tsp'),
          ('Soy sauce', 2, 'tbsp'),
        ]),
        <String, Object?>{
          'slot': 'lunch',
          'name': 'Chilli',
          'leftover': '2026-12-09',
        },
      ],
    },
    <String, Object?>{
      'day': '2026-12-10',
      'meals': <Object?>[
        _meal('Stew', <(String, num, String)>[
          ('beef mince', 300, 'g'),
          ('Onions', 0.5, 'item'),
          ('Paprika', 1, 'tbsp'),
          ('Stock', 500, 'ml'),
        ]),
      ],
    },
  ],
}, DateTime(2026, 12, 6))!;

KitchenItem _held(String name, [double? amount, KitchenUnit? unit]) =>
    KitchenItem(
      name: name,
      place: KitchenPlace.cupboard,
      amount: amount,
      unit: unit,
      at: DateTime(2026, 12, 1),
    );

void main() {
  final DateTime today = DateTime(2026, 12, 9);

  test('the remaining meals, summed by name and unit, less the kitchen', () {
    final ShoppingList list = shoppingList(_plan, <KitchenItem>[
      _held('Beef Mince', 200, KitchenUnit.g),
      _held('Cumin'),
      _held('Stock', 2, KitchenUnit.item),
      _held('Soy sauce', 150, KitchenUnit.ml),
    ], today);

    expect(list.from, today);
    expect(
      <String, (double, double)>{
        for (final ShoppingLine l in list.buy) l.name: (l.need, l.have),
      },
      <String, (double, double)>{'Beef mince': (800, 200), 'Onions': (1.5, 0)},
    );
    expect(list.buy.firstWhere((l) => l.name == 'Onions').buyWords, '2');
    // Paprika, a spoonful none held (tbsp counts as 3 tsp), is to check;
    // Stock, held in another unit, is not counted against, only flagged.
    expect(
      <String, (double, String?)>{
        for (final ShoppingLine l in list.check) l.name: (l.need, l.held),
      },
      <String, (double, String?)>{'Paprika': (3, null), 'Stock': (500, '2')},
    );
    // Cumin and the soy sauce: a spoonful of what is held at all is in.
    expect(list.covered, 2);
  });

  test('a plan for a later week counts every day, and the share text lists '
      'what to buy then what to check', () {
    final ShoppingList list = shoppingList(_plan, <KitchenItem>[
      _held('Stock'),
    ], DateTime(2026, 12, 1));
    expect(list.from, DateTime(2026, 12, 7));
    expect(list.buy.map((l) => l.name), contains('Saffron'));
    expect(
      list.shareText(),
      allOf(
        contains('Beef mince, 800 g'),
        endsWith('Check there is enough:\nCumin\nPaprika\nSoy sauce\nStock'),
      ),
    );
  });

  test('with an empty kitchen, spoonfuls are to check, never to buy', () {
    final ShoppingList list = shoppingList(_plan, <KitchenItem>[], today);
    expect(list.buy.map((l) => l.name), <String>[
      'Beef mince',
      'Onions',
      'Stock',
    ]);
    expect(list.check.map((l) => l.name), <String>[
      'Cumin',
      'Paprika',
      'Soy sauce',
    ]);
    expect(list.check.every((l) => l.held == null), isTrue);
    expect(list.covered, 0);
  });

  LoggedKitchenItem logged(String id, KitchenItem item) =>
      LoggedKitchenItem(item, id: id, createdAt: DateTime(2026, 12, 1));

  test('a tick adds what is left to buy to the item that holds it, and the '
      'list still reads as before it', () {
    final List<LoggedKitchenItem> kitchen = <LoggedKitchenItem>[
      logged('k1', _held('Beef mince', 200, KitchenUnit.g)),
    ];
    final ShoppingLine mince = shoppingList(
      _plan,
      kitchen.map((k) => k.entry),
      today,
    ).buy.firstWhere((l) => l.name == 'Beef mince');
    final t = tickInto(
      kitchen,
      name: mince.name,
      amount: mince.tickAmount,
      unit: mince.measure.kitchen,
      newId: 'new',
    );
    expect(t.id, 'k1');
    expect(t.creates, isFalse);
    expect(t.entry.amount, 800);
    final ShoppingTicks ticks = ShoppingTicks.none(
      _plan.at,
    ).withTick(mince.key, t.tick);

    final List<LoggedKitchenItem> after = <LoggedKitchenItem>[
      logged('k1', t.entry),
    ];
    expect(kitchenBeforeTicks(after, ticks).single.amount, 200);
    final ShoppingList again = shoppingList(
      _plan,
      kitchenBeforeTicks(after, ticks),
      today,
    );
    expect(again.buy.map((l) => l.name), contains('Beef mince'));
    expect(again.shareText(ticks), isNot(contains('Beef mince')));
    expect(again.shareText(), contains('Beef mince, 600 g'));

    // Unticked: back to what it held.
    expect(untickedItem(t.entry, t.tick)?.amount, 200);
  });

  test('a spoonful ticked is a new item holding some, gone when unticked', () {
    final t = tickInto(
      const <LoggedKitchenItem>[],
      name: 'Cumin',
      amount: null,
      unit: null,
      newId: 'new',
    );
    expect(t.creates, isTrue);
    expect(t.entry.unit, isNull);
    expect(t.entry.place, KitchenPlace.cupboard);
    expect(untickedItem(t.entry, t.tick), isNull);
    // Changed to a measure since: left alone.
    final KitchenItem measured = t.entry.copyWith(
      measure: () => (50, KitchenUnit.g),
    );
    expect(untickedItem(measured, t.tick), same(measured));
  });

  test('ticks belong to the plan they were made on', () {
    final ShoppingTicks ticks = ShoppingTicks.none(
      _plan.at,
    ).withTick('cumin|spoon', const ShopTick(item: 'k1'));
    final ShoppingTicks? read = ShoppingTicks.fromJson(ticks.toJson());
    expect(ShoppingTicks.of(read, _plan.at).ticked('cumin|spoon'), isTrue);
    expect(
      ShoppingTicks.of(read, _plan.at.add(const Duration(minutes: 1))).lines,
      isEmpty,
    );
  });
}
