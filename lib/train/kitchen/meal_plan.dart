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
  // A week's breakfast for two makes 14 (household trial, 2026-12-13).
  static const int maxServings = 24;
  static const int maxPortion = 12;
  static const int maxMinutes = 240;
  static const int maxIngredients = 15;
  static const double maxIngredientAmount = 5000;
  static const int minSteps = 3;
  static const int maxSteps = 6;
  static const int step = 200;
  static const int maxPrices = 60;
  static const double maxPrice = 500;

  /// A child's servings of a recipe's serving (train9).
  static const double maxChildServings = 4;
}

/// A child as an action names them (`c1` to `c4`); a stored plan names them
/// by their document's id (MealPlan.rekeyedChildren).
final RegExp _childRef = RegExp(r'^c[1-4]$');

final RegExp _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// The members of a household plan as an action names them; a stored plan
/// names them by uid (MealPlan.rekeyed).
const String youKey = 'you';
const String partnerKey = 'partner';
const List<String> _whoKeys = <String>[youKey, partnerKey];

/// A household plan's servings for one person: 0 (they do not eat it) to
/// 12, in quarters.
double? servingsIn(Object? v) {
  if (v is! num || !v.isFinite || v < 0 || v > PlanBounds.maxPortion) {
    return null;
  }
  return (v * 4 - (v * 4).round()).abs() < 1e-9 ? v.toDouble() : null;
}

/// A uid as a stored plan holds one.
bool _memberKey(Object? v) => v is String && v.isNotEmpty && v.length <= 128;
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

  MealFigures times(double n) => MealFigures(
    kcal: kcal * n,
    proteinG: proteinG * n,
    carbG: carbG * n,
    fatG: fatG * n,
    fibreG: fibreG * n,
  );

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
    this.cooks = const <String>{},
    this.portions = const <String, double>{},
    this.made,
    this.children = const <String, double>{},
    this.childOnly = false,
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

  /// In a household plan, who cooks it, by member: a uid as stored, [youKey]
  /// or [partnerKey] in an action. Empty for a leftover and outside one.
  final Set<String> cooks;

  /// In a household plan, each member's servings, keyed as [cooks].
  final Map<String, double> portions;

  /// In a household plan, when a member marked it cooked.
  final MealMade? made;

  /// Each child's servings of it: by handle (`c1`) in an action, by their
  /// document's id as stored.
  final Map<String, double> children;

  /// Only the children eat it: no meal of the adults', counted in no
  /// adult's day.
  final bool childOnly;

  bool get cooked => leftover == null;

  /// The children's servings, added up.
  double get childServings =>
      children.values.fold(0, (double s, double v) => s + v);

  PlannedMeal copyWith({
    Set<String>? cooks,
    Map<String, double>? portions,
    MealMade? Function()? made,
    Map<String, double>? children,
  }) => PlannedMeal(
    slot: slot,
    name: name,
    time: time,
    servings: servings,
    per: per,
    minutes: minutes,
    ingredients: ingredients,
    steps: steps,
    leftover: leftover,
    cooks: cooks ?? this.cooks,
    portions: portions ?? this.portions,
    made: made == null ? this.made : made(),
    children: children ?? this.children,
    childOnly: childOnly,
  );

  /// As stored, or with [action] as the coach writes it: cook as one word,
  /// each portion as `{servings}`.
  Map<String, Object?> toJson({bool action = false}) => <String, Object?>{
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
    if (cooks.isNotEmpty)
      'cook': action
          ? (cooks.length > 1 ? 'both' : cooks.single)
          : (cooks.toList()..sort()),
    if (portions.isNotEmpty)
      'portions': <String, Object?>{
        for (final MapEntry<String, double> e in portions.entries)
          e.key: action ? <String, Object?>{'servings': e.value} : e.value,
      },
    if (made case final MealMade m when !action) 'made': m.toJson(),
    if (children.isNotEmpty) 'children': children,
    if (childOnly) 'childOnly': true,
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

  /// A household plan's portions as an action ([stored] false: `{you:
  /// {servings}, partner: {servings}}`) or as stored (uid to servings);
  /// empty when absent, null when out of bounds.
  static Map<String, double>? _readPortions(
    Object? raw, {
    required bool stored,
  }) {
    if (raw == null) return const <String, double>{};
    if (raw is! Map || raw.isEmpty) return null;
    final Map<String, double> out = <String, double>{};
    for (final MapEntry<Object?, Object?> e in raw.entries) {
      final Object? key = e.key;
      final Object? value = e.value;
      final double? n;
      if (stored) {
        if (!_memberKey(key)) return null;
        n = servingsIn(value);
      } else {
        // A portion's kcal and proteinG, as the request shows them, may
        // come back with it; they are worked out from servings, so only
        // bounded here.
        bool figure(Object? v, double max) =>
            v == null || (v is num && v.isFinite && v >= 0 && v <= max);
        if (!_whoKeys.contains(key) ||
            value is! Map ||
            value.keys.any(
              (Object? k) => k != 'servings' && k != 'kcal' && k != 'proteinG',
            ) ||
            !figure(value['kcal'], 30000) ||
            !figure(value['proteinG'], 3600)) {
          return null;
        }
        n = servingsIn(value['servings']);
      }
      if (n == null) return null;
      out[key! as String] = n;
    }
    return out;
  }

  /// Each child's servings, as an action (`{c1: 0.25}`) or as stored
  /// (document id to servings); empty when absent, null when out of bounds.
  static Map<String, double>? _readChildren(
    Object? raw, {
    required bool stored,
  }) {
    if (raw == null) return const <String, double>{};
    if (raw is! Map || raw.isEmpty) return null;
    final Map<String, double> out = <String, double>{};
    for (final MapEntry<Object?, Object?> e in raw.entries) {
      final Object? key = e.key;
      final double? n = servingsIn(e.value);
      if (n == null || n <= 0 || n > PlanBounds.maxChildServings) return null;
      if (stored
          ? !_memberKey(key)
          : key is! String || !_childRef.hasMatch(key)) {
        return null;
      }
      out[key! as String] = n;
    }
    return out;
  }

  /// Who cooks, as an action (`you`, `partner` or `both`) or as stored (1 or
  /// 2 uids); empty when absent, null when out of bounds.
  static Set<String>? _readCooks(Object? raw, {required bool stored}) {
    if (raw == null) return const <String>{};
    if (!stored) {
      return switch (raw) {
        youKey => <String>{youKey},
        partnerKey => <String>{partnerKey},
        'both' => <String>{youKey, partnerKey},
        _ => null,
      };
    }
    if (raw is! List || raw.isEmpty || raw.length > 2) return null;
    if (!raw.every(_memberKey)) return null;
    return <String>{for (final Object? k in raw) k! as String};
  }

  /// The meal [json] describes, every bound kept, or null. [stored]: as a
  /// stored plan holds it, else as the coach's action writes it.
  static PlannedMeal? read(Object? json, {bool stored = false}) {
    if (json is! Map) return null;
    final MealSlot? slot = MealSlot.read(json['slot']);
    final String? name = kitchenName(json['name']);
    final Object? rawTime = json['time'];
    if (slot == null || name == null) return null;
    if (rawTime != null && (rawTime is! String || !_time.hasMatch(rawTime))) {
      return null;
    }
    final String? time = rawTime as String?;
    final Map<String, double>? portions = _readPortions(
      json['portions'],
      stored: stored,
    );
    if (portions == null) return null;
    final Map<String, double>? children = _readChildren(
      json['children'],
      stored: stored,
    );
    if (children == null) return null;
    final Object? rawChildOnly = json['childOnly'];
    if (rawChildOnly != null &&
        (rawChildOnly != true ||
            children.isEmpty ||
            json['portions'] != null)) {
      return null;
    }
    final bool childOnly = rawChildOnly == true;
    if (json['leftover'] != null) {
      final DateTime? day = kitchenDay(json['leftover']);
      if (day == null) return null;
      if (json.keys.any(
        (Object? k) => !<String>{
          'slot',
          'time',
          'name',
          'leftover',
          'portions',
          'children',
          'childOnly',
        }.contains(k),
      )) {
        return null;
      }
      return PlannedMeal(
        slot: slot,
        name: name,
        time: time,
        leftover: day,
        portions: portions,
        children: children,
        childOnly: childOnly,
      );
    }
    if (json.keys.any(
      (Object? k) =>
          !_cookedKeys.contains(k) &&
          k != 'portions' &&
          k != 'cook' &&
          k != 'children' &&
          k != 'childOnly' &&
          !(stored && k == 'made'),
    )) {
      return null;
    }
    final Set<String>? cooks = _readCooks(json['cook'], stored: stored);
    if (cooks == null) return null;
    final MealMade? made = json['made'] == null
        ? null
        : MealMade.fromJson(json['made']);
    if (json['made'] != null && made == null) return null;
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
      cooks: cooks,
      portions: portions,
      made: made,
      children: children,
      childOnly: childOnly,
    );
  }
}

/// A household plan's cooked mark: when, and which member (a uid).
class MealMade {
  const MealMade({required this.at, required this.by});

  final DateTime at;
  final String by;

  Map<String, Object?> toJson() => <String, Object?>{
    'at': at.millisecondsSinceEpoch,
    'by': by,
  };

  static MealMade? fromJson(Object? json) {
    if (json is! Map || json.keys.any((Object? k) => k != 'at' && k != 'by')) {
      return null;
    }
    final Object? at = json['at'];
    final Object? by = json['by'];
    if (at is! int || !_memberKey(by)) return null;
    return MealMade(
      at: DateTime.fromMillisecondsSinceEpoch(at),
      by: by! as String,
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

  Map<String, Object?> toJson({bool action = false}) => <String, Object?>{
    'day': dayKey(day),
    'kcal': ?kcal,
    'offTarget': ?offTarget,
    'meals': <Object?>[
      for (final PlannedMeal m in meals) m.toJson(action: action),
    ],
  };

  static PlanDay? read(Object? json, {bool stored = false}) {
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
      final PlannedMeal? m = PlannedMeal.read(raw, stored: stored);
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
    this.kcals = const <String, int>{},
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

  /// In a household plan, each member's energy target, keyed as
  /// [PlannedMeal.cooks]: an action gives only [partnerKey]'s (its
  /// `partnerKcal`; [kcal] is the planner's own).
  final Map<String, int> kcals;

  /// The index in [day]'s meals of the cooked meal at [slot] named [name]
  /// (case and spacing ignored), or -1.
  static int cookedAt(PlanDay day, MealSlot slot, String name) =>
      day.meals.indexWhere(
        (PlannedMeal m) =>
            m.cooked && m.slot == slot && sameName(m.name) == sameName(name),
      );

  /// This plan with the meal at [index] of [day]'s meals marked [made], or
  /// unmarked with none.
  MealPlan withMade(PlanDay day, int index, MealMade? made) =>
      withMeal(day, index, day.meals[index].copyWith(made: () => made));

  /// Whether any part is a household plan's.
  bool get shared =>
      kcals.isNotEmpty ||
      days.any(
        (PlanDay d) => d.meals.any(
          (PlannedMeal m) => m.cooks.isNotEmpty || m.portions.isNotEmpty,
        ),
      );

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

  /// A serving of each of [d]'s meals the person eats: not one only the
  /// children eat.
  MealFigures totalOf(PlanDay d) => d.meals
      .where((PlannedMeal m) => !m.childOnly)
      .fold(
        MealFigures.zero,
        (MealFigures sum, PlannedMeal m) =>
            sum + (figuresOf(m) ?? MealFigures.zero),
      );

  int targetOf(PlanDay d) => d.kcal ?? kcal;

  /// This plan with [day]'s meal at [index] replaced by [meal], every other
  /// field kept.
  MealPlan withMeal(PlanDay day, int index, PlannedMeal meal) => MealPlan(
    weekStart: weekStart,
    kcal: kcal,
    why: why,
    avoid: avoid,
    kcals: kcals,
    at: at,
    prices: prices,
    currency: currency,
    days: <PlanDay>[
      for (final PlanDay d in days)
        d != day
            ? d
            : PlanDay(
                day: d.day,
                kcal: d.kcal,
                offTarget: d.offTarget,
                meals: <PlannedMeal>[
                  for (final (int i, PlannedMeal m) in d.meals.indexed)
                    i == index ? meal : m,
                ],
              ),
    ],
  );

  /// [who]'s servings of each of [d]'s meals, in a household plan.
  MealFigures personTotalOf(PlanDay d, String who) => d.meals.fold(
    MealFigures.zero,
    (MealFigures sum, PlannedMeal m) =>
        sum + (figuresOf(m) ?? MealFigures.zero).times(m.portions[who] ?? 0),
  );

  /// This plan with its members renamed by [keys] (an action's `you` and
  /// `partner` to uids, or a stored plan's uids to the request's words);
  /// a member [keys] does not name is dropped.
  MealPlan rekeyed(Map<String, String> keys) {
    Map<String, V> map<V>(Map<String, V> m) => <String, V>{
      for (final MapEntry<String, V> e in m.entries)
        if (keys[e.key] case final String k) k: e.value,
    };
    return MealPlan(
      weekStart: weekStart,
      kcal: kcal,
      why: why,
      avoid: avoid,
      kcals: map(kcals),
      days: <PlanDay>[
        for (final PlanDay d in days)
          PlanDay(
            day: d.day,
            kcal: d.kcal,
            offTarget: d.offTarget,
            meals: <PlannedMeal>[
              for (final PlannedMeal m in d.meals)
                m.copyWith(
                  cooks: <String>{for (final String c in m.cooks) ?keys[c]},
                  portions: map(m.portions),
                  made: () => switch (m.made) {
                    final MealMade x when keys[x.by] != null => MealMade(
                      at: x.at,
                      by: keys[x.by]!,
                    ),
                    final MealMade x => x,
                    null => null,
                  },
                ),
            ],
          ),
      ],
      at: at,
      prices: prices,
      currency: currency,
    );
  }

  /// This plan with its children renamed by [keys] (an action's `c1` to
  /// document ids, or a stored plan's ids to the request's handles); a
  /// child [keys] does not name is dropped.
  MealPlan rekeyedChildren(Map<String, String> keys) => MealPlan(
    weekStart: weekStart,
    kcal: kcal,
    why: why,
    avoid: avoid,
    kcals: kcals,
    days: <PlanDay>[
      for (final PlanDay d in days)
        PlanDay(
          day: d.day,
          kcal: d.kcal,
          offTarget: d.offTarget,
          meals: <PlannedMeal>[
            for (final PlannedMeal m in d.meals)
              m.copyWith(
                children: <String, double>{
                  for (final MapEntry<String, double> e in m.children.entries)
                    if (keys[e.key] case final String k) k: e.value,
                },
              ),
          ],
        ),
    ],
    at: at,
    prices: prices,
    currency: currency,
  );

  /// This plan's days from [today] on, and before it [stored]'s, if it is a
  /// plan of the same week: set_meal_plan never changes a past day.
  MealPlan over(MealPlan? stored, DateTime today) {
    final DateTime t = startOfDay(today);
    final List<PlanDay> kept = <PlanDay>[
      if (stored != null && stored.weekStart == weekStart)
        ...stored.days.where((PlanDay d) => d.day.isBefore(t)),
    ];
    // A household meal kept from today on keeps its cooked mark.
    MealMade? madeOf(PlanDay d, PlannedMeal m) {
      if (m.made != null || !m.cooked || stored?.weekStart != weekStart) {
        return m.made;
      }
      return stored!
          .dayOf(d.day)
          ?.meals
          .where(
            (PlannedMeal x) =>
                x.cooked &&
                x.slot == m.slot &&
                sameName(x.name) == sameName(m.name),
          )
          .firstOrNull
          ?.made;
    }

    return MealPlan(
      weekStart: weekStart,
      kcal: kcal,
      why: why,
      avoid: avoid,
      kcals: kcals,
      days: <PlanDay>[
        ...kept,
        for (final PlanDay d in days)
          if (!d.day.isBefore(t))
            PlanDay(
              day: d.day,
              kcal: d.kcal,
              offTarget: d.offTarget,
              meals: <PlannedMeal>[
                for (final PlannedMeal m in d.meals)
                  m.copyWith(made: () => madeOf(d, m)),
              ],
            ),
      ]..sort((PlanDay a, PlanDay b) => a.day.compareTo(b.day)),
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
    kcals: kcals,
    prices: prices,
    currency: prices.isEmpty ? null : code,
  );

  /// As stored, or with [action] as the coach writes it (no `v`, `at` or
  /// `currency`; the partner's kcal as `partnerKcal`).
  Map<String, Object?> toJson({bool action = false}) => <String, Object?>{
    if (!action) 'v': 1,
    'weekStart': dayKey(weekStart),
    'kcal': kcal,
    if (action && kcals[partnerKey] != null) 'partnerKcal': kcals[partnerKey],
    'why': ?why,
    if (avoid.isNotEmpty) 'avoid': avoid,
    if (!action && kcals.isNotEmpty) 'kcals': kcals,
    'days': <Object?>[for (final PlanDay d in days) d.toJson(action: action)],
    if (prices.isNotEmpty)
      'prices': <Object?>[for (final PlanPrice p in prices) p.toJson()],
    if (!action) 'currency': ?currency,
    if (!action) 'at': at.millisecondsSinceEpoch,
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
      stored: true,
    )?.inCurrency(currency as String?);
  }

  /// The plan [json] describes as an action, or with [stored] as a stored
  /// plan, stamped [at], or null when any field is out of its bounds.
  static MealPlan? read(
    Map<Object?, Object?> json,
    DateTime at, {
    bool stored = false,
  }) {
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
      final PlanDay? d = PlanDay.read(raw, stored: stored);
      if (d == null) return null;
      days.add(d);
    }
    final Map<String, int> kcals = <String, int>{};
    if (stored) {
      final Object? raw = json['kcals'];
      if (raw != null) {
        if (raw is! Map || raw.isEmpty || raw.length > 2) return null;
        for (final MapEntry<Object?, Object?> e in raw.entries) {
          if (!_memberKey(e.key) || !_kcalReads(e.value)) return null;
          kcals[e.key! as String] = e.value! as int;
        }
      }
    } else if (json['partnerKcal'] case final Object raw) {
      if (!_kcalReads(raw)) return null;
      kcals[partnerKey] = raw as int;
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
      kcals: kcals,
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
    this.rev,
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

  /// A household plan's `rev` as read ([LoggedKitchenItem.rev]).
  final int? rev;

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
