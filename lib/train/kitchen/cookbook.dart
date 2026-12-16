// The cookbook (docs/architecture/food-and-kitchen.md, "The cookbook"): every recipe
// the coach's meal plans have held up to today, read from the plans already
// stored. Nothing is kept for it.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart' show sameName;
import 'package:tracker/train/kitchen/meal_plan.dart';

/// One dish in the book: its latest recipe and how often it came round.
class CookbookRecipe {
  const CookbookRecipe({
    required this.meal,
    required this.lastDay,
    required this.planned,
    required this.made,
    this.lastMade,
  });

  /// The dish as the latest plan holding it wrote it.
  final PlannedMeal meal;

  /// The latest day on or before today it was planned to be cooked.
  final DateTime lastDay;

  /// The days it was planned to be cooked, on or before today.
  final int planned;

  /// Of those, the ones a household member marked cooked.
  final int made;

  /// The latest of those marks.
  final MealMade? lastMade;

  String get name => meal.name;
  MealSlot get slot => meal.slot;
}

/// The book from [plans]: each dish cooked on a day up to [today] once,
/// matched by name ([sameName]) whatever its slot, with the recipe of its
/// latest day. Leftovers are not recipes; days after today have not come.
/// Sorted by name.
List<CookbookRecipe> cookbook(Iterable<LoggedMealPlan> plans, DateTime today) {
  final DateTime last = startOfDay(today);
  final Map<String, _Tally> tally = <String, _Tally>{};
  for (final LoggedMealPlan p in planByWeek(plans)) {
    for (final PlanDay d in p.plan.days) {
      if (d.day.isAfter(last)) continue;
      for (final PlannedMeal m in d.meals) {
        if (!m.cooked) continue;
        (tally[sameName(m.name)] ??= _Tally()).add(m, d.day);
      }
    }
  }
  return <CookbookRecipe>[for (final _Tally t in tally.values) t.recipe]
    ..sort((CookbookRecipe a, CookbookRecipe b) {
      final int byName = sameName(a.name).compareTo(sameName(b.name));
      return byName != 0 ? byName : a.slot.index.compareTo(b.slot.index);
    });
}

class _Tally {
  PlannedMeal? _meal;
  DateTime? _day;
  int _planned = 0;
  int _made = 0;
  MealMade? _lastMade;

  void add(PlannedMeal m, DateTime day) {
    _planned++;
    // Plans come oldest week first, days in order, so a later one is newer.
    if (_day == null || !day.isBefore(_day!)) {
      _meal = m;
      _day = day;
    }
    final MealMade? made = m.made;
    if (made != null) {
      _made++;
      if (_lastMade == null || made.at.isAfter(_lastMade!.at)) {
        _lastMade = made;
      }
    }
  }

  CookbookRecipe get recipe => CookbookRecipe(
    meal: _meal!,
    lastDay: _day!,
    planned: _planned,
    made: _made,
    lastMade: _lastMade,
  );
}
