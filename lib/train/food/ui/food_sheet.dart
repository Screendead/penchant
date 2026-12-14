import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/spend/shop_sheet.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/train/food/ui/event_words.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_edits.dart';
import 'package:tracker/train/food/ui/food_list.dart';
import 'package:tracker/train/food/ui/food_sheet_view.dart';
import 'package:tracker/train/food/ui/pick_food.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/settle_write.dart';

/// Logs something eaten or drunk, from anywhere: a photo or words to the
/// coach, or a food had before in one tap, offline too. What was logged is
/// said, with Undo, over [context]'s page.
Future<void> showFoodSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const FoodSheet(),
);

class FoodSheet extends ConsumerWidget {
  const FoodSheet({super.key});

  // [ask] is a food never asked about, which the bar then offers to.
  Future<void> _log(
    BuildContext context,
    WidgetRef ref,
    Future<LoggedEvent> Function(OneEvent events) log, {
    required String title,
    required String figures,
    Food? ask,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final OneEvent events = ref.read(oneEventProvider);
    navigator.pop();
    void say(String words) {
      if (messenger.mounted) showUndoBar(messenger, TextSpan(text: words));
    }

    try {
      final LoggedEvent event = await log(events);
      if (!messenger.mounted || !navigator.mounted) return;
      SkinHost.mark(navigator.context, SkinOccasion.entrySaved);
      final LoggedMeal? meal = event.meal;
      final String counted = countedText(navigator.context, <CountedHabit>[
        for (final ItemCount c in event.also)
          (habit: c.habit, amount: c.amount),
      ]);
      final String detail = <String>[
        if (figures.isNotEmpty) '${figures.replaceAll(' · ', ', ')}.',
        if (counted.isNotEmpty) 'Counts as $counted.',
      ].join(' ');
      showUndoBar(
        messenger,
        TextSpan(
          children: <InlineSpan>[
            const TextSpan(text: 'Logged '),
            TextSpan(text: title, style: undoBarBold),
          ],
        ),
        detail: detail.isEmpty ? null : detail,
        onUndo: () => unawaited(event.undo()),
        steps: <BarStep>[
          if (ask != null)
            (
              label: countsAsLabel,
              onPressed: () =>
                  unawaited(askCounts(navigator.context, ask, meal: meal)),
            )
          else if (meal != null)
            (
              label: changeFoodLabel,
              onPressed: () =>
                  unawaited(changeMealFood(navigator.context, meal)),
            ),
        ],
      );
    } on CoachStateRefused catch (e) {
      say(e.reason == 'no_key' ? noJournalKeyMessage : FoodEdits.failed);
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while logging a food');
      say(FoodEdits.failed);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<Food>> saved = ref.watch(savedFoodsProvider);
    final List<Food> foods = saved.value ?? const <Food>[];
    final List<LoggedMeal> log =
        ref.watch(mealsProvider).value ?? const <LoggedMeal>[];
    final bool locked = ref.watch(sealerProvider) == null;
    void coach({bool photo = false}) {
      final NavigatorState navigator = Navigator.of(context)..pop();
      tellCoach(navigator, photo: photo);
    }

    final List<(DateTime?, FoodChoice)> choices = <(DateTime?, FoodChoice)>[
      for (final LoggedMeal m in mealsToRepeat(log, today))
        (
          m.createdAt,
          FoodChoice(
            name: m.entry.text,
            amount: asBefore(m.entry, today),
            figures: mealFigures(m.entry.totals.sum, est: m.entry.est),
            counts: habitsOfMeal(m.entry, foods),
            onTap: () => unawaited(
              _log(
                context,
                ref,
                (OneEvent events) => events.logAgain(m.entry),
                title: m.entry.text,
                figures: mealFigures(m.entry.totals.sum, est: m.entry.est),
              ),
            ),
          ),
        ),
      for (final Food f in foods)
        (
          lastEaten(f, log),
          choiceOf(
            usualAmountOf(f, log),
            onTap: (FoodAmount a) => unawaited(
              _log(
                context,
                ref,
                (OneEvent events) => events.pickFood(a.food, a.amount, a.unit),
                title: a.title,
                figures: a.figures(),
                ask: a.food.counts == null ? a.food : null,
              ),
            ),
          ),
        ),
    ];
    return FoodSheetView(
      onPhoto: () => coach(photo: true),
      onSay: coach,
      onShop: () {
        final NavigatorState navigator = Navigator.of(context)..pop();
        unawaited(showShopSheet(navigator.context));
      },
      loading: locked || (!saved.hasValue && !saved.hasError),
      foods: byLast(choices),
    );
  }
}
