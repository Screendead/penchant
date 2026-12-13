// What the coach is sent of the kitchen and the week's meals
// (docs/fitness/coach-kitchen.md, "The request"): the targets always, the
// items and plans when they were read. Train's own data, sent as the food
// log is.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/train/coach/kitchen_apply.dart' show HouseholdTurn;
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/plan_check.dart';

/// The request's `kitchen` and its handles: `i<n>` to document id, the
/// oldest item `i1`.
typedef CoachKitchen = (Map<String, Object?> json, Map<String, String> handles);

/// [currency] is what plans are priced in: the budget's when one is set.
CoachKitchen coachKitchenJson({
  required MealTargets targets,
  required DateTime now,
  required String currency,
  List<LoggedKitchenItem>? items,
  List<LoggedMealPlan>? plans,
  BuyingLevel? buying,
  FoodBudget? budget,
  Map<String, String> childRefs = const <String, String>{},
}) {
  final (Map<String, String> handles, Map<String, String> handleOf) =
      _handlesOf(items, 'i');
  final Set<DateTime> weeks = _weeks(now);
  return (
    <String, Object?>{
      'targets': targets.toJson(),
      'currency': budget?.currency ?? currency,
      'buying': ?buying?.name,
      'budget': ?budget?.amount,
      if (items != null)
        'items': <Object?>[
          for (final LoggedKitchenItem i in byPlace(items))
            if (handleOf[i.id] case final String h) _item(h, i.entry),
        ],
      if (plans != null)
        'plans': <Object?>[
          for (final LoggedMealPlan p in planByWeek(plans))
            if (weeks.contains(p.weekStart))
              _plan(p.plan.rekeyedChildren(childRefs)),
        ],
    },
    handles,
  );
}

/// Handles for [items], oldest first, `[prefix]1` on: handle to document
/// id, and back.
(Map<String, String>, Map<String, String>) _handlesOf(
  List<LoggedKitchenItem>? items,
  String prefix,
) {
  final Map<String, String> handles = <String, String>{};
  final Map<String, String> handleOf = <String, String>{};
  if (items != null) {
    final List<LoggedKitchenItem> oldest = items.toList()
      ..sort((LoggedKitchenItem a, LoggedKitchenItem b) {
        final int t = a.createdAt.compareTo(b.createdAt);
        return t != 0 ? t : a.id.compareTo(b.id);
      });
    for (final LoggedKitchenItem i in oldest.take(maxKitchenItems)) {
      final String h = '$prefix${handles.length + 1}';
      handles[h] = i.id;
      handleOf[i.id] = h;
    }
  }
  return (handles, handleOf);
}

/// This week's Monday and next.
Set<DateTime> _weeks(DateTime now) {
  final DateTime today = startOfDay(now);
  final DateTime monday = addDays(today, -(today.weekday - 1));
  return <DateTime>{monday, addDays(monday, 7)};
}

/// A household turn's `household` (coach-kitchen.md, "In a household"),
/// with the kitchen's handles (`k<n>` to document id) and the plans' meals
/// (`s<n>`). The members are `you` and `partner`; no uid is sent, and of
/// [theirs] only what their switches let into their summary.
typedef CoachHousehold = (
  Map<String, Object?> json,
  Map<String, String> handles,
  Map<String, SlotRef> slots,
);

/// The most recent uses a request carries.
const int maxRequestUses = 40;

CoachHousehold coachHouseholdJson({
  required HouseholdTurn members,
  required DateTime now,
  List<LoggedKitchenItem>? items,
  List<LoggedMealPlan>? plans,
  HouseholdSummary? mine,
  HouseholdSummary? theirs,
  Map<String, String> childRefs = const <String, String>{},
}) {
  final (Map<String, String> handles, Map<String, String> handleOf) =
      _handlesOf(items, 'k');
  final Set<DateTime> weeks = _weeks(now);
  final Map<String, SlotRef> slots = <String, SlotRef>{};
  final DateTime since = now.subtract(recentUsesFor);
  final List<(String, KitchenTaken)> uses =
      <(String, KitchenTaken)>[
          for (final KitchenTaken u in mine?.uses ?? const <KitchenTaken>[])
            (youKey, u),
          for (final KitchenTaken u in theirs?.uses ?? const <KitchenTaken>[])
            (partnerKey, u),
        ]
        ..retainWhere(((String, KitchenTaken) u) => u.$2.at.isAfter(since))
        ..sort(
          ((String, KitchenTaken) a, (String, KitchenTaken) b) =>
              b.$2.at.compareTo(a.$2.at),
        );
  return (
    <String, Object?>{
      if (theirs != null) 'partner': theirs.toRequestJson(),
      if (mine != null) 'you': mine.toRequestJson(),
      if (items != null)
        'kitchen': <Object?>[
          for (final LoggedKitchenItem i in byPlace(items))
            if (handleOf[i.id] case final String h)
              <String, Object?>{..._item(h, i.entry)..remove('id'), 'ref': h},
        ],
      if (plans != null)
        'plans': <Object?>[
          for (final LoggedMealPlan p in planByWeek(plans))
            if (weeks.contains(p.weekStart))
              _sharedPlan(
                p.plan.rekeyed(members.request).rekeyedChildren(childRefs),
                slots,
              ),
        ],
      'recentUses': <Object?>[
        for (final (String by, KitchenTaken u) in uses.take(maxRequestUses))
          <String, Object?>{
            if (handleOf[u.item] case final String h) 'item': h,
            'name': u.name,
            if (u.amount case final double a) ...<String, Object?>{
              'amount': a,
              'unit': u.unit?.name ?? KitchenUnit.item.name,
            } else
              'all': true,
            'dish': ?u.dish,
            'by': by,
            'at': '${dayKey(u.at)} ${_hm(u.at)}',
          },
      ],
    },
    handles,
    slots,
  );
}

String _hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

double _one(double v) => (v * 10).round() / 10;

// A household plan, its members already `you` and `partner`, as the coach
// reads it: [_plan]'s, with each meal's handle (recorded in [slots]), who
// cooks, each person's portion and figures, and the cooked mark.
Map<String, Object?> _sharedPlan(MealPlan p, Map<String, SlotRef> slots) {
  final Map<String, Object?> json = _plan(p);
  json['kcal'] = p.kcals[youKey] ?? p.kcal;
  if (p.kcals[partnerKey] case final int k) json['partnerKcal'] = k;
  final List<Object?> days = json['days']! as List<Object?>;
  for (final (int i, PlanDay d) in p.days.indexed) {
    final List<Object?> meals =
        (days[i]! as Map<String, Object?>)['meals']! as List<Object?>;
    for (final (int j, PlannedMeal m) in d.meals.indexed) {
      final String ref = 's${slots.length + 1}';
      slots[ref] = (week: p.weekStart, day: d.day, slot: m.slot, name: m.name);
      final MealFigures per = p.figuresOf(m) ?? MealFigures.zero;
      meals[j] = <String, Object?>{
        'ref': ref,
        ...meals[j]! as Map<String, Object?>,
        if (m.cooks.isNotEmpty)
          'cook': m.cooks.length > 1 ? 'both' : m.cooks.single,
        if (m.portions.isNotEmpty)
          'portions': <String, Object?>{
            for (final MapEntry<String, double> e in m.portions.entries)
              e.key: <String, Object?>{
                'servings': e.value,
                'kcal': _one(per.kcal * e.value),
                'proteinG': _one(per.proteinG * e.value),
              },
          },
        if (m.made != null) 'cooked': true,
      };
    }
  }
  return json;
}

Map<String, Object?> _item(String handle, KitchenItem e) => <String, Object?>{
  'id': handle,
  'name': e.name,
  'place': e.place.name,
  if (e.amount case final double a) 'amount': a,
  if (e.unit case final KitchenUnit u) 'unit': u.name,
  if (e.opened) 'opened': true,
  if (e.useBy case final DateTime d) 'useBy': dayKey(d),
  'day': dayKey(e.at),
};

// A stored plan as the coach reads it: no steps or minutes, a leftover with
// its source's figures.
Map<String, Object?> _plan(MealPlan p) => <String, Object?>{
  'weekStart': dayKey(p.weekStart),
  'kcal': p.kcal,
  if (p.avoid.isNotEmpty) 'avoid': p.avoid,
  'days': <Object?>[
    for (final PlanDay d in p.days)
      <String, Object?>{
        'day': dayKey(d.day),
        'kcal': ?d.kcal,
        'offTarget': ?d.offTarget,
        'meals': <Object?>[
          for (final PlannedMeal m in d.meals)
            <String, Object?>{
              'slot': m.slot.name,
              'time': ?m.time,
              'name': m.name,
              'servings': ?m.servings,
              if (m.leftover case final DateTime from) 'leftover': dayKey(from),
              if (p.figuresOf(m) case final MealFigures f) 'per': f.toJson(),
              if (m.cooked)
                'ingredients': <Object?>[
                  for (final Ingredient i in m.ingredients) i.toJson(),
                ],
              if (m.children.isNotEmpty) 'children': m.children,
              if (m.childOnly) 'childOnly': true,
            },
        ],
      },
  ],
  if (p.prices.isNotEmpty)
    'prices': <Object?>[for (final PlanPrice x in p.prices) x.toJson()],
  'currency': ?p.currency,
};

/// The request's `dependents` (train9) and their handles: `c1` to `c4`,
/// oldest first, to document ids, and back. A child past the fourth is not
/// sent.
typedef CoachDependents = (
  List<Object?> json,
  Map<String, String> handles,
  Map<String, String> refOf,
);

CoachDependents coachDependentsJson(
  List<LoggedDependent> children,
  DateTime now,
) {
  final Map<String, String> handles = <String, String>{};
  final Map<String, String> refOf = <String, String>{};
  final List<Object?> json = <Object?>[];
  for (final LoggedDependent c in oldestFirst(
    children,
  ).take(DependentBounds.children)) {
    final String ref = 'c${handles.length + 1}';
    handles[ref] = c.id;
    refOf[c.id] = ref;
    json.add(c.entry.toRequestJson(ref, now));
  }
  return (json, handles, refOf);
}
