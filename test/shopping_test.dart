// The shopping list is arithmetic over stored plans and the kitchen: what
// the remaining meals need less what is held, by name and unit.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/shopping.dart';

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
      <String, (double, double)>{
        'Beef mince': (800, 200),
        'Onions': (1.5, 0),
        // tbsp counts as 3 tsp; none held.
        'Paprika': (3, 0),
      },
    );
    expect(list.buy.firstWhere((l) => l.name == 'Onions').buyWords, '2');
    // Held, but in another unit: not counted against, only flagged.
    expect(list.check.single.name, 'Stock');
    expect(list.check.single.held, '2');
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
        endsWith('Check there is enough:\nStock'),
      ),
    );
  });
}
