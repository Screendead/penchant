// What the meal plan's screens share: the words for a meal and a day, the
// plan of a week, and the meal guide its days are held to.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/ui/food_day.dart' show estimateMark;
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';

String slotWord(MealSlot s) => switch (s) {
  MealSlot.breakfast => 'Breakfast',
  MealSlot.lunch => 'Lunch',
  MealSlot.dinner => 'Dinner',
  MealSlot.snack => 'Snack',
};

/// "1,840", grouped, whole.
String wholeWords(double v) =>
    NumberFormat.decimalPattern(formatLocale).format(v.round());

/// The coach's figures are its estimate, so each starts with the mark.
String estimate(double v) => '$estimateMark${wholeWords(v)}';

/// "Monday 14 Dec".
String planDayWords(DateTime day) =>
    '${DateFormat.EEEE(formatLocale).format(day)} '
    '${DateFormat.MMMd(formatLocale).format(day)}';

/// "the week of 14 Dec".
String weekWords(DateTime monday) =>
    'the week of ${DateFormat.MMMd(formatLocale).format(monday)}';

/// A breakfast or snack made for several days is the same again each
/// morning; anything else eaten later is leftovers.
bool _sameAgain(PlannedMeal m, PlannedMeal? cooked) =>
    cooked != null &&
    cooked.slot == m.slot &&
    (m.slot == MealSlot.breakfast || m.slot == MealSlot.snack);

/// "Leftovers from Monday's dinner", "Same as Monday's breakfast", or the
/// day alone when no slot fits.
String leftoverWords(MealPlan plan, PlannedMeal m) {
  final DateTime from = m.leftover!;
  final PlannedMeal? cooked = plan.cookedOf(m);
  final String day = DateFormat.EEEE(formatLocale).format(from);
  if (cooked == null) return 'Leftovers from $day';
  final String slot = slotWord(cooked.slot).toLowerCase();
  return _sameAgain(m, cooked)
      ? 'Same as $day’s $slot'
      : 'Leftovers from $day’s $slot';
}

/// What the composer opens with for "Tell my coach"; once [logged] or
/// [cooked] (its recipe out of the kitchen), it says so, so that the coach
/// does neither again.
String logDraft(
  MealPlan plan,
  PlannedMeal m, {
  bool logged = false,
  bool cooked = false,
}) =>
    'I had ${m.name} for ${slotWord(m.slot).toLowerCase()} from my plan'
    '${m.cooked || _sameAgain(m, plan.cookedOf(m)) ? '' : ' (leftovers)'}.'
    '${switch ((logged, cooked)) {
      (true, true) => ' It’s logged and out of the kitchen already.',
      (true, false) => ' It’s logged already.',
      (false, true) => ' It’s out of the kitchen already.',
      _ => '',
    }}';

/// The draft "Ask your coach for one" opens with.
const String askForPlan = 'Make me a meal plan for next week.';

/// The plan of the week starting [monday], if any.
MealPlan? planOfWeek(List<LoggedMealPlan> plans, DateTime monday) => plans
    .where((LoggedMealPlan p) => p.weekStart == startOfDay(monday))
    .firstOrNull
    ?.plan;

DateTime mondayOfWeek(DateTime day) =>
    addDays(startOfDay(day), -(day.weekday - DateTime.monday));

/// The meal guide the plan's days are held to, once the profile is in.
final Provider<NutritionGuide?> planGuideProvider =
    Provider.autoDispose<NutritionGuide?>((ref) {
      final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
      if (profile == null) return null;
      return nutritionFor(
        profile,
        strengthDay: false,
        intake:
            ref.watch(coachStateProvider).value?.intake ?? const IntakeState(),
        bodyKg: ref.watch(bodyKgProvider),
      );
    });

/// The next of [plan]'s meals today at or after [now]'s time, else the
/// first without a time; null when today has none left.
PlannedMeal? nextMeal(MealPlan plan, DateTime now) {
  final PlanDay? today = plan.dayOf(now);
  if (today == null) return null;
  final String clock =
      '${now.hour.toString().padLeft(2, '0')}:'
      '${now.minute.toString().padLeft(2, '0')}';
  for (final PlannedMeal m in today.meals) {
    if (m.time == null || m.time!.compareTo(clock) >= 0) return m;
  }
  return null;
}

/// [servings] in quarters as a cook reads them: "¼", "1½".
String quarterWords(double servings) {
  final int quarters = (servings * 4).round();
  final int whole = quarters ~/ 4;
  final String part = const <String>['', '¼', '½', '¾'][quarters % 4];
  return whole == 0 ? (part.isEmpty ? '0' : part) : '$whole$part';
}
