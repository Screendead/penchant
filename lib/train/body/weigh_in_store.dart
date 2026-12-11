// Where weigh-ins live (docs/architecture/data-model.md, "Train"):
// `weighIns/{id}`, each one [WeighIn] sealed with the file envelope, beside
// plaintext `ownerID` and `createdAt`. The weigh-in's own time is inside the
// envelope and is what every reader sorts by; `createdAt` stays as first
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
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/train/model.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One change to the weigh-ins: [entry] written to document [id], or with
/// none the document deleted.
class WeighInWrite {
  const WeighInWrite(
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
  final WeighIn? entry;

  /// The weigh-in before, for [refused] to say which one a deletion was of.
  final WeighIn? was;

  /// The banner's line when the server refuses it. The queued-write journal
  /// keeps it in plain text, so it says when and never the weight.
  String get refused {
    final WeighIn? e = entry ?? was;
    final String when = e == null ? '' : ' on ${formatShortDay(e.at)}';
    return entry == null
        ? 'Not deleted: a weigh-in$when'
        : creates
        ? 'Not saved: a weigh-in$when'
        : 'Not saved: a change to a weigh-in$when';
  }
}

abstract interface class WeighInStore {
  /// Every weigh-in, newest first by its own time. One that will not open
  /// is left out.
  Stream<List<LoggedWeighIn>> watch(String uid);

  String newId();

  /// Throws [CoachStateRefused] `no_key` when this device has no journal
  /// key. The write returned is made on this device at once;
  /// [settleWeighIn] follows it to the server.
  Future<SentWrite> write(String uid, WeighInWrite change);
}

class FirestoreWeighInStore implements WeighInStore {
  FirestoreWeighInStore(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  @override
  Stream<List<LoggedWeighIn>> watch(String uid) {
    final SealedOpener opener = SealedOpener(_sealer);
    return _firestore
        .collection(weighInsCollection)
        .where('ownerID', isEqualTo: uid)
        .snapshots()
        .asyncMap(
          (QuerySnapshot<Map<String, dynamic>> snapshot) async =>
              newestFirst(<LoggedWeighIn>[
                for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
                    in snapshot.docs)
                  ?await _open(opener, doc.id, doc.data()),
              ]),
        );
  }

  Future<LoggedWeighIn?> _open(
    SealedOpener opener,
    String id,
    Map<String, dynamic> data,
  ) async {
    final WeighIn? entry = WeighIn.fromJson(
      await opener.open(weighInsCollection, id, data),
    );
    if (entry == null) return null;
    return LoggedWeighIn(
      entry,
      id: id,
      createdAt: switch (data['createdAt']) {
        final Timestamp t => t.toDate(),
        _ => entry.at,
      },
    );
  }

  @override
  String newId() => _firestore.collection(weighInsCollection).doc().id;

  @override
  Future<SentWrite> write(String uid, WeighInWrite change) async {
    final DocumentReference<Map<String, dynamic>> doc = _firestore
        .collection(weighInsCollection)
        .doc(change.id);
    final WeighIn? entry = change.entry;
    final Future<void> sent;
    if (entry == null) {
      sent = doc.delete();
    } else {
      final FieldSealer? sealer = _sealer;
      if (sealer is! FileSealer) throw const CoachStateRefused('no_key');
      final Uint8List envelope = await (sealer as FileSealer).sealFile(
        utf8.encode(jsonEncode(entry.toJson())),
        context: sealContext(weighInsCollection, change.id),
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
      collection: weighInsCollection,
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
Future<bool> settleWeighIn(
  RejectedWrites rejected,
  SentWrite sent,
  WeighInWrite change,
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
    reportError(e, stack, context: 'while writing a weigh-in');
    report(e);
    return false;
  }
}

final Provider<WeighInStore> weighInStoreProvider = Provider<WeighInStore>(
  (Ref ref) => FirestoreWeighInStore(
    FirebaseFirestore.instance,
    ref.watch(sealerProvider),
  ),
);

final weighInsForUserProvider = StreamProvider.autoDispose
    .family<List<LoggedWeighIn>, String>(
      retry: firestoreRetry,
      (ref, uid) => ref.watch(weighInStoreProvider).watch(uid),
    );

/// Every weigh-in, newest first.
final Provider<AsyncValue<List<LoggedWeighIn>>> weighInsProvider =
    Provider.autoDispose<AsyncValue<List<LoggedWeighIn>>>(
      (ref) => watchForSignedInUser(ref, weighInsForUserProvider.call),
    );

/// The body weight everything in Train reads: the latest weigh-in, else the
/// profile's undated number, which is kept as it was and never rewritten.
final Provider<double?> bodyKgProvider = Provider.autoDispose<double?>((ref) {
  final List<LoggedWeighIn>? all = ref.watch(weighInsProvider).value;
  if (all != null && all.isNotEmpty) return all.first.kg;
  return ref.watch(
    trainingProfileProvider.select(
      (AsyncValue<TrainingProfile?> p) => p.value?.bodyKg,
    ),
  );
});
