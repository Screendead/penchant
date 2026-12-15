// "I had this": what a planned meal logs as, whose servings, and which meal
// of the log is it.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/plan_log.dart';

import 'kitchen_fixtures.dart';

MealPlan get _plan => kitchenPlans(next: false).single.plan;

PlannedMeal _meal(int day, int i) => _plan.dayOf(kitchenPlanDay(day))!.meals[i];

LoggedMeal _logged(
  String text, {
  DateTime? day,
  List<String> items = const <String>[],
  required DateTime at,
}) => LoggedMeal(
  MealEntry(
    day: day ?? kitchenToday,
    text: text,
    items: <MealItem>[
      for (final String n in items)
        MealItem(
          name: n,
          amount: 1,
          unit: AmountUnit.serving,
          est: true,
          nutrients: Nutrients.none,
        ),
    ],
    at: at,
  ),
  id: text,
  createdAt: at,
);

void main() {
  group('servings', () {
    final PlannedMeal chicken = _meal(0, 1);

    test('one outside a household', () {
      expect(servingsFor(chicken, 'u'), 1);
    });

    test('the person’s own portion in a household, none when they eat none '
        'or are not named', () {
      final PlannedMeal shared = chicken.copyWith(
        portions: <String, double>{'u': 1.5, 'v': 0},
      );
      expect(servingsFor(shared, 'u'), 1.5);
      expect(servingsFor(shared, 'v'), isNull);
      expect(servingsFor(shared, 'w'), isNull);
      expect(servingsFor(shared, null), isNull);
    });

    test('none of a meal only the children eat', () {
      final PlannedMeal m = PlannedMeal.read(<String, Object?>{
        ...chicken.toJson(),
        'children': <String, Object?>{'c1': 0.5},
        'childOnly': true,
      })!;
      expect(m.childOnly, isTrue);
      expect(servingsFor(m, 'u'), isNull);
      expect(plannedEntry(_plan, m, 'u', kitchenNow), isNull);
    });
  });

  group('the item', () {
    test('is a serving’s figures times the servings, named after the meal', () {
      final MealItem item = plannedItem(_plan, _meal(0, 1), 1.5)!;
      expect(item.name, 'Chicken, rice and peas');
      expect(item.amount, 1.5);
      expect(item.unit, AmountUnit.serving);
      expect(item.est, isTrue);
      expect(item.nutrients.kcal, 1170);
      expect(item.nutrients.proteinG, 82.5);
      expect(item.nutrients[Nutrient.carbG], 135);
      expect(item.nutrients[Nutrient.fatG], 30);
      expect(item.nutrients[Nutrient.fibreG], 10.5);
    });

    test('of a leftover reads the meal it was cooked as', () {
      final PlannedMeal left = _meal(1, 1);
      expect(left.cooked, isFalse);
      expect(left.per, isNull);
      expect(plannedItem(_plan, left, 1)!.nutrients.kcal, 780);
    });

    test('is none when the plan holds no figures for it', () {
      final PlannedMeal orphan = PlannedMeal(
        slot: MealSlot.dinner,
        name: 'Soup',
        leftover: kitchenPlanDay(0),
      );
      expect(plannedItem(_plan, orphan, 1), isNull);
      expect(plannedEntry(_plan, orphan, 'u', kitchenNow), isNull);
    });
  });

  test('the entry is one meal logged as a food, today', () {
    final MealEntry e = plannedEntry(_plan, _meal(2, 2), 'u', kitchenNow)!;
    expect(e.text, 'Beef chilli with rice');
    expect(e.via, MealVia.food);
    expect(e.day, kitchenToday);
    expect(e.items.single.nutrients.kcal, _plan.figuresOf(_meal(0, 2))!.kcal);
    expect(e.fits, isTrue);
  });

  group('had', () {
    final PlannedMeal chilli = _meal(2, 2);

    test('by the meal’s name, whatever its case or spaces', () {
      final LoggedMeal l = _logged(
        '  beef CHILLI  with rice',
        at: kitchenToday.add(const Duration(hours: 19)),
      );
      expect(hadOn(<LoggedMeal>[l], chilli, kitchenToday), l);
    });

    test('by the coach’s words naming it', () {
      final LoggedMeal l = _logged(
        'I had Beef chilli with rice for dinner from my plan (leftovers).',
        at: kitchenToday.add(const Duration(hours: 19)),
      );
      expect(hadOn(<LoggedMeal>[l], chilli, kitchenToday), l);
    });

    test('by an item the coach logged under the meal’s name', () {
      final LoggedMeal l = _logged(
        'Dinner from my plan',
        items: <String>['Beef chilli with rice'],
        at: kitchenToday.add(const Duration(hours: 19)),
      );
      expect(hadOn(<LoggedMeal>[l], chilli, kitchenToday), l);
    });

    test('never on another day, nor another meal', () {
      expect(
        hadOn(
          <LoggedMeal>[
            _logged(
              'Beef chilli with rice',
              day: addDays(kitchenToday, -2),
              at: addDays(kitchenToday, -2),
            ),
            _logged('Beef chilli', at: kitchenNow),
          ],
          chilli,
          kitchenToday,
        ),
        isNull,
      );
    });

    test('the first logged of two', () {
      final LoggedMeal early = _logged(
        'Beef chilli with rice',
        at: kitchenToday.add(const Duration(hours: 18)),
      );
      final LoggedMeal late = _logged(
        'Beef chilli with rice',
        at: kitchenToday.add(const Duration(hours: 20)),
      );
      expect(hadOn(<LoggedMeal>[late, early], chilli, kitchenToday), early);
    });
  });
}
