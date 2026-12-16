import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/clock/eating_clock_page.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/reference_intakes.dart';
import 'package:tracker/train/food/spend/spend_view.dart';
import 'package:tracker/train/food/ui/day_meals.dart';
import 'package:tracker/train/food/ui/day_nutrients.dart';
import 'package:tracker/train/food/ui/food_calendar.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/food_trends.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/home/eating_page.dart';
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';

enum FoodTab {
  day('Day'),
  meals('Meals'),
  kitchen('Kitchen'),
  spend('Spend'),
  trends('Trends'),
  foods('Saved foods');

  const FoodTab(this.label);
  final String label;
}

/// What the Food place shows: its tab, and the day the Day tab is on (null
/// follows today across midnight). Kept as the place is and reset with the
/// person, so a tap elsewhere can open the place on a day.
typedef FoodView = ({FoodTab tab, DateTime? day});

class FoodViewNotifier extends Notifier<FoodView> {
  static const FoodView start = (tab: FoodTab.day, day: null);

  @override
  FoodView build() {
    ref.listen<String?>(userProvider.select((u) => u.value?.uid), (
      String? was,
      String? now,
    ) {
      if (was != null && was != now) state = start;
    });
    return start;
  }

  void tab(FoodTab tab) => state = (tab: tab, day: state.day);

  void day(DateTime? day) => state = (tab: state.tab, day: day);

  void openOn(DateTime? day) => state = (tab: FoodTab.day, day: day);
}

final NotifierProvider<FoodViewNotifier, FoodView> foodViewProvider =
    NotifierProvider<FoodViewNotifier, FoodView>(FoodViewNotifier.new);

/// What the person ate: a day at a time, a nutrient over many, and the foods
/// the coach has saved (docs/fitness/coach-food-photos.md, "The Food page").
/// With [shell] it is the app's Food place, whose tab and day are
/// [foodViewProvider]'s; without, a page of its own.
class FoodPage extends ConsumerStatefulWidget {
  const FoodPage({super.key, this.day, this.tab = FoodTab.day, this.shell});

  /// The day to open on; today without one.
  final DateTime? day;

  final FoodTab tab;

  final TrainShell? shell;

  static const String route = '/train/food';
  static const String title = 'Food';
  static const String emptyTitle = 'Nothing logged';
  static const String emptyBody =
      'Log what you ate with Food in the Log button, or tell your coach, '
      'with a photo of the label if there is one.';
  static const String estimateNote =
      '$estimateMark marks an estimate, or a total with one in it.';
  static const String failed = 'Your meals didn’t load';
  static const String eatingDetail = 'Protein for today, and what else matters';

  /// The Food place on [day]'s meals, today's without one, with every page
  /// over the shell closed.
  static void open(BuildContext context, WidgetRef ref, {DateTime? day}) {
    final DateTime? asked = day == null ? null : startOfDay(day);
    ref
        .read(foodViewProvider.notifier)
        .openOn(asked == ref.read(todayProvider) ? null : asked);
    showPlace(Navigator.of(context), ref, TrainPlace.food);
  }

  @override
  ConsumerState<FoodPage> createState() => _FoodPageState();
}

class _FoodPageState extends ConsumerState<FoodPage> {
  bool get _place => widget.shell != null;

  late FoodTab _ownTab = widget.tab;

  /// Null follows today across midnight.
  late DateTime? _ownDay = widget.day == null ? null : startOfDay(widget.day!);
  Nutrient _nutrient = Nutrient.proteinG;

  FoodTab get _tab => _place ? ref.watch(foodViewProvider).tab : _ownTab;

  DateTime? get _day => _place ? ref.watch(foodViewProvider).day : _ownDay;

  void _setTab(FoodTab tab) => _place
      ? ref.read(foodViewProvider.notifier).tab(tab)
      : setState(() => _ownTab = tab);

  void _goTo(DateTime? day) => _place
      ? ref.read(foodViewProvider.notifier).openOn(day)
      : setState(() {
          _ownDay = day;
          _ownTab = FoodTab.day;
        });

  void _openTrend(Nutrient n) {
    setState(() => _nutrient = n);
    _setTab(FoodTab.trends);
  }

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<LoggedMeal>> log = ref.watch(foodLogProvider);
    final AsyncValue<List<Food>> foods = ref.watch(savedFoodsProvider);
    final bool locked = ref.watch(sealerProvider) == null;
    final AsyncValue<Object?> needed = _tab == FoodTab.foods ? foods : log;

    final FoodTab tab = _tab;
    // Six tabs are more than a phone's width holds as one row of equal
    // pills, so they scroll sideways, and wrap at large text.
    final Widget chips = TrainChoiceChips<FoodTab>(
      scroll: true,
      options: <(FoodTab, String)>[
        for (final FoodTab t in FoodTab.values) (t, t.label),
      ],
      selected: <FoodTab>{tab},
      onTap: _setTab,
    );
    final List<Widget> body = <Widget>[
      // The week's meals and the kitchen load on their own, never waiting on
      // the food log (docs/fitness/coach-kitchen.md).
      if (tab == FoodTab.meals)
        MealsView(onKitchen: () => _setTab(FoodTab.kitchen))
      else if (tab == FoodTab.kitchen)
        const KitchenView()
      else if (tab == FoodTab.spend)
        const SpendView()
      else if (needed is AsyncError<Object?>)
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
        ...switch (tab) {
          FoodTab.day => _dayView(context, log.requireValue, today),
          FoodTab.trends => <Widget>[
            const EatingClockRow(),
            FoodTrendsView(
              log: log.requireValue,
              today: today,
              nutrient: _nutrient,
              person: _person(today),
              guide: _guide,
              onNutrient: (Nutrient n) => setState(() => _nutrient = n),
              onOpenDay: _goTo,
            ),
          ],
          FoodTab.foods => <Widget>[SavedFoodsView(foods: foods.requireValue)],
          FoodTab.meals || FoodTab.kitchen || FoodTab.spend => const <Widget>[],
        },
    ];

    if (widget.shell case final TrainShell shell) {
      return TrainScaffold(
        place: TrainPlace.food,
        onSettings: shell.onSettings,
        tabs: chips,
        children: <Widget>[
          if (tab != FoodTab.day)
            const SizedBox(height: DialSpace.l - DialSpace.s),
          ...body,
        ],
      );
    }
    return TrainRoute(
      title: FoodPage.title,
      maxWidth: trainIsWide(context) ? 1040 : 640,
      children: <Widget>[
        chips,
        SizedBox(height: tab == FoodTab.day ? DialSpace.s : DialSpace.l),
        ...body,
      ],
    );
  }

  IntakeState get _intake =>
      ref.watch(coachStateProvider).value?.intake ?? const IntakeState();

  NutritionGuide? get _guide {
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    return profile == null
        ? null
        : nutritionFor(
            profile,
            strengthDay: false,
            intake: _intake,
            bodyKg: ref.watch(bodyKgProvider),
          );
  }

  // What to eat for the plan: Train's, so there only once it is set up.
  Widget? _eating() {
    if (_guide == null) return null;
    final TrainColors train = TrainColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.m),
      child: TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TrainInboxRow(
          icon: const TrainIcon(TrainGlyph.heart),
          hue: train.sun,
          title: EatingPage.title,
          detail: FoodPage.eatingDetail,
          onTap: () {
            final bool strengthDay =
                ref
                    .read(trainHomeProvider)
                    .value
                    ?.todays
                    .any(
                      (ScheduledSession s) =>
                          s.plan.kind == SessionKind.strength,
                    ) ??
                false;
            final TrainingProfile? profile = ref
                .read(trainingProfileProvider)
                .value;
            if (profile == null) return;
            final NutritionGuide guide = nutritionFor(
              profile,
              strengthDay: strengthDay,
              intake: ref.read(coachStateProvider).value?.intake,
              bodyKg: ref.read(bodyKgProvider),
            );
            unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => EatingPage(guide: guide),
                ),
              ),
            );
          },
        ),
      ),
    );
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
      dairyFree: intakeDairyFree(_intake),
    );
  }

  List<Widget> _dayView(
    BuildContext context,
    List<LoggedMeal> log,
    DateTime today,
  ) {
    final DateTime first = addDays(today, 1 - mealLogDays);
    final DateTime asked = _day ?? today;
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
        TrainEmpty(
          art: InkArt.plate,
          hue: TrainColors.of(context).sun,
          title: FoodPage.emptyTitle,
          body: FoodPage.emptyBody,
        ),
        ?_eating(),
      ] else
        TrainColumns(
          main: <Widget>[
            DayEnergyCard(day: day, guide: _guide),
            if (day.anyEst) const FoodFoot(FoodPage.estimateNote),
            const SizedBox(height: DialSpace.m),
            const TrainSectionLabel('Meals'),
            DayMeals(key: ValueKey<DateTime>(shown), day: day),
            const SizedBox(height: DialSpace.xl),
          ],
          side: <Widget>[
            DayNutrients(day: day, person: _person(today), onOpen: _openTrend),
            ?_eating(),
          ],
        ),
    ];
  }
}
