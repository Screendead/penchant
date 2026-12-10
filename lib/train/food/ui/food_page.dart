import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/reference_intakes.dart';
import 'package:tracker/train/food/ui/day_meals.dart';
import 'package:tracker/train/food/ui/day_nutrients.dart';
import 'package:tracker/train/food/ui/food_calendar.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/food_sheet.dart';
import 'package:tracker/train/food/ui/food_trends.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';

enum FoodTab {
  day('Day'),
  trends('Trends'),
  foods('Saved foods');

  const FoodTab(this.label);
  final String label;
}

/// What the person ate: a day at a time, a nutrient over many, and the foods
/// the coach has saved (docs/fitness/coach-food-photos.md, "The Food page").
class FoodPage extends ConsumerStatefulWidget {
  const FoodPage({super.key, this.day, this.meal, this.tab = FoodTab.day});

  /// The day to open on; today without one.
  final DateTime? day;

  /// The meal to open, on whichever day it is by now.
  final String? meal;
  final FoodTab tab;

  static const String route = '/train/food';
  static const String title = 'Food';
  static const String emptyTitle = 'Nothing logged';
  static const String emptyBody =
      'Tell your coach what you ate, with a photo of the label if there is '
      'one.';
  static const String tellCoach = 'Tell your coach';
  static const String logFood = 'Log food';
  static const String estimateNote =
      '$estimateMark marks an estimate, or a total with one in it.';
  static const String failed = 'Your meals didn’t load';

  static Future<void> open(
    BuildContext context, {
    DateTime? day,
    String? meal,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: route),
      builder: (_) => FoodPage(day: day, meal: meal),
    ),
  );

  @override
  ConsumerState<FoodPage> createState() => _FoodPageState();
}

class _FoodPageState extends ConsumerState<FoodPage> {
  late FoodTab _tab = widget.tab;

  /// Null follows today across midnight.
  late DateTime? _day = widget.day == null ? null : startOfDay(widget.day!);
  late String? _meal = widget.meal;
  Nutrient _nutrient = Nutrient.proteinG;

  void _goTo(DateTime? day) => setState(() {
    _day = day;
    _meal = null;
  });

  void _openTrend(Nutrient n) => setState(() {
    _nutrient = n;
    _tab = FoodTab.trends;
  });

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<LoggedMeal>> log = ref.watch(foodLogProvider);
    final AsyncValue<List<Food>> foods = ref.watch(savedFoodsProvider);
    final bool locked = ref.watch(sealerProvider) == null;
    final AsyncValue<Object?> needed = _tab == FoodTab.foods ? foods : log;

    return TrainRoute(
      title: FoodPage.title,
      maxWidth: trainIsWide(context) ? 1040 : 640,
      children: <Widget>[
        TrainChoiceChips<FoodTab>(
          even: true,
          options: <(FoodTab, String)>[
            for (final FoodTab t in FoodTab.values) (t, t.label),
          ],
          selected: <FoodTab>{_tab},
          onTap: (FoodTab t) => setState(() => _tab = t),
        ),
        SizedBox(height: _tab == FoodTab.day ? DialSpace.s : DialSpace.l),
        if (needed is AsyncError<Object?>)
          TrainNotice(
            title: FoodPage.failed,
            body: firestoreErrorMessage(needed.error),
          )
        // Without the journal key every meal reads as missing, which is not
        // a day with nothing eaten.
        else if (locked || !needed.hasValue)
          const Padding(
            padding: EdgeInsets.only(top: 96),
            child: Center(child: CircularProgressIndicator.adaptive()),
          )
        else
          ...switch (_tab) {
            FoodTab.day => _dayView(context, log.requireValue, today),
            FoodTab.trends => <Widget>[
              FoodTrendsView(
                log: log.requireValue,
                today: today,
                nutrient: _nutrient,
                person: _person(today),
                guide: _guide,
                onNutrient: (Nutrient n) => setState(() => _nutrient = n),
                onOpenDay: (DateTime d) {
                  _goTo(d);
                  _tab = FoodTab.day;
                },
              ),
            ],
            FoodTab.foods => <Widget>[
              SavedFoodsView(foods: foods.requireValue),
            ],
          },
      ],
    );
  }

  IntakeState get _intake =>
      ref.watch(coachStateProvider).value?.intake ?? const IntakeState();

  NutritionGuide? get _guide {
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    return profile == null
        ? null
        : nutritionFor(profile, strengthDay: false, intake: _intake);
  }

  FoodPerson _person(DateTime today) {
    final int? born = ref.watch(trainingProfileProvider).value?.birthYear;
    return (
      age: born == null ? 30 : today.year - born,
      sex: switch (intakeChoice(_intake, sexId)) {
        sexMale => ReferenceSex.male,
        sexFemale => ReferenceSex.female,
        _ => null,
      },
    );
  }

  List<Widget> _dayView(
    BuildContext context,
    List<LoggedMeal> log,
    DateTime today,
  ) {
    final DateTime first = addDays(today, 1 - mealLogDays);
    final LoggedMeal? opened = _meal == null
        ? null
        : log.where((LoggedMeal m) => m.id == _meal).firstOrNull;
    final DateTime asked = opened == null
        ? _day ?? today
        : startOfDay(opened.entry.day);
    final DateTime shown = asked.isBefore(first)
        ? first
        : asked.isAfter(today)
        ? today
        : asked;
    final FoodDay day = FoodDay.of(log, shown);
    return <Widget>[
      FoodDayPicker(
        day: shown,
        today: today,
        first: first,
        logged: <DateTime>{
          for (final LoggedMeal m in log) startOfDay(m.entry.day),
        },
        onDay: (DateTime d) => _goTo(d == today ? null : d),
      ),
      const SizedBox(height: DialSpace.s),
      if (day.meals.isEmpty) ...<Widget>[
        TrainNotice(
          icon: const TrainIcon(TrainGlyph.food),
          title: FoodPage.emptyTitle,
          body: FoodPage.emptyBody,
          action: FoodPage.tellCoach,
          onAction: () => tellCoach(Navigator.of(context)),
        ),
        if (shown == today) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          TrainButton(
            label: FoodPage.logFood,
            kind: TrainButtonKind.outline,
            icon: const StrokeIcon(DialGlyph.plus),
            onPressed: () => unawaited(showFoodSheet(context)),
          ),
        ],
      ] else
        TrainColumns(
          main: <Widget>[
            DayEnergyCard(day: day, guide: _guide),
            if (day.anyEst) const FoodFoot(FoodPage.estimateNote),
            const SizedBox(height: DialSpace.m),
            TrainSectionLabel(
              'Meals',
              trailing: shown == today
                  ? TrainRoundButton(
                      icon: const StrokeIcon(DialGlyph.plus),
                      tooltip: FoodPage.logFood,
                      size: 32,
                      onPressed: () => unawaited(showFoodSheet(context)),
                    )
                  : null,
            ),
            DayMeals(key: ValueKey<DateTime>(shown), day: day, opened: _meal),
            const SizedBox(height: DialSpace.xl),
          ],
          side: <Widget>[
            DayNutrients(day: day, person: _person(today), onOpen: _openTrend),
          ],
        ),
    ];
  }
}

/// Today's way in: what is logged so far.
class FoodTodayCard extends ConsumerWidget {
  const FoodTodayCard({super.key});

  static const String none = 'Nothing logged today';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<LoggedMeal>? log = ref.watch(foodLogProvider).value;
    final FoodDay? day = log == null || ref.watch(sealerProvider) == null
        ? null
        : FoodDay.of(log, ref.watch(todayProvider));
    final String figures = day == null
        ? ''
        : <String>[
            for (final (Nutrient n, String after) in const <(Nutrient, String)>[
              (Nutrient.kcal, ''),
              (Nutrient.proteinG, ' protein'),
            ])
              if (day.totals[n] case final double v)
                '${figureWords(n, v, est: day.est(n))}$after',
          ].join(' · ');
    return TrainCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Semantics(
        button: true,
        label: <String>[
          FoodPage.title,
          spokenFigure(_detail(day, figures)),
        ].join(', '),
        excludeSemantics: true,
        onTap: () => unawaited(FoodPage.open(context)),
        child: TrainInboxRow(
          icon: const TrainIcon(TrainGlyph.food),
          hue: TrainColors.of(context).sun,
          title: FoodPage.title,
          detail: _detail(day, figures),
          onTap: () => unawaited(FoodPage.open(context)),
        ),
      ),
    );
  }

  static String _detail(FoodDay? day, String figures) => day == null
      ? 'What you ate, day by day'
      : day.meals.isEmpty
      ? none
      : figures.isEmpty
      ? 'Logged, no figures'
      : figures;
}
