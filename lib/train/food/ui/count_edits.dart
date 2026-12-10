// What the person is asked about a food, and what they answered
// (docs/fitness/one-event.md, "Asked once"). Pure.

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
