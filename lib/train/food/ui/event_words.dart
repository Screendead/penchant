// What an event's parts read as: the habits an item counted as, and the
// name of an amount of a food. Pure.

import 'package:tracker/data/category.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/food_day.dart';

/// The word beside figures nobody has said: the habit's usual.
const String usualWord = 'your usual';

/// Whether what is logged under [category] is eaten or drunk.
bool goesWithFood(ViceCategory category) => switch (category) {
  ViceCategory.food || ViceCategory.caffeine || ViceCategory.alcohol => true,
  _ => false,
};

/// What [items] counted as, a habit each, in the order first named.
List<CountedHabit> countedIn(Iterable<MealItem> items) {
  final Map<String, double> by = <String, double>{};
  for (final MealItem i in items) {
    for (final ItemCount c in i.counts ?? const <ItemCount>[]) {
      by[c.habit] = (by[c.habit] ?? 0) + c.amount;
    }
  }
  return <CountedHabit>[
    for (final MapEntry<String, double> e in by.entries)
      (habit: e.key, amount: countOf(e.value)),
  ];
}

/// The habits [food] counts as, without how much of each.
List<CountedHabit> habitsOf(Food food) => <CountedHabit>[
  for (final HabitAmount h in food.counts?.habits ?? const <HabitAmount>[])
    (habit: h.habit, amount: null),
];

/// The habits [meal] would count as eaten again, by its saved foods now.
List<CountedHabit> habitsOfMeal(MealEntry meal, List<Food> foods) =>
    <CountedHabit>[
      for (final String habit in <String>{
        for (final MealItem i in meal.items)
          if (i.saved)
            for (final HabitAmount h
                in foodNamed(foods, i.name)?.counts?.habits ??
                    const <HabitAmount>[])
              h.habit,
      })
        (habit: habit, amount: null),
    ];

/// How much [item] was, a serving or a pack of one of [foods] as what it
/// holds: "500 ml".
String itemSize(MealItem item, List<Food> foods) {
  final Food? food = item.saved ? foodNamed(foods, item.name) : null;
  return food == null
      ? amountWords(item.amount, item.unit)
      : (food: food, amount: item.amount, unit: item.unit).size;
}

/// "Energy drink, 500 ml"; one serving of what is not saved, by name alone.
String itemTitle(MealItem item, List<Food> foods) =>
    itemSize(item, foods) == '1 serving'
    ? item.name
    : '${item.name}, ${itemSize(item, foods)}';

/// What its figures rest on, as a word beside them; null for a label's.
String? restsOn(Iterable<MealItem> items) {
  if (items.isEmpty) return null;
  if (items.every((MealItem i) => i.guess)) return usualWord;
  final Iterable<MealItem> guessed = items.where(
    (MealItem i) => i.est && !i.guess,
  );
  return guessed.isEmpty
      ? null
      : guessed.length == items.length
      ? 'estimate'
      : 'part estimate';
}

/// An amount of a saved food, to log or to keep as a usual.
typedef FoodAmount = ({Food food, double amount, AmountUnit unit});

extension FoodAmountWords on FoodAmount {
  /// "500 ml", a serving or a pack given as what it holds.
  String get size =>
      switch (food.weightless ? null : food.amountOf(amount, unit)) {
        final double v => '${amountFigure(v)} ${food.unit.name}',
        null => amountWords(amount, unit),
      };

  /// "Energy drink, 500 ml".
  String get title => '${food.name}, $size';

  bool get est => food.source == FoodSource.estimate;

  String figures({bool sugar = false}) =>
      switch (food.nutrientsFor(amount, unit)) {
        final Nutrients n => mealFigures(n, est: est, sugar: sugar),
        null => '',
      };
}

/// How much of [food] to offer: what was last eaten of it in [log], newest
/// first, else its serving, its pack or 100. A batch's pack is the whole
/// pot, never offered.
FoodAmount usualAmountOf(Food food, Iterable<LoggedMeal> log) {
  for (final LoggedMeal m in log) {
    for (final MealItem i in m.entry.items) {
      if (i.saved &&
          i.name.toLowerCase() == food.name.toLowerCase() &&
          food.amountOf(i.amount, i.unit) != null) {
        return (food: food, amount: i.amount, unit: i.unit);
      }
    }
  }
  if (food.serving != null) {
    return (food: food, amount: 1, unit: AmountUnit.serving);
  }
  if (food.pack != null && food.batch == null) {
    return (food: food, amount: 1, unit: AmountUnit.pack);
  }
  return (
    food: food,
    amount: 100,
    unit: food.unit == FoodUnit.g ? AmountUnit.g : AmountUnit.ml,
  );
}

/// The meals of several things in [log], newest first, that a tap can log
/// again as they were: one of each name, at most [most], from the last
/// fortnight.
List<LoggedMeal> mealsToRepeat(
  Iterable<LoggedMeal> log,
  DateTime today, {
  int most = 6,
}) {
  final Set<String> seen = <String>{};
  return <LoggedMeal>[
    for (final LoggedMeal m in log)
      if (m.editable &&
          m.entry.items.length > 1 &&
          daysBetween(m.entry.day, today) <= 14 &&
          seen.length < most &&
          seen.add(m.entry.text.toLowerCase()))
        m,
  ];
}

/// "as this morning", "as yesterday", "as on Dec 5".
String asBefore(MealEntry meal, DateTime today) {
  final int days = daysBetween(meal.day, today);
  if (days == 1) return 'as yesterday';
  if (days != 0) return 'as on ${formatShortDay(meal.day)}';
  final int? hour = meal.time == null
      ? null
      : int.parse(meal.time!.substring(0, 2));
  return switch (hour) {
    null => 'as earlier today',
    < 12 => 'as this morning',
    < 18 => 'as this afternoon',
    _ => 'as this evening',
  };
}

/// When [food] was last eaten in [log], newest first.
DateTime? lastEaten(Food food, Iterable<LoggedMeal> log) => log
    .where(
      (LoggedMeal m) => m.entry.items.any(
        (MealItem i) =>
            i.saved && i.name.toLowerCase() == food.name.toLowerCase(),
      ),
    )
    .firstOrNull
    ?.createdAt;

/// The last had first, what is not in the log after, each kept in its order
/// where two are the same.
List<T> byLast<T>(List<(DateTime?, T)> all) {
  final List<(int, (DateTime?, T))> order = all.indexed.toList()
    ..sort(((int, (DateTime?, T)) a, (int, (DateTime?, T)) b) {
      final DateTime? x = a.$2.$1;
      final DateTime? y = b.$2.$1;
      final int byTime = x == null || y == null
          ? (x == null ? 1 : 0) - (y == null ? 1 : 0)
          : y.compareTo(x);
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
  return <T>[for (final (int _, (DateTime? _, T v)) in order) v];
}
