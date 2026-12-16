// "I had this" in the kitchen (docs/architecture/food-and-kitchen.md, "I had this"): a
// planned meal's recipe taken out of the kitchen and the meal marked
// cooked, once, however many people log it; and Undo, which puts back what
// was taken and unmarks it. Alone, the writes are plain ones that queue
// offline. In a household they are the coach's cooked transaction
// (cookInHousehold), which finds a meal another member marked first and
// then takes nothing, and needs a connection.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/kitchen_take.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/model.dart' show TrainingProfile;
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// What a tap did to the kitchen.
sealed class HadThisKitchenResult {
  const HadThisKitchenResult();
}

/// The recipe taken out and the meal marked cooked by this tap.
class KitchenTookOut extends HadThisKitchenResult {
  const KitchenTookOut({
    required this.slot,
    required this.mark,
    required this.took,
    required this.gaps,
    this.planId,
  });

  final SlotRef slot;
  final MealMade mark;
  final List<KitchenTook> took;
  final List<KitchenGap> gaps;

  /// The personal plan's document id; null in a household.
  final String? planId;
}

/// Marked cooked already, by the coach or the other member: nothing taken.
class KitchenAlreadyCooked extends HadThisKitchenResult {
  const KitchenAlreadyCooked();
}

/// A leftover, whose food left the kitchen when it was cooked.
class KitchenLeftover extends HadThisKitchenResult {
  const KitchenLeftover();
}

/// The shared kitchen could not be reached, or this phone had not loaded
/// the kitchen: nothing taken or marked.
class KitchenNotReached extends HadThisKitchenResult {
  const KitchenNotReached({this.shared = true});

  /// The household's kitchen, which needs a connection; else this phone's
  /// copy of the kitchen was not there to take from.
  final bool shared;
}

/// The kitchen as "I had this" sees it at a tap, and where it writes.
class HadThisKitchen {
  const HadThisKitchen({
    required this.uid,
    required this.kitchen,
    required this.plans,
    this.rejected,
    this.household,
    this.remote,
    this.summaries,
    this.summary,
    this.profile,
    this.offline = false,
  });

  /// Whether the phone is offline now: a household's transaction is not
  /// started then, so a tap never waits on one.
  final bool offline;

  final String uid;
  final KitchenStore kitchen;
  final MealPlanStore plans;

  /// Follows the personal writes to the server; none in tests.
  final RejectedWrites? rejected;

  /// The household open on this phone, else null.
  final HouseholdOpen? household;
  final HouseholdRemote? remote;
  final HouseholdSummaryWrites? summaries;

  /// This member's summary as last read, and their profile.
  final HouseholdSummary? summary;
  final TrainingProfile? profile;

  /// [meal] of [day] in [plan] cooked now: its recipe out of [items] and
  /// the meal marked, unless it is marked already or a leftover. With no
  /// [items] (the kitchen not loaded) nothing is taken or marked, since a
  /// mark over nothing taken would stop anyone taking it later.
  Future<HadThisKitchenResult> take({
    required LoggedMealPlan plan,
    required PlanDay day,
    required PlannedMeal meal,
    required List<LoggedKitchenItem>? items,
    required DateTime now,
  }) async {
    if (!meal.cooked) return const KitchenLeftover();
    final int at = MealPlan.cookedAt(day, meal.slot, meal.name);
    if (at < 0 || day.meals[at].made != null) {
      return const KitchenAlreadyCooked();
    }
    if (items == null) return const KitchenNotReached(shared: false);
    final SlotRef slot = (
      week: plan.weekStart,
      day: day.day,
      slot: meal.slot,
      name: meal.name,
    );
    final MealMade mark = MealMade(at: now, by: uid);
    final HouseholdOpen? home = household;
    if (home != null) {
      if (offline) return const KitchenNotReached();
      return _takeShared(home, slot, mark, meal, items);
    }
    final RecipeTakes takes = recipeTakes(meal, items);
    await _put(
      MealPlanWrite(
        plan.id,
        creates: false,
        plan: plan.plan.withMade(day, at, mark),
      ),
    );
    final Map<String, LoggedKitchenItem> byId = <String, LoggedKitchenItem>{
      for (final LoggedKitchenItem i in items) i.id: i,
    };
    final List<KitchenTook> took = <KitchenTook>[];
    for (final MapEntry<String, double> use in takes.uses.entries) {
      final LoggedKitchenItem had = byId[use.key]!;
      final KitchenItem? left = takeFrom(
        had.entry,
        use.value,
        now,
        via: KitchenVia.person,
      );
      took.add(KitchenTook.of(had.id, had.entry, had.createdAt, left));
      await _write(
        KitchenWrite(
          had.id,
          createdAt: had.createdAt,
          creates: false,
          entry: left,
        ),
      );
    }
    return KitchenTookOut(
      slot: slot,
      mark: mark,
      took: took,
      gaps: takes.gaps,
      planId: plan.id,
    );
  }

  Future<HadThisKitchenResult> _takeShared(
    HouseholdOpen home,
    SlotRef slot,
    MealMade mark,
    PlannedMeal meal,
    List<LoggedKitchenItem> items,
  ) async {
    final RecipeTakes takes = recipeTakes(
      meal,
      items,
      maxItems: householdTransactionDocs - 1,
    );
    final List<KitchenTook> took = <KitchenTook>[];
    final String? why;
    try {
      why = await cookInHousehold(
        remote!,
        home,
        CookWrite(
          slot: slot,
          uses: takes.uses,
          by: mark.by,
          at: mark.at,
          via: KitchenVia.person,
        ),
        took: took,
      );
    } on FirebaseException catch (e, stack) {
      if (e.code != 'unavailable') {
        reportError(e, stack, context: 'while taking a meal from the kitchen');
      }
      return const KitchenNotReached();
    }
    switch (why) {
      case null:
        break;
      case 'already_cooked':
        return const KitchenAlreadyCooked();
      default:
        return const KitchenNotReached();
    }
    final List<KitchenTaken> uses = <KitchenTaken>[
      for (final KitchenTook t in took)
        KitchenTaken(
          item: t.id,
          name: t.before.name,
          amount: t.amount,
          unit: t.before.unit,
          dish: meal.name,
          at: mark.at,
        ),
    ];
    if (uses.isNotEmpty) {
      unawaited(
        summaries
            ?.addUses(
              home,
              uid,
              uses,
              had: summary,
              profile: profile,
              now: mark.at,
            )
            .catchError((Object e, StackTrace stack) {
              reportError(
                e,
                stack,
                context: 'while noting the kitchen\'s uses',
              );
            }),
      );
    }
    return KitchenTookOut(slot: slot, mark: mark, took: took, gaps: takes.gaps);
  }

  /// [t] taken back: each item given back what it gave, recreated when it
  /// is gone, and the meal unmarked while the mark is still this tap's.
  /// [items] and [plan] are the kitchen and the week as this phone has them
  /// now, and [summary] this member's; a household reads the kitchen and
  /// the week in one transaction.
  Future<void> undo(
    KitchenTookOut t, {
    required List<LoggedKitchenItem>? items,
    required LoggedMealPlan? plan,
    HouseholdSummary? summary,
    required DateTime now,
  }) async {
    final HouseholdOpen? home = household;
    if (home != null) {
      await uncookInHousehold(remote!, home, t.slot, t.mark, t.took, now);
      final HouseholdSummary? had = summary ?? this.summary;
      if (had != null && t.took.isNotEmpty) {
        await summaries?.write(
          home,
          uid,
          had.withUses(<KitchenTaken>[
            for (final KitchenTaken u in had.uses)
              if (!(u.at.millisecondsSinceEpoch ==
                      t.mark.at.millisecondsSinceEpoch &&
                  sameName(u.dish ?? '') == sameName(t.slot.name)))
                u,
          ], now),
          exists: true,
        );
      }
      return;
    }
    final MealPlan? week = plan?.plan;
    final PlanDay? day = week?.dayOf(t.slot.day);
    final int at = day == null
        ? -1
        : MealPlan.cookedAt(day, t.slot.slot, t.slot.name);
    final MealMade? made = at < 0 ? null : day!.meals[at].made;
    if (made != null &&
        made.by == t.mark.by &&
        made.at.millisecondsSinceEpoch == t.mark.at.millisecondsSinceEpoch) {
      await _put(
        MealPlanWrite(
          plan!.id,
          creates: false,
          plan: week!.withMade(day!, at, null),
        ),
      );
    }
    final Map<String, LoggedKitchenItem> byId = <String, LoggedKitchenItem>{
      for (final LoggedKitchenItem i in items ?? const <LoggedKitchenItem>[])
        i.id: i,
    };
    for (final KitchenTook took in t.took) {
      // With no copy of the kitchen to hand, the item is as this tap left
      // it.
      final KitchenItem? held = items == null
          ? takeFrom(took.before, took.amount, now)
          : byId[took.id]?.entry;
      final KitchenItem? back = putBack(held, took, now);
      if (back == null) continue;
      await _write(
        KitchenWrite(
          took.id,
          createdAt: took.createdAt,
          creates: held == null,
          entry: back,
        ),
      );
    }
  }

  /// [w] made on this device now, followed to the server without waiting.
  Future<void> _write(KitchenWrite w) async {
    final SentWrite sent = await kitchen.write(uid, w);
    final RejectedWrites? r = rejected;
    unawaited(
      r == null
          ? sent.done.then((_) {}, onError: (Object _) {})
          : settleKitchen(r, sent, w),
    );
  }

  Future<void> _put(MealPlanWrite w) async {
    final SentWrite sent = await plans.write(uid, w);
    final RejectedWrites? r = rejected;
    unawaited(
      r == null
          ? sent.done.then((_) {}, onError: (Object _) {})
          : settleMealPlan(r, sent, w),
    );
  }
}
