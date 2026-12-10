// Which food an entry was: the food log read the other way round
// (docs/fitness/one-event.md, "What is stored").

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';

/// The item that names an entry.
typedef EntryFood = ({LoggedMeal meal, int index});

extension EntryFoodItem on EntryFood {
  MealItem get item => meal.entry.items[index];

  /// What else the item counts as than [entry].
  List<ItemCount> alsoThan(String entry) => <ItemCount>[
    for (final ItemCount c in item.counts ?? const <ItemCount>[])
      if (c.entry != entry) c,
  ];
}

class EventBook {
  EventBook(Iterable<LoggedMeal> meals) {
    for (final LoggedMeal m in meals) {
      final String? id = m.id;
      if (id == null) continue;
      _meals[id] = m;
      for (final (int i, MealItem x) in m.entry.items.indexed) {
        for (final ItemCount c in x.counts ?? const <ItemCount>[]) {
          _named.putIfAbsent(c.entry, () => (meal: m, index: i));
        }
      }
    }
  }

  final Map<String, LoggedMeal> _meals = <String, LoggedMeal>{};
  final Map<String, EntryFood> _named = <String, EntryFood>{};

  Iterable<LoggedMeal> get meals => _meals.values;

  LoggedMeal? meal(String id) => _meals[id];

  /// The food entry [id] was; null when nothing names it.
  EntryFood? operator [](String id) => _named[id];
}

/// Built once for each change to the food log. Empty, and nothing is read,
/// for someone who has never used the coach, through which the first food comes.
/// A food deleted since leaves its meals here.
final Provider<EventBook> eventBookProvider = Provider.autoDispose<EventBook>((
  Ref ref,
) {
  final bool eats = ref.watch(
    coachStateProvider.select((AsyncValue<CoachState?> s) => s.value != null),
  );
  return EventBook(
    eats
        ? ref.watch(mealsProvider).value ?? const <LoggedMeal>[]
        : const <LoggedMeal>[],
  );
});

/// One entry's food, for the screen that shows that entry.
final entryFoodProvider = Provider.autoDispose.family<EntryFood?, String>(
  (Ref ref, String entry) =>
      ref.watch(eventBookProvider.select((EventBook b) => b[entry])),
);
