// Where the week's meals live (docs/fitness/coach-kitchen.md, "Storage"):
// `mealPlans/{id}`, each one [MealPlan] sealed with the file envelope, beside
// plaintext `ownerID` and `createdAt`, the plan's Monday at local midnight, so
// the document says only which week it is for. In a household
// [mealPlanStoreProvider] gives the household's store instead
// (lib/household/household_kitchen.dart): one plan a week at
// `households/{hid}/mealPlans/{yyyy-MM-dd}`, sealed with the household key.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One plan written to document [id]: a new one when [creates], else in
/// place of what it held.
class MealPlanWrite {
  const MealPlanWrite(
    this.id, {
    required this.creates,
    required this.plan,
    this.baseRev,
  });

  final String id;
  final bool creates;
  final MealPlan plan;

  /// The household plan's [LoggedMealPlan.rev] this one was made from
  /// ([KitchenWrite.baseRev]).
  final int? baseRev;

  /// The banner's line when the server refuses it. The queued-write journal
  /// keeps it in plain text, so it names the week alone.
  String get refused {
    final DateTime m = plan.weekStart;
    return 'Not saved: the meal plan for the week of '
        '${m.day} ${_months[m.month - 1]}';
  }
}

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

abstract interface class MealPlanStore {
  /// The plans of weeks from [since]'s, one a week (planByWeek), oldest
  /// first. One that will not open is left out.
  Stream<List<LoggedMealPlan>> watch(String uid, DateTime since);

  String newId();

  /// Throws [CoachStateRefused] `no_key` when this device has no journal
  /// key. The write returned is made on this device at once;
  /// [settleMealPlan] follows it to the server.
  Future<SentWrite> write(String uid, MealPlanWrite change);

  /// Replaces plan [planId]'s shopping list ticks with [ticks]: a plain
  /// update of the `ticks` field alone, so it queues offline. Throws
  /// [CoachStateRefused] `no_key` as [write].
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks);
}

/// The ticks' associated data: the plan document's path and the field, so
/// neither envelope opens as the other.
String ticksContext(String planId) =>
    '${sealContext(mealPlansCollection, planId)}/$ticksField';

const String ticksField = 'ticks';

class FirestoreMealPlanStore implements MealPlanStore {
  FirestoreMealPlanStore(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  @override
  Stream<List<LoggedMealPlan>> watch(String uid, DateTime since) {
    final SealedOpener opener = SealedOpener(_sealer);
    // Named, not mealPlansCollection: test/firestore_indexes_test.dart reads
    // the collection of each query from its literal.
    return _firestore
        .collection('mealPlans')
        .where('ownerID', isEqualTo: uid)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .orderBy('createdAt', descending: true)
        .snapshots()
        .asyncMap(
          (QuerySnapshot<Map<String, dynamic>> snapshot) async => planByWeek(
            await opener.openSnapshot(
              snapshot.docs,
              (String id, Map<String, dynamic> data) => _open(opener, id, data),
            ),
          ),
        );
  }

  Future<LoggedMealPlan?> _open(
    SealedOpener opener,
    String id,
    Map<String, dynamic> data,
  ) async {
    final MealPlan? plan = MealPlan.fromJson(
      await opener.open(mealPlansCollection, id, data),
    );
    if (plan == null) return null;
    return LoggedMealPlan(
      plan,
      id: id,
      storedTicks: await _ticks(opener, id, data[ticksField]),
      createdAt: switch (data['createdAt']) {
        final Timestamp t => t.toDate(),
        _ => plan.weekStart,
      },
    );
  }

  // Ticks that will not open are none: they only ever save a few taps.
  Future<ShoppingTicks?> _ticks(
    SealedOpener opener,
    String id,
    Object? envelope,
  ) async {
    if (envelope is! Blob || _sealer is! FileSealer) return null;
    try {
      return ShoppingTicks.fromJson(
        await opener.openBesideFile(envelope.bytes, context: ticksContext(id)),
      );
    } on Object catch (e, stack) {
      diag.event(DiagCode.sealedOpenFailed, <String, Object>{
        'collection': DiagReason('mealPlans.ticks'),
        'doc': DiagId(id),
        'error': DiagReason(e.runtimeType.toString()),
      });
      reportError(e, stack, context: 'while opening a plan\'s ticks');
      return null;
    }
  }

  @override
  String newId() => _firestore.collection(mealPlansCollection).doc().id;

  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) async {
    final FieldSealer? sealer = _sealer;
    if (sealer is! FileSealer) throw const CoachStateRefused('no_key');
    final Uint8List envelope = await (sealer as FileSealer).sealFile(
      utf8.encode(jsonEncode(ticks.toJson())),
      context: ticksContext(planId),
    );
    return SentWrite(
      _firestore.collection(mealPlansCollection).doc(planId).update(
        <String, Object?>{ticksField: Blob(envelope)},
      ),
      collection: mealPlansCollection,
      id: planId,
      op: WriteOp.update,
    );
  }

  @override
  Future<SentWrite> write(String uid, MealPlanWrite change) async {
    final DocumentReference<Map<String, dynamic>> doc = _firestore
        .collection(mealPlansCollection)
        .doc(change.id);
    final FieldSealer? sealer = _sealer;
    if (sealer is! FileSealer) throw const CoachStateRefused('no_key');
    final Uint8List envelope = await (sealer as FileSealer).sealFile(
      utf8.encode(jsonEncode(change.plan.toJson())),
      context: sealContext(mealPlansCollection, change.id),
    );
    final Future<void> sent = change.creates
        ? doc.set(<String, Object?>{
            sealedField: Blob(envelope),
            'ownerID': uid,
            'createdAt': startOfDay(change.plan.weekStart),
          })
        : doc.update(<String, Object?>{sealedField: Blob(envelope)});
    return SentWrite(
      sent,
      collection: mealPlansCollection,
      id: change.id,
      op: change.creates ? WriteOp.create : WriteOp.update,
    );
  }
}

/// Follows [sent], which [change] became, to the server's answer: a refusal,
/// however late, is named in the banner. False when it was refused before
/// the write timeout.
Future<bool> settleMealPlan(
  RejectedWrites rejected,
  SentWrite sent,
  MealPlanWrite change,
) async {
  final bool creates = sent.op == WriteOp.create;
  final void Function(FirebaseException) report = rejected.reporter(
    change.refused,
    creates: creates ? sent.id : null,
    changes: creates ? null : sent.id,
  );
  try {
    if (isHouseholdShelfPath(sent.collection)) {
      return await settleWrite(sent.done, onRejectedLater: report);
    }
    await rejected.settle(sent, change.refused);
    return true;
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while writing a meal plan');
    report(e);
    return false;
  }
}

const String ticksRefused = 'Not saved: a tick on the shopping list';

/// [settleMealPlan] for a [MealPlanStore.writeTicks].
Future<bool> settleTicks(RejectedWrites rejected, SentWrite sent) async {
  final void Function(FirebaseException) report = rejected.reporter(
    ticksRefused,
    changes: sent.id,
  );
  try {
    // The queued-write journal reconciles personal collections only.
    if (isHouseholdShelfPath(sent.collection)) {
      return await settleWrite(sent.done, onRejectedLater: report);
    }
    await rejected.settle(sent, ticksRefused);
    return true;
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while writing shopping list ticks');
    report(e);
    return false;
  }
}

/// The person's own plans, or their household's while they are in one, as
/// [kitchenStoreProvider] chooses.
final Provider<MealPlanStore> mealPlanStoreProvider = Provider<MealPlanStore>((
  Ref ref,
) {
  if (ref.watch(sealerProvider) == null) {
    return ref.watch(personalMealPlanStoreProvider);
  }
  return switch (ref.watch(householdProvider)) {
    AsyncData(value: NoHousehold()) => ref.watch(personalMealPlanStoreProvider),
    AsyncData(value: final HouseholdOpen open) => HouseholdMealPlanStore(
      ref.watch(householdRemoteProvider),
      open,
    ),
    AsyncError(:final Object error) => UnavailableKitchenStore(error: error),
    _ => UnavailableKitchenStore(),
  };
});

/// The person's own plans whether or not they are in a household
/// ([personalKitchenStoreProvider]).
final Provider<MealPlanStore> personalMealPlanStoreProvider =
    Provider<MealPlanStore>(
      (Ref ref) => FirestoreMealPlanStore(
        FirebaseFirestore.instance,
        ref.watch(sealerProvider),
      ),
    );

final mealPlansForUserProvider = StreamProvider.autoDispose
    .family<List<LoggedMealPlan>, ({String uid, DateTime since})>(
      retry: firestoreRetry,
      (ref, key) => ref.watch(mealPlanStoreProvider).watch(key.uid, key.since),
    );

/// The plans from last week's on, one a week, oldest first.
final Provider<AsyncValue<List<LoggedMealPlan>>> mealPlansProvider =
    Provider.autoDispose<AsyncValue<List<LoggedMealPlan>>>((ref) {
      final DateTime today = ref.watch(todayProvider);
      final DateTime monday = addDays(today, -(today.weekday - 1));
      final DateTime since = addDays(monday, -7);
      return watchForSignedInUser(
        ref,
        (String uid) => mealPlansForUserProvider((uid: uid, since: since)),
      );
    });

/// How far back the cookbook reads: a year of plans, one document a week.
const int cookbookWeeks = 52;

/// [mealPlanStoreProvider]'s store, but a household's is an instance of its
/// own: a household store's writes check the `rev` its last watch saw, which
/// the book's wider watch must not stand in for.
final Provider<MealPlanStore> _cookbookStoreProvider =
    Provider.autoDispose<MealPlanStore>(
      (Ref ref) => switch (ref.watch(mealPlanStoreProvider)) {
        final HouseholdMealPlanStore h => HouseholdMealPlanStore(
          ref.watch(householdRemoteProvider),
          h.household,
        ),
        final MealPlanStore other => other,
      },
    );

final _cookbookPlansForUserProvider = StreamProvider.autoDispose
    .family<List<LoggedMealPlan>, ({String uid, DateTime since})>(
      retry: firestoreRetry,
      (ref, key) => ref.watch(_cookbookStoreProvider).watch(key.uid, key.since),
    );

/// The plans of the last [cookbookWeeks] weeks to this one, one a week,
/// oldest first, for the cookbook.
final Provider<AsyncValue<List<LoggedMealPlan>>> cookbookPlansProvider =
    Provider.autoDispose<AsyncValue<List<LoggedMealPlan>>>((ref) {
      final DateTime today = ref.watch(todayProvider);
      final DateTime monday = addDays(today, -(today.weekday - 1));
      final DateTime since = addDays(monday, -7 * cookbookWeeks);
      return watchForSignedInUser(
        ref,
        (String uid) => _cookbookPlansForUserProvider((uid: uid, since: since)),
      );
    });
