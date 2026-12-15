// The shopping list (docs/fitness/coach-kitchen.md, "What the person sees"):
// what a plan's cooked meals from today to the week's end need, less what the
// kitchen holds. Pure.

import 'package:intl/intl.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';

/// How an amount is counted: tsp and tbsp together, in tsp.
enum ShopMeasure {
  g,
  ml,
  item,
  spoon;

  static ShopMeasure of(IngredientUnit u) => switch (u) {
    IngredientUnit.g => g,
    IngredientUnit.ml => ml,
    IngredientUnit.item => item,
    IngredientUnit.tsp || IngredientUnit.tbsp => spoon,
  };

  KitchenUnit? get kitchen => switch (this) {
    g => KitchenUnit.g,
    ml => KitchenUnit.ml,
    item => KitchenUnit.item,
    spoon => null,
  };
}

/// One thing the plan uses.
class ShoppingLine {
  const ShoppingLine({
    required this.name,
    required this.measure,
    required this.need,
    this.have = 0,
    this.held,
    this.price,
  });

  /// As the plan first names it.
  final String name;
  final ShopMeasure measure;

  /// What the meals use, in [measure] (tsp for a spoon).
  final double need;

  /// What the kitchen holds of it in the same unit.
  final double have;

  /// The kitchen holds it, but not in an amount that can be taken off:
  /// with none, or in another unit. The kitchen's words for it ("some",
  /// "3"), or null when it holds none of it that way.
  final String? held;

  /// The coach's estimate of buying it for the week, in the plan's currency.
  final double? price;

  double get toBuy => need - have > 0 ? need - have : 0;

  /// [shopLineKey] of this line.
  String get key => shopLineKey(name, measure.name);

  /// What a tick adds to the kitchen: what is left to buy, a count whole; or
  /// for a line the kitchen holds unmeasured, what the meals need; nothing
  /// measured for a spoon.
  double? get tickAmount => switch (measure) {
    ShopMeasure.spoon => null,
    ShopMeasure.item => (held == null ? toBuy : need).ceilToDouble(),
    _ => held == null ? toBuy : need,
  };

  /// [toBuy] in its unit: "400 g", "1.2 kg", "2", "1 tbsp"; a count whole,
  /// since half an onion is bought as one.
  String get buyWords => amountWords(
    measure == ShopMeasure.item ? toBuy.ceilToDouble() : toBuy,
    measure,
  );
  String get needWords => amountWords(need, measure);
  String get haveWords => amountWords(have, measure);

  /// "Chicken thighs, 400 g"; a line that holds a count reads "Onion, 2".
  String get shareWords => '$name, $buyWords';
}

/// What a list holds, in reading order.
class ShoppingList {
  const ShoppingList({
    required this.buy,
    required this.check,
    required this.covered,
    required this.from,
    required this.to,
    this.currency,
  });

  /// What to buy, by name.
  final List<ShoppingLine> buy;

  /// What the kitchen holds some of in a way the list cannot measure.
  final List<ShoppingLine> check;

  /// How many things the kitchen already holds enough of.
  final int covered;

  /// The days counted, local midnights.
  final DateTime from;
  final DateTime to;

  /// The currency of the lines' prices.
  final String? currency;

  bool get isEmpty => buy.isEmpty && check.isEmpty;

  /// The coach's estimates of what is to buy, added up; null with none.
  double? get estimatedCost {
    final List<double> prices = <double>[
      for (final ShoppingLine l in buy) ?l.price,
    ];
    return prices.isEmpty
        ? null
        : prices.fold<double>(0, (double s, double p) => s + p);
  }

  /// The list as plain text for the share sheet, less the lines [ticks]
  /// holds as bought.
  String shareText([ShoppingTicks? ticks]) {
    final String week = DateFormat.MMMd(formatLocale).format(from);
    bool left(ShoppingLine l) => !(ticks?.ticked(l.key) ?? false);
    final List<ShoppingLine> toCheck = check.where(left).toList();
    return <String>[
      'Shopping for meals from $week',
      '',
      for (final ShoppingLine l in buy.where(left)) l.shareWords,
      if (toCheck.isNotEmpty) ...<String>[
        '',
        'Check there is enough:',
        for (final ShoppingLine l in toCheck) l.name,
      ],
    ].join('\n').trim();
  }
}

/// [v] of [m] for a person: whole grams and millilitres, kilograms and
/// litres from 1000, a count to a half, a spoon as tbsp when it is whole
/// ones.
String amountWords(double v, ShopMeasure m) {
  String n(double x, int places) {
    final NumberFormat f = NumberFormat.decimalPattern(formatLocale)
      ..maximumFractionDigits = places;
    return f.format(x);
  }

  return switch (m) {
    ShopMeasure.g when v >= 1000 => '${n(v / 1000, 2)} kg',
    ShopMeasure.g => '${n(v.ceilToDouble(), 0)} g',
    ShopMeasure.ml when v >= 1000 => '${n(v / 1000, 2)} L',
    ShopMeasure.ml => '${n(v.ceilToDouble(), 0)} ml',
    ShopMeasure.item => n((v * 2).ceilToDouble() / 2, 1),
    ShopMeasure.spoon when v >= 3 && (v / 3) == (v / 3).roundToDouble() =>
      '${n(v / 3, 0)} tbsp',
    ShopMeasure.spoon => '${n(v, 1)} tsp',
  };
}

/// The plain words of what a kitchen item holds: "600 g", "3", "some".
String kitchenAmountWords(KitchenItem item) => switch (item.unit) {
  null => 'some',
  final KitchenUnit u => amountWords(item.amount!, switch (u) {
    KitchenUnit.g => ShopMeasure.g,
    KitchenUnit.ml => ShopMeasure.ml,
    KitchenUnit.item => ShopMeasure.item,
  }),
};

/// What [meals]' recipes use, by name and measure (a spoon in tsp), named
/// as first given; a leftover uses nothing.
Map<(String, ShopMeasure), ({String name, double need})> recipeNeeds(
  Iterable<PlannedMeal> meals,
) {
  final Map<(String, ShopMeasure), ({String name, double need})> needs =
      <(String, ShopMeasure), ({String name, double need})>{};
  for (final PlannedMeal m in meals) {
    if (!m.cooked) continue;
    for (final Ingredient i in m.ingredients) {
      final ShopMeasure measure = ShopMeasure.of(i.unit);
      final double amount = i.unit == IngredientUnit.tbsp
          ? i.amount * 3
          : i.amount;
      final (String, ShopMeasure) key = (sameName(i.name), measure);
      final ({String name, double need})? had = needs[key];
      needs[key] = (name: had?.name ?? i.name, need: (had?.need ?? 0) + amount);
    }
  }
  return needs;
}

/// What [plan]'s cooked meals from [today] (or its first day, if later) to
/// its Sunday need, less what [kitchen] holds.
ShoppingList shoppingList(
  MealPlan plan,
  Iterable<KitchenItem> kitchen,
  DateTime today,
) {
  final DateTime t = startOfDay(today);
  final DateTime sunday = addDays(plan.weekStart, 6);
  final DateTime from = t.isAfter(plan.weekStart) ? t : plan.weekStart;

  final Map<(String, ShopMeasure), ({String name, double need})> needs =
      recipeNeeds(<PlannedMeal>[
        for (final PlanDay d in plan.days)
          if (!d.day.isBefore(from) && !d.day.isAfter(sunday)) ...d.meals,
      ]);

  final Map<String, List<KitchenItem>> held = <String, List<KitchenItem>>{};
  for (final KitchenItem k in kitchen) {
    (held[sameName(k.name)] ??= <KitchenItem>[]).add(k);
  }

  final List<ShoppingLine> buy = <ShoppingLine>[];
  final List<ShoppingLine> check = <ShoppingLine>[];
  int covered = 0;
  for (final MapEntry<(String, ShopMeasure), ({String name, double need})> e
      in needs.entries) {
    final ShopMeasure measure = e.key.$2;
    final List<KitchenItem> items = held[e.key.$1] ?? const <KitchenItem>[];
    final KitchenUnit? unit = measure.kitchen;
    final double have = unit == null
        ? 0
        : items
              .where((KitchenItem k) => k.unit == unit)
              .fold<double>(0, (double s, KitchenItem k) => s + k.amount!);
    final ShoppingLine line = ShoppingLine(
      name: e.value.name,
      measure: measure,
      need: e.value.need,
      have: have,
      price: measure == ShopMeasure.spoon ? null : plan.priceOf(e.value.name),
    );
    if (have >= e.value.need) {
      covered++;
    } else if (measure == ShopMeasure.spoon) {
      // A spoonful is a staple: in when the kitchen holds it at all, else
      // worth a look, never a thing to buy by the teaspoon.
      if (items.isNotEmpty) {
        covered++;
      } else {
        check.add(line);
      }
    } else if (items.isNotEmpty &&
        have == 0 &&
        items.every((KitchenItem k) => k.unit != unit)) {
      // An item held with no amount, or in another unit, cannot be counted
      // against.
      check.add(
        ShoppingLine(
          name: line.name,
          measure: measure,
          need: line.need,
          held: items.map(kitchenAmountWords).join(', '),
        ),
      );
    } else {
      buy.add(line);
    }
  }
  int byName(ShoppingLine a, ShoppingLine b) =>
      sameName(a.name).compareTo(sameName(b.name));
  return ShoppingList(
    buy: buy..sort(byName),
    check: check..sort(byName),
    covered: covered,
    from: from,
    to: sunday,
    currency: plan.currency,
  );
}
