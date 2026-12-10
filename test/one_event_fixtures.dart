// One invented day for the screens of "one event, logged once": the habits,
// their entries, and the foods and meals that went with them.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/nutrients.dart';

import 'fakes.dart';
import 'train_food_ui_fixtures.dart' show food;

/// A Wednesday.
final DateTime eventDay = DateTime(2026, 12, 9);
DateTime at(int hour, int minute) => DateTime(2026, 12, 9, hour, minute);
final DateTime drinkAt = at(14, 10);

Vice _habit(
  String id,
  String name,
  int order, {
  Unit unit = Unit.item,
  String? many,
  String? one,
  ViceCategory category = ViceCategory.other,
  bool archived = false,
}) => Vice(
  id: id,
  name: name,
  unit: unit,
  unitLabel: many,
  unitSingular: one,
  category: category,
  categoryStored: true,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, order)),
  archived: archived,
);

final Vice coffee = _habit(
  'coffee',
  'Coffee',
  1,
  many: 'cups',
  one: 'cup',
  category: ViceCategory.caffeine,
);
final Vice junk = _habit('junk', 'Junk food', 2, category: ViceCategory.food);
final Vice alcohol = _habit(
  'alcohol',
  'Alcohol',
  3,
  unit: Unit.drink,
  category: ViceCategory.alcohol,
);
final Vice late = _habit('late', 'Late nights', 4, unit: Unit.time);
final Vice energy = _habit(
  'energy',
  'Energy drinks',
  5,
  many: 'cans',
  one: 'can',
  category: ViceCategory.caffeine,
);
final List<Vice> habits = <Vice>[coffee, junk, alcohol, late, energy];

final Food drinkFood = food(
  'Energy drink',
  const <Nutrient, double>{
    Nutrient.kcal: 47,
    Nutrient.proteinG: 0,
    Nutrient.carbG: 11.6,
    Nutrient.sugarG: 11,
    Nutrient.fatG: 0,
    Nutrient.satFatG: 0,
    Nutrient.fibreG: 0,
    Nutrient.saltG: 0.2,
    Nutrient.caffeineMg: 32,
  },
  unit: FoodUnit.ml,
  serving: 500,
  pack: 500,
);
final Food flatWhite = food(
  'Flat white',
  const <Nutrient, double>{
    Nutrient.kcal: 45,
    Nutrient.proteinG: 2.6,
    Nutrient.carbG: 3.9,
    Nutrient.sugarG: 3.8,
    Nutrient.fatG: 2.1,
    Nutrient.satFatG: 1.3,
    Nutrient.fibreG: 0,
    Nutrient.saltG: 0.1,
    Nutrient.caffeineMg: 40,
  },
  unit: FoodUnit.ml,
  serving: 200,
);
final Food wrap = food('Chicken wrap', const <Nutrient, double>{
  Nutrient.kcal: 230,
  Nutrient.proteinG: 12,
  Nutrient.carbG: 25,
  Nutrient.sugarG: 2,
  Nutrient.fatG: 8.5,
  Nutrient.satFatG: 2,
  Nutrient.fibreG: 2,
  Nutrient.saltG: 1,
}, serving: 220);

List<ViceActivity> entriesAt(
  DateTime now, {
  bool drink = true,
  bool second = false,
}) => <ViceActivity>[
  for (final (Vice v, DateTime t) in <(Vice, DateTime)>[
    (late, at(0, 40)),
    (coffee, at(7, 40)),
    (coffee, at(10, 45)),
    if (drink) ...<(Vice, DateTime)>[(energy, drinkAt), (junk, drinkAt)],
    if (second) ...<(Vice, DateTime)>[(energy, at(14, 20)), (junk, at(14, 20))],
  ])
    if (!t.isAfter(now)) fakeActivity(v.id, 1, t),
];
