// set_meal_plan's stateless checks (docs/fitness/coach-kitchen.md, "Plan
// checks"), the same as functions/coach_talk.js's and pinned for both by
// coach_talk_fixture.json. The first that fails is the refusal.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/nutrition.dart';

/// What a plan's days are held to: the meal guide's figures and the meals a
/// day the intake gives. Sent as the request's `kitchen.targets`.
class MealTargets {
  const MealTargets({
    required this.proteinLowG,
    required this.proteinAimLowG,
    required this.proteinAimHighG,
    required this.fatLowG,
    required this.fatHighG,
    this.meals,
  });

  factory MealTargets.of(NutritionGuide guide, {int? meals}) => MealTargets(
    proteinLowG: guide.proteinLowG,
    proteinAimLowG: guide.proteinAimLowG,
    proteinAimHighG: guide.proteinAimHighG,
    fatLowG: guide.fatLowG,
    fatHighG: guide.fatHighG,
    meals: meals,
  );

  final int proteinLowG;
  final int proteinAimLowG;
  final int proteinAimHighG;
  final int fatLowG;
  final int fatHighG;

  /// The intake's diet.meals, 1 to 8.
  final int? meals;

  int get proteinMin {
    final int ninth = (proteinAimLowG * 0.9).round();
    return ninth > proteinLowG ? ninth : proteinLowG;
  }

  int get proteinMax => (proteinAimHighG * 1.15).round();
  int get fatMin => (fatLowG * 0.9).round();
  int get fatMax => (fatHighG * 1.2).round();

  Map<String, Object?> toJson() => <String, Object?>{
    'proteinLowG': proteinLowG,
    'proteinAimLowG': proteinAimLowG,
    'proteinAimHighG': proteinAimHighG,
    'fatLowG': fatLowG,
    'fatHighG': fatHighG,
    'meals': ?meals,
  };

  static MealTargets? fromJson(Object? json) {
    if (json is! Map) return null;
    int? g(String k) => switch (json[k]) {
      final int v when v >= 0 && v <= 1000 => v,
      _ => null,
    };
    final int? pLow = g('proteinLowG');
    final int? aimLow = g('proteinAimLowG');
    final int? aimHigh = g('proteinAimHighG');
    final int? fLow = g('fatLowG');
    final int? fHigh = g('fatHighG');
    if (pLow == null ||
        aimLow == null ||
        aimHigh == null ||
        fLow == null ||
        fHigh == null) {
      return null;
    }
    return MealTargets(
      proteinLowG: pLow,
      proteinAimLowG: aimLow,
      proteinAimHighG: aimHigh,
      fatLowG: fLow,
      fatHighG: fHigh,
      meals: switch (json['meals']) {
        final int n when n >= 1 && n <= 8 => n,
        _ => null,
      },
    );
  }
}

/// Whether a diet.avoid answer says anything, as guides.js's `said`.
bool avoidSays(String? answer) =>
    answer != null &&
    !RegExp(
      r'^(|no|none|nothing|n/a)[.!]?$',
      caseSensitive: false,
    ).hasMatch(answer.trim());

/// Whether [name] holds [term] as a whole word, or its plural.
bool holdsTerm(String name, String term) {
  final String t = term.trim().toLowerCase();
  final List<String> forms = <String>[
    t,
    if (t.endsWith('s')) t.substring(0, t.length - 1),
    if (t.endsWith('es')) t.substring(0, t.length - 2),
  ].where((String f) => f.length >= 3).toList();
  return forms.any(
    (String f) => RegExp(
      '\\b${RegExp.escape(f)}(e?s)?\\b',
      caseSensitive: false,
    ).hasMatch(name),
  );
}

/// A refusal of a plan: its code and the coach's hint.
typedef PlanRefusal = (String code, String hint);

String _day(DateTime d) => dayKey(d);
String _n(double v) => v.round().toString();

/// The first check [plan] fails as of [now], or null. [avoidAnswered]: the
/// intake's diet.avoid says something.
PlanRefusal? mealPlanRefusal(
  MealPlan plan,
  DateTime now, {
  required MealTargets targets,
  required bool avoidAnswered,
}) {
  final DateTime today = startOfDay(now);
  final DateTime monday = addDays(today, -(today.weekday - 1));
  final DateTime start = plan.weekStart;
  if (start != monday && start != addDays(monday, 7)) {
    return (
      'week_start',
      'weekStart is ${_day(monday)} or ${_day(addDays(monday, 7))}',
    );
  }
  final Set<DateTime> seen = <DateTime>{};
  for (final PlanDay d in plan.days) {
    final int offset = daysBetween(start, d.day);
    if (offset < 0 || offset > 6) {
      return ('day', '${_day(d.day)} is not in the week of ${_day(start)}');
    }
    if (d.day.isBefore(today)) return ('past', '${_day(d.day)} has passed');
    if (!seen.add(d.day)) return ('same_day', '${_day(d.day)} is given twice');
  }

  // A cooked meal by day and name, and how often it is eaten.
  final Map<(DateTime, String), PlannedMeal> cooked =
      <(DateTime, String), PlannedMeal>{
        for (final PlanDay d in plan.days)
          for (final PlannedMeal m in d.meals)
            if (m.cooked) (d.day, sameName(m.name)): m,
      };
  final Map<(DateTime, String), int> eaten = <(DateTime, String), int>{
    for (final (DateTime, String) k in cooked.keys) k: 1,
  };
  for (final PlanDay d in plan.days) {
    for (final PlannedMeal m in d.meals) {
      final DateTime? from = m.leftover;
      if (from == null) continue;
      final (DateTime, String) key = (from, sameName(m.name));
      if (from.isAfter(d.day) || !cooked.containsKey(key)) {
        return (
          'leftover',
          '${m.name} on ${_day(d.day)} is eaten from ${_day(from)}, which '
              'cooks no meal of that name',
        );
      }
      eaten[key] = eaten[key]! + 1;
      if (eaten[key]! > cooked[key]!.servings!) {
        return (
          'leftover',
          '${m.name} from ${_day(from)} makes ${cooked[key]!.servings} '
              'servings and is eaten ${eaten[key]} times',
        );
      }
    }
  }

  for (final PlanDay d in plan.days) {
    for (final PlannedMeal m in d.meals) {
      final MealFigures? per = m.per;
      if (per != null && !per.holdsTogether) {
        return (
          'energy',
          '${m.name}: the macros add up to ${_n(per.fromMacros)} kcal a '
              'serving, not ${_n(per.kcal)}',
        );
      }
    }
  }

  if (avoidAnswered && plan.avoid.isEmpty) {
    return (
      'avoid_list',
      'their intake names foods they avoid: give them as avoid terms',
    );
  }
  for (final PlanDay d in plan.days) {
    for (final PlannedMeal m in d.meals) {
      for (final String name in <String>[
        m.name,
        for (final Ingredient i in m.ingredients) i.name,
      ]) {
        for (final String term in plan.avoid) {
          if (holdsTerm(name, term)) {
            return ('avoid', '$name on ${_day(d.day)} holds "$term"');
          }
        }
      }
    }
  }

  for (final PlanDay d in plan.days) {
    if (d.offTarget != null) continue;
    final String day = _day(d.day);
    final int? meals = targets.meals;
    if (meals != null && d.meals.length != meals) {
      return (
        'meals',
        '$day has ${d.meals.length} meals and they eat $meals a day; give '
            'offTarget when that is meant',
      );
    }
    final MealFigures total = plan.totalOf(d);
    final int target = plan.targetOf(d);
    if ((total.kcal - target).abs() > target * 0.1) {
      return (
        'kcal',
        '$day comes to ${_n(total.kcal)} kcal against $target (within '
            '${(target * 0.1).round()})',
      );
    }
    if (total.proteinG < targets.proteinMin ||
        total.proteinG > targets.proteinMax) {
      return (
        'protein',
        '$day has ${_n(total.proteinG)} g of protein; it needs '
            '${targets.proteinMin} to ${targets.proteinMax}',
      );
    }
    if (total.fatG < targets.fatMin || total.fatG > targets.fatMax) {
      return (
        'fat',
        '$day has ${_n(total.fatG)} g of fat; it needs ${targets.fatMin} to '
            '${targets.fatMax}',
      );
    }
  }
  return null;
}
