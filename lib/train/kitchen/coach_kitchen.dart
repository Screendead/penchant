// What the coach is sent of the kitchen and the week's meals
// (docs/fitness/coach-kitchen.md, "The request"): the targets always, the
// items and plans when they were read. Train's own data, sent as the food
// log is.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/plan_check.dart';

/// The request's `kitchen` and its handles: `i<n>` to document id, the
/// oldest item `i1`.
typedef CoachKitchen = (Map<String, Object?> json, Map<String, String> handles);

/// [currency] is what plans are priced in: the budget's when one is set.
CoachKitchen coachKitchenJson({
  required MealTargets targets,
  required DateTime now,
  required String currency,
  List<LoggedKitchenItem>? items,
  List<LoggedMealPlan>? plans,
  BuyingLevel? buying,
  FoodBudget? budget,
}) {
  final Map<String, String> handles = <String, String>{};
  final Map<String, String> handleOf = <String, String>{};
  if (items != null) {
    final List<LoggedKitchenItem> oldest = items.toList()
      ..sort((LoggedKitchenItem a, LoggedKitchenItem b) {
        final int t = a.createdAt.compareTo(b.createdAt);
        return t != 0 ? t : a.id.compareTo(b.id);
      });
    for (final LoggedKitchenItem i in oldest.take(maxKitchenItems)) {
      final String h = 'i${handles.length + 1}';
      handles[h] = i.id;
      handleOf[i.id] = h;
    }
  }
  final DateTime today = startOfDay(now);
  final DateTime monday = addDays(today, -(today.weekday - 1));
  final Set<DateTime> weeks = <DateTime>{monday, addDays(monday, 7)};
  return (
    <String, Object?>{
      'targets': targets.toJson(),
      'currency': budget?.currency ?? currency,
      'buying': ?buying?.name,
      'budget': ?budget?.amount,
      if (items != null)
        'items': <Object?>[
          for (final LoggedKitchenItem i in byPlace(items))
            if (handleOf[i.id] case final String h) _item(h, i.entry),
        ],
      if (plans != null)
        'plans': <Object?>[
          for (final LoggedMealPlan p in planByWeek(plans))
            if (weeks.contains(p.weekStart)) _plan(p.plan),
        ],
    },
    handles,
  );
}

Map<String, Object?> _item(String handle, KitchenItem e) => <String, Object?>{
  'id': handle,
  'name': e.name,
  'place': e.place.name,
  if (e.amount case final double a) 'amount': a,
  if (e.unit case final KitchenUnit u) 'unit': u.name,
  if (e.opened) 'opened': true,
  if (e.useBy case final DateTime d) 'useBy': dayKey(d),
  'day': dayKey(e.at),
};

// A stored plan as the coach reads it: no steps or minutes, a leftover with
// its source's figures.
Map<String, Object?> _plan(MealPlan p) => <String, Object?>{
  'weekStart': dayKey(p.weekStart),
  'kcal': p.kcal,
  if (p.avoid.isNotEmpty) 'avoid': p.avoid,
  'days': <Object?>[
    for (final PlanDay d in p.days)
      <String, Object?>{
        'day': dayKey(d.day),
        'kcal': ?d.kcal,
        'offTarget': ?d.offTarget,
        'meals': <Object?>[
          for (final PlannedMeal m in d.meals)
            <String, Object?>{
              'slot': m.slot.name,
              'time': ?m.time,
              'name': m.name,
              'servings': ?m.servings,
              if (m.leftover case final DateTime from) 'leftover': dayKey(from),
              if (p.figuresOf(m) case final MealFigures f) 'per': f.toJson(),
              if (m.cooked)
                'ingredients': <Object?>[
                  for (final Ingredient i in m.ingredients) i.toJson(),
                ],
            },
        ],
      },
  ],
  if (p.prices.isNotEmpty)
    'prices': <Object?>[for (final PlanPrice x in p.prices) x.toJson()],
  'currency': ?p.currency,
};
