// Shopping ticks in a household (docs/fitness/coach-kitchen.md, "Ticks in a
// household"). A tick is a plain write of the plan's sealed `ticks`, which
// queues offline; the shared kitchen changes only in a `rev`-checked
// transaction, which never runs offline. So in a household a tick puts its
// kitchen change in the ticks as a pending delta (PendingKitchen), and this
// applies it once there is a connection: one transaction reads the plan's
// ticks, the items and `settings/ticksApplied`, puts each pending change on
// its item as stored then, adds its id to that ledger and writes the ticks
// without it. The ticks are written whole by whichever phone ticks last, so a
// phone working from an older copy can write an applied change back; the
// ledger is what keeps it from landing twice.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';

/// The most items one transaction applies changes to: with the plan and
/// the ledger, each write's rule reading the household once, under the 20
/// access calls a transaction may make.
const int pendingItemsPerTransaction = 12;

/// The ids the ledger keeps, newest last: a stale copy older than this many
/// applied changes could land one twice.
const int ticksAppliedKept = 300;

const ShelfDoc _ledgerDoc = (HouseholdShelf.settings, householdTicksAppliedDoc);

/// Applies the kitchen changes waiting in the ticks of household plan
/// [planId]. Waits for this app's queued writes to reach the server first.
/// Returns how many it applied; throws when the server cannot be reached.
Future<int> applyPendingTicks(
  HouseholdService service,
  HouseholdOpen household,
  String planId, {
  DateTime Function() now = DateTime.now,
}) async {
  final HouseholdRemote remote = service.remote;
  await remote.waitForPendingWrites();
  int applied = 0;
  for (int round = 0; round < maxPendingKitchen; round++) {
    final ShoppingTicks? seen = await _storedTicks(
      household,
      planId,
      (await remote.list(
        household.hid,
        HouseholdShelf.mealPlans,
      )).where((SealedRecord r) => r.id == planId).firstOrNull?.ticks,
    );
    if (seen == null || seen.pending.isEmpty) return applied;
    final List<String> items = <String>{
      for (final PendingKitchen p in seen.pending) p.item,
    }.take(pendingItemsPerTransaction).toList();
    int done = 0;
    int progress = 0;
    await remote.changeWithTicks(
      household.hid,
      planId,
      <ShelfDoc>[
        for (final String id in items) (HouseholdShelf.kitchenItems, id),
        _ledgerDoc,
      ],
      (Uint8List? envelope, Map<ShelfDoc, SealedRecord?> current) async {
        done = 0;
        progress = 0;
        final ShoppingTicks? ticks = await _storedTicks(
          household,
          planId,
          envelope,
        );
        if (ticks == null || ticks.pending.isEmpty) return null;
        final List<String> ledger = await _ledger(
          household,
          current[_ledgerDoc],
        );
        final Set<String> seenIds = ledger.toSet();
        final Map<String, KitchenItem?> was = <String, KitchenItem?>{
          for (final String id in items)
            id: await _item(
              household,
              current[(HouseholdShelf.kitchenItems, id)],
            ),
        };
        final Map<String, KitchenItem?> next = <String, KitchenItem?>{...was};
        final Set<String> consumed = <String>{};
        final DateTime at = now();
        for (final PendingKitchen p in ticks.pending) {
          if (seenIds.contains(p.id)) {
            consumed.add(p.id);
            continue;
          }
          // Each item's changes land in order; one whose item was not read
          // this time waits for the next round, as do those after it.
          if (!next.containsKey(p.item)) break;
          next[p.item] = p.applyTo(next[p.item], at);
          consumed.add(p.id);
          ledger.add(p.id);
          done++;
        }
        if (consumed.isEmpty) return null;
        progress = consumed.length;
        final Map<ShelfDoc, SealedChange> writes = <ShelfDoc, SealedChange>{};
        for (final String id in items) {
          final KitchenItem? before = was[id];
          final KitchenItem? after = next[id];
          if (identical(before, after)) continue;
          final ShelfDoc doc = (HouseholdShelf.kitchenItems, id);
          writes[doc] = after == null
              ? const SealedDelete()
              : SealedPut(
                  await sealHouseholdJson(
                    household,
                    HouseholdShelf.kitchenItems,
                    id,
                    after.toJson(),
                  ),
                  createdAt: current[doc]?.createdAt ?? at,
                );
        }
        writes[_ledgerDoc] = SealedPut(
          await sealHouseholdJson(
            household,
            HouseholdShelf.settings,
            householdTicksAppliedDoc,
            <String, Object?>{
              'v': 1,
              'ids': ledger.length > ticksAppliedKept
                  ? ledger.sublist(ledger.length - ticksAppliedKept)
                  : ledger,
            },
          ),
          createdAt: current[_ledgerDoc]?.createdAt ?? at,
        );
        return TicksChange(
          await household.sealer.sealFile(
            utf8.encode(jsonEncode(ticks.withoutPending(consumed).toJson())),
            context: householdTicksContext(household.hid, planId),
          ),
          writes,
        );
      },
    );
    applied += done;
    if (progress == 0) return applied;
  }
  return applied;
}

Future<ShoppingTicks?> _storedTicks(
  HouseholdOpen household,
  String planId,
  Uint8List? envelope,
) async {
  if (envelope == null) return null;
  try {
    return ShoppingTicks.fromJson(
      await openStateFile(
        household.sealer,
        envelope,
        context: householdTicksContext(household.hid, planId),
      ),
    );
  } on Object catch (e, stack) {
    diag.event(DiagCode.sealedOpenFailed, <String, Object>{
      'collection': DiagReason('household.mealPlans.ticks'),
      'doc': DiagId(planId),
      'error': DiagReason(e.runtimeType.toString()),
    });
    reportError(e, stack, context: 'while opening a household plan\'s ticks');
    return null;
  }
}

Future<List<String>> _ledger(HouseholdOpen household, SealedRecord? r) async {
  if (r == null) return <String>[];
  final Object? json = await openHouseholdJson(
    household,
    HouseholdShelf.settings,
    r,
  );
  final Object? ids = json is Map ? json['ids'] : null;
  return <String>[
    if (ids is List)
      for (final Object? id in ids)
        if (id is String) id,
  ];
}

Future<KitchenItem?> _item(HouseholdOpen household, SealedRecord? r) async =>
    r == null
    ? null
    : KitchenItem.fromJson(
        await openHouseholdJson(household, HouseholdShelf.kitchenItems, r),
      );

/// Runs [applyPendingTicks] at most once at a time per plan, again after a
/// run when asked meanwhile, and remembers the plans whose run failed for
/// [retry].
class HouseholdTicks {
  HouseholdTicks(this._service);

  final HouseholdService _service;
  final Map<String, Future<void>> _running = <String, Future<void>>{};
  final Set<String> _again = <String>{};
  final Map<String, (HouseholdOpen, String)> _failed =
      <String, (HouseholdOpen, String)>{};

  Future<void> apply(HouseholdOpen household, String planId) {
    final String key = '${household.hid}/$planId';
    final Future<void>? running = _running[key];
    if (running != null) {
      _again.add(key);
      return running;
    }
    _failed.remove(key);
    final Future<void> run = () async {
      try {
        do {
          _again.remove(key);
          await applyPendingTicks(_service, household, planId);
        } while (_again.contains(key));
      } on Object catch (e, stack) {
        _failed[key] = (household, planId);
        if (!(e is FirebaseException &&
            (e.code == 'unavailable' || e.code == 'aborted'))) {
          reportError(e, stack, context: 'while applying shopping ticks');
        }
      } finally {
        _running.remove(key);
      }
    }();
    _running[key] = run;
    return run;
  }

  /// Runs again each plan whose run failed: on resume.
  void retry() {
    for (final (HouseholdOpen h, String planId) in _failed.values.toList()) {
      unawaited(apply(h, planId));
    }
  }
}

final Provider<HouseholdTicks> householdTicksProvider =
    Provider<HouseholdTicks>(
      (Ref ref) => HouseholdTicks(ref.watch(householdServiceProvider)),
    );

/// Applies what waits in the open household's plans whenever they arrive
/// with changes pending: after a restart, or the other member's offline
/// ticks. The app listens to it for as long as someone is signed in.
final Provider<void> householdTicksKeeperProvider = Provider.autoDispose<void>((
  ref,
) {
  final HouseholdState? h = ref.watch(householdProvider).value;
  if (h is! HouseholdOpen) return;
  final List<LoggedMealPlan>? plans = ref.watch(mealPlansProvider).value;
  if (plans == null) return;
  final HouseholdTicks ticks = ref.read(householdTicksProvider);
  for (final LoggedMealPlan p in plans) {
    if (p.storedTicks?.pending.isNotEmpty ?? false) {
      unawaited(ticks.apply(h, p.id));
    }
  }
});
