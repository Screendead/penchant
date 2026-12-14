// The cookbook's fold: what joins the book, how a dish's times are counted
// and which version of it is kept. The renders show the rest.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/kitchen/cookbook.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/ui/cookbook_page.dart';
import 'package:tracker/train/kitchen/ui/plan_parts.dart' show planDayWords;

import 'cookbook_fixtures.dart';

CookbookRecipe _named(List<CookbookRecipe> book, String name) =>
    book.singleWhere((CookbookRecipe r) => r.name == name);

LoggedMealPlan _plan(DateTime monday, List<Map<String, Object?>> meals) =>
    LoggedMealPlan(
      MealPlan.read(
        <String, Object?>{
          'weekStart': dayKey(monday),
          'kcal': 2300,
          'days': <Object?>[
            <String, Object?>{'day': dayKey(monday), 'meals': meals},
          ],
        },
        monday,
        stored: true,
      )!,
      id: dayKey(monday),
      createdAt: monday,
    );

Map<String, Object?> _meal(String name, {String slot = 'dinner'}) =>
    <String, Object?>{
      'slot': slot,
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
        <String, Object?>{'name': 'Rice', 'amount': 150, 'unit': 'g'},
      ],
      'steps': <String>['One.', 'Two.', 'Three.'],
    };

void main() {
  final List<CookbookRecipe> book = cookbook(cookbookPlans(), cookbookToday);

  test('every dish cooked up to today joins once, sorted by name', () {
    expect(book.map((CookbookRecipe r) => r.name), <String>[
      'Beef chilli with rice',
      'Chicken and chickpea traybake',
      'Chicken, rice and peas',
      'Eggs on sourdough with spinach',
      'Greek yoghurt, oats and berries',
      'Hummus and carrot sticks',
      'Lentil and tomato soup',
      'Salmon, potatoes and greens',
      'Tofu and vegetable stir-fry',
      'Tuna and bean salad',
    ]);
  });

  test('leftovers and days after today are not counted', () {
    // Cooked on two Mondays; eaten again as leftovers on four days.
    expect(_named(book, 'Lentil and tomato soup').planned, 2);
    // Planned again for tomorrow, which has not come.
    expect(_named(book, 'Salmon, potatoes and greens').planned, 1);
    expect(
      _named(book, 'Salmon, potatoes and greens').lastDay,
      DateTime(2026, 12, 1),
    );
  });

  test('a dish counts its days and marks, and keeps its latest recipe', () {
    final CookbookRecipe chilli = _named(book, 'Beef chilli with rice');
    expect(chilli.planned, 3);
    expect(chilli.made, 2);
    expect(chilli.lastDay, cookbookToday);
    expect(chilli.lastMade?.by, cookbookOther);
    expect(startOfDay(chilli.lastMade!.at), DateTime(2026, 12, 14));
    // 35 minutes in the first week's version, 30 since.
    expect(chilli.meal.minutes, 30);
  });

  test('a name matches whatever its case and spacing', () {
    final DateTime m1 = DateTime(2026, 12, 7);
    final DateTime m2 = DateTime(2026, 12, 14);
    final List<CookbookRecipe> two = cookbook(<LoggedMealPlan>[
      _plan(m1, <Map<String, Object?>>[_meal('Fish  pie')]),
      _plan(m2, <Map<String, Object?>>[_meal('fish pie', slot: 'lunch')]),
    ], m2);
    expect(two, hasLength(1));
    expect(two.single.planned, 2);
    expect(two.single.name, 'fish pie');
    expect(two.single.slot, MealSlot.lunch);
  });

  test('no plans, no book', () {
    expect(cookbook(const <LoggedMealPlan>[], cookbookToday), isEmpty);
  });

  test('"cooked" only where a member marked it, named from this side', () {
    String words(String name, {String? self = cookbookSelf}) {
      final ({String count, String last}) h = cookbookHistory(
        _named(book, name),
        today: cookbookToday,
        selfUid: self,
      );
      return '${h.count} · ${h.last}';
    }

    expect(
      words('Beef chilli with rice'),
      'Cooked twice · Last by the other member on ${planDayWords(DateTime(2026, 12, 14))}',
    );
    expect(
      words('Beef chilli with rice', self: cookbookOther),
      'Cooked twice · Last by you on ${planDayWords(DateTime(2026, 12, 14))}',
    );
    expect(
      words('Chicken and chickpea traybake'),
      'Cooked twice · Last by you on ${planDayWords(DateTime(2026, 12, 15))}',
    );
    expect(
      words('Tofu and vegetable stir-fry'),
      'Planned once · Last on ${planDayWords(DateTime(2026, 12, 8))}',
    );
    expect(words('Tuna and bean salad'), 'Planned twice · Last today');
  });
}
