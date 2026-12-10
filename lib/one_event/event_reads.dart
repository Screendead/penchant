// What joining an event reads beyond the streams the app follows
// (docs/fitness/one-event.md): entries by id and by time, and the meals near
// them. A document this device has just written is never missing here, and
// only the server's word makes one so.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/writes/settle_write.dart' show writeTimeout;
import 'package:tracker/writes/tracker_writes.dart';

abstract interface class EventReads {
  /// The entries of [ids] that are there and open here: this device's copy,
  /// or the server's where it has none. [fresh] asks the server first for any
  /// this device is not still sending.
  Future<List<ViceActivity>> entries(
    String uid,
    Iterable<String> ids, {
    bool fresh = false,
  });

  /// Every entry from [from] to before [to] as this device has them, or with
  /// [server] as the server does, what is still being sent included; null
  /// when it does not answer.
  Future<List<ViceActivity>?> between(
    String uid,
    DateTime from,
    DateTime to, {
    required bool server,
  });

  /// The meals logged from [since], likewise.
  Future<List<LoggedMeal>?> mealsSince(
    String uid,
    DateTime since, {
    required bool server,
  });

  /// Whether the server says entry [id] is not there.
  Future<bool> gone(String uid, String id);
}

class FirestoreEventReads implements EventReads {
  FirestoreEventReads(this._firestore, this._sealer, this._writes, this._meals);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;
  final TrackerWrites _writes;
  final FirestoreMealStore _meals;

  @override
  Future<List<ViceActivity>> entries(
    String uid,
    Iterable<String> ids, {
    bool fresh = false,
  }) async => <ViceActivity>[
    for (final ViceActivity? a in await Future.wait(<Future<ViceActivity?>>[
      for (final String id in ids.toSet()) _entry(uid, id, fresh),
    ]))
      if (a != null && !a.locked) a,
  ];

  Future<ViceActivity?> _entry(String uid, String id, bool fresh) async {
    final SealedOpener opener = SealedOpener(_sealer);
    ViceActivity? here;
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await _firestore
          .collection('activities')
          .doc(id)
          .get(const GetOptions(source: Source.cache));
      if (doc.data() case final Map<String, dynamic> data) {
        here = await ViceActivity.open(doc, data, opener);
      }
    } on FirebaseException {
      // Not on this device.
    }
    if (here != null && (!fresh || here.pending)) return here;
    try {
      final Map<String, Object?>? data = await _writes
          .serverDocument('activities', id, ownerID: uid)
          .timeout(writeTimeout);
      return data == null
          ? null
          : ViceActivity.fromJson(
              id: id,
              json: data,
              opened: await opener.open('activities', id, data),
            );
    } on FirebaseException {
      return here;
    } on TimeoutException {
      return here;
    }
  }

  @override
  Future<List<ViceActivity>?> between(
    String uid,
    DateTime from,
    DateTime to, {
    required bool server,
  }) => _asked(
    () async => ViceActivity.openQuerySnapshot(
      await _firestore
          .collection('activities')
          .where('ownerID', isEqualTo: uid)
          .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
          .where('createdAt', isLessThan: Timestamp.fromDate(to))
          .orderBy('createdAt', descending: true)
          .get(GetOptions(source: server ? Source.server : Source.cache)),
      SealedOpener(_sealer),
    ),
  );

  @override
  Future<List<LoggedMeal>?> mealsSince(
    String uid,
    DateTime since, {
    required bool server,
  }) => _asked(() => _meals.since(uid, since, server: server));

  Future<T?> _asked<T>(Future<T> Function() read) async {
    try {
      return await read().timeout(writeTimeout);
    } on FirebaseException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  @override
  Future<bool> gone(String uid, String id) async {
    try {
      return await _writes
              .serverDocument('activities', id, ownerID: uid)
              .timeout(writeTimeout) ==
          null;
    } on FirebaseException {
      return false;
    } on TimeoutException {
      return false;
    }
  }
}

final Provider<EventReads> eventReadsProvider = Provider<EventReads>((Ref ref) {
  final FieldSealer? sealer = ref.watch(sealerProvider);
  return FirestoreEventReads(
    FirebaseFirestore.instance,
    sealer,
    ref.watch(trackerWritesProvider),
    FirestoreMealStore(FirebaseFirestore.instance, sealer),
  );
});
