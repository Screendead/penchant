// A week of planned meals (docs/fitness/coach-kitchen.md): the coach's
// set_meal_plan, kept as the sealed content of one `mealPlans` document. The
// readers here serve both the action and the stored plan; this file is the
// only guard of what is inside.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';

enum MealSlot {
  breakfast,
  lunch,
  dinner,
  snack;

  static MealSlot? read(Object? value) =>
      values.where((MealSlot s) => s.name == value).firstOrNull;
}

enum IngredientUnit {
  g,
  ml,
  item,
  tsp,
  tbsp;

  static IngredientUnit? read(Object? value) =>
      values.where((IngredientUnit u) => u.name == value).firstOrNull;
}

/// The plan's bounds, as the server's.
abstract final class PlanBounds {
  static const int minKcal = 1200;
  static const int maxKcal = 6000;
  static const int why = 400;
  static const int offTarget = 200;
  static const int maxAvoid = 20;
  static const int avoidMin = 2;
  static const int avoidMax = 40;
  static const int maxDays = 7;
  static const int maxMeals = 8;
  static const int maxServings = 12;
  static const int maxMinutes = 240;
  static const int maxIngredients = 15;
  static const double maxIngredientAmount = 5000;
  static const int minSteps = 3;
  static const int maxSteps = 6;
  static const int step = 200;
  static const int maxPrices = 60;
  static const double maxPrice = 500;
}

final RegExp _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
final RegExp _control = RegExp(r'[\u0000-\u001F\u007F\u0080-\u009F]');

String? _text(Object? v, int max, {int min = 1}) {
  if (v is! String) return null;
  final String t = v.trim();
  if (t.length < min || t.length > max || _control.hasMatch(t)) return null;
  return t;
}

/// The figures of one serving.
class MealFigures {
  const MealFigures({
    required this.kcal,
    required this.proteinG,
    required this.carbG,
    required this.fatG,
    required this.fibreG,
  });

  static const MealFigures zero = MealFigures(
    kcal: 0,
    proteinG: 0,
    carbG: 0,
    fatG: 0,
    fibreG: 0,
  );

  final double kcal;
  final double proteinG;
  final double carbG;
  final double fatG;
  final double fibreG;

  static const Map<String, double> _max = <String, double>{
    'kcal': 2500,
    'proteinG': 300,
    'carbG': 500,
    'fatG': 300,
    'fibreG': 100,
  };

  MealFigures operator +(MealFigures o) => MealFigures(
    kcal: kcal + o.kcal,
    proteinG: proteinG + o.proteinG,
    carbG: carbG + o.carbG,
    fatG: fatG + o.fatG,
    fibreG: fibreG + o.fibreG,
  );

  /// What the macros make: 4 x protein + 4 x carbohydrate + 9 x fat + 2 x
  /// fibre.
  double get fromMacros => 4 * proteinG + 4 * carbG + 9 * fatG + 2 * fibreG;

  /// Whether kcal is within 25 % of [fromMacros] or 30 kcal of it, the food
  /// check's rule.
  bool get holdsTogether {
    final double diff = (kcal - fromMacros).abs();
    return diff <= 30 || diff <= 0.25 * fromMacros;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'kcal': kcal,
    'proteinG': proteinG,
    'carbG': carbG,
    'fatG': fatG,
    'fibreG': fibreG,
  };

  /// All five, each a number from 0 to its bound, or null.
  static MealFigures? read(Object? json) {
    if (json is! Map) return null;
    final Map<String, double> v = <String, double>{};
    for (final MapEntry<String, double> e in _max.entries) {
      final Object? n = json[e.key];
      if (n is! num || !n.isFinite || n < 0 || n > e.value) return null;
      v[e.key] = n.toDouble();
    }
    if (json.keys.any((Object? k) => !_max.containsKey(k))) return null;
    return MealFigures(
      kcal: v['kcal']!,
      proteinG: v['proteinG']!,
      carbG: v['carbG']!,
      fatG: v['fatG']!,
      fibreG: v['fibreG']!,
    );
  }
}

class Ingredient {
  const Ingredient({
    required this.name,
    required this.amount,
    required this.unit,
  });

  final String name;
  final double amount;
  final IngredientUnit unit;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'amount': amount,
    'unit': unit.name,
  };

  static Ingredient? read(Object? json) {
    if (json is! Map) return null;
    final String? name = kitchenName(json['name']);
    final double? amount = kitchenAmount(
      json['amount'],
      max: PlanBounds.maxIngredientAmount,
    );
    final IngredientUnit? unit = IngredientUnit.read(json['unit']);
    if (name == null || amount == null || unit == null) return null;
    if (json.keys.any(
      (Object? k) => !<String>{'name', 'amount', 'unit'}.contains(k),
    )) {
      return null;
    }
    return Ingredient(name: name, amount: amount, unit: unit);
  }
}

/// The coach's estimate of what buying [name] for the week costs: whole
/// packs at a supermarket's usual price, once however many meals use it.
class PlanPrice {
  const PlanPrice({required this.name, required this.price});

  /// As an ingredient of the plan names it.
  final String name;

  /// In the plan's currency.
  final double price;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'price': price,
  };

  static PlanPrice? read(Object? json) {
    if (json is! Map) return null;
    final String? name = kitchenName(json['name']);
    final Object? price = json['price'];
    if (name == null ||
        price is! num ||
        !price.isFinite ||
        price < 0 ||
        price > PlanBounds.maxPrice ||
        json.keys.any((Object? k) => !<String>{'name', 'price'}.contains(k))) {
      return null;
    }
    return PlanPrice(name: name, price: price.toDouble());
  }
}

/// A meal on a day: cooked, with its recipe, or eaten from one cooked on
/// [leftover], an earlier day of the plan (or the same).
class PlannedMeal {
  const PlannedMeal({
    required this.slot,
    required this.name,
    this.time,
    this.servings,
    this.per,
    this.minutes,
    this.ingredients = const <Ingredient>[],
    this.steps = const <String>[],
    this.leftover,
  });

  final MealSlot slot;

  /// HH:mm.
  final String? time;
  final String name;

  /// What the recipe makes; null for a leftover.
  final int? servings;

  /// One serving's figures; null for a leftover, which takes its source's.
  final MealFigures? per;

  /// Active minutes.
  final int? minutes;
  final List<Ingredient> ingredients;
  final List<String> steps;
  final DateTime? leftover;

  bool get cooked => leftover == null;

  Map<String, Object?> toJson() => <String, Object?>{
    'slot': slot.name,
    'time': ?time,
    'name': name,
    if (leftover case final DateTime d)
      'leftover': dayKey(d)
    else ...<String, Object?>{
      'servings': servings,
      'per': per?.toJson(),
      'minutes': minutes,
      'ingredients': <Object?>[
        for (final Ingredient i in ingredients) i.toJson(),
      ],
      'steps': steps,
    },
  };

  static const Set<String> _cookedKeys = <String>{
    'slot',
    'time',
    'name',
    'servings',
    'per',
    'minutes',
    'ingredients',
    'steps',
  };

  /// The meal [json] describes, every bound kept, or null.
  static PlannedMeal? read(Object? json) {
    if (json is! Map) return null;
    final MealSlot? slot = MealSlot.read(json['slot']);
    final String? name = kitchenName(json['name']);
    final Object? rawTime = json['time'];
    if (slot == null || name == null) return null;
    if (rawTime != null && (rawTime is! String || !_time.hasMatch(rawTime))) {
      return null;
    }
    final String? time = rawTime as String?;
    if (json['leftover'] != null) {
      final DateTime? day = kitchenDay(json['leftover']);
      if (day == null) return null;
      if (json.keys.any(
        (Object? k) =>
            !<String>{'slot', 'time', 'name', 'leftover'}.contains(k),
      )) {
        return null;
      }
      return PlannedMeal(slot: slot, name: name, time: time, leftover: day);
    }
    if (json.keys.any((Object? k) => !_cookedKeys.contains(k))) return null;
    final Object? servings = json['servings'];
    final Object? minutes = json['minutes'];
    final MealFigures? per = MealFigures.read(json['per']);
    final Object? rawIngredients = json['ingredients'];
    final Object? rawSteps = json['steps'];
    if (servings is! int ||
        servings < 1 ||
        servings > PlanBounds.maxServings ||
        minutes is! int ||
        minutes < 0 ||
        minutes > PlanBounds.maxMinutes ||
        per == null ||
        rawIngredients is! List ||
        rawIngredients.isEmpty ||
        rawIngredients.length > PlanBounds.maxIngredients ||
        rawSteps is! List ||
        rawSteps.length < PlanBounds.minSteps ||
        rawSteps.length > PlanBounds.maxSteps) {
      return null;
    }
    final List<Ingredient> ingredients = <Ingredient>[];
    for (final Object? raw in rawIngredients) {
      final Ingredient? i = Ingredient.read(raw);
      if (i == null) return null;
      ingredients.add(i);
    }
    final List<String> steps = <String>[];
    for (final Object? raw in rawSteps) {
      final String? s = _text(raw, PlanBounds.step);
      if (s == null) return null;
      steps.add(s);
    }
    return PlannedMeal(
      slot: slot,
      name: name,
      time: time,
      servings: servings,
      per: per,
      minutes: minutes,
      ingredients: ingredients,
      steps: steps,
    );
  }
}

class PlanDay {
  const PlanDay({
    required this.day,
    required this.meals,
    this.kcal,
    this.offTarget,
  });

  /// A local midnight.
  final DateTime day;

  /// The day's own energy target, else the plan's.
  final int? kcal;

  /// Why the day is not held to the targets.
  final String? offTarget;
  final List<PlannedMeal> meals;

  Map<String, Object?> toJson() => <String, Object?>{
    'day': dayKey(day),
    'kcal': ?kcal,
    'offTarget': ?offTarget,
    'meals': <Object?>[for (final PlannedMeal m in meals) m.toJson()],
  };

  static PlanDay? read(Object? json) {
    if (json is! Map) return null;
    final DateTime? day = kitchenDay(json['day']);
    final Object? kcal = json['kcal'];
    final Object? off = json['offTarget'];
    final Object? rawMeals = json['meals'];
    if (day == null ||
        (kcal != null && !_kcalReads(kcal)) ||
        (off != null && _text(off, PlanBounds.offTarget) == null) ||
        rawMeals is! List ||
        rawMeals.isEmpty ||
        rawMeals.length > PlanBounds.maxMeals ||
        json.keys.any(
          (Object? k) =>
              !<String>{'day', 'kcal', 'offTarget', 'meals'}.contains(k),
        )) {
      return null;
    }
    final List<PlannedMeal> meals = <PlannedMeal>[];
    for (final Object? raw in rawMeals) {
      final PlannedMeal? m = PlannedMeal.read(raw);
      if (m == null) return null;
      meals.add(m);
    }
    return PlanDay(
      day: day,
      kcal: kcal as int?,
      offTarget: off == null ? null : _text(off, PlanBounds.offTarget),
      meals: meals,
    );
  }
}

bool _kcalReads(Object? v) =>
    v is int && v >= PlanBounds.minKcal && v <= PlanBounds.maxKcal;

class MealPlan {
  const MealPlan({
    required this.weekStart,
    required this.kcal,
    required this.days,
    required this.at,
    this.why,
    this.avoid = const <String>[],
    this.prices = const <PlanPrice>[],
    this.currency,
  });

  /// The Monday, a local midnight.
  final DateTime weekStart;

  /// The day's energy target the plan was built to.
  final int kcal;
  final String? why;

  /// The coach's terms for what the person avoids, checked against every
  /// name.
  final List<String> avoid;

  /// In day order.
  final List<PlanDay> days;

  /// When it was last set, the device clock.
  final DateTime at;

  /// What the coach estimates buying each thing costs, in [currency].
  final List<PlanPrice> prices;

  /// The currency of [prices], an ISO 4217 code: the request's when the plan
  /// was set. Null when there are none.
  final String? currency;

  /// The estimate for [name], or null.
  double? priceOf(String name) {
    final String key = sameName(name);
    return prices
        .where((PlanPrice p) => sameName(p.name) == key)
        .firstOrNull
        ?.price;
  }

  /// The week's estimated cost: every price added up; null with none.
  double? get estimatedCost => prices.isEmpty
      ? null
      : prices.fold<double>(0, (double s, PlanPrice p) => s + p.price);

  PlanDay? dayOf(DateTime day) =>
      days.where((PlanDay d) => d.day == startOfDay(day)).firstOrNull;

  /// The cooked meal [m] is, or is eaten from.
  PlannedMeal? cookedOf(PlannedMeal m) {
    final DateTime? from = m.leftover;
    if (from == null) return m;
    return dayOf(from)?.meals
        .where(
          (PlannedMeal c) => c.cooked && sameName(c.name) == sameName(m.name),
        )
        .firstOrNull;
  }

  /// One serving's figures of [m], a leftover's from its source.
  MealFigures? figuresOf(PlannedMeal m) => cookedOf(m)?.per;

  /// A serving of each of [d]'s meals.
  MealFigures totalOf(PlanDay d) => d.meals.fold(
    MealFigures.zero,
    (MealFigures sum, PlannedMeal m) =>
        sum + (figuresOf(m) ?? MealFigures.zero),
  );

  int targetOf(PlanDay d) => d.kcal ?? kcal;

  /// This plan's days from [today] on, and before it [stored]'s, if it is a
  /// plan of the same week: set_meal_plan never changes a past day.
  MealPlan over(MealPlan? stored, DateTime today) {
    final DateTime t = startOfDay(today);
    final List<PlanDay> kept = <PlanDay>[
      if (stored != null && stored.weekStart == weekStart)
        ...stored.days.where((PlanDay d) => d.day.isBefore(t)),
    ];
    return MealPlan(
      weekStart: weekStart,
      kcal: kcal,
      why: why,
      avoid: avoid,
      days: <PlanDay>[...kept, ...days.where((PlanDay d) => !d.day.isBefore(t))]
        ..sort((PlanDay a, PlanDay b) => a.day.compareTo(b.day)),
      at: at,
      prices: prices,
      currency: currency,
    );
  }

  /// This plan with its prices in [code], as the request named it.
  MealPlan inCurrency(String? code) => MealPlan(
    weekStart: weekStart,
    kcal: kcal,
    why: why,
    avoid: avoid,
    days: days,
    at: at,
    prices: prices,
    currency: prices.isEmpty ? null : code,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'weekStart': dayKey(weekStart),
    'kcal': kcal,
    'why': ?why,
    if (avoid.isNotEmpty) 'avoid': avoid,
    'days': <Object?>[for (final PlanDay d in days) d.toJson()],
    if (prices.isNotEmpty)
      'prices': <Object?>[for (final PlanPrice p in prices) p.toJson()],
    'currency': ?currency,
    'at': at.millisecondsSinceEpoch,
  };

  /// The plan as stored, or null. A stored plan was checked when it was set,
  /// so any part out of bounds makes the whole unreadable.
  static MealPlan? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? at = json['at'];
    if (at is! int) return null;
    final Object? currency = json['currency'];
    if (currency != null &&
        (currency is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(currency))) {
      return null;
    }
    return read(
      json,
      DateTime.fromMillisecondsSinceEpoch(at),
    )?.inCurrency(currency as String?);
  }

  /// The plan [json] describes as an action or a stored plan, stamped [at],
  /// or null when any field is out of its bounds.
  static MealPlan? read(Map<Object?, Object?> json, DateTime at) {
    final DateTime? weekStart = kitchenDay(json['weekStart']);
    final Object? kcal = json['kcal'];
    final Object? why = json['why'];
    final Object? rawAvoid = json['avoid'];
    final Object? rawDays = json['days'];
    final Object? rawPrices = json['prices'];
    if (weekStart == null ||
        !_kcalReads(kcal) ||
        (why != null && _text(why, PlanBounds.why) == null) ||
        rawDays is! List ||
        rawDays.isEmpty ||
        rawDays.length > PlanBounds.maxDays) {
      return null;
    }
    final List<String> avoid = <String>[];
    if (rawAvoid != null) {
      if (rawAvoid is! List ||
          rawAvoid.isEmpty ||
          rawAvoid.length > PlanBounds.maxAvoid) {
        return null;
      }
      for (final Object? raw in rawAvoid) {
        final String? t = _text(
          raw,
          PlanBounds.avoidMax,
          min: PlanBounds.avoidMin,
        );
        if (t == null) return null;
        avoid.add(t);
      }
    }
    final List<PlanDay> days = <PlanDay>[];
    for (final Object? raw in rawDays) {
      final PlanDay? d = PlanDay.read(raw);
      if (d == null) return null;
      days.add(d);
    }
    final List<PlanPrice> prices = <PlanPrice>[];
    if (rawPrices != null) {
      if (rawPrices is! List ||
          rawPrices.isEmpty ||
          rawPrices.length > PlanBounds.maxPrices) {
        return null;
      }
      for (final Object? raw in rawPrices) {
        final PlanPrice? p = PlanPrice.read(raw);
        if (p == null) return null;
        prices.add(p);
      }
    }
    return MealPlan(
      weekStart: weekStart,
      kcal: kcal! as int,
      why: why == null ? null : _text(why, PlanBounds.why),
      avoid: avoid,
      days: days,
      at: at,
      prices: prices,
    );
  }
}

/// A plan as stored: its document and what it holds.
class LoggedMealPlan {
  const LoggedMealPlan(
    this.plan, {
    required this.id,
    required this.createdAt,
    this.storedTicks,
  });

  final MealPlan plan;
  final String id;

  /// The document's `ticks` as stored, whichever plan they were for.
  final ShoppingTicks? storedTicks;

  /// The shopping list's ticks for this plan: none once a later plan
  /// replaced the one they were for.
  ShoppingTicks get ticks => ShoppingTicks.of(storedTicks, plan.at);

  /// The plaintext time: its Monday's local midnight.
  final DateTime createdAt;

  DateTime get weekStart => plan.weekStart;
}

/// One plan a week from [all]: where two documents hold a week, the later
/// set. Oldest week first.
List<LoggedMealPlan> planByWeek(Iterable<LoggedMealPlan> all) {
  final Map<DateTime, LoggedMealPlan> byWeek = <DateTime, LoggedMealPlan>{};
  for (final LoggedMealPlan p in all) {
    final LoggedMealPlan? had = byWeek[p.weekStart];
    if (had == null || p.plan.at.isAfter(had.plan.at)) byWeek[p.weekStart] = p;
  }
  return byWeek.values.toList()..sort(
    (LoggedMealPlan a, LoggedMealPlan b) => a.weekStart.compareTo(b.weekStart),
  );
}
