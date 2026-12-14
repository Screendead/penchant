// The household's documents as stored (docs/design/household.md, "Data"):
// plaintext structure and opaque envelopes only. Nothing here seals or opens;
// household_service.dart does, so this layer can be faked whole in tests.
// The key sets written here must match firestore.rules' create and update
// lists for households, their keys, summaries, kitchen items, meal plans and
// invites.

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/data/sealed.dart' show sealContext;

const String householdsCollection = 'households';
const String householdInvitesCollection = 'householdInvites';

/// The shared collections under `households/{hid}`. Each document holds one
/// file envelope under the household key and a plaintext `rev`. `settings`
/// holds only [householdFoodDoc], [householdTicksAppliedDoc] and
/// [householdBroughtInDoc].
enum HouseholdShelf { kitchenItems, mealPlans, dependents, batches, settings }

/// `settings/food`: the household's buying level and weekly budget.
const String householdFoodDoc = 'food';

/// `settings/ticksApplied`: which offline shopping ticks are in the kitchen.
const String householdTicksAppliedDoc = 'ticksApplied';

/// `settings/broughtIn`: the members whose own children and kitchen are in.
const String householdBroughtInDoc = 'broughtIn';

/// `households/{hid}/kitchenItems`: the collection part of a household
/// document's seal context, so an envelope opens only at its own path.
String householdShelfPath(String hid, HouseholdShelf shelf) =>
    '$householdsCollection/$hid/${shelf.name}';

/// Whether [collection] is a household shelf's path, not a personal
/// collection: a write there is a transaction the SDK never queues.
bool isHouseholdShelfPath(String collection) =>
    collection.startsWith('$householdsCollection/');

class HouseholdRecord {
  const HouseholdRecord({
    required this.hid,
    required this.members,
    required this.createdBy,
    required this.keyID,
    this.createdAt,
    this.joinedWith,
  });

  final String hid;
  final List<String> members;
  final String createdBy;
  final String keyID;

  /// Null while the server has not stamped it.
  final DateTime? createdAt;

  /// The last invite a member joined with; null for a household nobody has
  /// joined, so one member left after a join tells it apart from one still
  /// waiting for its second.
  final String? joinedWith;
}

class InviteRecord {
  const InviteRecord({
    required this.hid,
    required this.sealedKey,
    required this.createdBy,
    required this.expiresAt,
  });

  final String hid;
  final Uint8List sealedKey;
  final String createdBy;
  final DateTime expiresAt;
}

/// One shelf document: its id, its `rev`, its envelope and when it was first
/// recorded.
class SealedRecord {
  const SealedRecord({
    required this.id,
    required this.rev,
    required this.sealed,
    required this.createdAt,
    this.ticks,
  });

  final String id;
  final int rev;
  final Uint8List sealed;
  final DateTime? createdAt;

  /// A plan's shopping-list ticks envelope, when it has one.
  final Uint8List? ticks;
}

/// What a [HouseholdRemote.change] callback asks for.
sealed class SealedChange {
  const SealedChange();
}

class SealedDelete extends SealedChange {
  const SealedDelete();
}

/// Creates the document at `rev` 1 with [createdAt], or replaces its
/// envelope at `rev + 1` keeping the stored `createdAt`.
class SealedPut extends SealedChange {
  const SealedPut(this.sealed, {required this.createdAt});

  final Uint8List sealed;
  final DateTime createdAt;
}

/// Thrown inside a [HouseholdRemote.change] callback to give up without
/// writing: the document moved on since the caller last read it.
class HouseholdConflict implements Exception {
  const HouseholdConflict(this.path);

  final String path;

  @override
  String toString() => 'HouseholdConflict($path)';
}

abstract interface class HouseholdRemote {
  /// The households [uid] is in, by `members array-contains`. At most one,
  /// or two while a move to a fresh key is under way.
  Stream<List<HouseholdRecord>> householdsOf(String uid);

  Future<List<HouseholdRecord>> householdsOnce(String uid);

  /// `households/{hid}` read by id from the server, or null when it does not
  /// exist or [hid] does not admit this account (the rules refuse the read).
  /// Unlike [householdsOnce] it does not share a target with the listened
  /// query, so it sees a membership that query has not caught up with.
  Future<HouseholdRecord?> household(String hid);

  /// A new document id, as Firestore makes them.
  String newId();

  /// The household of only [HouseholdRecord.createdBy] and its wrap, in one
  /// batch.
  Future<void> create(HouseholdRecord household, {required Uint8List wrap});

  /// Null when [uid] has no wrap in [hid].
  Future<Uint8List?> wrap(String hid, String uid);

  /// [uid]'s own summary envelope in [hid], or null when it has none.
  Future<Uint8List?> summary(String hid, String uid);

  Future<void> putInvite(
    String inviteId, {
    required String hid,
    required Uint8List sealedKey,
    required String createdBy,
    required DateTime expiresAt,
  });

  /// Null when no invite has that id: never made, used, or deleted.
  Future<InviteRecord?> invite(String inviteId);

  Future<void> deleteInvite(String inviteId);

  /// One batch: [uid] added to the members, its wrap written, the invite
  /// deleted. The rules refuse it unless the invite is live and names [hid].
  Future<void> join({
    required String hid,
    required String uid,
    required String inviteId,
    required Uint8List wrap,
  });

  /// A member whose journal key changed: its wrap replaced and the invite
  /// deleted, in one batch. Membership is unchanged.
  Future<void> repair({
    required String hid,
    required String uid,
    required String inviteId,
    required Uint8List wrap,
  });

  /// One batch: [uid]'s wrap and summary deleted and [uid] removed from the
  /// members. Only for a household with another member.
  Future<void> leave({required String hid, required String uid});

  /// The last member's way out: every shelf document and summary deleted in
  /// small batches, then its own wrap and the household. Invites cannot be
  /// listed, so live ones are left to expire.
  Future<void> dissolve({required String hid, required String uid});

  /// [shelf]'s documents, with ids from [fromId] on when given.
  Stream<List<SealedRecord>> watch(
    String hid,
    HouseholdShelf shelf, {
    String? fromId,
  });

  Future<List<SealedRecord>> list(String hid, HouseholdShelf shelf);

  /// One transaction on `households/{hid}/{shelf}/{id}`: reads it, asks
  /// [apply] what to write given what is there now (null leaves it as it
  /// is; a [HouseholdConflict] thrown gives up), and writes it with `rev`
  /// raised by one. [apply] may run more than once when the document changes
  /// under it. Returns the `rev` written, or null when it deleted or left the
  /// document. Needs a connection: the SDK never queues a transaction.
  Future<int?> change(
    String hid,
    HouseholdShelf shelf,
    String id,
    Future<SealedChange?> Function(SealedRecord? current) apply,
  );

  /// As [change], for at most [householdTransactionDocs] documents in one
  /// transaction: [apply] is given each as it is now (null when missing)
  /// and answers what to write to each it changes. Returns each written
  /// document's new `rev` (null for a delete).
  Future<Map<ShelfDoc, int?>> changeAll(
    String hid,
    List<ShelfDoc> docs,
    Future<Map<ShelfDoc, SealedChange>> Function(
      Map<ShelfDoc, SealedRecord?> current,
    )
    apply,
  );

  /// As [changeAll], with the plan [planId]'s shopping-list ticks read and
  /// written in the same transaction: [apply] is given the stored ticks
  /// envelope (null when the plan has none, or there is no plan) and each of
  /// [docs], and answers the ticks to store and what to write to each doc;
  /// null writes nothing. The ticks change alone, leaving the plan's `rev`.
  Future<void> changeWithTicks(
    String hid,
    String planId,
    List<ShelfDoc> docs,
    Future<TicksChange?> Function(
      Uint8List? ticks,
      Map<ShelfDoc, SealedRecord?> current,
    )
    apply,
  );

  /// Resolves once every write this app made has reached the server (at
  /// once when none waits): a transaction reads the server, so it would not
  /// see a tick still queued here.
  Future<void> waitForPendingWrites();

  /// The members' summaries, by uid (`households/{hid}/summaries`).
  Stream<Map<String, SealedRecord>> watchSummaries(String hid);

  /// The shopping list's [ticks] envelope on the plan [id]: a plain update of
  /// `ticks` alone that leaves `rev` as it is, so it queues offline.
  Future<void> putTicks(String hid, String id, Uint8List ticks);

  /// [uid]'s summary written: created with [exists] false, else only its
  /// envelope changed. A plain write, so it waits offline.
  Future<void> putSummary(
    String hid,
    String uid,
    Uint8List sealed, {
    required bool exists,
  });
}

/// A document under a household's shelves.
typedef ShelfDoc = (HouseholdShelf shelf, String id);

/// What a [HouseholdRemote.changeWithTicks] callback writes.
class TicksChange {
  const TicksChange(this.ticks, this.docs);

  final Uint8List ticks;
  final Map<ShelfDoc, SealedChange> docs;
}

/// The most documents one [HouseholdRemote.changeAll] writes: each write's
/// rule reads the household once, under the 20 access calls a transaction
/// may make (firebase.google.com/docs/firestore/security/rules-conditions,
/// "Access calls").
const int householdTransactionDocs = 16;

/// The `summaries` collection's path.
String householdSummariesPath(String hid) =>
    '$householdsCollection/$hid/summaries';

/// The associated data of [uid]'s summary, a file envelope (Sealer.sealFile)
/// of its JSON bound to its path, as the shelves' bodies are.
String householdSummaryContext(String hid, String uid) =>
    sealContext(householdSummariesPath(hid), uid);

/// Each delete under a household checks membership with one `get` of the
/// household; the rules allow 20 access calls in a batch
/// (firebase.google.com/docs/firestore/security/rules-conditions, "Access
/// calls") and do not promise to cache repeats.
const int householdDeleteBatch = 9;

class FirestoreHouseholdRemote implements HouseholdRemote {
  FirestoreHouseholdRemote(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _household(String hid) =>
      _firestore.collection(householdsCollection).doc(hid);

  DocumentReference<Map<String, dynamic>> _wrap(String hid, String uid) =>
      _household(hid).collection('keys').doc(uid);

  DocumentReference<Map<String, dynamic>> _summary(String hid, String uid) =>
      _household(hid).collection('summaries').doc(uid);

  DocumentReference<Map<String, dynamic>> _invite(String inviteId) =>
      _firestore.collection(householdInvitesCollection).doc(inviteId);

  CollectionReference<Map<String, dynamic>> _shelf(
    String hid,
    HouseholdShelf shelf,
  ) => _household(hid).collection(shelf.name);

  Query<Map<String, dynamic>> _mine(String uid) =>
      _firestore.collection('households').where('members', arrayContains: uid);

  @override
  Stream<List<HouseholdRecord>> householdsOf(String uid) =>
      _mine(uid).snapshots().map(_records);

  @override
  Future<List<HouseholdRecord>> householdsOnce(String uid) async =>
      _records(await _mine(uid).get(const GetOptions(source: Source.server)));

  @override
  Future<HouseholdRecord?> household(String hid) async {
    final DocumentSnapshot<Map<String, dynamic>> d;
    try {
      d = await _household(hid).get(const GetOptions(source: Source.server));
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
    final Map<String, dynamic>? data = d.data();
    return data == null ? null : _record(hid, data);
  }

  List<HouseholdRecord> _records(QuerySnapshot<Map<String, dynamic>> s) =>
      <HouseholdRecord>[
        for (final QueryDocumentSnapshot<Map<String, dynamic>> d in s.docs)
          ?_record(d.id, d.data()),
      ];

  HouseholdRecord? _record(String hid, Map<String, dynamic> data) {
    final Object? members = data['members'];
    final Object? createdBy = data['createdBy'];
    final Object? keyID = data['keyID'];
    if (members is! List || createdBy is! String || keyID is! String) {
      return null;
    }
    return HouseholdRecord(
      hid: hid,
      members: <String>[...members.whereType<String>()],
      createdBy: createdBy,
      keyID: keyID,
      createdAt: _time(data['createdAt']),
      joinedWith: switch (data['joinedWith']) {
        final String s => s,
        _ => null,
      },
    );
  }

  @override
  String newId() => _firestore.collection(householdsCollection).doc().id;

  @override
  Future<void> create(HouseholdRecord household, {required Uint8List wrap}) {
    final WriteBatch batch = _firestore.batch()
      ..set(_household(household.hid), householdCreateFields(household))
      ..set(
        _wrap(household.hid, household.createdBy),
        householdWrapFields(wrap),
      );
    return batch.commit();
  }

  @override
  Future<Uint8List?> wrap(String hid, String uid) async {
    final DocumentSnapshot<Map<String, dynamic>> doc = await _wrap(
      hid,
      uid,
    ).get();
    return switch (doc.data()?['wrapped']) {
      final Blob b => b.bytes,
      _ => null,
    };
  }

  @override
  Future<Uint8List?> summary(String hid, String uid) async {
    final DocumentSnapshot<Map<String, dynamic>> doc = await _summary(
      hid,
      uid,
    ).get(const GetOptions(source: Source.server));
    return switch (doc.data()?['sealed']) {
      final Blob b => b.bytes,
      _ => null,
    };
  }

  @override
  Future<void> putInvite(
    String inviteId, {
    required String hid,
    required Uint8List sealedKey,
    required String createdBy,
    required DateTime expiresAt,
  }) => _invite(inviteId).set(
    householdInviteFields(
      hid: hid,
      sealedKey: sealedKey,
      createdBy: createdBy,
      expiresAt: expiresAt,
    ),
  );

  @override
  Future<InviteRecord?> invite(String inviteId) async {
    final Map<String, dynamic>? data = (await _invite(
      inviteId,
    ).get(const GetOptions(source: Source.server))).data();
    if (data == null) return null;
    final Object? hid = data['hid'];
    final Object? sealedKey = data['sealedKey'];
    final Object? createdBy = data['createdBy'];
    final DateTime? expiresAt = _time(data['expiresAt']);
    if (hid is! String ||
        sealedKey is! Blob ||
        createdBy is! String ||
        expiresAt == null) {
      return null;
    }
    return InviteRecord(
      hid: hid,
      sealedKey: sealedKey.bytes,
      createdBy: createdBy,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<void> deleteInvite(String inviteId) => _invite(inviteId).delete();

  @override
  Future<void> join({
    required String hid,
    required String uid,
    required String inviteId,
    required Uint8List wrap,
  }) {
    // The joiner cannot read the household until it is a member, so the
    // members list grows by arrayUnion; the rules check the result is the
    // old list plus this one uid.
    final WriteBatch batch = _firestore.batch()
      ..update(_household(hid), householdJoinFields(uid, inviteId))
      ..set(_wrap(hid, uid), householdWrapFields(wrap))
      ..delete(_invite(inviteId));
    return batch.commit();
  }

  @override
  Future<void> repair({
    required String hid,
    required String uid,
    required String inviteId,
    required Uint8List wrap,
  }) {
    final WriteBatch batch = _firestore.batch()
      ..set(_wrap(hid, uid), householdWrapFields(wrap))
      ..delete(_invite(inviteId));
    return batch.commit();
  }

  @override
  Future<void> leave({required String hid, required String uid}) {
    final WriteBatch batch = _firestore.batch()
      ..delete(_wrap(hid, uid))
      ..delete(_summary(hid, uid))
      ..update(_household(hid), <String, Object?>{
        'members': FieldValue.arrayRemove(<String>[uid]),
      });
    return batch.commit();
  }

  @override
  Future<void> dissolve({required String hid, required String uid}) async {
    final List<DocumentReference<Map<String, dynamic>>> children =
        <DocumentReference<Map<String, dynamic>>>[
          for (final HouseholdShelf shelf in HouseholdShelf.values)
            ...(await _shelf(hid, shelf).get()).docs.map((d) => d.reference),
          ...(await _household(
            hid,
          ).collection('summaries').get()).docs.map((d) => d.reference),
        ];
    for (int i = 0; i < children.length; i += householdDeleteBatch) {
      final WriteBatch batch = _firestore.batch();
      for (final DocumentReference<Map<String, dynamic>> ref
          in children.skip(i).take(householdDeleteBatch)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
    final WriteBatch last = _firestore.batch()
      ..delete(_wrap(hid, uid))
      ..delete(_household(hid));
    await last.commit();
  }

  @override
  Stream<List<SealedRecord>> watch(
    String hid,
    HouseholdShelf shelf, {
    String? fromId,
  }) {
    // Plans from a week on, by id; a chain from .collection(...) so
    // test/firestore_indexes_test.dart can read it.
    final Query<Map<String, dynamic>> query = fromId == null
        ? _shelf(hid, shelf)
        : _household(hid)
              .collection(shelf.name)
              .where(FieldPath.documentId, isGreaterThanOrEqualTo: fromId);
    return query.snapshots().map(_sealedRecords);
  }

  @override
  Future<List<SealedRecord>> list(String hid, HouseholdShelf shelf) async =>
      _sealedRecords(
        await _shelf(hid, shelf).get(const GetOptions(source: Source.server)),
      );

  List<SealedRecord> _sealedRecords(QuerySnapshot<Map<String, dynamic>> s) =>
      <SealedRecord>[
        for (final QueryDocumentSnapshot<Map<String, dynamic>> d in s.docs)
          ?_sealedRecord(d.id, d.data()),
      ];

  SealedRecord? _sealedRecord(String id, Map<String, dynamic>? data) {
    final Object? rev = data?['rev'];
    final Object? sealed = data?['sealed'];
    if (rev is! int || sealed is! Blob) return null;
    return SealedRecord(
      id: id,
      rev: rev,
      sealed: sealed.bytes,
      createdAt: _time(data?['createdAt']),
      ticks: switch (data?['ticks']) {
        final Blob b => b.bytes,
        _ => null,
      },
    );
  }

  @override
  Future<int?> change(
    String hid,
    HouseholdShelf shelf,
    String id,
    Future<SealedChange?> Function(SealedRecord? current) apply,
  ) {
    final DocumentReference<Map<String, dynamic>> ref = _shelf(
      hid,
      shelf,
    ).doc(id);
    return _firestore.runTransaction<int?>((Transaction tx) async {
      final DocumentSnapshot<Map<String, dynamic>> snap = await tx.get(ref);
      final SealedRecord? current = snap.exists
          ? _sealedRecord(id, snap.data())
          : null;
      final SealedChange? next = await apply(current);
      switch (next) {
        case null:
          return null;
        case SealedDelete():
          if (snap.exists) tx.delete(ref);
          return null;
        case SealedPut(:final Uint8List sealed, :final DateTime createdAt):
          if (!snap.exists) {
            tx.set(ref, shelfCreateFields(sealed, createdAt: createdAt));
            return 1;
          }
          // A document whose rev will not read is left to fail the rules
          // rather than be overwritten from nothing.
          final int rev = (current?.rev ?? -1) + 1;
          tx.update(ref, shelfUpdateFields(sealed, rev: rev));
          return rev;
      }
    });
  }

  @override
  Future<Map<ShelfDoc, int?>> changeAll(
    String hid,
    List<ShelfDoc> docs,
    Future<Map<ShelfDoc, SealedChange>> Function(
      Map<ShelfDoc, SealedRecord?> current,
    )
    apply,
  ) {
    if (docs.length > householdTransactionDocs) {
      throw ArgumentError.value(docs.length, 'docs', 'too many');
    }
    return _firestore.runTransaction<Map<ShelfDoc, int?>>((
      Transaction tx,
    ) async {
      final Map<ShelfDoc, DocumentSnapshot<Map<String, dynamic>>> snaps =
          <ShelfDoc, DocumentSnapshot<Map<String, dynamic>>>{
            for (final ShelfDoc d in docs)
              d: await tx.get(_shelf(hid, d.$1).doc(d.$2)),
          };
      final Map<ShelfDoc, SealedRecord?> current = <ShelfDoc, SealedRecord?>{
        for (final MapEntry<ShelfDoc, DocumentSnapshot<Map<String, dynamic>>> e
            in snaps.entries)
          e.key: e.value.exists
              ? _sealedRecord(e.key.$2, e.value.data())
              : null,
      };
      final Map<ShelfDoc, SealedChange> next = await apply(current);
      final Map<ShelfDoc, int?> revs = <ShelfDoc, int?>{};
      for (final MapEntry<ShelfDoc, SealedChange> e in next.entries) {
        final DocumentSnapshot<Map<String, dynamic>>? snap = snaps[e.key];
        if (snap == null) throw ArgumentError.value(e.key, 'apply', 'unread');
        switch (e.value) {
          case SealedDelete():
            if (snap.exists) tx.delete(snap.reference);
            revs[e.key] = null;
          case SealedPut(:final Uint8List sealed, :final DateTime createdAt):
            if (!snap.exists) {
              tx.set(
                snap.reference,
                shelfCreateFields(sealed, createdAt: createdAt),
              );
              revs[e.key] = 1;
            } else {
              final int rev = (current[e.key]?.rev ?? -1) + 1;
              tx.update(snap.reference, shelfUpdateFields(sealed, rev: rev));
              revs[e.key] = rev;
            }
        }
      }
      return revs;
    });
  }

  @override
  Future<void> changeWithTicks(
    String hid,
    String planId,
    List<ShelfDoc> docs,
    Future<TicksChange?> Function(
      Uint8List? ticks,
      Map<ShelfDoc, SealedRecord?> current,
    )
    apply,
  ) {
    if (docs.length + 1 > householdTransactionDocs) {
      throw ArgumentError.value(docs.length, 'docs', 'too many');
    }
    final DocumentReference<Map<String, dynamic>> planRef = _shelf(
      hid,
      HouseholdShelf.mealPlans,
    ).doc(planId);
    return _firestore.runTransaction<void>((Transaction tx) async {
      final DocumentSnapshot<Map<String, dynamic>> plan = await tx.get(planRef);
      final Map<ShelfDoc, DocumentSnapshot<Map<String, dynamic>>> snaps =
          <ShelfDoc, DocumentSnapshot<Map<String, dynamic>>>{
            for (final ShelfDoc d in docs)
              d: await tx.get(_shelf(hid, d.$1).doc(d.$2)),
          };
      final Map<ShelfDoc, SealedRecord?> current = <ShelfDoc, SealedRecord?>{
        for (final MapEntry<ShelfDoc, DocumentSnapshot<Map<String, dynamic>>> e
            in snaps.entries)
          e.key: e.value.exists
              ? _sealedRecord(e.key.$2, e.value.data())
              : null,
      };
      final TicksChange? next = await apply(switch (plan.data()?['ticks']) {
        final Blob b => b.bytes,
        _ => null,
      }, current);
      if (next == null || !plan.exists) return;
      for (final MapEntry<ShelfDoc, SealedChange> e in next.docs.entries) {
        final DocumentSnapshot<Map<String, dynamic>>? snap = snaps[e.key];
        if (snap == null) throw ArgumentError.value(e.key, 'apply', 'unread');
        switch (e.value) {
          case SealedDelete():
            if (snap.exists) tx.delete(snap.reference);
          case SealedPut(:final Uint8List sealed, :final DateTime createdAt):
            if (!snap.exists) {
              tx.set(
                snap.reference,
                shelfCreateFields(sealed, createdAt: createdAt),
              );
            } else {
              final int rev = (current[e.key]?.rev ?? -1) + 1;
              tx.update(snap.reference, shelfUpdateFields(sealed, rev: rev));
            }
        }
      }
      tx.update(planRef, planTicksFields(next.ticks));
    });
  }

  @override
  Future<void> waitForPendingWrites() => _firestore.waitForPendingWrites();

  @override
  Stream<Map<String, SealedRecord>> watchSummaries(String hid) =>
      _household(hid)
          .collection('summaries')
          .snapshots()
          .map(
            (QuerySnapshot<Map<String, dynamic>> s) => <String, SealedRecord>{
              for (final QueryDocumentSnapshot<Map<String, dynamic>> d
                  in s.docs)
                if (_summaryRecord(d.id, d.data()) case final SealedRecord r)
                  d.id: r,
            },
          );

  SealedRecord? _summaryRecord(String id, Map<String, dynamic> data) {
    final Object? sealed = data['sealed'];
    if (sealed is! Blob) return null;
    return SealedRecord(
      id: id,
      rev: 0,
      sealed: sealed.bytes,
      createdAt: _time(data['createdAt']),
    );
  }

  @override
  Future<void> putTicks(String hid, String id, Uint8List ticks) => _shelf(
    hid,
    HouseholdShelf.mealPlans,
  ).doc(id).update(planTicksFields(ticks));

  @override
  Future<void> putSummary(
    String hid,
    String uid,
    Uint8List sealed, {
    required bool exists,
  }) => exists
      ? _summary(hid, uid).update(summaryUpdateFields(sealed))
      : _summary(hid, uid).set(summaryCreateFields(sealed));
}

// What each write holds; each key set is the rules' create or update list
// (test/household/household_fields_test.dart compares them).

Map<String, Object?> householdCreateFields(HouseholdRecord household) =>
    <String, Object?>{
      'members': <String>[household.createdBy],
      'createdBy': household.createdBy,
      'createdAt': FieldValue.serverTimestamp(),
      'keyID': household.keyID,
    };

Map<String, Object?> householdJoinFields(String uid, String inviteId) =>
    <String, Object?>{
      'members': FieldValue.arrayUnion(<String>[uid]),
      'joinedWith': inviteId,
    };

Map<String, Object?> householdWrapFields(Uint8List wrap) => <String, Object?>{
  'wrapped': Blob(wrap),
  'createdAt': FieldValue.serverTimestamp(),
};

Map<String, Object?> householdInviteFields({
  required String hid,
  required Uint8List sealedKey,
  required String createdBy,
  required DateTime expiresAt,
}) => <String, Object?>{
  'hid': hid,
  'sealedKey': Blob(sealedKey),
  'createdBy': createdBy,
  'createdAt': FieldValue.serverTimestamp(),
  'expiresAt': Timestamp.fromDate(expiresAt),
};

Map<String, Object?> shelfCreateFields(
  Uint8List sealed, {
  required DateTime createdAt,
}) => <String, Object?>{
  'sealed': Blob(sealed),
  'rev': 1,
  'createdAt': Timestamp.fromDate(createdAt),
  'updatedAt': FieldValue.serverTimestamp(),
};

Map<String, Object?> shelfUpdateFields(Uint8List sealed, {required int rev}) =>
    <String, Object?>{
      'sealed': Blob(sealed),
      'rev': rev,
      'updatedAt': FieldValue.serverTimestamp(),
    };

Map<String, Object?> planTicksFields(Uint8List ticks) => <String, Object?>{
  'ticks': Blob(ticks),
};

Map<String, Object?> summaryCreateFields(Uint8List sealed) => <String, Object?>{
  'sealed': Blob(sealed),
  'createdAt': FieldValue.serverTimestamp(),
  'updatedAt': FieldValue.serverTimestamp(),
};

Map<String, Object?> summaryUpdateFields(Uint8List sealed) => <String, Object?>{
  'sealed': Blob(sealed),
  'updatedAt': FieldValue.serverTimestamp(),
};

DateTime? _time(Object? value) => switch (value) {
  final Timestamp t => t.toDate(),
  _ => null,
};
