// Tonight's dinner on the household's plan, for the card on Today: who said
// they will cook it, whether it was made, and what in the shared kitchen to
// use first. Read from what both phones already hold; the one write is who
// cooks (the stored `cook`), the same field the coach writes.

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/household/household_cook.dart' show SlotRef;
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';

/// How many days ahead an item's use-by date puts it on the card.
const int useFirstDays = 2;

/// The most items the card names.
const int useFirstMost = 3;

/// The household's dinner today, as this member's phone sees it.
class Tonight {
  const Tonight({
    required this.plan,
    required this.day,
    required this.meal,
    required this.uid,
    required this.partner,
    required this.partnerName,
    required this.useFirst,
  });

  final MealPlan plan;
  final PlanDay day;
  final PlannedMeal meal;

  /// This member's uid, and the other member's.
  final String uid;
  final String partner;

  /// The name the other member chose, when their phone has shared it.
  final String? partnerName;

  /// Kitchen items to use by [useFirstDays] from today, soonest first.
  final List<KitchenItem> useFirst;

  SlotRef get ref =>
      (week: plan.weekStart, day: day.day, slot: meal.slot, name: meal.name);

  bool get mine => meal.cooks.contains(uid);
  bool get theirs => meal.cooks.contains(partner);
}

/// The dinner [plans] hold for [today] (one only the children eat aside),
/// or null when there is none.
Tonight? tonightOf({
  required List<LoggedMealPlan> plans,
  required List<LoggedKitchenItem> kitchen,
  required DateTime today,
  required String uid,
  required String partner,
  String? partnerName,
}) {
  final DateTime day = startOfDay(today);
  for (final LoggedMealPlan p in plans.reversed) {
    final PlanDay? d = p.plan.dayOf(day);
    final PlannedMeal? dinner = d?.meals
        .where((PlannedMeal m) => m.slot == MealSlot.dinner && !m.childOnly)
        .firstOrNull;
    if (d == null || dinner == null) continue;
    final DateTime last = addDays(day, useFirstDays);
    final List<KitchenItem> soon =
        <KitchenItem>[
          for (final LoggedKitchenItem k in kitchen)
            if (k.entry.useBy case final DateTime by
                when !by.isBefore(day) && !by.isAfter(last))
              k.entry,
        ]..sort((KitchenItem a, KitchenItem b) {
          final int by = a.useBy!.compareTo(b.useBy!);
          return by != 0 ? by : a.name.compareTo(b.name);
        });
    return Tonight(
      plan: p.plan,
      day: d,
      meal: dinner,
      uid: uid,
      partner: partner,
      partnerName: partnerName,
      useFirst: soon.take(useFirstMost).toList(),
    );
  }
  return null;
}

/// Tonight's dinner in an open household of two, or null: outside one,
/// with no dinner planned today, or while the plan or kitchen loads.
final Provider<Tonight?> tonightProvider = Provider.autoDispose<Tonight?>((
  ref,
) {
  final HouseholdState? h = ref.watch(householdProvider).value;
  final String? uid = ref.watch(userProvider).value?.uid;
  if (h is! HouseholdOpen || uid == null || h.members.length < 2) return null;
  final String? partner = h.partnerOf(uid);
  if (partner == null) return null;
  final List<LoggedMealPlan>? plans = ref.watch(mealPlansProvider).value;
  final AsyncValue<List<LoggedKitchenItem>> kitchen = ref.watch(
    kitchenItemsProvider,
  );
  if (plans == null || kitchen.isLoading && !kitchen.hasValue) return null;
  return tonightOf(
    plans: plans,
    kitchen: kitchen.value ?? const <LoggedKitchenItem>[],
    today: ref.watch(todayProvider),
    uid: uid,
    partner: partner,
    partnerName: ref.watch(householdSummariesProvider).value?[partner]?.name,
  );
});

/// Who cooks the household's meal at [ref], set to [cooks] (uids; empty for
/// nobody) on the plan as stored now, in one transaction. Returns null when
/// done, or why not: `already_cooked` once a member marked it cooked,
/// `no_slot` when the plan no longer holds it. A refusal writes nothing.
Future<String?> setCooks(
  HouseholdRemote remote,
  HouseholdOpen household,
  SlotRef ref,
  Set<String> cooks,
) async {
  final DateTime monday = startOfDay(ref.week);
  final String id = dayKey(monday);
  String? refused;
  await remote.change(household.hid, HouseholdShelf.mealPlans, id, (
    SealedRecord? current,
  ) async {
    refused = null;
    final MealPlan? plan = current == null
        ? null
        : MealPlan.fromJson(
            await openHouseholdJson(
              household,
              HouseholdShelf.mealPlans,
              current,
            ),
          );
    final PlanDay? day = plan?.dayOf(ref.day);
    final int at =
        day?.meals.indexWhere(
          (PlannedMeal m) =>
              m.cooked &&
              m.slot == ref.slot &&
              sameName(m.name) == sameName(ref.name),
        ) ??
        -1;
    if (plan == null || day == null || at < 0) {
      refused = 'no_slot';
      return null;
    }
    final PlannedMeal meal = day.meals[at];
    if (meal.made != null) {
      refused = 'already_cooked';
      return null;
    }
    if (setEquals(meal.cooks, cooks)) return null;
    return SealedPut(
      await sealHouseholdJson(
        household,
        HouseholdShelf.mealPlans,
        id,
        plan.withMeal(day, at, meal.copyWith(cooks: cooks)).toJson(),
      ),
      createdAt: monday,
    );
  });
  return refused;
}
