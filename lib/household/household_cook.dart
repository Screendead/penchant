// A household meal cooked (docs/fitness/coach-kitchen.md, "In a household"):
// the cooked mark and what the meal used, taken off the shared kitchen in
// one transaction, so the second of two coaches to hear of the same dinner
// finds it cooked and takes nothing.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

/// A household plan's meal by its request handle (`s<n>`): its week, day,
/// slot and name, which find it again in whatever copy is stored then.
typedef SlotRef = ({DateTime week, DateTime day, MealSlot slot, String name});

/// One thing taken from the household's kitchen, kept in the member's own
/// summary for 48 hours so the other coach does not take it twice.
class KitchenTaken {
  const KitchenTaken({
    required this.item,
    required this.name,
    required this.at,
    this.amount,
    this.unit,
    this.dish,
  });

  /// The item's document id.
  final String item;
  final String name;

  /// Null: all of it.
  final double? amount;
  final KitchenUnit? unit;
  final String? dish;
  final DateTime at;
}

/// A cooked mark and what the meal used, made in one transaction
/// (HouseholdService.cook) on the plan and the items as stored then.
class CookWrite {
  const CookWrite({
    required this.slot,
    required this.uses,
    required this.by,
    required this.at,
    this.taken = const <KitchenTaken>[],
  });

  /// The uses as the member's summary keeps them, once the mark is made.
  final List<KitchenTaken> taken;

  final SlotRef slot;

  /// Item document id to the amount taken, null for all of it.
  final Map<String, double?> uses;

  /// The member's uid.
  final String by;
  final DateTime at;
}

/// [c] made: the meal marked cooked by [CookWrite.by] and each use taken off
/// its item as stored now (an item gone since is skipped, one used up is
/// deleted). Returns null when done, or why not: `already_cooked` when a
/// member marked it first, `no_slot` when the plan no longer holds it. A
/// mark this reply's own plan write already carries counts as this one.
Future<String?> cookInHousehold(
  HouseholdRemote remote,
  HouseholdOpen household,
  CookWrite c,
) async {
  final DateTime monday = startOfDay(c.slot.week);
  final ShelfDoc planDoc = (HouseholdShelf.mealPlans, dayKey(monday));
  final List<ShelfDoc> items = <ShelfDoc>[
    for (final String id in c.uses.keys) (HouseholdShelf.kitchenItems, id),
  ];
  String? refused;
  await remote.changeAll(household.hid, <ShelfDoc>[planDoc, ...items], (
    Map<ShelfDoc, SealedRecord?> current,
  ) async {
    refused = null;
    final SealedRecord? stored = current[planDoc];
    final MealPlan? plan = stored == null
        ? null
        : MealPlan.fromJson(
            await openHouseholdJson(
              household,
              HouseholdShelf.mealPlans,
              stored,
            ),
          );
    final PlanDay? day = plan?.dayOf(c.slot.day);
    final int at =
        day?.meals.indexWhere(
          (PlannedMeal m) =>
              m.cooked &&
              m.slot == c.slot.slot &&
              sameName(m.name) == sameName(c.slot.name),
        ) ??
        -1;
    if (plan == null || day == null || at < 0) {
      refused = 'no_slot';
      return const <ShelfDoc, SealedChange>{};
    }
    final MealMade? made = day.meals[at].made;
    // A stored mark keeps milliseconds; the device clock gives microseconds.
    if (made != null &&
        !(made.by == c.by &&
            made.at.millisecondsSinceEpoch == c.at.millisecondsSinceEpoch)) {
      refused = 'already_cooked';
      return const <ShelfDoc, SealedChange>{};
    }
    final Map<ShelfDoc, SealedChange> changes = <ShelfDoc, SealedChange>{};
    if (made == null) {
      final MealPlan marked = MealPlan(
        weekStart: plan.weekStart,
        kcal: plan.kcal,
        why: plan.why,
        avoid: plan.avoid,
        kcals: plan.kcals,
        at: plan.at,
        prices: plan.prices,
        currency: plan.currency,
        days: <PlanDay>[
          for (final PlanDay d in plan.days)
            d != day
                ? d
                : PlanDay(
                    day: d.day,
                    kcal: d.kcal,
                    offTarget: d.offTarget,
                    meals: <PlannedMeal>[
                      for (final (int i, PlannedMeal m) in d.meals.indexed)
                        i == at
                            ? m.copyWith(
                                made: () => MealMade(at: c.at, by: c.by),
                              )
                            : m,
                    ],
                  ),
        ],
      );
      changes[planDoc] = SealedPut(
        await sealHouseholdJson(
          household,
          HouseholdShelf.mealPlans,
          planDoc.$2,
          marked.toJson(),
        ),
        createdAt: monday,
      );
    }
    for (final ShelfDoc doc in items) {
      final SealedRecord? r = current[doc];
      final KitchenItem? item = r == null
          ? null
          : KitchenItem.fromJson(
              await openHouseholdJson(
                household,
                HouseholdShelf.kitchenItems,
                r,
              ),
            );
      if (r == null || item == null) continue;
      final double? take = c.uses[doc.$2];
      final double? left = take == null || item.amount == null
          ? null
          : item.amount! - take;
      if (take == null || (left != null && left <= 1e-9)) {
        changes[doc] = const SealedDelete();
        continue;
      }
      if (left == null) continue;
      changes[doc] = SealedPut(
        await sealHouseholdJson(
          household,
          HouseholdShelf.kitchenItems,
          doc.$2,
          item
              .copyWith(
                measure: () => (left, item.unit!),
                at: c.at,
                via: KitchenVia.coach,
              )
              .toJson(),
        ),
        createdAt: r.createdAt ?? item.at,
      );
    }
    return changes;
  });
  return refused;
}
