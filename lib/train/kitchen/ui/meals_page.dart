// This week's meals (docs/fitness/coach-kitchen.md, "What the person sees"):
// today's planned meals first, then the week by day, each day against its
// targets; next week once the coach has planned it.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping.dart';
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart';
import 'package:tracker/train/kitchen/ui/plan_parts.dart';
import 'package:tracker/train/kitchen/ui/shopping_page.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';

enum PlanWeek {
  thisWeek('This week'),
  nextWeek('Next week');

  const PlanWeek(this.label);
  final String label;
}

class MealsWords {
  static const String title = 'This week’s meals';
  static const String today = 'Today';
  static const String week = 'The week';
  static const String emptyTitle = 'No meal plan yet';
  static const String emptyBody =
      'Your coach plans a week of meals to hit your targets, using what is '
      'in your kitchen first and what you have time to cook.';
  static const String emptyNext =
      'Nothing planned for next week yet. Your coach plans it from Sunday, '
      'or now if you ask.';
  static const String ask = 'Ask your coach for one';
  static const String failed = 'Your meal plan didn’t load';
  static const String estimateNote =
      '~ marks your coach’s estimate, for one serving of each meal.';
  static const String shopping = 'Shopping list';
  static const String kitchen = 'Kitchen';
  static String offTarget(String why) => 'Not held to the targets: $why';
}

class MealsPage extends ConsumerStatefulWidget {
  const MealsPage({super.key});

  static const String route = '/train/meals';

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: route),
      builder: (_) => const MealsPage(),
    ),
  );

  @override
  ConsumerState<MealsPage> createState() => _MealsPageState();
}

class _MealsPageState extends ConsumerState<MealsPage> {
  PlanWeek? _week;

  /// The week shown, once the plans are in.
  PlanWeek _shownWeek = PlanWeek.thisWeek;

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<LoggedMealPlan>> plans = ref.watch(mealPlansProvider);
    final bool locked = ref.watch(sealerProvider) == null;
    final DateTime monday = mondayOfWeek(today);

    final List<Widget> body;
    if (plans case AsyncError<List<LoggedMealPlan>>(:final Object error)) {
      body = <Widget>[
        TrainNotice(
          title: MealsWords.failed,
          body: firestoreErrorMessage(error),
        ),
      ];
    } else if (locked || !plans.hasValue) {
      // Without the journal key every plan reads as missing, which is not a
      // week with nothing planned.
      body = const <Widget>[
        Padding(
          padding: EdgeInsets.only(top: 96),
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
      ];
    } else {
      final MealPlan? thisWeek = planOfWeek(plans.requireValue, monday);
      final MealPlan? nextWeek = planOfWeek(
        plans.requireValue,
        addDays(monday, 7),
      );
      final PlanWeek week =
          _week ??
          (thisWeek == null && nextWeek != null
              ? PlanWeek.nextWeek
              : PlanWeek.thisWeek);
      final MealPlan? shown = week == PlanWeek.thisWeek ? thisWeek : nextWeek;
      _shownWeek = week;
      body = <Widget>[
        if (nextWeek != null) ...<Widget>[
          TrainChoiceChips<PlanWeek>(
            even: true,
            hue: TrainColors.of(context).sun,
            options: <(PlanWeek, String)>[
              for (final PlanWeek w in PlanWeek.values) (w, w.label),
            ],
            selected: <PlanWeek>{week},
            onTap: (PlanWeek w) => setState(() => _week = w),
          ),
          const SizedBox(height: DialSpace.l),
        ],
        if (shown == null)
          TrainNotice(
            icon: const TrainIcon(TrainGlyph.food),
            title: MealsWords.emptyTitle,
            body: week == PlanWeek.nextWeek
                ? MealsWords.emptyNext
                : MealsWords.emptyBody,
            action: MealsWords.ask,
            onAction: () => tellCoach(Navigator.of(context), draft: askForPlan),
          )
        else
          ..._planView(context, shown, today),
        const SizedBox(height: DialSpace.l),
        _Links(plan: shown, today: today),
      ];
    }

    return TrainRoute(
      title: MealsWords.title,
      eyebrow: weekWords(
        _shownWeek == PlanWeek.nextWeek ? addDays(monday, 7) : monday,
      ),
      children: body,
    );
  }

  List<Widget> _planView(BuildContext context, MealPlan plan, DateTime today) {
    final NutritionGuide? guide = ref.watch(planGuideProvider);
    final PlanDay? todays = plan.dayOf(today);
    final List<PlanDay> rest = <PlanDay>[
      for (final PlanDay d in plan.days)
        if (d != todays) d,
    ];
    return <Widget>[
      if (todays != null) ...<Widget>[
        const TrainSectionLabel(MealsWords.today),
        _DayCard(
          plan: plan,
          day: todays,
          guide: guide,
          today: today,
          showDate: false,
        ),
        const SizedBox(height: DialSpace.l),
      ],
      if (rest.isNotEmpty) ...<Widget>[
        TrainSectionLabel(todays == null ? 'The days' : MealsWords.week),
        for (final PlanDay d in rest) ...<Widget>[
          _DayCard(plan: plan, day: d, guide: guide, today: today),
          const SizedBox(height: DialSpace.s),
        ],
      ],
      const FoodFoot(MealsWords.estimateNote),
    ];
  }
}

/// One day: its totals against its targets, then its meals.
class _DayCard extends StatefulWidget {
  const _DayCard({
    required this.plan,
    required this.day,
    required this.guide,
    required this.today,
    this.showDate = true,
  });

  final MealPlan plan;
  final PlanDay day;
  final NutritionGuide? guide;
  final DateTime today;
  final bool showDate;

  @override
  State<_DayCard> createState() => _DayCardState();
}

class _DayCardState extends State<_DayCard> {
  /// A past day's meals stay folded until asked for.
  late bool _open = !widget.day.day.isBefore(widget.today);

  @override
  Widget build(BuildContext context) {
    final MealPlan plan = widget.plan;
    final PlanDay day = widget.day;
    final bool showDate = widget.showDate;
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainHue sun = TrainColors.of(context).sun;
    final MealFigures total = plan.totalOf(day);
    final int target = plan.targetOf(day);
    final bool past = day.day.isBefore(widget.today);
    final NutritionGuide? g = widget.guide;
    final String protein =
        '${estimate(total.proteinG)} g protein'
        '${g == null ? '' : ' · aim\u00a0${g.proteinAimLowG}\u2060–\u2060${g.proteinAimHighG}\u00a0g'}';
    final String energy =
        '${estimate(total.kcal)} of ${wholeWords(target.toDouble())} kcal';
    return TrainCard(
      padding: const EdgeInsets.only(top: DialSpace.m, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: DialSpace.m),
            child: Semantics(
              container: true,
              label: <String>[
                if (showDate) planDayWords(day.day),
                energy.replaceAll('~', 'about '),
                protein.replaceAll('~', 'about '),
                if (day.offTarget case final String why)
                  MealsWords.offTarget(why),
              ].join(', '),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (showDate)
                    Text(
                      planDayWords(day.day),
                      style: foodTitle(context).copyWith(
                        color: past ? dial.muted : theme.colorScheme.onSurface,
                      ),
                    ),
                  Wrap(
                    spacing: DialSpace.s,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        energy,
                        style: DialTypeScale.label.copyWith(
                          color: sun.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(protein, style: foodSmall(context)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TrainMeter(
                    value: target == 0
                        ? 0
                        : (total.kcal / target).clamp(0, 1).toDouble(),
                    hue: sun,
                    height: 6,
                  ),
                  if (day.offTarget case final String why)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        MealsWords.offTarget(why),
                        style: foodSmall(context),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (_open)
            TrainRows(
              inset: DialSpace.m,
              children: <Widget>[
                for (final PlannedMeal m in day.meals)
                  PlannedMealRow(plan: plan, day: day, meal: m),
              ],
            )
          else
            Semantics(
              button: true,
              expanded: false,
              child: InkWell(
                onTap: () => setState(() => _open = true),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(DialSpace.m, 10, 12, 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Show its ${formatCount(day.meals.length)} '
                          '${pluralWord(day.meals.length, one: 'meal', other: 'meals')}',
                          style: foodSmall(
                            context,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      StrokeIcon(DialGlyph.down, size: 18, color: dial.muted),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A planned meal: when, which meal, its name and its figures. A tap opens
/// its recipe.
class PlannedMealRow extends StatelessWidget {
  const PlannedMealRow({
    super.key,
    required this.plan,
    required this.day,
    required this.meal,
  });

  final MealPlan plan;
  final PlanDay day;
  final PlannedMeal meal;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final MealFigures? per = plan.figuresOf(meal);
    final PlannedMeal? cooked = plan.cookedOf(meal);
    final String when = <String>[?meal.time, slotWord(meal.slot)].join(' · ');
    final String detail = <String>[
      if (!meal.cooked) leftoverWords(plan, meal),
      if (per != null) ...<String>[
        '${estimate(per.kcal)} kcal',
        '${estimate(per.proteinG)} g protein',
      ],
      if (meal.cooked && cooked?.minutes != null) '${cooked!.minutes} min',
    ].join(' · ');
    void open() =>
        unawaited(showMealSheet(context, plan: plan, day: day, meal: meal));
    return Semantics(
      button: true,
      label: '$when, ${meal.name}, ${detail.replaceAll('~', 'about ')}',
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
                    Text(
                      when,
                      style: DialTypeScale.monoM.copyWith(
                        fontSize: 13,
                        color: dial.muted,
                      ),
                    ),
                    Text(meal.name, style: foodTitle(context)),
                    Text(detail, style: foodSmall(context)),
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

/// The shopping list and the kitchen, from the plan's page.
class _Links extends ConsumerWidget {
  const _Links({required this.plan, required this.today});

  final MealPlan? plan;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<LoggedKitchenItem>? kitchen = ref
        .watch(kitchenItemsProvider)
        .value;
    final MealPlan? p = plan;
    final ShoppingList? list = p == null || kitchen == null
        ? null
        : shoppingList(p, <KitchenItem>[
            for (final LoggedKitchenItem k in kitchen) k.entry,
          ], today);
    return TrainCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TrainRows(
        children: <Widget>[
          if (p != null)
            TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.basket),
              hue: TrainColors.of(context).sun,
              title: MealsWords.shopping,
              detail: switch (list) {
                null => null,
                final ShoppingList l when l.buy.isEmpty =>
                  'Nothing to buy for the rest of the week',
                final ShoppingList l =>
                  '${formatCount(l.buy.length)} '
                      '${pluralWord(l.buy.length, one: 'thing', other: 'things')} to buy',
              },
              onTap: () => unawaited(ShoppingPage.open(context)),
            ),
          TrainInboxRow(
            icon: const TrainIcon(TrainGlyph.fridge),
            hue: TrainColors.of(context).sun,
            title: MealsWords.kitchen,
            detail: switch (kitchen?.length) {
              null => null,
              0 => 'Nothing recorded yet',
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

/// [now] as the next meal's words, for the Food page's entry.
String? nextMealWords(MealPlan? plan) {
  if (plan == null) return null;
  final PlannedMeal? m = nextMeal(plan, clock.now());
  if (m == null) return null;
  return 'Next: ${<String>[?m.time, m.name].join(' ')}';
}
