// Where the food log lives (docs/fitness/coach-food-photos.md, "The food
// log"): `meals/{id}`, each one [MealEntry] sealed with the file envelope.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// How far back the app follows the food log.
const int mealLogDays = 100;

/// One change to the food log: [entry] written to document [id], or with
/// none the document deleted.
class MealWrite {
  const MealWrite(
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
  final MealEntry? entry;

  /// The meal before, for [refused] to say which one a deletion was of.
  final MealEntry? was;

  /// The banner's line when the server refuses it. The queued-write journal
  /// keeps it in plain text, so it says when the meal was and never what.
  String get refused {
    final MealEntry? e = entry ?? was;
    final String when = e == null
        ? ''
        : ' on ${formatShortDay(e.day)}${e.time == null ? '' : ', ${e.time}'}';
    return entry == null
        ? 'Not deleted: a meal$when'
        : creates
        ? 'Not saved: a meal$when'
        : 'Not saved: a change to a meal$when';
  }
}

abstract interface class MealStore {
  /// The meals logged on or after [since], newest logged first. One that
  /// will not open is left out.
  Stream<List<LoggedMeal>> watch(String uid, DateTime since);

  /// One meal; null when it was deleted or will not open.
  Future<LoggedMeal?> read(String id);

  String newId();

  /// Throws [CoachStateRefused]: `no_key` when this device has no journal
  /// key, `too_long` for a meal past what one document holds. The write
  /// returned is made on this device at once; [settleMeal] follows it to the
  /// server.
  Future<SentWrite> write(String uid, MealWrite change);
}

class FirestoreMealStore implements MealStore {
  FirestoreMealStore(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  @override
  Stream<List<LoggedMeal>> watch(String uid, DateTime since) {
    final SealedOpener opener = SealedOpener(_sealer);
    return _firestore
        .collection('meals')
        .where('ownerID', isEqualTo: uid)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .orderBy('createdAt', descending: true)
        .snapshots()
        .asyncMap(
          (QuerySnapshot<Map<String, dynamic>> snapshot) =>
              _openAll(opener, snapshot),
        );
  }

  /// [watch]'s meals once, from this device or from the server alone.
  Future<List<LoggedMeal>> since(
    String uid,
    DateTime since, {
    required bool server,
  }) async => _openAll(
    SealedOpener(_sealer),
    await _firestore
        .collection('meals')
        .where('ownerID', isEqualTo: uid)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .orderBy('createdAt', descending: true)
        .get(GetOptions(source: server ? Source.server : Source.cache)),
  );

  Future<List<LoggedMeal>> _openAll(
    SealedOpener opener,
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) async => <LoggedMeal>[
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs)
      ?await _open(opener, doc.id, doc.data()),
  ];

  Future<LoggedMeal?> _open(
    SealedOpener opener,
    String id,
    Map<String, dynamic> data,
  ) async {
    final MealEntry? entry = MealEntry.fromJson(
      await opener.open(mealsCollection, id, data),
    );
    if (entry == null) return null;
    return LoggedMeal(
      entry,
      id: id,
      createdAt: switch (data['createdAt']) {
        final Timestamp t => t.toDate(),
        _ => entry.at,
      },
    );
  }

  @override
  Future<LoggedMeal?> read(String id) async {
    try {
      final Map<String, dynamic>? data =
          (await _firestore.collection('meals').doc(id).get()).data();
      return data == null ? null : await _open(SealedOpener(_sealer), id, data);
    } on FirebaseException catch (e) {
      // A missing document reads as denied under the rules.
      if (e.code == 'permission-denied' || e.code == 'not-found') return null;
      rethrow;
    }
  }

  @override
  String newId() => _firestore.collection('meals').doc().id;

  @override
  Future<SentWrite> write(String uid, MealWrite change) async {
    final DocumentReference<Map<String, dynamic>> doc = _firestore
        .collection('meals')
        .doc(change.id);
    final MealEntry? entry = change.entry;
    final Future<void> sent;
    if (entry == null) {
      sent = doc.delete();
    } else {
      final FieldSealer? sealer = _sealer;
      if (sealer is! FileSealer) throw const CoachStateRefused('no_key');
      if (!entry.fits) throw const CoachStateRefused('too_long');
      final Uint8List envelope = await (sealer as FileSealer).sealFile(
        utf8.encode(jsonEncode(entry.toJson())),
        context: sealContext(mealsCollection, change.id),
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
      collection: mealsCollection,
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
Future<bool> settleMeal(
  RejectedWrites rejected,
  SentWrite sent,
  MealWrite change,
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
    reportError(e, stack, context: 'while writing a meal');
    report(e);
    return false;
  }
}

final Provider<MealStore> mealStoreProvider = Provider<MealStore>(
  (Ref ref) =>
      FirestoreMealStore(FirebaseFirestore.instance, ref.watch(sealerProvider)),
);

final mealsForUserProvider = StreamProvider.autoDispose
    .family<List<LoggedMeal>, ({String uid, DateTime since})>(
      retry: firestoreRetry,
      (ref, key) => ref.watch(mealStoreProvider).watch(key.uid, key.since),
    );

/// The last [mealLogDays] days of meals, newest logged first, without those
/// an older build kept in the coach state ([foodLogProvider] has both).
final Provider<AsyncValue<List<LoggedMeal>>> mealsProvider =
    Provider.autoDispose<AsyncValue<List<LoggedMeal>>>((ref) {
      final DateTime since = addDays(ref.watch(todayProvider), -mealLogDays);
      return watchForSignedInUser(
        ref,
        (String uid) => mealsForUserProvider((uid: uid, since: since)),
      );
    });

/// Every meal to show: [mealsProvider]'s, then what an older build kept.
final Provider<AsyncValue<List<LoggedMeal>>> foodLogProvider =
    Provider.autoDispose<AsyncValue<List<LoggedMeal>>>((ref) {
      final List<MealRecord> older =
          ref.watch(coachStateProvider).value?.meals ?? const <MealRecord>[];
      return ref
          .watch(mealsProvider)
          .whenData(
            (List<LoggedMeal> meals) => <LoggedMeal>[
              ...meals,
              for (final MealRecord m in older) m.logged,
            ],
          );
    });

/// The food log as the person changes it.
extension MealEdits on LoggedMeal {
  /// Puts [to] in place of its entry.
  MealWrite replaced(MealEntry to) =>
      MealWrite(id!, createdAt: createdAt, creates: false, entry: to);

  MealWrite get removed =>
      MealWrite(id!, createdAt: createdAt, creates: false, was: entry);

  /// Puts it back once [removed].
  MealWrite get restored =>
      MealWrite(id!, createdAt: createdAt, creates: true, entry: entry);
}
