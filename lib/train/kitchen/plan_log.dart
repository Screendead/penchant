// "I had this": a planned meal logged as it stands in the plan, at one
// serving's figures times the person's servings. Pure. The kitchen is not
// touched; only the coach's kitchen_use takes out what a meal used.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

/// The servings of [m] that [uid] eats: their portion in a household plan,
/// else one. Null when they eat none of it, or only the children do.
double? servingsFor(PlannedMeal m, String? uid) {
  if (m.childOnly) return null;
  if (m.portions.isEmpty) return 1;
  final double n = m.portions[uid] ?? 0;
  return n > 0 ? n : null;
}

/// [m] as one item eaten: [servings] of it at its plan's figures, a
/// leftover's from the meal it was cooked as. Null when the plan holds no
/// figures for it.
MealItem? plannedItem(MealPlan plan, PlannedMeal m, double servings) {
  final MealFigures? per = plan.figuresOf(m);
  if (per == null || servings <= 0) return null;
  final MealFigures f = per.times(servings);
  return MealItem(
    name: m.name,
    amount: servings,
    unit: AmountUnit.serving,
    est: true,
    nutrients: Nutrients(<Nutrient, double>{
      Nutrient.kcal: figure(f.kcal),
      Nutrient.proteinG: figure(f.proteinG),
      Nutrient.carbG: figure(f.carbG),
      Nutrient.fatG: figure(f.fatG),
      Nutrient.fibreG: figure(f.fibreG),
    }),
  );
}

/// What "I had this" logs for [uid]: [m] as one meal named after it. Only
/// its text and items are kept; the log stamps the day and time.
MealEntry? plannedEntry(
  MealPlan plan,
  PlannedMeal m,
  String? uid,
  DateTime now,
) {
  final double? servings = servingsFor(m, uid);
  if (servings == null) return null;
  final MealItem? item = plannedItem(plan, m, servings);
  if (item == null) return null;
  return MealEntry(
    day: startOfDay(now),
    text: m.name,
    items: <MealItem>[item],
    at: now,
    via: MealVia.food,
  );
}

/// The meal in [log] on [day] that is [m], by name: one "I had this" made,
/// or one the coach logged with the meal's name in its words or as an item.
/// The first logged when there are several.
LoggedMeal? hadOn(List<LoggedMeal> log, PlannedMeal m, DateTime day) {
  final String name = sameName(m.name);
  LoggedMeal? first;
  for (final LoggedMeal l in log) {
    if (l.entry.day != day || l.entry.settled) continue;
    if (!sameName(l.entry.text).contains(name) &&
        !l.entry.items.any((MealItem i) => sameName(i.name) == name)) {
      continue;
    }
    if (first == null || l.createdAt.isBefore(first.createdAt)) first = l;
  }
  return first;
}
