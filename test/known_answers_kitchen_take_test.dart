// Writes the kitchen-take known-answer vectors from the real Dart code:
// taking from one item (takeFrom), what cooking a recipe takes and could not
// (recipeTakes, with and without an item cap), putting a take back (putBack)
// and the items to use first (tonightOf's useFirst). Skipped unless a
// directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_kitchen_take_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/household/tonight.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_take.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');

DateTime _ms(int day, [int hour = 9]) => DateTime(2026, 1, day, hour);

KitchenItem _item(
  String name,
  KitchenPlace place, {
  double? amount,
  KitchenUnit? unit,
  DateTime? useBy,
  bool opened = false,
  int day = 2,
  KitchenVia via = KitchenVia.coach,
}) => KitchenItem(
  name: name,
  place: place,
  amount: amount,
  unit: unit,
  useBy: useBy,
  opened: opened,
  at: _ms(day),
  via: via,
);

LoggedKitchenItem _held(String id, KitchenItem item, int createdDay) =>
    LoggedKitchenItem(item, id: id, createdAt: _ms(createdDay));

Map<String, Object?> _heldJson(LoggedKitchenItem k) => <String, Object?>{
  'id': k.id,
  'createdAt': k.createdAt.millisecondsSinceEpoch,
  'item': k.entry.toJson(),
};

PlannedMeal _meal(
  String name,
  List<Ingredient> ingredients, {
  int servings = 2,
  DateTime? leftover,
}) => leftover != null
    ? PlannedMeal(slot: MealSlot.dinner, name: name, leftover: leftover)
    : PlannedMeal(
        slot: MealSlot.dinner,
        name: name,
        servings: servings,
        ingredients: ingredients,
      );

Ingredient _ing(String name, double amount, IngredientUnit unit) =>
    Ingredient(name: name, amount: amount, unit: unit);

Map<String, Object?> _mealJson(PlannedMeal m) => <String, Object?>{
  'name': m.name,
  'servings': ?m.servings,
  if (m.leftover case final DateTime d) 'leftover': dayKey(d),
  'ingredients': <Object?>[
    for (final Ingredient i in m.ingredients) i.toJson(),
  ],
};

final List<LoggedKitchenItem> _kitchen = <LoggedKitchenItem>[
  _held(
    'k1',
    _item('Oat milk', KitchenPlace.fridge, amount: 600, unit: KitchenUnit.ml),
    3,
  ),
  _held(
    'k2',
    _item(
      'oat  milk',
      KitchenPlace.cupboard,
      amount: 1000,
      unit: KitchenUnit.ml,
      useBy: DateTime(2026, 1, 20),
    ),
    1,
  ),
  _held(
    'k3',
    _item('Oat milk', KitchenPlace.freezer, amount: 500, unit: KitchenUnit.ml),
    1,
  ),
  _held(
    'k4',
    _item('Spinach', KitchenPlace.fridge, amount: 120, unit: KitchenUnit.g),
    2,
  ),
  _held(
    'k5',
    _item('Eggs', KitchenPlace.fridge, amount: 6, unit: KitchenUnit.item),
    2,
  ),
  _held('k6', _item('Rice', KitchenPlace.cupboard), 1),
  _held(
    'k7',
    _item('Butter', KitchenPlace.fridge, amount: 2, unit: KitchenUnit.item),
    4,
  ),
  _held(
    'k8',
    _item('Salmon', KitchenPlace.fridge, amount: 1, unit: KitchenUnit.item),
    5,
  ),
  _held(
    'k9',
    _item('Salmon', KitchenPlace.freezer, amount: 2, unit: KitchenUnit.item),
    5,
  ),
  _held(
    'k10',
    _item(
      'Yoghurt',
      KitchenPlace.fridge,
      amount: 500,
      unit: KitchenUnit.g,
      useBy: DateTime(2026, 1, 11),
    ),
    6,
  ),
];

Map<String, Object?> _takeFromCase(
  String name,
  KitchenItem item,
  double? take,
  KitchenVia via,
) => <String, Object?>{
  'name': name,
  'item': item.toJson(),
  'take': take,
  'at': _ms(9, 18).millisecondsSinceEpoch,
  'via': via.name,
  'result': takeFrom(item, take, _ms(9, 18), via: via)?.toJson(),
};

Map<String, Object?> _recipeCase(
  String name,
  PlannedMeal meal, {
  int? maxItems,
  List<LoggedKitchenItem>? kitchen,
}) {
  final List<LoggedKitchenItem> from = kitchen ?? _kitchen;
  final RecipeTakes r = recipeTakes(meal, from, maxItems: maxItems);
  return <String, Object?>{
    'name': name,
    'meal': _mealJson(meal),
    'maxItems': maxItems,
    'kitchen': <Object?>[for (final LoggedKitchenItem k in from) _heldJson(k)],
    'uses': <Object?>[
      for (final MapEntry<String, double> e in r.uses.entries)
        <String, Object?>{'id': e.key, 'amount': e.value},
    ],
    'gaps': <Object?>[
      for (final KitchenGap g in r.gaps)
        <String, Object?>{
          'name': g.name,
          'kind': g.kind.name,
          'measure': g.measure.name,
          'need': g.need,
          'have': g.have,
        },
    ],
  };
}

Map<String, Object?> _putBackCase(
  String name,
  KitchenItem? now,
  KitchenItem before,
  double amount,
) {
  final KitchenTook took = KitchenTook(
    id: 'k1',
    before: before,
    createdAt: _ms(1),
    amount: amount,
  );
  return <String, Object?>{
    'name': name,
    'now': now?.toJson(),
    'before': before.toJson(),
    'amount': amount,
    'at': _ms(10, 8).millisecondsSinceEpoch,
    'result': putBack(now, took, _ms(10, 8))?.toJson(),
  };
}

Map<String, Object?> _useFirstCase(String name, DateTime today) {
  final List<LoggedMealPlan> plans = <LoggedMealPlan>[
    LoggedMealPlan(
      MealPlan(
        weekStart: DateTime(2026, 1, 5),
        kcal: 2000,
        at: _ms(4),
        days: <PlanDay>[
          for (int d = 5; d <= 11; d++)
            PlanDay(
              day: DateTime(2026, 1, d),
              meals: <PlannedMeal>[
                _meal('Soup', <Ingredient>[
                  _ing('Leek', 1, IngredientUnit.item),
                ]),
              ],
            ),
        ],
      ),
      id: 'p1',
      createdAt: _ms(4),
    ),
  ];
  final List<LoggedKitchenItem> kitchen = <LoggedKitchenItem>[
    _held(
      'a',
      _item('spinach', KitchenPlace.fridge, useBy: DateTime(2026, 1, 9)),
      1,
    ),
    _held(
      'b',
      _item('Yoghurt', KitchenPlace.fridge, useBy: DateTime(2026, 1, 10)),
      1,
    ),
    _held(
      'c',
      _item('Salmon', KitchenPlace.fridge, useBy: DateTime(2026, 1, 8)),
      1,
    ),
    _held('d', _item('Rice', KitchenPlace.cupboard), 1),
    _held(
      'e',
      _item('Ham', KitchenPlace.fridge, useBy: DateTime(2026, 1, 7)),
      1,
    ),
    _held(
      'f',
      _item('Kale', KitchenPlace.fridge, useBy: DateTime(2026, 1, 9)),
      1,
    ),
    _held(
      'g',
      _item('Milk', KitchenPlace.fridge, useBy: DateTime(2026, 1, 8)),
      1,
    ),
  ];
  final Tonight? t = tonightOf(
    plans: plans,
    kitchen: kitchen,
    today: today,
    uid: 'u1',
    partner: 'u2',
  );
  return <String, Object?>{
    'name': name,
    'today': dayKey(today),
    'kitchen': <Object?>[
      for (final LoggedKitchenItem k in kitchen) _heldJson(k),
    ],
    'useFirst': <Object?>[
      for (final KitchenItem i in t?.useFirst ?? const <KitchenItem>[]) i.name,
    ],
  };
}

Map<String, Object?> kitchenTake() => <String, Object?>{
  'about':
      'lib/train/kitchen/kitchen_take.dart and tonight.dart\'s use-first, '
      'each case under its part. Times are milliseconds since the epoch in '
      'Europe/London.',
  'cases': <Object?>[
    for (final MapEntry<String, List<Object?>> part in _parts().entries)
      for (final Object? c in part.value)
        <String, Object?>{'part': part.key, ...c! as Map<String, Object?>},
  ],
};

Map<String, List<Object?>> _parts() => <String, List<Object?>>{
  'takeFrom': <Object?>[
    _takeFromCase(
      'part',
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 1000,
        unit: KitchenUnit.ml,
      ),
      250,
      KitchenVia.person,
    ),
    _takeFromCase(
      'all by amount',
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 1000,
        unit: KitchenUnit.ml,
      ),
      1000,
      KitchenVia.coach,
    ),
    _takeFromCase(
      'within a hair of all',
      _item('Flour', KitchenPlace.cupboard, amount: 0.3, unit: KitchenUnit.g),
      0.1 + 0.2,
      KitchenVia.coach,
    ),
    _takeFromCase(
      'all of it',
      _item('Eggs', KitchenPlace.fridge, amount: 6, unit: KitchenUnit.item),
      null,
      KitchenVia.person,
    ),
    _takeFromCase(
      'all of one held with none',
      _item('Rice', KitchenPlace.cupboard),
      null,
      KitchenVia.coach,
    ),
    _takeFromCase(
      'part of an opened one with a use-by',
      _item(
        'Cream',
        KitchenPlace.fridge,
        amount: 300,
        unit: KitchenUnit.ml,
        opened: true,
        useBy: DateTime(2026, 1, 12),
      ),
      100.5,
      KitchenVia.person,
    ),
  ],
  'recipeTakes': <Object?>[
    _recipeCase(
      'soonest use-by, then fridge, cupboard, freezer, then oldest',
      _meal('Porridge', <Ingredient>[
        _ing('oat milk', 1800, IngredientUnit.ml),
      ]),
    ),
    _recipeCase(
      'short: all of it taken',
      _meal('Big porridge', <Ingredient>[
        _ing('Oat Milk', 2500, IngredientUnit.ml),
      ]),
    ),
    _recipeCase(
      'missing, kept, spoonfuls skipped, lines of one name added',
      _meal('Salmon rice', <Ingredient>[
        _ing('Salmon', 2, IngredientUnit.item),
        _ing('Rice', 150, IngredientUnit.g),
        _ing('Lemon', 1, IngredientUnit.item),
        _ing('Butter', 1, IngredientUnit.tbsp),
        _ing('Spinach', 50, IngredientUnit.g),
        _ing('spinach', 30, IngredientUnit.g),
        _ing('Spinach', 1, IngredientUnit.item),
        _ing('Eggs', 2, IngredientUnit.item),
        _ing('Yoghurt', 100, IngredientUnit.ml),
      ]),
    ),
    _recipeCase(
      'a cap of two items',
      _meal('Brunch', <Ingredient>[
        _ing('Eggs', 2, IngredientUnit.item),
        _ing('Salmon', 2, IngredientUnit.item),
        _ing('Spinach', 50, IngredientUnit.g),
        _ing('Pepper', 1, IngredientUnit.item),
      ]),
      maxItems: 2,
    ),
    _recipeCase(
      'a leftover takes nothing',
      _meal('Porridge', const <Ingredient>[], leftover: DateTime(2026, 1, 8)),
    ),
    _recipeCase(
      'an empty kitchen',
      _meal('Omelette', <Ingredient>[_ing('Eggs', 3, IngredientUnit.item)]),
      kitchen: const <LoggedKitchenItem>[],
    ),
  ],
  'putBack': <Object?>[
    _putBackCase(
      'gone: made again holding what was taken',
      null,
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 1000,
        unit: KitchenUnit.ml,
      ),
      400,
    ),
    _putBackCase(
      'untouched since: as it was',
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 600,
        unit: KitchenUnit.ml,
        day: 9,
      ),
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 1000,
        unit: KitchenUnit.ml,
      ),
      400,
    ),
    _putBackCase(
      'changed since: the take added',
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 300,
        unit: KitchenUnit.ml,
        day: 9,
      ),
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 1000,
        unit: KitchenUnit.ml,
      ),
      400,
    ),
    _putBackCase(
      'moved since: the take added',
      _item(
        'Oat milk',
        KitchenPlace.cupboard,
        amount: 600,
        unit: KitchenUnit.ml,
        day: 9,
      ),
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 1000,
        unit: KitchenUnit.ml,
      ),
      400,
    ),
    _putBackCase(
      'another unit now: left as it is',
      _item('Oat milk', KitchenPlace.fridge, amount: 1, unit: KitchenUnit.item),
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 1000,
        unit: KitchenUnit.ml,
      ),
      400,
    ),
    _putBackCase(
      'no amount now: left as it is',
      _item('Oat milk', KitchenPlace.fridge),
      _item(
        'Oat milk',
        KitchenPlace.fridge,
        amount: 1000,
        unit: KitchenUnit.ml,
      ),
      400,
    ),
  ],
  'useFirst': <Object?>[
    _useFirstCase(
      'today to two days on, soonest, then name, three',
      DateTime(2026, 1, 8),
    ),
    _useFirstCase('the last day', DateTime(2026, 1, 10)),
  ],
};

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{'37-kitchen-take': kitchenTake};

void main() {
  test('writes the kitchen-take known-answer vectors', () async {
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
