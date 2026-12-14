// A meal in the food log (docs/fitness/coach-food-photos.md, "The food
// log"): the sealed content of one `meals` document, the items a tool call
// names, and a day's totals. Pure.

import 'dart:convert';

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/nutrients.dart';

const int maxMealItems = 12;
const int maxMealText = 300;

/// The most a meal's JSON may be: Sealer.sealFile's 16 KiB bucket less its
/// length prefix.
const int maxMealBytes = 16384 - 4;

/// "HH:mm", local.
final RegExp mealTimePattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// One thing eaten, with what that amount held. Editing a food later never
/// changes it.
class MealItem {
  const MealItem({
    required this.name,
    required this.amount,
    required this.unit,
    required this.est,
    required this.nutrients,
    this.saved = false,
    this.counts,
    this.guess = false,
  });

  final String name;

  /// It came from the saved food called [name].
  final bool saved;
  final double amount;
  final AmountUnit unit;

  /// Its figures are an estimate, not a label's.
  final bool est;

  /// For the whole [amount].
  final Nutrients nutrients;

  /// The entries it counts as; null when its food was never asked about.
  final List<ItemCount>? counts;

  /// Only what the habit usually goes with: nobody has said so.
  final bool guess;

  /// The same item at another amount of the same unit, its counts as they
  /// were.
  MealItem withAmount(double to) => MealItem(
    name: name,
    saved: saved,
    amount: to,
    unit: unit,
    est: est,
    nutrients: nutrients.scaled(to / amount),
    counts: counts,
    guess: guess,
  );

  MealItem counting(List<ItemCount>? counts, {bool guess = false}) => MealItem(
    name: name,
    saved: saved,
    amount: amount,
    unit: unit,
    est: est,
    nutrients: nutrients,
    counts: counts,
    guess: guess,
  );

  /// "45 g Skyr".
  String get words => '${amountWords(amount, unit)} $name';

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    if (saved) 'food': true,
    'amount': numberOut(amount),
    'unit': unit.name,
    'est': est,
    'nutrients': nutrients.toJson(),
    if (counts case final List<ItemCount> c)
      'counts': <Object?>[for (final ItemCount x in c) x.toJson()],
    if (guess) 'guess': true,
  };

  static MealItem? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? name = textIn(m['name'], maxFoodName);
    final double? amount = amountIn(m['amount'], maxFoodAmount);
    final AmountUnit? unit = byName(AmountUnit.values, m['unit']);
    if (name == null || amount == null || unit == null) return null;
    return MealItem(
      name: name,
      saved: m['food'] == true,
      amount: amount,
      unit: unit,
      est: m['est'] != false,
      nutrients: Nutrients.fromJson(m['nutrients']),
      counts: m['counts'] is List
          ? listOf<ItemCount>(
              m['counts'],
              ItemCount.fromJson,
              max: maxItemCounts,
            )
          : null,
      guess: m['guess'] == true,
    );
  }
}

/// How a meal was logged when the person did not tell the coach: a [tap] in
/// the tracker, or a [food] picked from the Log button.
enum MealVia { tap, food }

class MealEntry {
  const MealEntry({
    required this.day,
    required this.text,
    required this.items,
    required this.at,
    this.time,
    this.via,
  });

  final DateTime day;

  /// "HH:mm", local.
  final String? time;

  /// What the person said they ate.
  final String text;
  final List<MealItem> items;

  /// When it was logged.
  final DateTime at;

  /// Null when the person told the coach.
  final MealVia? via;

  /// A tap's meal that says it had no food, which nothing shows.
  bool get settled => via == MealVia.tap && items.isEmpty;

  NutrientTotals get totals =>
      NutrientTotals.of(items.map((MealItem i) => i.nutrients));

  /// Whether any of it is an estimate.
  bool get est => items.any((MealItem i) => i.est);

  MealEntry copyWith({
    DateTime? day,
    String? time,
    String? text,
    List<MealItem>? items,
  }) => MealEntry(
    day: day ?? this.day,
    time: time ?? this.time,
    text: text ?? this.text,
    items: items ?? this.items,
    at: at,
    via: via,
  );

  /// With the item at [index] changed to [item], or taken out when null.
  MealEntry withItem(int index, MealItem? item) => copyWith(
    items: <MealItem>[
      for (final (int i, MealItem x) in items.indexed)
        if (i != index) x else ?item,
    ],
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'day': dayOut(day),
    'time': ?time,
    'text': text,
    'items': <Object?>[for (final MealItem i in items) i.toJson()],
    'at': instantOut(at),
    'via': ?via?.name,
  };

  bool get fits => utf8.encode(jsonEncode(toJson())).length <= maxMealBytes;

  static MealEntry? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? day = dayIn(m['day']);
    final String? text = textIn(m['text'], maxMealText);
    final DateTime? at = instantIn(m['at']);
    if (day == null || text == null || at == null) return null;
    final Object? time = m['time'];
    return MealEntry(
      day: day,
      time: time is String && mealTimePattern.hasMatch(time) ? time : null,
      text: text,
      items: listOf<MealItem>(m['items'], MealItem.fromJson, max: maxMealItems),
      at: at,
      via: byName(MealVia.values, m['via']),
    );
  }
}

/// A meal as the log holds it: a `meals` document, or with no [id] one an
/// older build kept in the coach state, which nothing edits.
class LoggedMeal {
  const LoggedMeal(this.entry, {required this.createdAt, this.id});

  final String? id;
  final DateTime createdAt;
  final MealEntry entry;

  bool get editable => id != null;
}

/// A meal told only as words and, at most, two figures: one estimated item
/// when there is a figure, none otherwise.
MealEntry plainMeal({
  required DateTime day,
  required String text,
  required DateTime at,
  String? time,
  int? proteinG,
  int? kcal,
}) => MealEntry(
  day: day,
  time: time,
  text: text,
  at: at,
  items: <MealItem>[
    if (proteinG != null || kcal != null)
      MealItem(
        name: _cut(text, maxFoodName),
        amount: 1,
        unit: AmountUnit.serving,
        est: true,
        nutrients: Nutrients(<Nutrient, double>{
          Nutrient.kcal: ?kcal?.toDouble(),
          Nutrient.proteinG: ?proteinG?.toDouble(),
        }),
      ),
  ],
);

// Never half a surrogate pair.
String _cut(String s, int max) {
  if (s.length <= max) return s;
  final int end = (s.codeUnitAt(max - 1) & 0xFC00) == 0xD800 ? max - 1 : max;
  return s.substring(0, end).trim();
}

/// [meals] eaten on [day], by the time given, those without one last.
List<LoggedMeal> mealsOn(Iterable<LoggedMeal> meals, DateTime day) =>
    <LoggedMeal>[
      for (final LoggedMeal m in meals)
        if (!m.entry.settled && daysBetween(m.entry.day, day) == 0) m,
    ]..sort((LoggedMeal a, LoggedMeal b) {
      final int byTime = (a.entry.time ?? '~').compareTo(b.entry.time ?? '~');
      return byTime != 0 ? byTime : a.createdAt.compareTo(b.createdAt);
    });

/// What was eaten on [day].
NutrientTotals dayTotals(Iterable<LoggedMeal> meals, DateTime day) =>
    NutrientTotals.of(<Nutrients>[
      for (final LoggedMeal m in meals)
        if (daysBetween(m.entry.day, day) == 0)
          for (final MealItem i in m.entry.items) i.nutrients,
    ]);

/// An item as a tool call gives it: an amount of a saved [food], or one that
/// is not saved with the coach's estimate for the whole amount.
class MealItemSpec {
  const MealItemSpec({
    required this.name,
    required this.amount,
    required this.unit,
    this.saved = false,
    this.nutrients,
    this.another = false,
  });

  final String name;
  final bool saved;
  final double amount;
  final AmountUnit unit;

  /// The estimate; null on a saved food, and where the one given did not
  /// read, which [refusal] then says.
  final Nutrients? nutrients;

  /// One more than what is logged already: it is matched to nothing.
  final bool another;

  /// What is wrong with it whatever foods are saved.
  String? get refusal {
    if (saved) return null;
    final Nutrients? n = nutrients;
    if (n == null) return 'nutrients';
    return checkNutrients(
      n,
      weight: unit.measured ? amount : null,
      rounded: true,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    if (saved) 'food': name else 'name': name,
    'amount': numberOut(amount),
    'unit': unit.name,
    if (!saved) 'nutrients': nutrients?.toJson(),
    if (another) 'another': true,
  };

  static MealItemSpec? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final bool saved = m['food'] != null;
    if (saved == (m['name'] != null)) return null;
    final String? name = textIn(saved ? m['food'] : m['name'], maxFoodName);
    final double? amount = amountIn(m['amount'], maxFoodAmount);
    final AmountUnit? unit = byName(AmountUnit.values, m['unit']);
    if (name == null || amount == null || unit == null) return null;
    if (m['another'] != null && m['another'] != true) return null;
    if (saved ? m['nutrients'] != null : m['nutrients'] is! Map) return null;
    return MealItemSpec(
      name: name,
      saved: saved,
      amount: amount,
      unit: unit,
      nutrients: saved ? null : Nutrients.read(m['nutrients']),
      another: m['another'] == true,
    );
  }

  /// The 1 to [max] items of [json]; null when one does not read.
  static List<MealItemSpec>? listIn(Object? json, {int max = maxMealItems}) {
    if (json is! List || json.isEmpty || json.length > max) {
      return null;
    }
    final List<MealItemSpec> out = <MealItemSpec>[];
    for (final Object? i in json) {
      final MealItemSpec? spec = fromJson(i);
      if (spec == null) return null;
      out.add(spec);
    }
    return out;
  }

  /// The item for the log, or why not: `no_food`, or `unit` for a size the
  /// saved food does not have.
  (MealItem?, String?) resolve(List<Food> foods) {
    if (!saved) {
      return (
        MealItem(
          name: name,
          amount: amount,
          unit: unit,
          est: true,
          nutrients: nutrients!,
        ),
        null,
      );
    }
    final Food? food = foodNamed(foods, name);
    if (food == null) return (null, 'no_food');
    final double? of = food.amountOf(amount, unit);
    if (of == null || of > maxFoodAmount) return (null, 'unit');
    return (
      MealItem(
        name: food.name,
        saved: true,
        amount: amount,
        unit: unit,
        est: food.source == FoodSource.estimate,
        nutrients: food.per100.scaled(of / 100),
      ),
      null,
    );
  }
}

/// A cooked batch as a saved food: [items] added up and divided by what the
/// pot made. With [madeG], figures per 100 g, the pack the whole batch and a
/// serving its share of [servings]; with [servings] alone, "per 100" holds
/// one serving (see [Food.weightless]). A nutrient not every item with
/// energy gives is left out, never understated. functions/coach/food.js's
/// `batch` does the same arithmetic.
Food batchFood({
  required String name,
  required List<MealItem> items,
  required double? madeG,
  required int? servings,
  required DateTime at,
  FoodCounts? counts,
}) {
  final NutrientTotals totals = NutrientTotals.of(
    items.map((MealItem i) => i.nutrients),
  );
  final Nutrients whole = Nutrients(<Nutrient, double>{
    for (final MapEntry<Nutrient, double> e in totals.sum.values.entries)
      if (totals.known[e.key] == 1) e.key: e.value,
  });
  return Food(
    name: name,
    unit: FoodUnit.g,
    per100: whole.scaled(madeG != null ? 100 / madeG : 1 / servings!),
    serving: madeG == null
        ? 100
        : servings == null
        ? null
        : figure(madeG / servings),
    pack: madeG ?? 100.0 * servings!,
    source: items.any((MealItem i) => i.est)
        ? FoodSource.estimate
        : FoodSource.label,
    at: at,
    counts: counts,
    batch: FoodBatch(
      items: <BatchItem>[
        for (final MealItem i in items)
          BatchItem(name: i.name, amount: i.amount, unit: i.unit),
      ],
      madeG: madeG,
      servings: servings,
    ),
  );
}
