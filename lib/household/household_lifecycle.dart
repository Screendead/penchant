// What the account's own lifecycle does with its household
// (docs/design/household.md, "Account deletion" and "Backup, restore,
// export"): deletion leaves it first, a backup carries it as stored, and an
// export opens it.

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/account/account.dart' show StoredDocument;
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

/// Leaves [record], or deletes it and everything in it when [uid] is its last
/// member. Invites cannot be listed, so live ones are left to expire and the
/// server's daily cleanup deletes them.
Future<void> leaveOrDissolve(
  HouseholdRemote remote,
  HouseholdRecord record,
  String uid,
) async {
  try {
    await (record.members.length <= 1 && record.members.contains(uid)
        ? remote.dissolve(hid: record.hid, uid: uid)
        : remote.leave(hid: record.hid, uid: uid));
  } on FirebaseException catch (e, stack) {
    // The SDK sends a batch again when its answer is lost after the commit,
    // and the rules refuse a leave or dissolve that already happened: it is
    // done when the household, read from the server, no longer holds [uid].
    if (e.code != 'permission-denied' ||
        await _stillIn(remote, record.hid, uid)) {
      Error.throwWithStackTrace(e, stack);
    }
  }
}

Future<bool> _stillIn(HouseholdRemote remote, String hid, String uid) async {
  try {
    return (await remote.household(hid))?.members.contains(uid) ?? false;
  } on Object {
    return true;
  }
}

/// Leaves every household [uid] is in (two while a move is unfinished),
/// whether or not this device can open it. [beforeCommit] runs before the
/// first write. Returns how many it left.
Future<int> leaveEveryHousehold(
  HouseholdRemote remote,
  String uid, {
  void Function()? beforeCommit,
}) async {
  final List<HouseholdRecord> records = await remote.householdsOnce(uid);
  for (final HouseholdRecord record in records) {
    beforeCommit?.call();
    await leaveOrDissolve(remote, record, uid);
  }
  return records.length;
}

/// One household as a backup carries it: the member's own wrap and summary
/// and the shelves' documents exactly as stored, envelopes unopened.
class HouseholdBackup {
  const HouseholdBackup({
    required this.hid,
    required this.keyID,
    required this.wrapped,
    required this.shelves,
    this.summary,
  });

  final String hid;
  final String keyID;

  /// The household key under the member's journal key, bound to [hid] and
  /// the backup's uid.
  final Uint8List wrapped;

  /// The member's own summary envelope; never the other member's.
  final Uint8List? summary;

  /// By [HouseholdShelf.name]; each document's data holds `rev`, `sealed`
  /// and, when stamped, `createdAt`.
  final Map<String, List<StoredDocument>> shelves;

  int get documentCount =>
      shelves.values.fold(0, (int n, List<StoredDocument> d) => n + d.length);
}

/// The household as an export shows it: opened, the member's own summary
/// only.
class HouseholdExport {
  const HouseholdExport({
    required this.kitchen,
    required this.plans,
    this.summary,
    this.children = const <Map<String, Object?>>[],
    this.batches = const <Map<String, Object?>>[],
  });

  final List<LoggedKitchenItem> kitchen;
  final List<LoggedMealPlan> plans;
  final Map<String, Object?>? summary;

  /// The children the household cooks for, each as stored.
  final List<Map<String, Object?>> children;

  /// The batches it cooked, each saved food as stored.
  final List<Map<String, Object?>> batches;

  bool get isEmpty =>
      kitchen.isEmpty &&
      plans.isEmpty &&
      summary == null &&
      children.isEmpty &&
      batches.isEmpty;
}

/// The household work [Account] does on deletion, backup and export.
abstract interface class AccountHouseholds {
  /// Leaves every household [uid] is in; [beforeCommit] runs before the
  /// first write.
  Future<void> leaveAll(String uid, {required void Function() beforeCommit});

  /// The household this device can open, as stored, and while a move is
  /// unfinished the one it is moving from; empty when there is none or it
  /// will not open here (a backup could not open it either).
  Future<List<HouseholdBackup>> stored(String uid);

  /// The household opened, or null when there is none or it will not open.
  Future<HouseholdExport?> opened(String uid);
}

class ServiceAccountHouseholds implements AccountHouseholds {
  ServiceAccountHouseholds(this._service, this._journalKey);

  final HouseholdService Function() _service;
  final JournalKey? Function() _journalKey;

  @override
  Future<void> leaveAll(String uid, {required void Function() beforeCommit}) =>
      leaveEveryHousehold(_service().remote, uid, beforeCommit: beforeCommit);

  Future<List<HouseholdOpen>> _open(String uid) async {
    final HouseholdService service = _service();
    final HouseholdState state = await service.resolve(
      await service.remote.householdsOnce(uid),
      uid: uid,
      journalKey: _journalKey(),
    );
    if (state is! HouseholdOpen) return const <HouseholdOpen>[];
    return <HouseholdOpen>[state, ?state.movingFrom];
  }

  @override
  Future<List<HouseholdBackup>> stored(String uid) async {
    final HouseholdRemote remote = _service().remote;
    return <HouseholdBackup>[
      for (final HouseholdOpen h in await _open(uid))
        if (await remote.wrap(h.hid, uid) case final Uint8List wrapped)
          HouseholdBackup(
            hid: h.hid,
            keyID: h.record.keyID,
            wrapped: wrapped,
            summary: await remote.summary(h.hid, uid),
            shelves: <String, List<StoredDocument>>{
              for (final HouseholdShelf shelf in HouseholdShelf.values)
                shelf.name: <StoredDocument>[
                  for (final SealedRecord r in await remote.list(h.hid, shelf))
                    (
                      id: r.id,
                      data: <String, dynamic>{
                        'rev': r.rev,
                        sealedField: Blob(r.sealed),
                        if (r.createdAt case final DateTime at)
                          'createdAt': Timestamp.fromDate(at),
                      },
                    ),
                ],
            },
          ),
    ];
  }

  @override
  Future<HouseholdExport?> opened(String uid) async {
    final List<HouseholdOpen> open = await _open(uid);
    if (open.isEmpty) return null;
    final HouseholdRemote remote = _service().remote;
    // A move keeps every id, so the fresh household's copy wins.
    final Map<String, LoggedKitchenItem> kitchen =
        <String, LoggedKitchenItem>{};
    final Map<String, LoggedMealPlan> plans = <String, LoggedMealPlan>{};
    final Map<String, Map<String, Object?>> children =
        <String, Map<String, Object?>>{};
    final Map<String, Map<String, Object?>> batches =
        <String, Map<String, Object?>>{};
    for (final HouseholdOpen h in open) {
      for (final SealedRecord r in await remote.list(
        h.hid,
        HouseholdShelf.batches,
      )) {
        if (batches.containsKey(r.id)) continue;
        if (Food.fromJson(await openHouseholdJson(h, HouseholdShelf.batches, r))
            case final Food f) {
          batches[r.id] = f.toJson();
        }
      }
      for (final SealedRecord r in await remote.list(
        h.hid,
        HouseholdShelf.dependents,
      )) {
        if (children.containsKey(r.id)) continue;
        if (Dependent.fromJson(
              await openHouseholdJson(h, HouseholdShelf.dependents, r),
            )
            case final Dependent d) {
          children[r.id] = d.toJson();
        }
      }
      for (final SealedRecord r in await remote.list(
        h.hid,
        HouseholdShelf.kitchenItems,
      )) {
        if (kitchen.containsKey(r.id)) continue;
        final KitchenItem? item = KitchenItem.fromJson(
          await openHouseholdJson(h, HouseholdShelf.kitchenItems, r),
        );
        if (item == null) continue;
        kitchen[r.id] = LoggedKitchenItem(
          item,
          id: r.id,
          createdAt: r.createdAt ?? item.at,
          rev: r.rev,
        );
      }
      for (final SealedRecord r in await remote.list(
        h.hid,
        HouseholdShelf.mealPlans,
      )) {
        if (plans.containsKey(r.id)) continue;
        final MealPlan? plan = MealPlan.fromJson(
          await openHouseholdJson(h, HouseholdShelf.mealPlans, r),
        );
        if (plan == null) continue;
        plans[r.id] = LoggedMealPlan(
          plan,
          id: r.id,
          createdAt: r.createdAt ?? plan.weekStart,
          rev: r.rev,
        );
      }
    }
    return HouseholdExport(
      kitchen: byPlace(kitchen.values),
      plans: planByWeek(plans.values),
      summary: await _summary(open.first, uid),
      children: children.values.toList(),
      batches: batches.values.toList(),
    );
  }

  Future<Map<String, Object?>?> _summary(HouseholdOpen h, String uid) async {
    final Uint8List? sealed = await _service().remote.summary(h.hid, uid);
    if (sealed == null) return null;
    try {
      final Uint8List bytes = await h.sealer.openFile(
        sealed,
        context: householdSummaryContext(h.hid, uid),
      );
      return (jsonDecode(utf8.decode(bytes)) as Map<Object?, Object?>)
          .cast<String, Object?>();
    } catch (e, stack) {
      reportError(e, stack, context: 'while opening a household summary');
      return null;
    }
  }
}
