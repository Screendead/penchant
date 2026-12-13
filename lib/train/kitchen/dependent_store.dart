// Where the children a household cooks for live
// (docs/fitness/coach-kitchen.md, "Children"): `dependents/{id}`, each one
// [Dependent] sealed with the file envelope beside plaintext `ownerID` and
// `createdAt`, read whole by owner. In a household [dependentStoreProvider]
// gives the household's store instead (lib/household/household_kitchen.dart):
// the same bodies at `households/{hid}/dependents` under the household key.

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
import 'package:tracker/household/household_remote.dart'
    show isHouseholdShelfPath;
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One change to a child: [entry] written to document [id], or with none
/// the document deleted.
class DependentWrite {
  const DependentWrite(
    this.id, {
    required this.createdAt,
    required this.creates,
    this.entry,
    this.baseRev,
  });

  final String id;
  final DateTime createdAt;
  final bool creates;
  final Dependent? entry;

  /// The household document's [LoggedDependent.rev] this change was made
  /// from; a personal store ignores it.
  final int? baseRev;

  /// The banner's line when the server refuses it; never names the child.
  String get refused => entry == null
      ? 'Not deleted: a child you cook for'
      : creates
      ? 'Not saved: a child you cook for'
      : 'Not saved: a change to a child you cook for';
}

abstract interface class DependentStore {
  /// Every child, oldest first. One that will not open is left out.
  Stream<List<LoggedDependent>> watch(String uid);

  String newId();

  /// Throws [CoachStateRefused] `no_key` when this device has no key to
  /// seal with.
  Future<SentWrite> write(String uid, DependentWrite change);
}

class FirestoreDependentStore implements DependentStore {
  FirestoreDependentStore(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  @override
  Stream<List<LoggedDependent>> watch(String uid) {
    final SealedOpener opener = SealedOpener(_sealer);
    return _firestore
        .collection(dependentsCollection)
        .where('ownerID', isEqualTo: uid)
        .snapshots()
        .asyncMap(
          (QuerySnapshot<Map<String, dynamic>> snapshot) async =>
              oldestFirst(<LoggedDependent>[
                for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
                    in snapshot.docs)
                  ?await _open(opener, doc.id, doc.data()),
              ]),
        );
  }

  Future<LoggedDependent?> _open(
    SealedOpener opener,
    String id,
    Map<String, dynamic> data,
  ) async {
    final Dependent? entry = Dependent.fromJson(
      await opener.open(dependentsCollection, id, data),
    );
    if (entry == null) return null;
    return LoggedDependent(
      entry,
      id: id,
      createdAt: switch (data['createdAt']) {
        final Timestamp t => t.toDate(),
        _ => entry.at,
      },
    );
  }

  /// Every child as the server holds them, never a cache; throws when the
  /// server cannot be reached. One that will not open is left out.
  Future<List<LoggedDependent>> readFromServer(String uid) async {
    final SealedOpener opener = SealedOpener(_sealer);
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _firestore
        .collection(dependentsCollection)
        .where('ownerID', isEqualTo: uid)
        .get(const GetOptions(source: Source.server));
    return <LoggedDependent>[
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snapshot.docs)
        ?await _open(opener, doc.id, doc.data()),
    ];
  }

  @override
  String newId() => _firestore.collection(dependentsCollection).doc().id;

  @override
  Future<SentWrite> write(String uid, DependentWrite change) async {
    final DocumentReference<Map<String, dynamic>> doc = _firestore
        .collection(dependentsCollection)
        .doc(change.id);
    final Dependent? entry = change.entry;
    final Future<void> sent;
    if (entry == null) {
      sent = doc.delete();
    } else {
      final FieldSealer? sealer = _sealer;
      if (sealer is! FileSealer) throw const CoachStateRefused('no_key');
      final Uint8List envelope = await (sealer as FileSealer).sealFile(
        utf8.encode(jsonEncode(entry.toJson())),
        context: sealContext(dependentsCollection, change.id),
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
      collection: dependentsCollection,
      id: change.id,
      op: entry == null
          ? WriteOp.delete
          : change.creates
          ? WriteOp.create
          : WriteOp.update,
    );
  }
}

/// Follows [sent], which [change] became, to the server's answer, as
/// settleKitchen does. False when it was refused before the write timeout.
Future<bool> settleDependent(
  RejectedWrites rejected,
  SentWrite sent,
  DependentWrite change,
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
    reportError(e, stack, context: 'while writing a child you cook for');
    report(e);
    return false;
  }
}

/// The person's own children, or their household's while they are in one;
/// while the household is loading or its key will not open here, a store
/// that reads nothing and refuses every write.
final Provider<DependentStore> dependentStoreProvider =
    Provider<DependentStore>((Ref ref) {
      if (ref.watch(sealerProvider) == null) {
        return ref.watch(personalDependentStoreProvider);
      }
      return switch (ref.watch(householdProvider)) {
        AsyncData(value: NoHousehold()) => ref.watch(
          personalDependentStoreProvider,
        ),
        AsyncData(value: final HouseholdOpen open) => HouseholdDependentStore(
          ref.watch(householdRemoteProvider),
          open,
        ),
        AsyncError(:final Object error) => UnavailableDependentStore(
          error: error,
        ),
        _ => UnavailableDependentStore(),
      };
    });

/// The person's own children whether or not they are in a household: where
/// leaving copies the household's to.
final Provider<DependentStore> personalDependentStoreProvider =
    Provider<DependentStore>(
      (Ref ref) => FirestoreDependentStore(
        FirebaseFirestore.instance,
        ref.watch(sealerProvider),
      ),
    );

final dependentsForUserProvider = StreamProvider.autoDispose
    .family<List<LoggedDependent>, String>(
      retry: firestoreRetry,
      (ref, uid) => ref.watch(dependentStoreProvider).watch(uid),
    );

/// The children the household cooks for, oldest first.
final Provider<AsyncValue<List<LoggedDependent>>> dependentsProvider =
    Provider.autoDispose<AsyncValue<List<LoggedDependent>>>(
      (ref) => watchForSignedInUser(ref, dependentsForUserProvider.call),
    );
