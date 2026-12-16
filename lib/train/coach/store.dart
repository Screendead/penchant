// Where the coach's state and messages live (docs/fitness/coach-contract.md,
// "Storage"): `coachState/{uid}`, one document sealed with the file envelope
// and written only in transactions that raise `rev` by one, and
// `coachMessages`, append-only sealed messages. Every other coach file reads
// and writes through [CoachStore], so tests swap in a fake.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/read_document.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';

/// The most the encoded state may be before a write is refused: under the
/// rules' 256 KiB, with room for the length prefix.
const int maxStateBytes = 240 * 1024;

/// Messages the chat reads at first.
const int chatPage = 50;

/// A message as stored, with its document id.
class StoredMessage {
  const StoredMessage(this.id, this.message);

  final String id;
  final CoachMessage message;
}

/// Why a write to the state was not made.
class CoachStateRefused implements Exception {
  const CoachStateRefused(this.reason);

  /// `state_full`, `read_only` (a newer build wrote it), `no_key`,
  /// `unreadable` (sealed under a key this device does not hold).
  final String reason;

  @override
  String toString() => 'CoachStateRefused($reason)';
}

abstract interface class CoachStore {
  /// The state, or null before the first write. Never errors for content
  /// that will not open: that reads as empty.
  Stream<CoachState?> watchState(String uid);

  /// Reads, changes and writes the state in one transaction. [change] may
  /// run more than once. Returns the state written.
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  );

  /// The newest [limit] messages, newest first.
  Stream<List<StoredMessage>> watchMessages(String uid, {int limit});

  /// One message by id; null when it is missing, not the person's, or will
  /// not open.
  Future<CoachMessage?> readMessage(String id);

  /// A fresh message id, for a record that must name its message before it
  /// is written.
  String newMessageId();

  /// Writes [message] under [id] (or a fresh one) and returns the id.
  Future<String> addMessage(String uid, CoachMessage message, {String? id});

  /// Deletes the state, every message, meal and photo, for a new journal: what the old
  /// key sealed never opens again, and a state that will not open refuses
  /// every write.
  Future<void> forget(String uid);
}

/// The state's bytes before sealing, refused past [maxStateBytes].
Uint8List encodeState(CoachState state) {
  final Uint8List bytes = Uint8List.fromList(
    utf8.encode(jsonEncode(state.toJson())),
  );
  if (bytes.length > maxStateBytes) {
    throw const CoachStateRefused('state_full');
  }
  return bytes;
}

CoachState decodeState(List<int> bytes) {
  try {
    return CoachState.fromJson(jsonDecode(utf8.decode(bytes)));
  } on FormatException {
    return const CoachState();
  }
}

/// How a write to the coach's state ended, for its diagnostics event.
enum CoachWriteOutcome { ok, refused, firebase, timeout, threw }

class FirestoreCoachStore implements CoachStore {
  FirestoreCoachStore(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  FileSealer get _fileSealer {
    final FieldSealer? s = _sealer;
    if (s is FileSealer) return s as FileSealer;
    throw const CoachStateRefused('no_key');
  }

  DocumentReference<Map<String, dynamic>> _stateDoc(String uid) =>
      _firestore.collection(coachStateCollection).doc(uid);

  /// The stored state, a blank one when there is none or it will not open;
  /// with [strict], a sealed state that will not open is refused instead, so
  /// a write never replaces what another key wrote.
  Future<CoachState?> _open(
    String uid,
    Map<String, dynamic>? data, {
    bool strict = false,
  }) async {
    if (data == null) return null;
    final Object? rev = data['rev'];
    final Object? envelope = data[sealedField];
    if (envelope is! Blob) return const CoachState();
    try {
      final Uint8List bytes = await _fileSealer.openFile(
        envelope.bytes,
        context: sealContext(coachStateCollection, uid),
      );
      final CoachState state = decodeState(bytes);
      return rev is int ? state.copyWith(rev: rev) : state;
    } catch (e, stack) {
      diag.event(DiagCode.sealedOpenFailed, <String, Object>{
        'collection': DiagReason(coachStateCollection),
        'error': DiagReason(e.runtimeType.toString()),
        'strict': strict,
      });
      if (strict) throw const CoachStateRefused('unreadable');
      reportError(e, stack, context: 'while opening the coach state');
      return const CoachState();
    }
  }

  /// The state as the server holds it now, never a cache's; null when
  /// there is none. A sealed state that will not open is refused.
  Future<CoachState?> readFromServer(String uid) async {
    final DocumentSnapshot<Map<String, dynamic>> snap = await _stateDoc(
      uid,
    ).get(const GetOptions(source: Source.server));
    return _open(uid, snap.data(), strict: true);
  }

  @override
  Stream<CoachState?> watchState(String uid) =>
      _stateDoc(uid).snapshots().asyncMap(
        (DocumentSnapshot<Map<String, dynamic>> snap) =>
            _open(uid, snap.data()),
      );

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async {
    final Stopwatch total = Stopwatch()..start();
    final Stopwatch phase = Stopwatch();
    int attempts = 0;
    Duration read = Duration.zero;
    Duration open = Duration.zero;
    Duration seal = Duration.zero;
    int bytes = 0;
    CoachWriteOutcome outcome = CoachWriteOutcome.ok;
    DiagReason? reason;
    try {
      final DocumentReference<Map<String, dynamic>> doc = _stateDoc(uid);
      final FileSealer sealer = _fileSealer;
      return await _firestore.runTransaction<CoachState>((
        Transaction tx,
      ) async {
        attempts++;
        phase
          ..reset()
          ..start();
        final DocumentSnapshot<Map<String, dynamic>> snap = await tx.get(doc);
        read += phase.elapsed;
        phase.reset();
        final CoachState current =
            await _open(uid, snap.data(), strict: true) ?? const CoachState();
        open += phase.elapsed;
        if (!current.writable) throw const CoachStateRefused('read_only');
        final int rev = snap.exists ? current.rev + 1 : 1;
        final CoachState next = change(
          current,
        ).copyWith(rev: rev, version: coachStateVersion);
        phase.reset();
        final Uint8List sealed = await sealer.sealFile(
          encodeState(next),
          context: sealContext(coachStateCollection, uid),
        );
        seal += phase.elapsed;
        bytes = sealed.length;
        if (snap.exists) {
          tx.update(doc, <String, Object?>{
            sealedField: Blob(sealed),
            'rev': rev,
          });
        } else {
          tx.set(doc, <String, Object?>{
            sealedField: Blob(sealed),
            'ownerID': uid,
            'createdAt': clock.now(),
            'rev': rev,
          });
        }
        return next;
      });
    } on CoachStateRefused catch (e) {
      outcome = CoachWriteOutcome.refused;
      reason = DiagReason(e.reason);
      rethrow;
    } on FirebaseException catch (e) {
      outcome = CoachWriteOutcome.firebase;
      reason = DiagReason(e.code);
      rethrow;
    } on TimeoutException {
      outcome = CoachWriteOutcome.timeout;
      rethrow;
    } catch (e) {
      outcome = CoachWriteOutcome.threw;
      reason = DiagReason(e.runtimeType.toString());
      rethrow;
    } finally {
      diag.event(DiagCode.coachStateWrite, <String, Object>{
        'outcome': outcome,
        'reason': ?reason,
        'attempts': attempts,
        'ms': total.elapsed,
        'readMs': read,
        'openMs': open,
        'sealMs': seal,
        'bytes': bytes,
      });
    }
  }

  @override
  Stream<List<StoredMessage>> watchMessages(
    String uid, {
    int limit = chatPage,
  }) {
    final SealedOpener opener = SealedOpener(_sealer);
    return _firestore
        .collection('coachMessages')
        .where('ownerID', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .asyncMap((QuerySnapshot<Map<String, dynamic>> snapshot) async {
          final List<StoredMessage> out = <StoredMessage>[];
          for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
              in snapshot.docs) {
            final Map<String, Object?>? opened = await opener.open(
              coachMessagesCollection,
              doc.id,
              doc.data(),
            );
            final CoachMessage? m = CoachMessage.fromJson(opened);
            if (m != null) out.add(StoredMessage(doc.id, m));
          }
          return out;
        });
  }

  @override
  Future<CoachMessage?> readMessage(String id) async {
    final Map<String, dynamic>? data = await readDocument(
      _firestore.collection(coachMessagesCollection).doc(id),
    );
    return data == null
        ? null
        : CoachMessage.fromJson(
            await SealedOpener(_sealer).open(coachMessagesCollection, id, data),
          );
  }

  @override
  String newMessageId() =>
      _firestore.collection(coachMessagesCollection).doc().id;

  @override
  Future<String> addMessage(
    String uid,
    CoachMessage message, {
    String? id,
  }) async {
    final FieldSealer? sealer = _sealer;
    if (sealer == null) throw const CoachStateRefused('no_key');
    final DocumentReference<Map<String, dynamic>> doc = _firestore
        .collection(coachMessagesCollection)
        .doc(id);
    final Uint8List envelope = await sealer.seal(
      fitMessage(message).toJson(),
      context: sealContext(coachMessagesCollection, doc.id),
    );
    // Not awaited past the local write: offline, the message shows at once
    // and reaches the server when the connection returns.
    unawaited(
      doc
          .set(<String, Object?>{
            sealedField: Blob(envelope),
            'ownerID': uid,
            'createdAt': message.at,
          })
          .catchError((Object e, StackTrace stack) {
            reportError(e, stack, context: 'while writing a coach message');
          }),
    );
    return doc.id;
  }

  @override
  Future<void> forget(String uid) async {
    await _stateDoc(uid).delete();
    await _forgetAll(coachMessagesCollection, uid, page: 400);
    await _forgetAll(mealsCollection, uid, page: 400);
    await _forgetAll(weighInsCollection, uid, page: 400);
    await _forgetAll(kitchenItemsCollection, uid, page: 400);
    // Up to 256 KiB each.
    await _forgetAll(mealPlansCollection, uid, page: 30);
    await _forgetAll(foodSpendCollection, uid, page: 400);
    await _forgetAll(coachPhotosCollection, uid, page: Account.photoPageSize);
  }

  Future<void> _forgetAll(
    String collection,
    String uid, {
    required int page,
  }) async {
    while (true) {
      final QuerySnapshot<Map<String, dynamic>> docs = await _firestore
          .collection(collection)
          .where('ownerID', isEqualTo: uid)
          .limit(page)
          .get();
      if (docs.docs.isEmpty) return;
      final WriteBatch batch = _firestore.batch();
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in docs.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }
}

/// [message] cut to [maxMessageBytes]: the outcomes' words first, then which
/// meal each was, then the text. A verdict paragraph (1500 characters)
/// always fits whole.
CoachMessage fitMessage(CoachMessage message) {
  int size(CoachMessage m) => utf8.encode(jsonEncode(m.toJson())).length;
  if (size(message) <= maxMessageBytes) return message;
  CoachMessage m = message.copyWith(
    outcomes: <ActionOutcome>[
      for (final ActionOutcome o in message.outcomes) o.bare,
    ],
  );
  if (size(m) <= maxMessageBytes) return m;
  m = message.copyWith(
    outcomes: <ActionOutcome>[
      for (final ActionOutcome o in message.outcomes)
        ActionOutcome(type: o.type, applied: o.applied, reason: o.reason),
    ],
  );
  String? text = m.text;
  while (size(m) > maxMessageBytes && text != null && text.length > 1) {
    text = text.substring(0, (text.length * 0.9).floor());
    m = m.copyWith(text: '$text…');
  }
  return m;
}

final Provider<CoachStore> coachStoreProvider = Provider<CoachStore>(
  (Ref ref) => FirestoreCoachStore(
    FirebaseFirestore.instance,
    ref.watch(sealerProvider),
  ),
);

final coachStateForUserProvider = StreamProvider.autoDispose
    .family<CoachState?, String>(
      retry: firestoreRetry,
      (ref, uid) => ref.watch(coachStoreProvider).watchState(uid),
    );

/// The person's coach state; null before the coach was first used.
final Provider<AsyncValue<CoachState?>> coachStateProvider =
    Provider.autoDispose<AsyncValue<CoachState?>>(
      (ref) => watchForSignedInUser(ref, coachStateForUserProvider.call),
    );

final coachMessagesForUserProvider = StreamProvider.autoDispose
    .family<List<StoredMessage>, ({String uid, int limit})>(
      retry: firestoreRetry,
      (ref, key) => ref
          .watch(coachStoreProvider)
          .watchMessages(key.uid, limit: key.limit),
    );

/// The chat's newest messages, newest first.
final Provider<AsyncValue<List<StoredMessage>>> coachMessagesProvider =
    Provider.autoDispose<AsyncValue<List<StoredMessage>>>(
      (ref) => watchForSignedInUser(
        ref,
        (String uid) =>
            coachMessagesForUserProvider((uid: uid, limit: chatPage)),
      ),
    );
