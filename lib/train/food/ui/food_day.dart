// What the Food page works out: a day's figures and what each rests on, a
// nutrient over a run of days, the edits it makes, and its words for a
// figure. Pure.

import 'package:intl/intl.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';

/// How a figure resting on an estimate starts, on screen.
const String estimateMark = '~';

/// A reference intake as its table prints it: "14.8 mg", never rounded.
String referenceWords(Nutrient n, double v) => '${formatAmount(v)} ${n.unit}';

/// [v] in [n]'s own unit: "1,840 kcal", "0.35 mg"; whole from 10 up, as a
/// label prints it. An amount too small for the places shown reads "<0.1 mg",
/// since 0 would say there was none.
String figureWords(Nutrient n, double v, {bool est = false}) =>
    '${figureNumber(n, v, est: est)} ${n.unit}';

String figureNumber(Nutrient n, double v, {bool est = false}) {
  final double least = switch (n.places) {
    0 => 1,
    1 => 0.1,
    _ => 0.01,
  };
  final NumberFormat format = NumberFormat.decimalPattern(formatLocale)
    ..maximumFractionDigits = v >= 10 ? 0 : n.places;
  if (v > 0 && v < least / 2) {
    return '<${format.format(least)}';
  }
  return '${est ? estimateMark : ''}${format.format(v)}';
}

/// [words] for a screen reader.
String spokenFigure(String words) =>
    words.replaceAll(estimateMark, 'about ').replaceAll('<', 'under ');

/// "~420 kcal · 31 g protein", with what there is of caffeine and alcohol;
/// empty when none is known. [sugar] gives the sugar in place of the protein.
String mealFigures(Nutrients n, {required bool est, bool sugar = false}) {
  String? said(Nutrient of, String word, {double least = 1}) => switch (n[of]) {
    final double v when v >= least => '${figureWords(of, v, est: est)} $word',
    _ => null,
  };
  final List<String> words = <String>[
    if (n.kcal case final double v) figureWords(Nutrient.kcal, v, est: est),
    ?sugar
        ? said(Nutrient.sugarG, 'sugar')
        : said(Nutrient.proteinG, 'protein'),
    ?said(Nutrient.caffeineMg, 'caffeine'),
    ?said(Nutrient.alcoholG, 'alcohol'),
  ];
  return words.isNotEmpty
      ? words.join(' · ')
      : said(Nutrient.proteinG, 'protein', least: 0) ?? '';
}

/// One day of the food log.
class FoodDay {
  FoodDay._(this.day, this.meals)
    : totals = dayTotals(meals, day),
      _est = <Nutrient>{
        for (final LoggedMeal m in meals)
          for (final MealItem i in m.entry.items)
            if (i.est) ...i.nutrients.values.keys,
      };

  factory FoodDay.of(Iterable<LoggedMeal> log, DateTime day) =>
      FoodDay._(day, mealsOn(log, day));

  final DateTime day;

  /// By the time given, those without one last.
  final List<LoggedMeal> meals;
  final NutrientTotals totals;
  final Set<Nutrient> _est;

  /// Whether any of the day's [n] is an estimate.
  bool est(Nutrient n) => _est.contains(n);
  bool get anyEst => _est.isNotEmpty;
}

/// A nutrient over the days up to today, a place a day.
class FoodTrend {
  const FoodTrend({
    required this.nutrient,
    required this.from,
    required this.values,
    required this.shares,
    required this.logged,
  });

  factory FoodTrend.of(
    Iterable<LoggedMeal> log,
    Nutrient n, {
    required int days,
    required DateTime today,
  }) {
    final DateTime from = addDays(today, 1 - days);
    final Map<DateTime, List<LoggedMeal>> byDay =
        <DateTime, List<LoggedMeal>>{};
    for (final LoggedMeal m in log) {
      (byDay[startOfDay(m.entry.day)] ??= <LoggedMeal>[]).add(m);
    }
    final List<double?> values = <double?>[];
    final List<double> shares = <double>[];
    final List<bool> logged = <bool>[];
    for (int i = 0; i < days; i++) {
      final DateTime day = addDays(from, i);
      final List<LoggedMeal>? meals = byDay[day];
      final NutrientTotals? t = meals == null ? null : dayTotals(meals, day);
      logged.add(meals != null);
      values.add(t?[n]);
      shares.add(t?.shareOf(n) ?? 0);
    }
    return FoodTrend(
      nutrient: n,
      from: from,
      values: values,
      shares: shares,
      logged: logged,
    );
  }

  final Nutrient nutrient;
  final DateTime from;

  /// Null on a day with no meal logged, and on one whose meals do not say.
  final List<double?> values;

  /// How much of the day each value is known for, 0 to 1.
  final List<double> shares;
  final List<bool> logged;

  int get length => values.length;
  DateTime dayAt(int i) => addDays(from, i);

  int get loggedDays => logged.where((bool l) => l).length;

  /// The logged days that give a figure: what [average] is over.
  int get knownDays => values.whereType<double>().length;

  double? get average {
    final List<double> there = values.whereType<double>().toList();
    return there.isEmpty
        ? null
        : there.reduce((double a, double b) => a + b) / there.length;
  }

  /// What [average] rests on.
  String get basis {
    final String days =
        '${formatCount(loggedDays)} '
        '${pluralWord(loggedDays, one: 'day', other: 'days')}';
    if (loggedDays == 0) return 'No meals logged in these days';
    if (knownDays == 0) return '$days logged, none with a figure for this';
    if (knownDays == loggedDays) return 'Average over $days with a meal logged';
    return 'Average over ${formatCount(knownDays)} of the $days with a meal '
        'logged; the rest give no figure for this';
  }
}

/// Every nutrient [log] gives a figure for.
Set<Nutrient> nutrientsIn(Iterable<LoggedMeal> log) => <Nutrient>{
  for (final LoggedMeal m in log)
    for (final MealItem i in m.entry.items) ...i.nutrients.values.keys,
};

/// [now] with the item at [index] at another amount, or taken out when [to]
/// is null; null when the meal no longer has [was] there.
MealEntry? withAmountAt(MealEntry now, int index, MealItem was, double? to) {
  if (index >= now.items.length) return null;
  final MealItem item = now.items[index];
  if (item.name != was.name ||
      item.amount != was.amount ||
      item.unit != was.unit) {
    return null;
  }
  return now.withItem(index, to == null ? null : item.withAmount(to));
}

/// Why an item cannot be [to] of its unit, as a message; null when it can.
String? amountTrouble(MealItem item, double to) {
  if (to <= 0 || to > maxFoodAmount) {
    return 'An amount is more than 0 and at most '
        '${formatCount(maxFoodAmount)}.';
  }
  final Nutrients n = item.withAmount(to).nutrients;
  return n.values.entries.any(
        (MapEntry<Nutrient, double> e) => e.value > e.key.most,
      )
      ? 'That is more than one meal can hold.'
      : null;
}

/// Why [per100] cannot be a food's figures, as a message; null when they
/// can. [checkNutrients] decides, as it does for the coach's `save_food`.
String? foodTrouble(Nutrients per100, FoodUnit unit) {
  if (per100.isEmpty) return 'Give at least one figure.';
  final String? refused = checkNutrients(per100, weight: 100);
  if (refused == null) return null;
  double of(Nutrient n) => per100[n] ?? 0;
  final String hundred = '100 ${unit.name}';
  if (refused == 'energy') {
    return 'Protein, carbohydrate and fat add up to '
        '${figureWords(Nutrient.kcal, per100.macroKcal!)} per $hundred, not '
        '${figureWords(Nutrient.kcal, per100.kcal!)}. Check the label again.';
  }
  if (of(Nutrient.kcal) > 900) {
    return 'Nothing has more than 900 kcal per $hundred. Is that the kJ '
        'figure?';
  }
  for (final (Nutrient part, Nutrient whole) in const <(Nutrient, Nutrient)>[
    (Nutrient.sugarG, Nutrient.carbG),
    (Nutrient.satFatG, Nutrient.fatG),
  ]) {
    if (per100[whole] != null && of(part) > of(whole) + 0.5) {
      return '${part.label} can’t be more than '
          '${whole.label.toLowerCase()}.';
    }
  }
  for (final MapEntry<Nutrient, double> e in per100.values.entries) {
    if (e.key.unit == 'g' ? e.value > 100 : e.value > e.key.most) {
      return '${e.key.label} can’t be ${formatAmount(e.value)} ${e.key.unit} '
          'per $hundred.';
    }
  }
  return 'These add up to more than $hundred in $hundred.';
}
