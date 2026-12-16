// The cookbook (docs/architecture/food-and-kitchen.md, "The cookbook"): every recipe
// the meal plans have held up to today, by meal, each opening as a recipe
// with "Cook it again", which opens the coach prefilled.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/kitchen/cookbook.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart';
import 'package:tracker/train/kitchen/ui/plan_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

class CookbookWords {
  static const String title = 'Cookbook';
  static const String intro =
      'Every recipe your coach has planned, up to today, newest version '
      'kept.';
  static const String emptyTitle = 'No recipes yet';
  static const String emptyBody =
      'Each recipe in your meal plan joins the book once its day comes, so '
      'a dish worth having again is never lost when the week moves on.';
  static const String ask = 'Ask your coach for a plan';
  static const String failed = 'Your cookbook didn’t load';
  static const String link = 'Every recipe your plans have held';
  static const String again = 'Cook it again';
  static const String againFoot =
      'Opens your coach with it written out, to change or send.';
  static const String estimateNote =
      '~ marks your coach’s estimate, for one serving.';
  static const String you = 'you';
  static const String other = 'the other member';

  /// What "Cook it again" opens the coach with.
  static String againDraft(String name) =>
      'Put $name back in next week’s meal plan.';

  static String times(int n) => switch (n) {
    1 => 'once',
    2 => 'twice',
    _ => '${formatCount(n)} times',
  };
}

/// [day] as the book says when: "today", "yesterday", "on Tuesday" within
/// the week, else "on 7 Dec", with the year once it is another year's.
String _when(DateTime day, DateTime today) {
  final int ago = daysBetween(startOfDay(day), startOfDay(today));
  return switch (ago) {
    0 => 'today',
    1 => 'yesterday',
    < 7 => 'on ${DateFormat.EEEE(formatLocale).format(day)}',
    _ when day.year == today.year =>
      'on ${DateFormat.MMMd(formatLocale).format(day)}',
    _ => 'on ${DateFormat.yMMMd(formatLocale).format(day)}',
  };
}

/// How often [r] came round, and when last: a household's cooked marks where
/// there are any, else the days it was planned for.
({String count, String last}) cookbookHistory(
  CookbookRecipe r, {
  required DateTime today,
  String? selfUid,
}) {
  if (r.lastMade case final MealMade m) {
    final String who = m.by == selfUid
        ? CookbookWords.you
        : CookbookWords.other;
    return (
      count: 'Cooked ${CookbookWords.times(r.made)}',
      last: 'Last by $who ${_when(m.at, today)}',
    );
  }
  return (
    count: 'Planned ${CookbookWords.times(r.planned)}',
    last: 'Last ${_when(r.lastDay, today)}',
  );
}

class CookbookPage extends ConsumerWidget {
  const CookbookPage({super.key});

  static const String route = '/train/cookbook';

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: route),
      builder: (_) => const CookbookPage(),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<LoggedMealPlan>> plans = ref.watch(
      cookbookPlansProvider,
    );
    final bool locked = ref.watch(sealerProvider) == null;
    final DateTime today = ref.watch(todayProvider);
    final String? self = ref.watch(userProvider).value?.uid;

    final List<Widget> body;
    if (plans case AsyncError<List<LoggedMealPlan>>(:final Object error)) {
      body = <Widget>[
        TrainNotice(
          title: CookbookWords.failed,
          body: firestoreErrorMessage(error),
        ),
      ];
    } else if (locked || !plans.hasValue) {
      // Without the journal key every plan reads as missing, which is not
      // an empty book.
      body = const <Widget>[
        Padding(
          padding: EdgeInsets.only(top: 96),
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
      ];
    } else {
      final List<CookbookRecipe> book = cookbook(plans.requireValue, today);
      body = book.isEmpty
          ? <Widget>[
              TrainNotice(
                icon: const TrainIcon(TrainGlyph.book),
                title: CookbookWords.emptyTitle,
                body: CookbookWords.emptyBody,
                action: CookbookWords.ask,
                onAction: () =>
                    tellCoach(Navigator.of(context), draft: askForPlan),
              ),
            ]
          : <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, DialSpace.l),
                child: Text(
                  CookbookWords.intro,
                  style: DialTypeScale.body.copyWith(
                    color: DialColors.of(context).muted,
                  ),
                ),
              ),
              for (final MealSlot slot in MealSlot.values)
                if (<CookbookRecipe>[
                      for (final CookbookRecipe r in book)
                        if (r.slot == slot) r,
                    ]
                    case final List<CookbookRecipe> inSlot
                    when inSlot.isNotEmpty) ...<Widget>[
                  TrainSectionLabel(
                    slotWord(slot),
                    trailing: Text(
                      formatCount(inSlot.length),
                      style: DialTypeScale.monoM.copyWith(
                        fontSize: 13,
                        color: DialColors.of(context).muted,
                      ),
                    ),
                  ),
                  TrainCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: TrainRows(
                      inset: DialSpace.m,
                      children: <Widget>[
                        for (final CookbookRecipe r in inSlot)
                          _RecipeRow(recipe: r, today: today, selfUid: self),
                      ],
                    ),
                  ),
                  const SizedBox(height: DialSpace.l),
                ],
              const FoodFoot(CookbookWords.estimateNote),
            ];
    }
    return TrainRoute(title: CookbookWords.title, children: body);
  }
}

/// "~950 kcal · ~62 g protein · 30 min"
String _figures(PlannedMeal m) => <String>[
  if (m.per case final MealFigures per) ...<String>[
    '${estimate(per.kcal)} kcal',
    '${estimate(per.proteinG)} g protein',
  ],
  if (m.minutes case final int min) '$min min',
].join('\u00a0· ');

class _RecipeRow extends StatelessWidget {
  const _RecipeRow({
    required this.recipe,
    required this.today,
    required this.selfUid,
  });

  final CookbookRecipe recipe;
  final DateTime today;
  final String? selfUid;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final ({String count, String last}) history = cookbookHistory(
      recipe,
      today: today,
      selfUid: selfUid,
    );
    final String figures = _figures(recipe.meal);
    final String last =
        '${history.last[0].toLowerCase()}${history.last.substring(1)}';
    final String line = '${history.count} · $last';
    final bool cooked = recipe.made > 0;
    void open() => unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CookbookRecipePage(recipe: recipe),
        ),
      ),
    );
    return Semantics(
      button: true,
      label:
          '${recipe.name}, $line, '
          '${figures.replaceAll('~', 'about ')}',
      hint: 'Shows the recipe',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(DialSpace.m, 12, 12, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(recipe.name, style: foodTitle(context)),
                    Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          TextSpan(
                            text: history.count,
                            style: TextStyle(
                              fontWeight: cooked ? FontWeight.w700 : null,
                            ),
                          ),
                          TextSpan(text: '\u00a0· $last'),
                        ],
                      ),
                      style: DialTypeScale.bodyS.copyWith(
                        color: cooked
                            ? TrainColors.of(context).sun.ink
                            : dial.muted,
                      ),
                    ),
                    if (figures.isNotEmpty)
                      Text(figures, style: foodSmall(context)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// One recipe of the book: how often it came round, its figures, its
/// ingredients (marked where the kitchen holds them) and steps, and "Cook it
/// again". A plan's prices were for its week, so none show here.
class CookbookRecipePage extends ConsumerWidget {
  const CookbookRecipePage({super.key, required this.recipe});

  final CookbookRecipe recipe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final PlannedMeal meal = recipe.meal;
    final MealFigures? per = meal.per;
    final DateTime today = ref.watch(todayProvider);
    final ({String count, String last}) history = cookbookHistory(
      recipe,
      today: today,
      selfUid: ref.watch(userProvider).value?.uid,
    );
    final Set<String> held = <String>{
      for (final LoggedKitchenItem k
          in ref.watch(kitchenItemsProvider).value ??
              const <LoggedKitchenItem>[])
        sameName(k.name),
    };
    final String made = <String>[
      if (meal.minutes case final int m) '$m min active',
      if (meal.servings case final int n)
        'makes ${formatCount(n)} '
            '${pluralWord(n, one: 'serving', other: 'servings')}',
    ].join(' · ');
    final bool bare = MediaQuery.textScalerOf(context).scale(1) > 2;

    return TrainRoute(
      eyebrow: slotWord(meal.slot),
      title: meal.name,
      children: <Widget>[
        TrainCard(
          child: Semantics(
            container: true,
            label: '${history.count}. ${history.last}.',
            excludeSemantics: true,
            child: Row(
              children: <Widget>[
                if (!bare) ...<Widget>[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: train.sun.wash,
                      shape: Skin.of(context).disc,
                    ),
                    child: SizedBox.square(
                      dimension: 44,
                      child: Center(
                        child: TrainIcon(
                          TrainGlyph.food,
                          size: 22,
                          color: train.sun.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(history.count, style: foodTitle(context)),
                      Text(
                        history.last,
                        style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (per != null) ...<Widget>[
          const SizedBox(height: DialSpace.l),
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
        if (made.isNotEmpty)
          FoodFoot(made[0].toUpperCase() + made.substring(1)),
        const SizedBox(height: DialSpace.l),
        TrainSectionLabel(
          meal.servings == null || meal.servings == 1
              ? MealSheetWords.ingredients
              : MealSheetWords.forServings(meal.servings!),
        ),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            inset: DialSpace.m,
            children: <Widget>[
              for (final Ingredient i in meal.ingredients)
                IngredientRow(
                  ingredient: i,
                  held: held.contains(sameName(i.name)),
                ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.l),
        const TrainSectionLabel(MealSheetWords.steps),
        RecipeSteps(meal.steps),
        const SizedBox(height: DialSpace.l),
        TrainButton(
          label: CookbookWords.again,
          large: true,
          icon: const TrainIcon(TrainGlyph.coach),
          onPressed: () => tellCoach(
            Navigator.of(context),
            draft: CookbookWords.againDraft(meal.name),
          ),
        ),
        const FoodFoot(CookbookWords.againFoot),
        const FoodFoot(CookbookWords.estimateNote),
      ],
    );
  }
}
