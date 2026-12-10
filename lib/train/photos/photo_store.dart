// Where the photos sent to the coach live
// (docs/fitness/coach-food-photos.md, "Storage"): `coachPhotos/{id}`, each
// one JPEG sealed with the file envelope and never updated.

import 'dart:async';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;

/// The most one JPEG may be: the rules' 512 KiB bucket, with room for the
/// length prefix.
const int maxPhotoBytes = 520000;

/// A photo going with a message: the document it is stored as
/// ([PhotoStore.newId]) and its bytes, kept so Try again can send it again.
class SentPhoto {
  const SentPhoto(this.doc, this.jpeg);

  final String doc;
  final Uint8List jpeg;
}

bool isJpeg(List<int> bytes) =>
    bytes.length > 3 &&
    bytes[0] == 0xFF &&
    bytes[1] == 0xD8 &&
    bytes[2] == 0xFF;

/// The photo's document is there and will not open with this device's key.
class UnreadablePhoto implements Exception {
  const UnreadablePhoto();
}

abstract interface class PhotoStore {
  /// A fresh document id, for a message that must name its photo.
  String newId();

  /// Stores [jpeg] under [id]. Throws [CoachStateRefused] (`no_key`) when
  /// this device has no journal key, and [ArgumentError] for what is not a
  /// JPEG of at most [maxPhotoBytes].
  Future<void> add(String uid, String id, Uint8List jpeg);

  /// The JPEG; null when there is no such document. Throws
  /// [UnreadablePhoto] when there is one and it will not open.
  Future<Uint8List?> read(String id);

  Future<void> delete(String id);
}

class FirestorePhotoStore implements PhotoStore {
  FirestorePhotoStore(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  @override
  String newId() => _firestore.collection('coachPhotos').doc().id;

  @override
  Future<void> add(String uid, String id, Uint8List jpeg) async {
    if (!isJpeg(jpeg) || jpeg.length > maxPhotoBytes) {
      throw ArgumentError('not a photo the coach can be sent');
    }
    final FieldSealer? sealer = _sealer;
    if (sealer is! FileSealer) throw const CoachStateRefused('no_key');
    final Uint8List envelope = await (sealer as FileSealer).sealFile(
      jpeg,
      context: sealContext(coachPhotosCollection, id),
    );
    // Not awaited past the local write, as a message is not.
    unawaited(
      _firestore
          .collection('coachPhotos')
          .doc(id)
          .set(<String, Object?>{
            sealedField: Blob(envelope),
            'ownerID': uid,
            'createdAt': clock.now(),
          })
          .catchError((Object e, StackTrace stack) {
            reportError(e, stack, context: 'while storing a coach photo');
          }),
    );
  }

  @override
  Future<Uint8List?> read(String id) async {
    try {
      final Map<String, dynamic>? data =
          (await _firestore.collection('coachPhotos').doc(id).get()).data();
      if (data == null) return null;
      final Map<String, Object?>? opened = await SealedOpener(
        _sealer,
      ).open(coachPhotosCollection, id, data);
      return switch (opened?[openedPhotoField]) {
        final Blob jpeg => jpeg.bytes,
        _ => throw const UnreadablePhoto(),
      };
    } on FirebaseException catch (e) {
      // A missing document reads as denied under the rules.
      if (e.code == 'permission-denied' || e.code == 'not-found') return null;
      rethrow;
    }
  }

  @override
  Future<void> delete(String id) async {
    unawaited(
      _firestore.collection('coachPhotos').doc(id).delete().catchError((
        Object e,
        StackTrace stack,
      ) {
        reportError(e, stack, context: 'while deleting a coach photo');
      }),
    );
  }
}

final Provider<PhotoStore> photoStoreProvider = Provider<PhotoStore>(
  (Ref ref) => FirestorePhotoStore(
    FirebaseFirestore.instance,
    ref.watch(sealerProvider),
  ),
);

/// One photo's JPEG by document id, kept while something shows it: what
/// [PhotoStore.read] gives or throws.
final coachPhotoProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>(
      (ref, String id) => ref.watch(photoStoreProvider).read(id),
      // Another key brings another store, which reads again by itself.
      retry: (int count, Object error) =>
          error is UnreadablePhoto ? null : firestoreRetry(count, error),
    );
