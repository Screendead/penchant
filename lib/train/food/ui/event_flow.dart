import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/one_event/asking.dart';
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/ui/change_food_sheet.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/count_edits.dart';
import 'package:tracker/train/food/ui/counts_sheet.dart';
import 'package:tracker/train/food/ui/day_meals.dart' show showAmountSheet;
import 'package:tracker/train/food/ui/event_words.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_edits.dart';
import 'package:tracker/train/food/ui/pick_food.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/intake/intake_store.dart' show IntakeSave;
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';

const String changeFoodLabel = 'Change';
const String addFoodLabel = 'Add food';
const String sameOneLabel = 'Same one';
const String countsAsLabel = 'What does it count as?';

/// What a bar says of an event, and its steps. [message] is the first line
/// when a second follows, short enough to leave it room; null for the bar's
/// own.
typedef EventBar = ({InlineSpan? message, String? detail, List<BarStep> steps});

/// The bar of a tap on [vice] that became [event]: what went with it and
/// Change; or the coach's own from shortly before and Same one; or, with no
/// usual, the bar as it was and a way to add the food. [ask] is "What was
/// going on?", null once it has been asked. [context] is of a page that
/// stays: the steps open over it.
EventBar tapBar(
  BuildContext context,
  LoggedEvent event, {
  required Vice vice,
  num amount = 1,
  BarStep? ask,
  CoachHas? coachHas,
}) {
  final NavigatorState navigator = Navigator.of(context);
  final InlineSpan logged = TextSpan(
    children: <InlineSpan>[
      const TextSpan(text: 'Logged '),
      TextSpan(
        text: '${vice.units.label(amount)} of ${vice.name}',
        style: undoBarBold,
      ),
    ],
  );
  if (coachHas != null) {
    final String time = formatTime(
      coachHas.at,
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return (
      message: logged,
      detail: 'Your coach has one at $time.',
      steps: <BarStep>[
        (
          label: sameOneLabel,
          onPressed: () =>
              unawaited(_events(navigator).sameOne(event, coachHas)),
        ),
        ?ask,
      ],
    );
  }
  final LoggedMeal? meal = event.meal;
  if (meal == null || meal.entry.items.isEmpty) {
    return (
      message: null,
      detail: null,
      steps: <BarStep>[
        ?ask,
        if (goesWithFood(vice.category) && !vice.locked)
          (
            label: addFoodLabel,
            onPressed: () => unawaited(
              addEntryFood(navigator.context, event.id, habit: vice.id),
            ),
          ),
      ],
    );
  }
  final String figures = mealFigures(
    meal.entry.totals.sum,
    est: meal.entry.items.any((MealItem i) => i.est),
  ).replaceAll(' · ', ', ');
  final String also = countedText(context, <CountedHabit>[
    for (final ItemCount c in event.also) (habit: c.habit, amount: c.amount),
  ]);
  return (
    message: logged,
    detail: <String>[
      figures.isEmpty ? 'Your usual.' : 'Your usual: $figures.',
      if (also.isNotEmpty) 'Also $also.',
    ].join(' '),
    steps: <BarStep>[
      (
        label: changeFoodLabel,
        onPressed: () =>
            unawaited(changeEntryFood(navigator.context, event.id, meal: meal)),
      ),
      ?ask,
    ],
  );
}

ProviderContainer _containerOf(NavigatorState navigator) =>
    ProviderScope.containerOf(navigator.context, listen: false);

OneEvent _events(NavigatorState navigator) =>
    _containerOf(navigator).read(oneEventProvider);

// For the last edit alone: an earlier one's bar is gone.
ProviderSubscription<List<RejectedWrite>>? _refusals;

/// Runs [edit] and says [done] with one Undo, or why it was not made, when
/// this is null.
Future<EventEdit?> sayEdit(
  ScaffoldMessengerState messenger,
  Future<EventEdit?> Function() edit, {
  required String done,
  String gone = FoodEdits.changed,
  String failed = FoodEdits.failed,
}) async {
  void say(String words, {VoidCallback? onUndo}) {
    if (messenger.mounted) {
      showUndoBar(messenger, TextSpan(text: words), onUndo: onUndo);
    }
  }

  // The banner names a write the server refuses, so the bar that said it was
  // made goes: its Undo would undo nothing.
  final DateTime asked = clock.now();
  _refusals?.close();
  _refusals = ProviderScope.containerOf(messenger.context, listen: false)
      .listen(rejectedWritesProvider, (
        List<RejectedWrite>? was,
        List<RejectedWrite> now,
      ) {
        if (clock.now().difference(asked) <= undoDuration &&
            now.length > (was?.length ?? 0) &&
            messenger.mounted) {
          messenger.hideCurrentSnackBar();
        }
      });
  try {
    final EventEdit? made = await edit();
    if (made == null) {
      say(gone);
      return null;
    }
    say(done, onUndo: () => unawaited(made.undo()));
    return made;
  } on CoachStateRefused catch (e) {
    say(switch (e.reason) {
      'no_key' => noJournalKeyMessage,
      'too_long' => FoodEdits.tooLong,
      _ => failed,
    });
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while changing a meal');
    say(failed);
  }
  return null;
}

/// Chooses the food of entry [entry], of [habit], which has none.
Future<void> addEntryFood(
  BuildContext context,
  String entry, {
  required String habit,
  String title = 'What was it?',
}) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final NavigatorState navigator = Navigator.of(context);
  final FoodAmount? picked = await askForFood(context, title: title);
  if (picked == null || !navigator.mounted) return;
  final EventEdit? made = await sayEdit(
    messenger,
    () => _events(navigator).setFood(
      entry,
      food: picked.food,
      amount: picked.amount,
      unit: picked.unit,
    ),
    done: picked.title,
    gone: 'That entry is gone.',
  );
  // Asked once, the first time it goes with anything.
  if (made != null && picked.food.counts == null && navigator.mounted) {
    await askCounts(
      navigator.context,
      picked.food,
      meal: made.meal,
      tapped: habit,
    );
  }
}

/// The sheet that changes the food of entry [entry]: how much, another, what
/// it counts as, or none. [meal] is the one just logged, until the food log
/// has it.
Future<void> changeEntryFood(
  BuildContext context,
  String entry, {
  LoggedMeal? meal,
}) async {
  final (FoodChange, LoggedMeal, int)? chosen = await _askChange(
    context,
    (WidgetRef ref) =>
        ref.watch(entryFoodProvider(entry)) ??
        (meal == null || meal.entry.items.isEmpty
            ? null
            : (
                meal: meal,
                index: meal.entry.items
                    .indexWhere(
                      (MealItem i) =>
                          i.counts?.any((ItemCount c) => c.entry == entry) ??
                          false,
                    )
                    .clamp(0, meal.entry.items.length - 1),
              )),
    entry: entry,
  );
  if (chosen == null || !context.mounted) return;
  await _change(context, chosen, entry: entry);
}

/// A meal's one editor: for a meal of one item, the same sheet as an entry's
/// food, with Delete this meal in place of taking the food off; for one of
/// several, each item's amount and the same delete.
Future<void> changeMealFood(BuildContext context, LoggedMeal meal) async {
  final (FoodChange, LoggedMeal, int)? chosen = await _askChange(
    context,
    (WidgetRef ref) => (
      meal:
          ref
              .watch(mealsProvider)
              .value
              ?.where((LoggedMeal m) => m.id == meal.id)
              .firstOrNull ??
          meal,
      index: 0,
    ),
    wholeMeal: true,
  );
  if (chosen == null || !context.mounted) return;
  await _change(context, chosen);
}

Future<(FoodChange, LoggedMeal, int)?> _askChange(
  BuildContext context,
  EntryFood? Function(WidgetRef ref) read, {
  String? entry,
  bool wholeMeal = false,
}) => showModalBottomSheet<(FoodChange, LoggedMeal, int)>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => Consumer(
    builder: (BuildContext context, WidgetRef ref, _) {
      final EntryFood? at = read(ref);
      if (at == null) return const SizedBox.shrink();
      final List<Food> foods =
          ref.watch(savedFoodsProvider).value ?? const <Food>[];
      final List<MealItem> all = at.meal.entry.items;
      // A meal of words alone has no item, so only its delete.
      if (wholeMeal && all.length != 1) {
        return ChangeFoodSheet(
          title: at.meal.entry.text,
          figures: mealFigures(
            at.meal.entry.totals.sum,
            est: at.meal.entry.est,
            sugar: true,
          ),
          amount: '',
          counts: null,
          canSwap: false,
          ofEntry: false,
          items: <({String title, String detail})>[
            for (final MealItem i in all)
              (
                title: '${itemSize(i, foods)} ${i.name}',
                detail: mealFigures(i.nutrients, est: i.est),
              ),
          ],
          onItem: (int i) =>
              Navigator.of(context).pop((FoodChange.amount, at.meal, i)),
          onPick: (FoodChange c) =>
              Navigator.of(context).pop((c, at.meal, at.index)),
        );
      }
      final MealItem item = at.item;
      final List<CountedHabit> counted = countedIn(<MealItem>[item]);
      return ChangeFoodSheet(
        title: itemTitle(item, foods),
        figures: mealFigures(item.nutrients, est: item.est, sugar: true),
        amount: itemSize(item, foods),
        counts: !item.saved || (foodNamed(foods, item.name)?.weightless ?? true)
            ? null
            : countedNames(ref, counted),
        canSwap: entry != null || counted.isNotEmpty,
        ofEntry: entry != null,
        onPick: (FoodChange c) =>
            Navigator.of(context).pop((c, at.meal, at.index)),
      );
    },
  ),
);

Future<void> _change(
  BuildContext context,
  (FoodChange, LoggedMeal, int) chosen, {
  String? entry,
}) async {
  final (FoodChange change, LoggedMeal meal, int index) = chosen;
  final NavigatorState navigator = Navigator.of(context);
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final ProviderContainer container = _containerOf(navigator);
  if (change == FoodChange.remove && entry == null) {
    await FoodEdits.over(container, messenger).deleteMeal(meal);
    return;
  }
  final MealItem item = meal.entry.items[index];
  final String? of = entry ?? item.counts?.firstOrNull?.entry;
  switch (change) {
    case FoodChange.amount:
      await showAmountSheet(context, meal: meal, index: index);
    case FoodChange.food:
      if (of == null) return;
      final FoodAmount? picked = await askForFood(
        context,
        title: ChangeFoodSheet.another,
        picked: item.name,
      );
      if (picked == null) return;
      await sayEdit(
        messenger,
        () => container
            .read(oneEventProvider)
            .setFood(
              of,
              food: picked.food,
              amount: picked.amount,
              unit: picked.unit,
            ),
        done: 'Changed to ${picked.title}',
      );
    case FoodChange.counts:
      final Food? food = foodNamed(
        container.read(coachStateProvider).value?.foods ?? const <Food>[],
        item.name,
      );
      if (food != null) await askCounts(context, food, meal: meal);
    case FoodChange.remove:
      await sayEdit(
        messenger,
        () => container.read(oneEventProvider).setFood(entry!),
        done: 'Took off ${item.name}',
      );
  }
}

/// Asks what [food] counts as, or changes the answer. [tapped], the habit
/// that led here, is ticked the first time, beside those its figures
/// suggest; [meal], just logged,
/// takes the answer too.
Future<void> askCounts(
  BuildContext context,
  Food food, {
  LoggedMeal? meal,
  String? tapped,
}) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final CountsAnswer? answer = await showModalBottomSheet<CountsAnswer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AskCounts(food: food, tapped: tapped),
  );
  if (answer == null || !messenger.mounted) return;
  final IntakeSave saved =
      await ProviderScope.containerOf(messenger.context, listen: false)
          .read(oneEventProvider)
          .answer(
            food,
            counts: answer.counts,
            usual: answer.usual,
            unshared: answer.unshared,
            meal: meal,
          );
  saySave(messenger, saved, done: 'Saved for next time');
}

/// Says [done], or why [saved] was not.
void saySave(
  ScaffoldMessengerState messenger,
  IntakeSave saved, {
  String? done,
}) {
  final String? words = switch (saved) {
    IntakeSave.saved => done,
    IntakeSave.offline => FoodEdits.offline,
    IntakeSave.readOnly => FoodEdits.readOnly,
    IntakeSave.failed => FoodEdits.failed,
  };
  if (words != null && messenger.mounted) {
    showUndoBar(messenger, TextSpan(text: words));
  }
}

/// [CountsSheet] on what is stored; closes with the answer.
class AskCounts extends ConsumerWidget {
  const AskCounts({super.key, required this.food, this.tapped});

  final Food food;
  final String? tapped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CoachState state =
        ref.watch(coachStateProvider).value ?? const CoachState();
    final List<Vice> habits = <Vice>[
      for (final Vice v
          in ref.watch(unarchivedViceListProvider).value ?? const <Vice>[])
        if (!v.locked) v,
    ];
    final FoodAmount one = (
      food: food,
      amount: usualSize(food),
      unit: food.unit == FoodUnit.g ? AmountUnit.g : AmountUnit.ml,
    );
    return CountsSheet(
      title: one.title,
      figures: one.figures(sugar: true),
      unit: food.unit,
      habits: habits,
      usuals: <String, String>{
        for (final Vice v in habits)
          if (state.usualOf(v.id) case (usual: _, food: final Food f))
            if (f.name != food.name) v.id: f.name,
      },
      initial: CountsAnswer.of(
        state,
        food,
        ticked: tickedFor(food, habits, tapped: tapped),
      ),
      onSave: (CountsAnswer a) => Navigator.of(context).pop(a),
    );
  }
}

/// Keeps [to] as what goes with each tap of [habit], or none. The food then
/// counts as the habit too, one for that amount, unless it already says.
Future<IntakeSave> setHabitUsual(
  OneEvent events,
  CoachState state,
  String habit,
  FoodAmount? to,
) async {
  if (to == null) return events.setUsual(habit, null);
  final double? size = to.food.amountOf(to.amount, to.unit);
  final CountsAnswer now = CountsAnswer.of(state, to.food);
  final CountsAnswer? counted = size == null ? null : now.counting(habit, size);
  if (counted != null && !identical(counted, now)) {
    final IntakeSave saved = await events.answer(
      to.food,
      counts: counted.counts,
      usual: counted.usual,
      unshared: counted.unshared,
    );
    if (saved == IntakeSave.readOnly || saved == IntakeSave.failed) {
      return saved;
    }
  }
  return events.setUsual(
    habit,
    Usual(
      food: to.food.name,
      amount: to.amount,
      unit: to.unit,
      at: clock.now(),
    ),
  );
}
