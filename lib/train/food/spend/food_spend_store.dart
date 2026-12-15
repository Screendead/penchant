// Where food shops live (docs/architecture/data-model.md, "Food spend"):
// `foodSpend/{id}`, each one [FoodSpend] sealed with the file envelope,
// beside plaintext `ownerID` and `createdAt`. The shop's own time is inside
// the envelope and is what every reader sorts by; `createdAt` stays as first
// written, so the list is read whole by owner, never windowed on it.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/train/kitchen/food_budget_provider.dart';
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One change to the food shops: [entry] written to document [id], or with
/// none the document deleted.
class FoodSpendWrite {
  const FoodSpendWrite(
    this.id, {
    required this.createdAt,
    required this.creates,
    this.entry,
    this.was,
  });

  final String id;
  final DateTime createdAt;

  /// Whether the document does not exist yet.
  final bool creates;
  final FoodSpend? entry;

  /// The shop before, for [refused] to say which one a deletion was of.
  final FoodSpend? was;

  /// The banner's line when the server refuses it. The queued-write journal
  /// keeps it in plain text, so it says when and never the total or shop.
  String get refused {
    final FoodSpend? e = entry ?? was;
    final String when = e == null ? '' : ' on ${formatShortDay(e.at)}';
    return entry == null
        ? 'Not deleted: a food shop$when'
        : creates
        ? 'Not saved: a food shop$when'
        : 'Not saved: a change to a food shop$when';
  }
}

abstract interface class FoodSpendStore {
  /// Every shop, newest first by its own time. One that will not open
  /// is left out.
  Stream<List<LoggedFoodSpend>> watch(String uid);

  String newId();

  /// Throws [CoachStateRefused] `no_key` when this device has no journal
  /// key. The write returned is made on this device at once;
  /// [settleFoodSpend] follows it to the server.
  Future<SentWrite> write(String uid, FoodSpendWrite change);
}

class FirestoreFoodSpendStore implements FoodSpendStore {
  FirestoreFoodSpendStore(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  @override
  Stream<List<LoggedFoodSpend>> watch(String uid) {
    final SealedOpener opener = SealedOpener(_sealer);
    return _firestore
        .collection(foodSpendCollection)
        .where('ownerID', isEqualTo: uid)
        .snapshots()
        .asyncMap(
          (QuerySnapshot<Map<String, dynamic>> snapshot) async =>
              spendNewestFirst(
                await opener.openSnapshot(
                  snapshot.docs,
                  (String id, Map<String, dynamic> data) =>
                      _open(opener, id, data),
                ),
              ),
        );
  }

  Future<LoggedFoodSpend?> _open(
    SealedOpener opener,
    String id,
    Map<String, dynamic> data,
  ) async {
    final FoodSpend? entry = FoodSpend.fromJson(
      await opener.open(foodSpendCollection, id, data),
    );
    if (entry == null) return null;
    return LoggedFoodSpend(
      entry,
      id: id,
      createdAt: switch (data['createdAt']) {
        final Timestamp t => t.toDate(),
        _ => entry.at,
      },
    );
  }

  @override
  String newId() => _firestore.collection(foodSpendCollection).doc().id;

  @override
  Future<SentWrite> write(String uid, FoodSpendWrite change) async {
    final DocumentReference<Map<String, dynamic>> doc = _firestore
        .collection(foodSpendCollection)
        .doc(change.id);
    final FoodSpend? entry = change.entry;
    final Future<void> sent;
    if (entry == null) {
      sent = doc.delete();
    } else {
      final FieldSealer? sealer = _sealer;
      if (sealer is! FileSealer) throw const CoachStateRefused('no_key');
      final Uint8List envelope = await (sealer as FileSealer).sealFile(
        utf8.encode(jsonEncode(entry.toJson())),
        context: sealContext(foodSpendCollection, change.id),
      );
      sent = change.creates
          ? doc.set(<String, Object?>{
              sealedField: Blob(envelope),
              'ownerID': uid,
              'createdAt': change.createdAt,
            })
          : doc.update(<String, Object?>{sealedField: Blob(envelope)});
    }
    return SentWrite(
      sent,
      collection: foodSpendCollection,
      id: change.id,
      op: entry == null
          ? WriteOp.delete
          : change.creates
          ? WriteOp.create
          : WriteOp.update,
    );
  }
}

/// Follows [sent], which [change] became, to the server's answer: a refusal,
/// however late, is named in the banner. False when it was refused before
/// the write timeout.
Future<bool> settleFoodSpend(
  RejectedWrites rejected,
  SentWrite sent,
  FoodSpendWrite change,
) async {
  final bool creates = sent.op == WriteOp.create;
  // Made now: it drops a refusal that arrives in another person's session.
  final void Function(FirebaseException) report = rejected.reporter(
    change.refused,
    creates: creates ? sent.id : null,
    changes: creates ? null : sent.id,
  );
  try {
    await rejected.settle(sent, change.refused);
    return true;
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while writing a food shop');
    report(e);
    return false;
  }
}

final Provider<FoodSpendStore> foodSpendStoreProvider =
    Provider<FoodSpendStore>(
      (Ref ref) => FirestoreFoodSpendStore(
        FirebaseFirestore.instance,
        ref.watch(sealerProvider),
      ),
    );

final foodSpendForUserProvider = StreamProvider.autoDispose
    .family<List<LoggedFoodSpend>, String>(
      retry: firestoreRetry,
      (ref, uid) => ref.watch(foodSpendStoreProvider).watch(uid),
    );

/// Every shop, newest first.
final Provider<AsyncValue<List<LoggedFoodSpend>>> foodSpendProvider =
    Provider.autoDispose<AsyncValue<List<LoggedFoodSpend>>>(
      (ref) => watchForSignedInUser(ref, foodSpendForUserProvider.call),
    );

/// The weekly food budget the spend is shown against, from Settings > Food,
/// in [weeklyFoodBudgetCurrencyProvider]'s currency; null while none is set.
/// None in a household: the budget covers both people and the spend is one
/// person's, so the comparison would always read as under.
final Provider<double?> weeklyFoodBudgetProvider =
    Provider.autoDispose<double?>((Ref ref) {
      final FoodSettings? food = ref.watch(foodSettingsProvider);
      return food?.household == null ? food?.budget?.amount : null;
    });
