// Where the kitchen lives (docs/fitness/coach-kitchen.md, "Storage"):
// `kitchenItems/{id}`, each one [KitchenItem] sealed with the file envelope,
// beside plaintext `ownerID` and `createdAt`. The kitchen is read whole by
// owner. In a household [kitchenStoreProvider] gives the household's store
// instead (lib/household/household_kitchen.dart): the same items at
// `households/{hid}/kitchenItems`, sealed with the household key.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One change to the kitchen: [entry] written to document [id], or with
/// none the document deleted.
class KitchenWrite {
  const KitchenWrite(
    this.id, {
    required this.createdAt,
    required this.creates,
    this.entry,
    this.baseRev,
  });

  final String id;
  final DateTime createdAt;

  /// Whether the document does not exist yet.
  final bool creates;
  final KitchenItem? entry;

  /// The household item's [LoggedKitchenItem.rev] this change was made
  /// from. Without it a household store checks against the `rev` its
  /// listener last delivered. A personal store ignores it.
  final int? baseRev;

  /// The banner's line when the server refuses it. The queued-write journal
  /// keeps it in plain text, so it never names the item.
  String get refused => entry == null
      ? 'Not deleted: a kitchen item'
      : creates
      ? 'Not saved: a kitchen item'
      : 'Not saved: a change to a kitchen item';
}

abstract interface class KitchenStore {
  /// The whole kitchen, by place then name. One that will not open is left
  /// out.
  Stream<List<LoggedKitchenItem>> watch(String uid);

  String newId();

  /// Throws [CoachStateRefused] `no_key` when this device has no journal
  /// key. The write returned is made on this device at once;
  /// [settleKitchenItem] follows it to the server.
  Future<SentWrite> write(String uid, KitchenWrite change);
}

class FirestoreKitchenStore implements KitchenStore {
  FirestoreKitchenStore(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  @override
  Stream<List<LoggedKitchenItem>> watch(String uid) {
    final SealedOpener opener = SealedOpener(_sealer);
    return _firestore
        .collection(kitchenItemsCollection)
        .where('ownerID', isEqualTo: uid)
        .snapshots()
        .asyncMap(
          (QuerySnapshot<Map<String, dynamic>> snapshot) async =>
              byPlace(<LoggedKitchenItem>[
                for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
                    in snapshot.docs)
                  ?await _open(opener, doc.id, doc.data()),
              ]),
        );
  }

  Future<LoggedKitchenItem?> _open(
    SealedOpener opener,
    String id,
    Map<String, dynamic> data,
  ) async {
    final KitchenItem? entry = KitchenItem.fromJson(
      await opener.open(kitchenItemsCollection, id, data),
    );
    if (entry == null) return null;
    return LoggedKitchenItem(
      entry,
      id: id,
      createdAt: switch (data['createdAt']) {
        final Timestamp t => t.toDate(),
        _ => entry.at,
      },
    );
  }

  /// The whole kitchen as the server holds it, never a cache; throws when
  /// the server cannot be reached. One that will not open is left out.
  Future<List<LoggedKitchenItem>> readFromServer(String uid) async {
    final SealedOpener opener = SealedOpener(_sealer);
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _firestore
        .collection(kitchenItemsCollection)
        .where('ownerID', isEqualTo: uid)
        .get(const GetOptions(source: Source.server));
    return <LoggedKitchenItem>[
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snapshot.docs)
        ?await _open(opener, doc.id, doc.data()),
    ];
  }

  @override
  String newId() => _firestore.collection(kitchenItemsCollection).doc().id;

  @override
  Future<SentWrite> write(String uid, KitchenWrite change) async {
    final DocumentReference<Map<String, dynamic>> doc = _firestore
        .collection(kitchenItemsCollection)
        .doc(change.id);
    final KitchenItem? entry = change.entry;
    final Future<void> sent;
    if (entry == null) {
      sent = doc.delete();
    } else {
      final FieldSealer? sealer = _sealer;
      if (sealer is! FileSealer) throw const CoachStateRefused('no_key');
      final Uint8List envelope = await (sealer as FileSealer).sealFile(
        utf8.encode(jsonEncode(entry.toJson())),
        context: sealContext(kitchenItemsCollection, change.id),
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
      collection: kitchenItemsCollection,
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
Future<bool> settleKitchen(
  RejectedWrites rejected,
  SentWrite sent,
  KitchenWrite change,
) async {
  final bool creates = sent.op == WriteOp.create;
  // Made now: it drops a refusal that arrives in another person's session.
  final void Function(FirebaseException) report = rejected.reporter(
    change.refused,
    creates: creates ? sent.id : null,
    changes: creates ? null : sent.id,
  );
  try {
    // A household write is a transaction, which the SDK never queues, so
    // there is nothing for the queued-write journal to check next launch.
    if (isHouseholdShelfPath(sent.collection)) {
      return await settleWrite(sent.done, onRejectedLater: report);
    }
    await rejected.settle(sent, change.refused);
    return true;
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while writing a kitchen item');
    report(e);
    return false;
  }
}

/// The person's own kitchen, or their household's while they are in one.
/// While the household is loading or its key will not open here, a store
/// that reads nothing and refuses every write: never the personal kitchen in
/// its place. With no journal key nothing opens or saves either way, so the
/// household is not asked.
final Provider<KitchenStore> kitchenStoreProvider = Provider<KitchenStore>((
  Ref ref,
) {
  if (ref.watch(sealerProvider) == null) {
    return ref.watch(personalKitchenStoreProvider);
  }
  return switch (ref.watch(householdProvider)) {
    AsyncData(value: NoHousehold()) => ref.watch(personalKitchenStoreProvider),
    AsyncData(value: final HouseholdOpen open) => HouseholdKitchenStore(
      ref.watch(householdRemoteProvider),
      open,
    ),
    AsyncError(:final Object error) => UnavailableKitchenStore(error: error),
    _ => UnavailableKitchenStore(),
  };
});

/// The person's own kitchen whether or not they are in a household: where
/// leaving copies the household's kitchen to
/// (HouseholdService.copyToOwnAccount).
final Provider<KitchenStore> personalKitchenStoreProvider =
    Provider<KitchenStore>(
      (Ref ref) => FirestoreKitchenStore(
        FirebaseFirestore.instance,
        ref.watch(sealerProvider),
      ),
    );

final kitchenItemsForUserProvider = StreamProvider.autoDispose
    .family<List<LoggedKitchenItem>, String>(
      retry: firestoreRetry,
      (ref, uid) => ref.watch(kitchenStoreProvider).watch(uid),
    );

/// The whole kitchen, by place then name.
final Provider<AsyncValue<List<LoggedKitchenItem>>> kitchenItemsProvider =
    Provider.autoDispose<AsyncValue<List<LoggedKitchenItem>>>(
      (ref) => watchForSignedInUser(ref, kitchenItemsForUserProvider.call),
    );
