// Foods the coach has read off a label or estimated
// (docs/fitness/coach-food-photos.md, "Foods"), kept in `coachState.foods`,
// and what an amount of one holds. Pure.

import 'dart:convert';

import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/nutrients.dart';

const int maxFoods = 200;

/// The most the foods may take of the coach state: past it the least
/// recently used go, whatever their number.
const int maxFoodsBytes = 80 * 1024;
const int maxFoodName = 60;
const int maxFoodBrand = 40;

/// The most an amount eaten, a serving or a pack may be.
const double maxFoodAmount = 5000;
const double maxFoodBasis = 2000;

/// `f<n>`: a photo's handle in the album.
final RegExp photoIdPattern = RegExp(r'^f\d{1,6}$');

enum FoodUnit { g, ml }

enum FoodSource { label, estimate }

enum AmountUnit {
  g,
  ml,
  serving,
  pack;

  bool get measured => this == g || this == ml;
}

/// What a cooked batch may hold and make (`save_batch`).
const int maxBatchItems = 30;
const int maxBatchServings = 40;

/// What every estimate in a batch gives, 0 where it has none.
const List<Nutrient> batchKeys = <Nutrient>[
  Nutrient.kcal,
  Nutrient.proteinG,
  Nutrient.carbG,
  Nutrient.fatG,
  Nutrient.fibreG,
];

/// One thing that went into a batch, as the coach gave it.
class BatchItem {
  const BatchItem({
    required this.name,
    required this.amount,
    required this.unit,
  });

  final String name;
  final double amount;
  final AmountUnit unit;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'amount': numberOut(amount),
    'unit': unit.name,
  };

  static BatchItem? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? name = textIn(m['name'], maxFoodName);
    final double? amount = amountIn(m['amount'], maxFoodAmount);
    final AmountUnit? unit = byName(AmountUnit.values, m['unit']);
    return name == null || amount == null || unit == null
        ? null
        : BatchItem(name: name, amount: amount, unit: unit);
  }
}

/// A food the person cooked as a batch: what went in and what it made, its
/// cooked weight in g ([madeG]) or its portions ([servings]) or both.
class FoodBatch {
  const FoodBatch({required this.items, this.madeG, this.servings});

  final List<BatchItem> items;
  final double? madeG;
  final int? servings;

  Map<String, Object?> toJson() => <String, Object?>{
    'items': <Object?>[for (final BatchItem i in items) i.toJson()],
    if (madeG case final double g) 'madeG': numberOut(g),
    'servings': ?servings,
  };

  static FoodBatch? fromJson(Object? json) {
    if (json is! Map) return null;
    final Map<String, Object?> m = mapIn(json);
    final double? madeG = amountIn(m['madeG'], maxFoodAmount);
    final int? servings = intIn(m['servings'], 1, maxBatchServings);
    if (madeG == null && servings == null) return null;
    return FoodBatch(
      items: listOf<BatchItem>(
        m['items'],
        BatchItem.fromJson,
        max: maxBatchItems,
      ),
      madeG: madeG,
      servings: servings,
    );
  }
}

/// A number above 0 to [max].
double? amountIn(Object? v, double max) =>
    v is num && v.isFinite && v > 0 && v <= max ? v.toDouble() : null;

class Food {
  const Food({
    required this.name,
    required this.unit,
    required this.per100,
    required this.source,
    required this.at,
    this.brand,
    this.serving,
    this.pack,
    this.photo,
    this.counts,
    this.batch,
  });

  /// Unique among the saved foods, whatever its case.
  final String name;
  final String? brand;
  final FoodUnit unit;

  /// For 100 of [unit].
  final Nutrients per100;

  /// In [unit].
  final double? serving;
  final double? pack;
  final FoodSource source;
  final DateTime at;

  /// The album id of the photo its figures came from.
  final String? photo;

  /// What it counts as; null until the person has been asked.
  final FoodCounts? counts;

  /// Set on a batch the person cooked (`save_batch`). An older build reads
  /// the food without it, as an estimate or a label.
  final FoodBatch? batch;

  /// A batch saved by its portions alone: [per100] holds one serving, its
  /// [serving] is 100 and its [pack] 100 a serving, and no weight of it is
  /// known, so it takes no g.
  bool get weightless => batch != null && batch!.madeG == null;

  /// [amount] of [as] in [unit]; null when the food has no such size, or is
  /// measured the other way.
  double? amountOf(double amount, AmountUnit as) => switch (as) {
    AmountUnit.g => unit == FoodUnit.g && !weightless ? amount : null,
    AmountUnit.ml => unit == FoodUnit.ml && !weightless ? amount : null,
    AmountUnit.serving => serving == null ? null : amount * serving!,
    AmountUnit.pack => pack == null ? null : amount * pack!,
  };

  /// What [amount] of [as] holds; null as [amountOf].
  Nutrients? nutrientsFor(double amount, AmountUnit as) {
    final double? of = amountOf(amount, as);
    return of == null ? null : per100.scaled(of / 100);
  }

  Food copyWith({
    String? name,
    Nutrients? per100,
    double? serving,
    double? pack,
    FoodSource? source,
    DateTime? at,
    FoodCounts? counts,
  }) => Food(
    name: name ?? this.name,
    brand: brand,
    unit: unit,
    per100: per100 ?? this.per100,
    serving: serving ?? this.serving,
    pack: pack ?? this.pack,
    source: source ?? this.source,
    at: at ?? this.at,
    photo: photo,
    counts: counts ?? this.counts,
    batch: batch,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'brand': ?brand,
    'unit': unit.name,
    'per100': per100.toJson(),
    if (serving case final double s) 'serving': numberOut(s),
    if (pack case final double p) 'pack': numberOut(p),
    'source': source.name,
    'at': instantOut(at),
    'photo': ?photo,
    'counts': ?counts?.toJson(),
    'batch': ?batch?.toJson(),
  };

  static Food? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? name = textIn(m['name'], maxFoodName);
    final FoodUnit? unit = byName(FoodUnit.values, m['unit']);
    final DateTime? at = instantIn(m['at']);
    if (name == null || unit == null || at == null) return null;
    final Object? photo = m['photo'];
    return Food(
      name: name,
      brand: textIn(m['brand'], maxFoodBrand),
      unit: unit,
      per100: Nutrients.fromJson(m['per100']),
      serving: amountIn(m['serving'], maxFoodAmount),
      pack: amountIn(m['pack'], maxFoodAmount),
      source: byName(FoodSource.values, m['source']) ?? FoodSource.estimate,
      at: at,
      photo: photo is String && photoIdPattern.hasMatch(photo) ? photo : null,
      counts: FoodCounts.fromJson(m['counts']),
      batch: FoodBatch.fromJson(m['batch']),
    );
  }
}

/// What goes with one of a habit when nobody says: [amount] of the food
/// called [food].
class Usual {
  const Usual({
    required this.food,
    required this.amount,
    required this.unit,
    required this.at,
  });

  final String food;
  final double amount;
  final AmountUnit unit;

  /// When it was set: an entry made before has none.
  final DateTime at;

  Map<String, Object?> toJson() => <String, Object?>{
    'food': food,
    'amount': numberOut(amount),
    'unit': unit.name,
    'at': instantOut(at),
  };

  static Usual? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? food = textIn(m['food'], maxFoodName);
    final double? amount = amountIn(m['amount'], maxFoodAmount);
    final AmountUnit? unit = byName(AmountUnit.values, m['unit']);
    final DateTime? at = instantIn(m['at']);
    return food == null || amount == null || unit == null || at == null
        ? null
        : Usual(food: food, amount: amount, unit: unit, at: at);
  }
}

bool _same(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// The food of [foods] called [name], ignoring case.
Food? foodNamed(List<Food> foods, String name) =>
    foods.where((Food f) => _same(f.name, name)).firstOrNull;

// The saved foods run from the least to the most recently used.

/// [foods] with [food] saved, in place of one of its name or of [replacing]
/// (a food renamed), the least recently used dropped past the limits.
List<Food> withFood(List<Food> foods, Food food, {String? replacing}) =>
    _fitting(<Food>[
      for (final Food f in foods)
        if (!_same(f.name, food.name) &&
            (replacing == null || !_same(f.name, replacing)))
          f,
      food,
    ]);

List<Food> withoutFood(List<Food> foods, String name) => <Food>[
  for (final Food f in foods)
    if (!_same(f.name, name)) f,
];

/// [foods] with the one called [name] the most recently used.
List<Food> usedFood(List<Food> foods, String name) {
  final Food? used = foodNamed(foods, name);
  return used == null
      ? foods
      : <Food>[
          for (final Food f in foods)
            if (!identical(f, used)) f,
          used,
        ];
}

List<Food> _fitting(List<Food> foods) {
  int room = maxFoodsBytes;
  int from = foods.length;
  while (from > 0 && foods.length - from < maxFoods) {
    room -= utf8.encode(jsonEncode(foods[from - 1].toJson())).length + 1;
    if (room < 0) break;
    from--;
  }
  return from == 0 ? foods : foods.sublist(from);
}

/// [v] as an amount reads: "45", "1.5".
String amountFigure(double v) {
  final double r = (v * 10).round() / 10;
  return r == r.roundToDouble() ? '${r.round()}' : '$r';
}

/// "45 g", "1 serving", "2 packs".
String amountWords(double amount, AmountUnit unit) => switch (unit) {
  AmountUnit.g || AmountUnit.ml => '${amountFigure(amount)} ${unit.name}',
  AmountUnit.serving || AmountUnit.pack =>
    '${amountFigure(amount)} ${unit.name}${amount == 1 ? '' : 's'}',
};
