// A household meal cooked (docs/fitness/coach-kitchen.md, "In a household"):
// the cooked mark and what the meal used, taken off the shared kitchen in
// one transaction, so the second of two coaches to hear of the same dinner
// finds it cooked and takes nothing.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_take.dart';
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
    this.via = KitchenVia.coach,
  });

  /// Who the items' changes are said to be by: the coach, or the person
  /// through "I had this".
  final KitchenVia via;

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
/// [took], when given, is filled with what each item gave, as committed.
Future<String?> cookInHousehold(
  HouseholdRemote remote,
  HouseholdOpen household,
  CookWrite c, {
  List<KitchenTook>? took,
}) async {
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
    took?.clear();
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
    final int at = day == null
        ? -1
        : MealPlan.cookedAt(day, c.slot.slot, c.slot.name);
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
      final MealPlan marked = plan.withMade(
        day,
        at,
        MealMade(at: c.at, by: c.by),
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
      if (take != null && item.amount == null) continue;
      final KitchenItem? left = takeFrom(item, take, c.at, via: c.via);
      final DateTime createdAt = r.createdAt ?? item.at;
      if (item.amount != null) {
        took?.add(KitchenTook.of(doc.$2, item, createdAt, left));
      }
      changes[doc] = left == null
          ? const SealedDelete()
          : SealedPut(
              await sealHouseholdJson(
                household,
                HouseholdShelf.kitchenItems,
                doc.$2,
                left.toJson(),
              ),
              createdAt: createdAt,
            );
    }
    return changes;
  });
  return refused;
}

/// A cook taken back in one transaction: the meal unmarked if [mark] is
/// still its mark, and each of [took] put back on its item as stored now
/// (putBack). Needs a connection, as [cookInHousehold] does.
Future<void> uncookInHousehold(
  HouseholdRemote remote,
  HouseholdOpen household,
  SlotRef slot,
  MealMade mark,
  List<KitchenTook> took,
  DateTime now,
) async {
  final DateTime monday = startOfDay(slot.week);
  final ShelfDoc planDoc = (HouseholdShelf.mealPlans, dayKey(monday));
  final Map<ShelfDoc, KitchenTook> items = <ShelfDoc, KitchenTook>{
    for (final KitchenTook t in took) (HouseholdShelf.kitchenItems, t.id): t,
  };
  await remote.changeAll(household.hid, <ShelfDoc>[planDoc, ...items.keys], (
    Map<ShelfDoc, SealedRecord?> current,
  ) async {
    final Map<ShelfDoc, SealedChange> changes = <ShelfDoc, SealedChange>{};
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
    final PlanDay? day = plan?.dayOf(slot.day);
    final int at = day == null
        ? -1
        : MealPlan.cookedAt(day, slot.slot, slot.name);
    final MealMade? made = at < 0 ? null : day!.meals[at].made;
    if (plan != null &&
        made != null &&
        made.by == mark.by &&
        made.at.millisecondsSinceEpoch == mark.at.millisecondsSinceEpoch) {
      changes[planDoc] = SealedPut(
        await sealHouseholdJson(
          household,
          HouseholdShelf.mealPlans,
          planDoc.$2,
          plan.withMade(day!, at, null).toJson(),
        ),
        createdAt: monday,
      );
    }
    for (final MapEntry<ShelfDoc, KitchenTook> e in items.entries) {
      final SealedRecord? r = current[e.key];
      final KitchenItem? item = r == null
          ? null
          : KitchenItem.fromJson(
              await openHouseholdJson(
                household,
                HouseholdShelf.kitchenItems,
                r,
              ),
            );
      if (r != null && item == null) continue;
      final KitchenItem? back = putBack(item, e.value, now);
      if (back == null) continue;
      changes[e.key] = SealedPut(
        await sealHouseholdJson(
          household,
          HouseholdShelf.kitchenItems,
          e.key.$2,
          back.toJson(),
        ),
        createdAt: r?.createdAt ?? e.value.createdAt,
      );
    }
    return changes;
  });
}
