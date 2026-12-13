// The way into the week's meals and the kitchen from a Food screen: the next
// planned meal today, and the kitchen's count. One widget, so it moves with
// the navigation as a whole.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/kitchen/ui/plan_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';

class MealPlanEntry extends ConsumerWidget {
  const MealPlanEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final DateTime monday = mondayOfWeek(today);
    final List<LoggedMealPlan>? plans = ref.watch(mealPlansProvider).value;
    final List<LoggedKitchenItem>? kitchen = ref
        .watch(kitchenItemsProvider)
        .value;
    final MealPlan? thisWeek = plans == null ? null : planOfWeek(plans, monday);
    final bool planned =
        thisWeek != null ||
        (plans != null && planOfWeek(plans, addDays(monday, 7)) != null);
    final TrainHue sun = TrainColors.of(context).sun;
    return TrainCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TrainRows(
        children: <Widget>[
          TrainInboxRow(
            icon: const TrainIcon(TrainGlyph.food),
            hue: sun,
            title: MealsWords.title,
            detail: plans == null
                ? null
                : nextMealWords(thisWeek) ??
                      (planned
                          ? 'Nothing more planned today'
                          : 'No plan yet: ask your coach for one'),
            onTap: () => unawaited(MealsPage.open(context)),
          ),
          TrainInboxRow(
            icon: const TrainIcon(TrainGlyph.fridge),
            hue: sun,
            title: KitchenWords.title,
            detail: switch (kitchen?.length) {
              null => null,
              0 => 'Send your coach photos of what you have',
              final int n =>
                '${formatCount(n)} ${pluralWord(n, one: 'item', other: 'items')}',
            },
            onTap: () => unawaited(KitchenPage.open(context)),
          ),
        ],
      ),
    );
  }
}
