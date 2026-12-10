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
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';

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
  });

  final String id;
  final DateTime createdAt;

  /// Whether the document does not exist yet.
  final bool creates;
  final MealEntry? entry;
}

abstract interface class MealStore {
  /// The meals logged on or after [since], newest logged first. One that
  /// will not open is left out.
  Stream<List<LoggedMeal>> watch(String uid, DateTime since);

  /// One meal; null when it was deleted or will not open.
  Future<LoggedMeal?> read(String id);

  String newId();

  /// Throws [CoachStateRefused]: `no_key` when this device has no journal
  /// key, `too_long` for a meal past what one document holds.
  Future<void> write(String uid, MealWrite change);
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
        .asyncMap((QuerySnapshot<Map<String, dynamic>> snapshot) async {
          return <LoggedMeal>[
            for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
                in snapshot.docs)
              ?await _open(opener, doc.id, doc.data()),
          ];
        });
  }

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
  Future<void> write(String uid, MealWrite change) async {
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
    // Not awaited past the local write: offline it shows at once and reaches
    // the server when the connection returns.
    unawaited(
      sent.catchError((Object e, StackTrace stack) {
        reportError(e, stack, context: 'while writing a meal');
      }),
    );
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
extension MealEdits on MealStore {
  /// Puts [entry] in place of [meal]'s.
  Future<void> replace(String uid, LoggedMeal meal, MealEntry entry) => write(
    uid,
    MealWrite(
      meal.id!,
      createdAt: meal.createdAt,
      creates: false,
      entry: entry,
    ),
  );

  Future<void> remove(String uid, LoggedMeal meal) => write(
    uid,
    MealWrite(meal.id!, createdAt: meal.createdAt, creates: false),
  );
}
