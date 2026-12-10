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

  /// What [state] holds for [food]. With nothing answered yet, [ticked] gives
  /// the habits, and the one whose usual it may start as.
  factory CountsAnswer.of(
    CoachState state,
    Food food, {
    Ticked ticked = const (habits: <String>{}, lead: null),
  }) {
    final FoodCounts? now = food.counts;
    final List<HabitAmount> counted =
        now?.habits ??
        <HabitAmount>[
          for (final String h in ticked.habits.take(maxFoodHabits))
            HabitAmount(h, 1),
        ];
    return CountsAnswer(
      size: now?.size ?? usualSize(food),
      habits: counted,
      usual: <String>{
        for (final HabitAmount h in counted)
          if (switch (state.usualOf(h.habit)) {
            (usual: _, food: final Food f) => f.name == food.name,
            null => now == null && h.habit == ticked.lead,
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

/// The habits ticked before the person says, and the one that led to the
/// food: it alone starts as that habit's usual, where it has none.
typedef Ticked = ({Set<String> habits, String? lead});

/// What to tick before the person says: [tapped], which led here, then those its
/// figures suggest ([likelyHabits]). Two habits of one kind are told apart by
/// name, and neither is ticked when that says nothing, or one drink would
/// count twice. With none tapped, the one habit the name settled leads.
Ticked tickedFor(Food food, List<Vice> habits, {String? tapped}) {
  final Set<String> ticked = <String>{?tapped};
  final Set<String> byName = <String>{};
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
    final List<Vice> named = <Vice>[
      for (final Vice v in of)
        if (words(v.name).intersection(name).isNotEmpty) v,
    ];
    if (named.length == 1) {
      ticked.add(named.single.id);
      byName.add(named.single.id);
    } else if (of.length == 1) {
      ticked.add(of.single.id);
    }
  }
  return (
    habits: ticked,
    lead: tapped ?? (byName.length == 1 ? byName.single : null),
  );
}
