// Where the kitchen lives (docs/fitness/coach-kitchen.md, "Storage"):
// `kitchenItems/{id}`, each one [KitchenItem] sealed with the file envelope,
// beside plaintext `ownerID` and `createdAt`. The kitchen is read whole by
// owner. A household would read by its id instead and seal with its key
// (coach-kitchen.md, "Toward a household"): [FirestoreKitchenStore]'s
// sealer is that seam.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One change to the kitchen: [entry] written to document [id], or with
/// none the document deleted.
class KitchenWrite {
  const KitchenWrite(
    this.id, {
    required this.createdAt,
    required this.creates,
    this.entry,
  });

  final String id;
  final DateTime createdAt;

  /// Whether the document does not exist yet.
  final bool creates;
  final KitchenItem? entry;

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
    await rejected.settle(sent, change.refused);
    return true;
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while writing a kitchen item');
    report(e);
    return false;
  }
}

final Provider<KitchenStore> kitchenStoreProvider = Provider<KitchenStore>(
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
