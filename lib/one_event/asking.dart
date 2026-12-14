// What a food is asked about once, and what an item never asked about counts
// as meanwhile (docs/fitness/one-event.md, "Asked once"), worked out on the
// device. Pure.

import 'package:tracker/data/category.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';

/// A serving holding this much is offered as a habit of that kind.
const double askCaffeineMg = 20;
const double askAlcoholG = 1;

/// The saved food behind [item], while what it counts as was never asked.
Food? unaskedFood(MealItem item, List<Food> foods) {
  if (!item.saved) return null;
  final Food? f = foodNamed(foods, item.name);
  // A batch without a weight has no size in g to count by.
  return f == null || f.counts != null || f.weightless ? null : f;
}

/// How much of [food] is one, before the person says.
double usualSize(Food food) =>
    food.serving ?? (food.batch == null ? food.pack : null) ?? 100;

/// The habits of [habits] to offer ticked: caffeine's and alcohol's where a
/// serving holds enough.
List<Vice> likelyHabits(Food food, List<Vice> habits) =>
    likelyFor(food.per100.scaled(usualSize(food) / 100), habits);

/// The habits of [habits] that [one], one of something, holds enough for.
List<Vice> likelyFor(Nutrients one, List<Vice> habits) {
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

/// The habits something called [name] holding [one] fits: [tapped], which
/// led to it, then one of each kind [one] holds enough for. Two of one kind
/// are told apart by name; where that says nothing, neither fits, or one
/// drink would count twice, and both are [open]. [lead] is [tapped], else
/// the one habit the name settled.
({Set<String> habits, String? lead, List<Vice> open}) fitting(
  String name,
  Nutrients one,
  List<Vice> habits, {
  String? tapped,
}) {
  final Set<String> ticked = <String>{?tapped};
  final Set<String> byName = <String>{};
  final List<Vice> open = <Vice>[];
  final Set<ViceCategory> settled = <ViceCategory>{
    for (final Vice v in habits)
      if (ticked.contains(v.id)) v.category,
  };
  final List<Vice> likely = <Vice>[
    for (final Vice v in likelyFor(one, habits))
      if (!settled.contains(v.category)) v,
  ];
  Set<String> words(String s) => <String>{
    for (final String w in s.toLowerCase().split(RegExp('[^a-z0-9]+')))
      if (w.length > 2) w.endsWith('s') ? w.substring(0, w.length - 1) : w,
  };
  final Set<String> said = words(name);
  for (final ViceCategory c in <ViceCategory>{
    for (final Vice v in likely) v.category,
  }) {
    final List<Vice> of = <Vice>[
      for (final Vice v in likely)
        if (v.category == c) v,
    ];
    final List<Vice> named = <Vice>[
      for (final Vice v in of)
        if (words(v.name).intersection(said).isNotEmpty) v,
    ];
    if (named.length == 1) {
      ticked.add(named.single.id);
      byName.add(named.single.id);
    } else if (of.length == 1) {
      ticked.add(of.single.id);
    } else {
      open.addAll(of);
    }
  }
  return (
    habits: ticked,
    lead: tapped ?? (byName.length == 1 ? byName.single : null),
    open: open,
  );
}

/// How many of a habit [item] is while nobody has said how much of it is
/// one: that many servings or packs, and one when it was given in g or ml,
/// for a 330 ml can is still one can.
double onesIn(MealItem item) => item.unit.measured ? 1 : countOf(item.amount);

/// What [item], never asked about, counts as by what one of it holds, or
/// what it counts as once [chosen] (a habit's id) answers the kinds left
/// [fitting]'s open; with [answered] and none chosen, those count nothing.
/// Null while that is not known: [habits] not loaded, a kind still open, or
/// nothing it holds fits a habit.
List<HabitAmount>? countsByContent(
  MealItem item,
  List<Vice>? habits, {
  String? chosen,
  bool answered = false,
}) {
  if (habits == null) return null;
  final double ones = onesIn(item);
  final ({Set<String> habits, String? lead, List<Vice> open}) fit = fitting(
    item.name,
    item.nutrients.scaled(1 / ones),
    habits,
  );
  final bool asked = answered || chosen != null;
  if (fit.open.isNotEmpty && !asked) return null;
  final List<String> ids = <String>[
    ...fit.habits,
    if (chosen != null && fit.open.any((Vice v) => v.id == chosen)) chosen,
  ];
  if (ids.isEmpty && !asked) return null;
  return <HabitAmount>[
    for (final String h in ids.take(maxFoodHabits)) HabitAmount(h, ones),
  ];
}
