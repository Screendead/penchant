// A planned meal opened: its figures, its ingredients (marked where the
// kitchen holds them) and its steps; today, "I had this", which logs it at
// once and takes its recipe out of the kitchen, and on any day "Tell my
// coach", which opens the coach's composer prefilled so the coach logs it
// and takes what it used out of the kitchen.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/ui/cost_line.dart';
import 'package:tracker/train/kitchen/ui/had_this.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart' show ChildPortions;
import 'package:tracker/train/kitchen/ui/plan_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

class MealSheetWords {
  static const String ingredients = 'Ingredients';
  static const String steps = 'Steps';
  static const String held = 'In your kitchen';
  static const String log = 'Tell my coach';
  static const String logFoot =
      'Opens your coach with it written out, to change or send. Your coach '
      'logs it and takes what it used out of your kitchen.';
  static const String logFootHad =
      'Opens your coach with it written out, saying it is logged, so your '
      'coach only takes what it used out of your kitchen.';
  static const String logFootDone =
      'Opens your coach with it written out, saying it is logged and out '
      'of your kitchen.';
  static String forServings(int n) =>
      'Ingredients for ${formatCount(n)} '
      '${pluralWord(n, one: 'serving', other: 'servings')}';
}

Future<void> showMealSheet(
  BuildContext context, {
  required MealPlan plan,
  required PlanDay day,
  required PlannedMeal meal,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => MealSheet(plan: plan, day: day, meal: meal),
);

/// [i]'s amount as a recipe says it: "400 g", "2", "1 tbsp".
String ingredientAmount(Ingredient i) {
  final NumberFormat f = NumberFormat.decimalPattern(formatLocale)
    ..maximumFractionDigits = 1;
  final String n = f.format(i.amount);
  return switch (i.unit) {
    IngredientUnit.item => n,
    IngredientUnit.g => '$n g',
    IngredientUnit.ml => '$n ml',
    IngredientUnit.tsp => '$n tsp',
    IngredientUnit.tbsp => '$n tbsp',
  };
}

class MealSheet extends ConsumerWidget {
  const MealSheet({
    super.key,
    required this.plan,
    required this.day,
    required this.meal,
  });

  final MealPlan plan;
  final PlanDay day;
  final PlannedMeal meal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final PlannedMeal? cooked = plan.cookedOf(meal);
    final MealFigures? per = cooked?.per;
    final MealEntry? entry = hadThisEntry(ref, plan, day, meal);
    final LoggedMeal? had = day.day == ref.watch(todayProvider)
        ? hadThisLogged(ref, meal, day.day)
        : null;
    final Set<String> held = <String>{
      for (final LoggedKitchenItem k
          in ref.watch(kitchenItemsProvider).value ??
              const <LoggedKitchenItem>[])
        sameName(k.name),
    };
    final String when = <String>[
      slotWord(meal.slot),
      ?meal.time,
      planDayWords(day.day),
    ].join(' · ');

    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      when,
                      style: DialTypeScale.monoM.copyWith(
                        fontSize: 13,
                        color: dial.muted,
                      ),
                    ),
                    Semantics(
                      header: true,
                      child: Text(
                        meal.name,
                        style: DialTypeScale.displayM.copyWith(
                          fontSize: 22,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SheetCloseButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          if (!meal.cooked)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(leftoverWords(plan, meal), style: foodSmall(context)),
            ),
          if (meal.children.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: ChildPortions(meal: meal),
            ),
          if (per != null) ...<Widget>[
            const SizedBox(height: DialSpace.m),
            TrainStatRow(
              children: <Widget>[
                TrainStat(
                  label: 'A serving',
                  value: per.kcal,
                  unit: 'kcal',
                  hue: train.sun,
                  format: estimate,
                ),
                TrainStat(
                  label: 'Protein',
                  value: per.proteinG,
                  unit: 'g',
                  format: estimate,
                ),
              ],
            ),
            const SizedBox(height: DialSpace.xs),
            FoodFoot(
              '${estimate(per.carbG)} g carbohydrate · '
              '${estimate(per.fatG)} g fat · ${estimate(per.fibreG)} g fibre',
            ),
          ],
          if (cooked != null) ...<Widget>[
            if (<String>[
                  if (cooked.minutes case final int m) '$m min active',
                  if (cooked.servings case final int n)
                    'makes ${formatCount(n)} '
                        '${pluralWord(n, one: 'serving', other: 'servings')}',
                ].join(' · ')
                case final String line when line.isNotEmpty)
              FoodFoot(line[0].toUpperCase() + line.substring(1)),
          ],
          if (had != null) ...<Widget>[
            const SizedBox(height: DialSpace.l),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: HadThisLine(meal: had),
            ),
            FoodFoot(HadThisWords.kitchenFor(meal, had: true)),
          ] else if (entry != null) ...<Widget>[
            const SizedBox(height: DialSpace.l),
            TrainButton(
              label: HadThisWords.label,
              large: true,
              hue: train.sun,
              icon: const StrokeIcon(DialGlyph.check),
              onPressed: () => unawaited(
                logHadThis(
                  context,
                  ref,
                  entry,
                  plan: plan,
                  day: day,
                  meal: meal,
                  closing: true,
                ),
              ),
            ),
            FoodFoot(
              '${HadThisWords.logs(entry)} '
              '${HadThisWords.kitchenFor(meal, had: false)}',
            ),
          ],
          if (cooked != null) ...<Widget>[
            const SizedBox(height: DialSpace.l),
            TrainSectionLabel(
              cooked.servings == null || cooked.servings == 1
                  ? MealSheetWords.ingredients
                  : MealSheetWords.forServings(cooked.servings!),
            ),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: DialSpace.m,
                children: <Widget>[
                  for (final Ingredient i in cooked.ingredients)
                    IngredientRow(
                      ingredient: i,
                      held: held.contains(sameName(i.name)),
                      price: switch (plan.priceOf(i.name)) {
                        final double p
                            when i.unit != IngredientUnit.tsp &&
                                i.unit != IngredientUnit.tbsp =>
                          '${CostWords.est(p, plan.currency)} '
                              '${CostWords.forTheWeek}',
                        _ => null,
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.l),
            const TrainSectionLabel(MealSheetWords.steps),
            RecipeSteps(cooked.steps),
          ],
          const SizedBox(height: DialSpace.l),
          TrainButton(
            label: MealSheetWords.log,
            large: had == null && entry == null,
            kind: had == null && entry == null
                ? TrainButtonKind.filled
                : TrainButtonKind.outline,
            icon: const TrainIcon(TrainGlyph.coach),
            onPressed: () => tellCoach(
              Navigator.of(context),
              draft: logDraft(
                plan,
                meal,
                logged: had != null,
                cooked: meal.made != null,
              ),
            ),
          ),
          FoodFoot(
            had == null
                ? MealSheetWords.logFoot
                : meal.made != null
                ? MealSheetWords.logFootDone
                : MealSheetWords.logFootHad,
          ),
        ],
      ),
    );
  }
}

/// One of a recipe's ingredients: its name, whether the kitchen holds it, its
/// price when the plan has one, and its amount.
class IngredientRow extends StatelessWidget {
  const IngredientRow({
    super.key,
    required this.ingredient,
    required this.held,
    this.price,
  });

  final Ingredient ingredient;
  final bool held;

  /// "£1.50 est. for the week"
  final String? price;

  @override
  Widget build(BuildContext context) {
    final TrainHue leaf = TrainColors.of(context).leaf;
    final String amount = ingredientAmount(ingredient);
    return Semantics(
      label: <String>[
        ingredient.name,
        amount,
        if (held) MealSheetWords.held,
        ?price,
      ].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(DialSpace.m, 10, DialSpace.m, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(ingredient.name, style: foodTitle(context)),
                  if (held)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        StrokeIcon(DialGlyph.check, size: 14, color: leaf.ink),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            MealSheetWords.held,
                            style: DialTypeScale.bodyS.copyWith(
                              color: leaf.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (price != null) Text(price!, style: foodSmall(context)),
                ],
              ),
            ),
            const SizedBox(width: DialSpace.s),
            Text(
              amount,
              style: DialTypeScale.label.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A recipe's steps, numbered.
class RecipeSteps extends StatelessWidget {
  const RecipeSteps(this.steps, {super.key});

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final Color ink = Theme.of(context).colorScheme.onSurface;
    final TrainHue sun = TrainColors.of(context).sun;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (int n, String step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, DialSpace.s),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 28,
                  child: Text(
                    '${n + 1}',
                    style: DialTypeScale.label.copyWith(
                      color: sun.ink,
                      fontWeight: DialFonts.weight(FontWeight.w800),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    step,
                    style: DialTypeScale.body.copyWith(color: ink),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
