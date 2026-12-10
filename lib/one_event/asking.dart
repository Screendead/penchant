// What a food is asked about once (docs/fitness/one-event.md, "Asked once"),
// worked out on the device. Pure.

import 'package:tracker/data/category.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';

/// A serving holding this much is offered as a habit of that kind.
const double askCaffeineMg = 20;
const double askAlcoholG = 1;

/// The saved food behind [item], while what it counts as was never asked.
Food? unaskedFood(MealItem item, List<Food> foods) {
  if (!item.saved || item.counts != null) return null;
  final Food? f = foodNamed(foods, item.name);
  return f == null || f.counts != null ? null : f;
}

/// How much of [food] is one, before the person says.
double usualSize(Food food) => food.serving ?? food.pack ?? 100;

/// The habits of [habits] to offer ticked: caffeine's and alcohol's where a
/// serving holds enough.
List<Vice> likelyHabits(Food food, List<Vice> habits) {
  final Nutrients one = food.per100.scaled(usualSize(food) / 100);
  bool likely(Vice v) => switch (v.category) {
    ViceCategory.caffeine => (one[Nutrient.caffeineMg] ?? 0) >= askCaffeineMg,
    ViceCategory.alcohol => (one[Nutrient.alcoholG] ?? 0) >= askAlcoholG,
    _ => false,
  };
  return <Vice>[
    for (final Vice v in habits)
      if (!v.archived && !v.locked && likely(v)) v,
  ];
}
