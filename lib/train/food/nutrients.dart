// What a food or a meal holds (docs/fitness/coach-food-photos.md,
// "Nutrients"): the nutrients the app knows, reading a label's figures,
// scaling them to an amount, adding them up with how much of each total is
// known, and the checks that catch a misread label. Pure.
// functions/coach_talk.js runs the same checks and arithmetic
// (functions/coach_talk_fixture.json, `train3`).

import 'dart:math' as math;

import 'package:tracker/train/coach/read.dart';

enum NutrientGroup {
  /// What a UK or EU label has to print.
  label,
  more,
  vitamin,
  mineral,
}

/// Enum names are the stored keys, so none is ever renamed.
enum Nutrient {
  kcal('Energy', 'kcal', 0, NutrientGroup.label),
  proteinG('Protein', 'g', 1, NutrientGroup.label),
  carbG('Carbohydrate', 'g', 1, NutrientGroup.label),
  sugarG('Sugars', 'g', 1, NutrientGroup.label),
  fatG('Fat', 'g', 1, NutrientGroup.label),
  satFatG('Saturated fat', 'g', 1, NutrientGroup.label),
  monoFatG('Monounsaturated fat', 'g', 1, NutrientGroup.more),
  polyFatG('Polyunsaturated fat', 'g', 1, NutrientGroup.more),
  transFatG('Trans fat', 'g', 1, NutrientGroup.more),
  omega3G('Omega-3', 'g', 2, NutrientGroup.more),
  fibreG('Fibre', 'g', 1, NutrientGroup.label),
  saltG('Salt', 'g', 2, NutrientGroup.label),
  alcoholG('Alcohol', 'g', 1, NutrientGroup.more),
  cholesterolMg('Cholesterol', 'mg', 0, NutrientGroup.more),
  caffeineMg('Caffeine', 'mg', 0, NutrientGroup.more),
  vitAUg('Vitamin A', 'µg', 0, NutrientGroup.vitamin),
  vitCMg('Vitamin C', 'mg', 0, NutrientGroup.vitamin),
  vitDUg('Vitamin D', 'µg', 1, NutrientGroup.vitamin),
  vitEMg('Vitamin E', 'mg', 1, NutrientGroup.vitamin),
  vitKUg('Vitamin K', 'µg', 0, NutrientGroup.vitamin),
  b1Mg('Thiamin (B1)', 'mg', 1, NutrientGroup.vitamin),
  b2Mg('Riboflavin (B2)', 'mg', 1, NutrientGroup.vitamin),
  b3Mg('Niacin (B3)', 'mg', 1, NutrientGroup.vitamin),
  b5Mg('Pantothenic acid (B5)', 'mg', 1, NutrientGroup.vitamin),
  b6Mg('Vitamin B6', 'mg', 1, NutrientGroup.vitamin),
  b7Ug('Biotin (B7)', 'µg', 0, NutrientGroup.vitamin),
  folateUg('Folate', 'µg', 0, NutrientGroup.vitamin),
  b12Ug('Vitamin B12', 'µg', 1, NutrientGroup.vitamin),
  calciumMg('Calcium', 'mg', 0, NutrientGroup.mineral),
  ironMg('Iron', 'mg', 1, NutrientGroup.mineral),
  magnesiumMg('Magnesium', 'mg', 0, NutrientGroup.mineral),
  phosphorusMg('Phosphorus', 'mg', 0, NutrientGroup.mineral),
  potassiumMg('Potassium', 'mg', 0, NutrientGroup.mineral),
  zincMg('Zinc', 'mg', 1, NutrientGroup.mineral),
  copperMg('Copper', 'mg', 2, NutrientGroup.mineral),
  manganeseMg('Manganese', 'mg', 1, NutrientGroup.mineral),
  seleniumUg('Selenium', 'µg', 0, NutrientGroup.mineral),
  iodineUg('Iodine', 'µg', 0, NutrientGroup.mineral),
  chlorideMg('Chloride', 'mg', 0, NutrientGroup.mineral),
  cholineMg('Choline', 'mg', 0, NutrientGroup.vitamin),
  creatineG('Creatine', 'g', 1, NutrientGroup.more);

  const Nutrient(this.label, this.unit, this.places, this.group);

  final String label;
  final String unit;

  /// Decimal places shown.
  final int places;
  final NutrientGroup group;

  static Nutrient? read(Object? key) => byName(values, key);

  /// The 8 a label has to print, in a label's order of reading here.
  static final List<Nutrient> onLabel = <Nutrient>[
    for (final Nutrient n in values)
      if (n.group == NutrientGroup.label) n,
  ];

  /// The most one food or item may hold.
  double get most => switch (unit) {
    'kcal' => 8000,
    'g' => 5000,
    'mg' => 100000,
    _ => 1000000,
  };
}

/// [v] to 5 significant figures, as every computed figure is kept: the same
/// digits as JavaScript's `Number(v.toPrecision(5))`.
double figure(double v) => double.parse(v.toStringAsPrecision(5));

/// [v] as JSON: a whole number without a decimal point.
num numberOut(double v) => v == v.roundToDouble() ? v.round() : v;

/// Amounts of nutrients. One that is absent is not known, never 0.
class Nutrients {
  const Nutrients(this.values);

  final Map<Nutrient, double> values;

  static const Nutrients none = Nutrients(<Nutrient, double>{});

  double? operator [](Nutrient n) => values[n];

  bool get isEmpty => values.isEmpty;

  double? get kcal => values[Nutrient.kcal];
  double? get proteinG => values[Nutrient.proteinG];

  /// Each amount times [by].
  Nutrients scaled(double by) => Nutrients(<Nutrient, double>{
    for (final MapEntry<Nutrient, double> e in values.entries)
      e.key: figure(e.value * by),
  });

  /// With [n] set to [amount], or no longer known when null.
  Nutrients withValue(Nutrient n, double? amount) =>
      Nutrients(<Nutrient, double>{
        for (final Nutrient k in Nutrient.values)
          if (k == n) k: ?amount else if (values[k] case final double v) k: v,
      });

  Nutrients only(Iterable<Nutrient> keep) => Nutrients(<Nutrient, double>{
    for (final Nutrient n in keep)
      if (values[n] case final double v) n: v,
  });

  Map<String, Object?> toJson() => <String, Object?>{
    for (final Nutrient n in Nutrient.values)
      if (values[n] case final double v) n.name: numberOut(v),
  };

  /// A stored map: whatever will not read is not known. Never throws.
  static Nutrients fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    return Nutrients(<Nutrient, double>{
      for (final Nutrient n in Nutrient.values)
        if (_amount(m[n.name]) case final double v) n: v,
    });
  }

  /// The figures of a tool call, or null (the refusal `nutrients`) for an
  /// unknown key, a figure that is not a number of at least 0, none at all,
  /// or salt and sodium, or kcal and kJ, that disagree. A null is a figure
  /// left out.
  static Nutrients? read(Object? json) {
    if (json is! Map) return null;
    final Map<Nutrient, double> out = <Nutrient, double>{};
    double? sodiumMg;
    double? kj;
    for (final MapEntry<String, Object?> e in mapIn(json).entries) {
      if (e.value == null) continue;
      final double? v = _amount(e.value);
      if (v == null) return null;
      if (e.key == 'sodiumMg') {
        sodiumMg = v;
      } else if (e.key == 'kj') {
        kj = v;
      } else if (Nutrient.read(e.key) case final Nutrient n) {
        out[n] = v;
      } else {
        return null;
      }
    }
    if (!_joined(
          out,
          Nutrient.saltG,
          sodiumMg == null ? null : sodiumMg * 2.5 / 1000,
          rounding: 0.05,
        ) ||
        !_joined(
          out,
          Nutrient.kcal,
          kj == null ? null : kj / kjPerKcal,
          rounding: 2,
        )) {
      return null;
    }
    return out.isEmpty ? null : Nutrients(out);
  }

  static double? _amount(Object? v) =>
      v is num && v.isFinite && v >= 0 ? v.toDouble() : null;

  // Both given agree within 5 % of the larger, or within what a label's own
  // rounding explains; the app's own unit is kept.
  static bool _joined(
    Map<Nutrient, double> out,
    Nutrient n,
    double? converted, {
    required double rounding,
  }) {
    if (converted == null) return true;
    final double? given = out[n];
    if (given == null) {
      out[n] = figure(converted);
      return true;
    }
    final double apart = (given - converted).abs();
    return apart <= rounding || apart <= 0.05 * math.max(given, converted);
  }

  /// What the macros add up to, in kcal: 4 a gram of protein and
  /// carbohydrate, 9 of fat, 2 of fibre, 7 of alcohol. Null unless protein,
  /// carbohydrate and fat are all known.
  double? get macroKcal {
    final double? p = values[Nutrient.proteinG];
    final double? c = values[Nutrient.carbG];
    final double? f = values[Nutrient.fatG];
    if (p == null || c == null || f == null) return null;
    return 4 * p +
        4 * c +
        9 * f +
        2 * (values[Nutrient.fibreG] ?? 0) +
        7 * (values[Nutrient.alcoholG] ?? 0);
  }
}

const double kjPerKcal = 4.184;

/// Why [n], the figures for [weight] grams or millilitres (null when the
/// weight is not known), cannot be right, or null: `nutrients`, or `energy`
/// when kcal is not what the macros add up to. [rounded] allows an estimate
/// for a small amount 1 g and 10 kcal of rounding.
String? checkNutrients(Nutrients n, {double? weight, bool rounded = false}) {
  double of(Nutrient k) => n[k] ?? 0;
  if (n.values.entries.any(
    (MapEntry<Nutrient, double> e) => e.value > e.key.most,
  )) {
    return 'nutrients';
  }
  if (weight != null) {
    final double slack = rounded ? 1 : 0;
    if (of(Nutrient.kcal) > 9 * weight + 10 * slack) return 'nutrients';
    if (n.values.entries.any(
      (MapEntry<Nutrient, double> e) =>
          e.key.unit == 'g' && e.value > weight + slack,
    )) {
      return 'nutrients';
    }
    final double all =
        of(Nutrient.proteinG) +
        of(Nutrient.carbG) +
        of(Nutrient.fatG) +
        of(Nutrient.fibreG) +
        of(Nutrient.saltG) +
        of(Nutrient.alcoholG);
    if (all > 1.05 * weight + slack) return 'nutrients';
  }
  for (final (Nutrient part, Nutrient whole) in const <(Nutrient, Nutrient)>[
    (Nutrient.sugarG, Nutrient.carbG),
    (Nutrient.satFatG, Nutrient.fatG),
  ]) {
    final double? p = n[part];
    final double? w = n[whole];
    if (p != null && w != null && p > w + 0.5) return 'nutrients';
  }
  if ((n.kcal, n.macroKcal) case (final double kcal, final double sum)) {
    final double apart = (kcal - sum).abs();
    if (apart > 30 && apart > 0.25 * sum) return 'energy';
  }
  return null;
}

/// A sum of items, and for each nutrient the share of the energy (0 to 1)
/// that came from items giving it: a total with a share under 1 is at least
/// what it says.
class NutrientTotals {
  const NutrientTotals(this.sum, this.known);

  /// An item with no kcal weighs as the average of those that have it, and
  /// all weigh the same when none has any. Amounts are added as kept, then
  /// rounded once.
  factory NutrientTotals.of(Iterable<Nutrients> items) {
    final List<Nutrients> all = items.toList();
    final List<double> given = <double>[for (final Nutrients n in all) ?n.kcal];
    final double mean = given.isEmpty
        ? 0
        : given.reduce((double a, double b) => a + b) / given.length;
    final List<double> weights = <double>[
      for (final Nutrients n in all) mean == 0 ? 1 : n.kcal ?? mean,
    ];
    final double weight = weights.fold(0, (double a, double b) => a + b);
    final Map<Nutrient, double> sum = <Nutrient, double>{};
    final Map<Nutrient, double> known = <Nutrient, double>{};
    for (final Nutrient k in Nutrient.values) {
      double total = 0;
      double share = 0;
      bool any = false;
      for (final (int i, Nutrients n) in all.indexed) {
        final double? v = n[k];
        if (v == null) continue;
        any = true;
        total += v;
        share += weights[i];
      }
      if (!any) continue;
      sum[k] = figure(total);
      known[k] = (share / weight * 100).round() / 100;
    }
    return NutrientTotals(Nutrients(sum), known);
  }

  final Nutrients sum;
  final Map<Nutrient, double> known;

  double? operator [](Nutrient n) => sum[n];

  /// 0 for a nutrient nothing gave.
  double shareOf(Nutrient n) => known[n] ?? 0;

  bool get isEmpty => sum.isEmpty;
}

/// [v] in words for the chat, as whole numbers: "28 kcal", "5 g protein";
/// empty when neither is known.
String energyWords(Nutrients n, {String between = ', '}) => <String>[
  if (n.kcal case final double k) '${k.round()} kcal',
  if (n.proteinG case final double p) '${p.round()} g protein',
].join(between);
