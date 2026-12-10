// What the person is asked about a food, and what they answered
// (docs/fitness/one-event.md, "Asked once"). Pure.

import 'package:tracker/data/category.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/one_event/asking.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';

/// [size] of a food is each of [habits] by its amount, it is the usual of
/// each in [usual], and the coach may not see the taps of each in
/// [unshared].
class CountsAnswer {
  const CountsAnswer({
    required this.size,
    this.habits = const <HabitAmount>[],
    this.usual = const <String>{},
    this.unshared = const <String>{},
  });

  /// What [state] holds for [food]. With nothing answered yet, [habits] are
  /// ticked, each as its usual where the habit has none.
  factory CountsAnswer.of(
    CoachState state,
    Food food, {
    Iterable<String> habits = const <String>[],
  }) {
    final FoodCounts? now = food.counts;
    final List<HabitAmount> counted =
        now?.habits ??
        <HabitAmount>[
          for (final String h in habits.take(maxFoodHabits)) HabitAmount(h, 1),
        ];
    return CountsAnswer(
      size: now?.size ?? usualSize(food),
      habits: counted,
      usual: <String>{
        for (final HabitAmount h in counted)
          if (switch (state.usualOf(h.habit)) {
            (usual: _, food: final Food f) => f.name == food.name,
            null => now == null,
          })
            h.habit,
      },
      unshared: <String>{for (final String h in state.unshared) h},
    );
  }

  final double size;
  final List<HabitAmount> habits;
  final Set<String> usual;
  final Set<String> unshared;

  FoodCounts get counts => FoodCounts(size: size, habits: habits);

  /// This with [habit] counted too, one for [of] of the food, and as its
  /// usual; null when the food counts as too many habits already.
  CountsAnswer? counting(String habit, double of) =>
      habits.any((HabitAmount h) => h.habit == habit)
      ? this
      : habits.length >= maxFoodHabits
      ? null
      : CountsAnswer(
          size: habits.isEmpty ? of : size,
          habits: <HabitAmount>[
            ...habits,
            HabitAmount(habit, habits.isEmpty ? 1 : countOf(size / of)),
          ],
          usual: <String>{...usual, habit},
          unshared: unshared,
        );
}

/// The habits to tick before the person says: [known], then those its
/// figures suggest ([likelyHabits]). Two habits of one kind are told apart by
/// name, and neither is ticked when that says nothing, or one drink would
/// count twice.
Set<String> tickedFor(
  Food food,
  List<Vice> habits, {
  Iterable<String> known = const <String>[],
}) {
  final Set<String> ticked = <String>{...known};
  final Set<ViceCategory> settled = <ViceCategory>{
    for (final Vice v in habits)
      if (ticked.contains(v.id)) v.category,
  };
  final List<Vice> likely = <Vice>[
    for (final Vice v in likelyHabits(food, habits))
      if (!settled.contains(v.category)) v,
  ];
  Set<String> words(String s) => <String>{
    for (final String w in s.toLowerCase().split(RegExp('[^a-z0-9]+')))
      if (w.length > 2) w.endsWith('s') ? w.substring(0, w.length - 1) : w,
  };
  final Set<String> name = words(food.name);
  for (final ViceCategory c in <ViceCategory>{
    for (final Vice v in likely) v.category,
  }) {
    final List<Vice> of = <Vice>[
      for (final Vice v in likely)
        if (v.category == c) v,
    ];
    final List<Vice> named = of.length == 1
        ? of
        : <Vice>[
            for (final Vice v in of)
              if (words(v.name).intersection(name).isNotEmpty) v,
          ];
    if (named.length == 1) ticked.add(named.single.id);
  }
  return ticked;
}
