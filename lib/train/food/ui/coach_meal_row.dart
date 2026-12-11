import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/one_event/asking.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/train/food/ui/event_words.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// A meal the coach logged or changed, as the food log has it by now: its
/// figures, what it counted as, the tap it took, and the row's steps.
class CoachMealRow extends ConsumerWidget {
  const CoachMealRow({
    super.key,
    required this.outcome,
    required this.line,
    required this.action,
    this.below = const <Widget>[],
    this.undo,
  });

  final ActionOutcome outcome;

  /// What the outcome says of itself, for a change or a meal since deleted.
  final String line;
  final List<Widget> below;

  /// The row's own step, drawn as every row's are.
  final Widget Function(String label, VoidCallback? onTap) action;
  final Widget? undo;

  static const String another = 'It was another';

  String _matched(
    BuildContext context,
    List<MatchedEntry> taps,
    MealEntry meal,
    List<Vice> habits,
  ) {
    String at(DateTime t) => formatTime(
      t,
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    if (taps.length > 1) {
      return 'Matched to your taps at '
          '${taps.map((MatchedEntry m) => at(m.at)).join(' and ')}';
    }
    final MatchedEntry tap = taps.single;
    final String name = meal.items
        .firstWhere((MealItem i) => _names(i, tap))
        .name;
    return 'Matched to your ${at(tap.at)} $name';
  }

  static bool _names(MealItem i, MatchedEntry m) =>
      i.counts?.any((ItemCount c) => c.entry == m.entry) ?? false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LoggedMeal? meal = ref
        .watch(mealsProvider)
        .value
        ?.where((LoggedMeal m) => m.id == outcome.meal)
        .firstOrNull;
    final List<Food> foods =
        ref.watch(savedFoodsProvider).value ?? const <Food>[];
    final List<Vice> habits =
        ref.watch(viceListProvider).value ?? const <Vice>[];
    final List<MealItem> items = meal?.entry.items ?? const <MealItem>[];
    final bool logged = outcome.type == 'log_meal' && items.isNotEmpty;
    // Once "It was another" is done, nothing names the tap any more.
    final List<MatchedEntry> taps = <MatchedEntry>[
      for (final MatchedEntry m in outcome.matched)
        if (items.any((MealItem i) => _names(i, m))) m,
    ];
    final String figures = logged
        ? <String>[
            mealFigures(
              meal!.entry.totals.sum,
              est: meal.entry.est,
            ).replaceAll(' · ', ', '),
            ?restsOn(items),
          ].where((String s) => s.isNotEmpty).join(', ')
        : '';
    final String said = taps.isEmpty
        ? figures
        : figures.isEmpty
        ? 'Counted once.'
        : '$figures. Counted once.';
    // Two habits of one kind that its name does not tell apart: which one.
    final (int, List<Vice>)? choose = !logged
        ? null
        : <(int, List<Vice>)>[
            for (final (int i, MealItem x) in items.indexed)
              if (x.counts == null)
                (
                  i,
                  fitting(
                    x.name,
                    x.nutrients.scaled(1 / onesIn(x)),
                    habits,
                  ).open,
                ),
          ].where(((int, List<Vice>) c) => c.$2.isNotEmpty).firstOrNull;
    final Food? unasked = !logged || habits.isEmpty || choose != null
        ? null
        : items.map((MealItem i) => unaskedFood(i, foods)).nonNulls.firstOrNull;
    void chosen(Vice? v) => unawaited(
      sayEdit(
        ScaffoldMessenger.of(context),
        () => ref.read(oneEventProvider).chooseFor(meal!, choose!.$1, v?.id),
        done: v == null ? 'Counted as neither' : 'Counted as ${v.name}',
      ),
    );
    final List<Widget> steps = <Widget>[
      if (meal != null && taps.isNotEmpty)
        action(
          another,
          () => unawaited(
            sayEdit(
              ScaffoldMessenger.of(context),
              () => ref.read(oneEventProvider).itWasAnother(meal.id!),
              done: 'Logged as another',
            ),
          ),
        )
      else if (meal != null)
        action(
          changeFoodLabel,
          () => unawaited(
            items.length == 1
                ? changeMealFood(context, meal)
                : FoodPage.open(context, day: meal.entry.day, meal: meal.id),
          ),
        ),
      ?undo,
      if (unasked != null)
        action(
          countsAsLabel,
          () => unawaited(askCounts(context, unasked, meal: meal)),
        ),
    ];
    final List<Widget> choices = <Widget>[
      if (choose != null && meal != null) ...<Widget>[
        for (final Vice v in choose.$2) action(v.name, () => chosen(v)),
        action('Neither', () => chosen(null)),
      ],
    ];
    return TrainChangeRow(
      glyph: TrainGlyph.food,
      what: taps.isNotEmpty
          ? _matched(context, taps, meal!.entry, habits)
          : logged
          ? 'Logged ${items.length == 1 ? itemTitle(items.single, foods) : meal!.entry.text}'
          : line,
      spoken: logged ? null : spokenFigure(line),
      below: <Widget>[
        if (said.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              said,
              semanticsLabel: spokenFigure(said),
              style: DialTypeScale.bodyS.copyWith(
                color: DialColors.of(context).muted,
              ),
            ),
          ),
        CountChips(countedIn(items), gap: 7),
        ...below,
        if (choices.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${items[choose!.$1].name}: which does it count as?',
              style: DialTypeScale.bodyS,
            ),
          ),
          Wrap(spacing: 20, children: choices),
        ],
        if (steps.isNotEmpty) Wrap(spacing: 20, children: steps),
      ],
    );
  }
}
