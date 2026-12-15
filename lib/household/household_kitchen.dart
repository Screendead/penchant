// The kitchen and meal-plan stores of an account in a household: the same
// interfaces as the personal ones (kitchen_store.dart, meal_plan_store.dart),
// reading and writing `households/{hid}/kitchenItems` and `.../mealPlans`
// under the household key. kitchenStoreProvider and mealPlanStoreProvider
// pick these while the household is open.
//
// A KitchenWrite or MealPlanWrite carries a finished document computed from
// what its caller read, so it carries that copy's `rev` too (`baseRev`, from
// LoggedKitchenItem.rev or LoggedMealPlan.rev), and the store refuses it when
// the stored `rev` differs, rather than overwrite the other member's change.
// A write without one is checked against the `rev` the store's listener last
// delivered, which a caller holding an older copy while the listener runs
// slips past: such callers pass `baseRev`. A change to a stored document
// with neither is refused. Callers that can re-apply a change on the fresh
// copy use HouseholdService.changeKitchenItem and changeMealPlan instead.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/sealed.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// The error a household write's [SentWrite.done] fails with when the other
/// member changed the document since this phone last read it. The banner
/// names the write, and the next read shows the other member's version.
FirebaseException householdConflictError(String path) => FirebaseException(
  plugin: 'household',
  code: 'aborted',
  message: 'Changed on the other phone first: $path',
);

/// The associated data of a household plan's ticks envelope.
String householdTicksContext(String hid, String planId) =>
    '${sealContext(householdShelfPath(hid, HouseholdShelf.mealPlans), planId)}/$ticksField';

class _Revs {
  final Map<String, int> _seen = <String, int>{};

  void saw(Iterable<SealedRecord> records) {
    _seen
      ..clear()
      ..addEntries(records.map((SealedRecord r) => MapEntry(r.id, r.rev)));
  }

  int? of(String id) => _seen[id];

  void wrote(String id, int? rev) =>
      rev == null ? _seen.remove(id) : _seen[id] = rev;
}

/// The checks a household write makes against what is stored now, given the
/// `rev` it was made from ([base]): a change to a document the other member
/// deleted, or any write over a stored one made from nothing or from
/// another `rev`.
void _check(
  SealedRecord? current, {
  required int? base,
  required bool creates,
  required bool deletes,
  required String path,
}) {
  if (current == null) {
    if (!creates && !deletes) throw HouseholdConflict(path);
    return;
  }
  if (base == null || current.rev != base) throw HouseholdConflict(path);
}

// Marked handled at once: the caller follows it only after an await, and a
// conflict found before then would otherwise surface as an uncaught error.
Future<void> _done(Future<int?> change, _Revs revs, String id) {
  final Future<void> done = change.then(
    (int? rev) => revs.wrote(id, rev),
    onError: (Object e, StackTrace stack) => switch (e) {
      HouseholdConflict(:final String path) => Error.throwWithStackTrace(
        householdConflictError(path),
        stack,
      ),
      _ => Error.throwWithStackTrace(e, stack),
    },
  );
  done.ignore();
  return done;
}

class HouseholdKitchenStore implements KitchenStore {
  HouseholdKitchenStore(this._remote, this.household);

  final HouseholdRemote _remote;
  final HouseholdOpen household;
  final _Revs _revs = _Revs();

  String get _path =>
      householdShelfPath(household.hid, HouseholdShelf.kitchenItems);

  @override
  Stream<List<LoggedKitchenItem>> watch(String uid) {
    final HouseholdShelfOpener opener = HouseholdShelfOpener(
      household,
      HouseholdShelf.kitchenItems,
    );
    Future<LoggedKitchenItem?> open(SealedRecord r) => _open(opener, r);
    return _remote.watch(household.hid, HouseholdShelf.kitchenItems).asyncMap((
      List<SealedRecord> records,
    ) async {
      _revs.saw(records);
      return byPlace(await opener.openSnapshot(records, open));
    });
  }

  Future<LoggedKitchenItem?> _open(
    HouseholdShelfOpener opener,
    SealedRecord r,
  ) async {
    final KitchenItem? entry = KitchenItem.fromJson(await opener.json(r));
    if (entry == null) return null;
    return LoggedKitchenItem(
      entry,
      id: r.id,
      createdAt: r.createdAt ?? entry.at,
      rev: r.rev,
    );
  }

  @override
  String newId() => _remote.newId();

  @override
  Future<SentWrite> write(String uid, KitchenWrite change) async {
    final KitchenItem? entry = change.entry;
    final int? base = change.baseRev ?? _revs.of(change.id);
    final String path = '$_path/${change.id}';
    final Future<int?> sent = _remote.change(
      household.hid,
      HouseholdShelf.kitchenItems,
      change.id,
      (SealedRecord? current) async {
        _check(
          current,
          base: base,
          creates: change.creates,
          deletes: entry == null,
          path: path,
        );
        if (entry == null) return current == null ? null : const SealedDelete();
        return SealedPut(
          await sealHouseholdJson(
            household,
            HouseholdShelf.kitchenItems,
            change.id,
            entry.toJson(),
          ),
          createdAt: change.createdAt,
        );
      },
    );
    return SentWrite(
      _done(sent, _revs, change.id),
      collection: _path,
      id: change.id,
      op: entry == null
          ? WriteOp.delete
          : change.creates
          ? WriteOp.create
          : WriteOp.update,
    );
  }
}

class HouseholdMealPlanStore implements MealPlanStore {
  HouseholdMealPlanStore(this._remote, this.household);

  final HouseholdRemote _remote;
  final HouseholdOpen household;
  final _Revs _revs = _Revs();

  String get _path =>
      householdShelfPath(household.hid, HouseholdShelf.mealPlans);

  /// A household's plan lives under its Monday, whatever id the caller made.
  static String weekId(DateTime weekStart) => dayKey(startOfDay(weekStart));

  @override
  Stream<List<LoggedMealPlan>> watch(String uid, DateTime since) {
    final HouseholdShelfOpener opener = HouseholdShelfOpener(
      household,
      HouseholdShelf.mealPlans,
    );
    Future<LoggedMealPlan?> open(SealedRecord r) => _open(opener, r);
    return _remote
        .watch(household.hid, HouseholdShelf.mealPlans, fromId: weekId(since))
        .asyncMap((List<SealedRecord> records) async {
          _revs.saw(records);
          return planByWeek(await opener.openSnapshot(records, open));
        });
  }

  Future<LoggedMealPlan?> _open(
    HouseholdShelfOpener opener,
    SealedRecord r,
  ) async {
    final MealPlan? plan = MealPlan.fromJson(await opener.json(r));
    if (plan == null) return null;
    return LoggedMealPlan(
      plan,
      id: r.id,
      createdAt: r.createdAt ?? plan.weekStart,
      rev: r.rev,
      storedTicks: await _ticks(opener, r),
    );
  }

  String _ticksContext(String id) => householdTicksContext(household.hid, id);

  Future<ShoppingTicks?> _ticks(
    HouseholdShelfOpener opener,
    SealedRecord r,
  ) async {
    final Uint8List? envelope = r.ticks;
    if (envelope == null) return null;
    try {
      return ShoppingTicks.fromJson(
        await opener.besideFile(envelope, context: _ticksContext(r.id)),
      );
    } on Object catch (e, stack) {
      diag.event(DiagCode.sealedOpenFailed, <String, Object>{
        'collection': DiagReason('household.mealPlans.ticks'),
        'doc': DiagId(r.id),
        'error': DiagReason(e.runtimeType.toString()),
      });
      reportError(e, stack, context: 'while opening a household plan\'s ticks');
      return null;
    }
  }

  @override
  String newId() => _remote.newId();

  /// Writes the week's one document whether or not [MealPlanWrite.creates]:
  /// both coaches may plan the same week, and the later replaces the
  /// earlier only if it was planned from it.
  @override
  Future<SentWrite> write(String uid, MealPlanWrite change) async {
    final String id = weekId(change.plan.weekStart);
    final int? base = change.baseRev ?? _revs.of(id);
    final String path = '$_path/$id';
    final Future<int?> sent = _remote.change(
      household.hid,
      HouseholdShelf.mealPlans,
      id,
      (SealedRecord? current) async {
        _check(current, base: base, creates: true, deletes: false, path: path);
        return SealedPut(
          await sealHouseholdJson(
            household,
            HouseholdShelf.mealPlans,
            id,
            change.plan.toJson(),
          ),
          createdAt: startOfDay(change.plan.weekStart),
        );
      },
    );
    return SentWrite(
      _done(sent, _revs, id),
      collection: _path,
      id: id,
      op: base == null ? WriteOp.create : WriteOp.update,
    );
  }

  // Not a transaction: the rules let `ticks` change alone without the rev,
  // so the tick queues offline (docs/fitness/coach-kitchen.md, "Ticks").
  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) async {
    final Uint8List envelope = await household.sealer.sealFile(
      utf8.encode(jsonEncode(ticks.toJson())),
      context: _ticksContext(planId),
    );
    return SentWrite(
      _remote.putTicks(household.hid, planId, envelope),
      collection: _path,
      id: planId,
      op: WriteOp.update,
    );
  }
}

/// The household's children at `households/{hid}/dependents`, rev-checked
/// as its kitchen items are.
class HouseholdDependentStore implements DependentStore {
  HouseholdDependentStore(this._remote, this.household);

  final HouseholdRemote _remote;
  final HouseholdOpen household;
  final _Revs _revs = _Revs();

  String get _path =>
      householdShelfPath(household.hid, HouseholdShelf.dependents);

  @override
  Stream<List<LoggedDependent>> watch(String uid) {
    final HouseholdShelfOpener opener = HouseholdShelfOpener(
      household,
      HouseholdShelf.dependents,
    );
    Future<LoggedDependent?> open(SealedRecord r) => _open(opener, r);
    return _remote.watch(household.hid, HouseholdShelf.dependents).asyncMap((
      List<SealedRecord> records,
    ) async {
      _revs.saw(records);
      return oldestFirst(await opener.openSnapshot(records, open));
    });
  }

  Future<LoggedDependent?> _open(
    HouseholdShelfOpener opener,
    SealedRecord r,
  ) async {
    final Dependent? entry = Dependent.fromJson(await opener.json(r));
    if (entry == null) return null;
    return LoggedDependent(
      entry,
      id: r.id,
      createdAt: r.createdAt ?? entry.at,
      rev: r.rev,
    );
  }

  @override
  String newId() => _remote.newId();

  @override
  Future<SentWrite> write(String uid, DependentWrite change) async {
    final Dependent? entry = change.entry;
    final int? base = change.baseRev ?? _revs.of(change.id);
    final String path = '$_path/${change.id}';
    final Future<int?> sent = _remote.change(
      household.hid,
      HouseholdShelf.dependents,
      change.id,
      (SealedRecord? current) async {
        _check(
          current,
          base: base,
          creates: change.creates,
          deletes: entry == null,
          path: path,
        );
        if (entry == null) return current == null ? null : const SealedDelete();
        return SealedPut(
          await sealHouseholdJson(
            household,
            HouseholdShelf.dependents,
            change.id,
            entry.toJson(),
          ),
          createdAt: change.createdAt,
        );
      },
    );
    return SentWrite(
      _done(sent, _revs, change.id),
      collection: _path,
      id: change.id,
      op: entry == null
          ? WriteOp.delete
          : change.creates
          ? WriteOp.create
          : WriteOp.update,
    );
  }
}

/// [UnavailableKitchenStore]'s twin for the children.
class UnavailableDependentStore implements DependentStore {
  UnavailableDependentStore({this.error});

  final Object? error;
  final UnavailableKitchenStore _ids = UnavailableKitchenStore();

  @override
  Stream<List<LoggedDependent>> watch(String uid) {
    final Object? e = error;
    return e == null
        ? StreamController<List<LoggedDependent>>().stream
        : Stream<List<LoggedDependent>>.error(e);
  }

  @override
  String newId() => _ids.newId();

  @override
  Future<SentWrite> write(String uid, DependentWrite change) async =>
      throw const CoachStateRefused('no_key');
}

/// The stores while the household is loading or its key will not open
/// here: nothing is read (the providers stay loading) and every write is
/// refused, so nothing meant for the household lands in the personal
/// kitchen.
class UnavailableKitchenStore implements KitchenStore, MealPlanStore {
  /// With [error], the household could not be looked up, and reads fail
  /// with it rather than wait for ever.
  UnavailableKitchenStore({this.error});

  final Object? error;
  final Random _random = Random.secure();

  @override
  Stream<Never> watch(String uid, [DateTime? since]) {
    final Object? e = error;
    return e == null
        ? StreamController<Never>().stream
        : Stream<Never>.error(e);
  }

  @override
  String newId() => String.fromCharCodes(
    List<int>.generate(20, (_) => _alphabet.codeUnitAt(_random.nextInt(62))),
  );

  @override
  Future<SentWrite> write(String uid, Object change) async =>
      throw const CoachStateRefused('no_key');
  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) async =>
      throw const CoachStateRefused('no_key');
}

const String _alphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// One of the household's batches: a saved food either member's coach
/// cooked (`households/{hid}/batches`), with its document's id and `rev`.
class LoggedBatch {
  const LoggedBatch(this.food, {required this.id, required this.rev});

  final Food food;
  final String id;
  final int rev;
}

/// The household's batches. A batch saved under the name of one already
/// there replaces it at its id, whoever saved it: saving it again is how a
/// batch is corrected, so it is no stale copy to refuse.
class HouseholdBatchStore {
  HouseholdBatchStore(this._remote, this.household);

  final HouseholdRemote _remote;
  final HouseholdOpen household;

  String get _path => householdShelfPath(household.hid, HouseholdShelf.batches);

  Stream<List<LoggedBatch>> watch() {
    final HouseholdShelfOpener opener = _opener();
    return _remote
        .watch(household.hid, HouseholdShelf.batches)
        .asyncMap((List<SealedRecord> records) => _openAll(opener, records));
  }

  Future<List<LoggedBatch>> list() async => _openAll(
    _opener(),
    await _remote.list(household.hid, HouseholdShelf.batches),
  );

  HouseholdShelfOpener _opener() =>
      HouseholdShelfOpener(household, HouseholdShelf.batches);

  Future<List<LoggedBatch>> _openAll(
    HouseholdShelfOpener opener,
    List<SealedRecord> records,
  ) => opener.openSnapshot(
    records,
    (SealedRecord r) async => switch (Food.fromJson(await opener.json(r))) {
      final Food food => LoggedBatch(food, id: r.id, rev: r.rev),
      null => null,
    },
  );

  /// Saves [food], or deletes the batch called [deletes].
  Future<SentWrite> write({Food? food, String? deletes}) async {
    final String name = (food?.name ?? deletes!).trim().toLowerCase();
    final String? had = (await list())
        .where((LoggedBatch b) => b.food.name.trim().toLowerCase() == name)
        .firstOrNull
        ?.id;
    final String id = had ?? _remote.newId();
    final Future<int?> sent = food == null && had == null
        ? Future<int?>.value()
        : _remote.change(household.hid, HouseholdShelf.batches, id, (
            SealedRecord? current,
          ) async {
            if (food == null) {
              return current == null ? null : const SealedDelete();
            }
            return SealedPut(
              await sealHouseholdJson(
                household,
                HouseholdShelf.batches,
                id,
                food.toJson(),
              ),
              createdAt: current?.createdAt ?? food.at,
            );
          });
    final Future<void> done = sent.then<void>((_) {});
    done.ignore();
    return SentWrite(
      done,
      collection: _path,
      id: id,
      op: food == null
          ? WriteOp.delete
          : had == null
          ? WriteOp.create
          : WriteOp.update,
    );
  }
}
