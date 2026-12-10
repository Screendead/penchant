import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/photos/photo_store.dart';

/// Keeps the photos last shown open in memory, so scrolling back to one
/// neither reads nor decrypts it again. Never on disk; gone on sign-out.
final photosKeptProvider = NotifierProvider<PhotosKept, void>(PhotosKept.new);

class PhotosKept extends Notifier<void> {
  /// Some 20 MB at the largest a photo may be.
  static const int most = 40;

  final Map<String, ProviderSubscription<AsyncValue<Uint8List?>>> _kept =
      <String, ProviderSubscription<AsyncValue<Uint8List?>>>{};

  @override
  void build() {
    ref.watch(userProvider.select((AsyncValue<User?> u) => u.value?.uid));
    // The subscriptions close with each rebuild.
    _kept.clear();
  }

  void keep(String doc) {
    final ProviderSubscription<AsyncValue<Uint8List?>>? had = _kept.remove(doc);
    _kept[doc] = had ?? ref.listen(coachPhotoProvider(doc), (_, _) {});
    while (_kept.length > most) {
      _kept.remove(_kept.keys.first)!.close();
    }
  }
}

/// What the album says of one photo: its kind and the coach's note.
final albumEntryProvider = Provider.autoDispose.family<AlbumPhoto?, String>((
  Ref ref,
  String doc,
) {
  for (final AlbumPhoto p
      in ref.watch(coachStateProvider).value?.album ?? const <AlbumPhoto>[]) {
    if (p.doc == doc) return p;
  }
  return null;
});

/// The photos of the person's body, oldest first.
final bodyPhotosProvider = Provider.autoDispose<List<AlbumPhoto>>(
  (Ref ref) => <AlbumPhoto>[
    for (final AlbumPhoto p
        in ref.watch(coachStateProvider).value?.album ?? const <AlbumPhoto>[])
      if (p.kind == PhotoKind.body) p,
  ]..sort((AlbumPhoto a, AlbumPhoto b) => a.at.compareTo(b.at)),
);

/// Deletes the photo in document [doc] and its album entry; false when the
/// album could not be written. The album goes first: it needs a connection,
/// and an entry left behind would offer the coach a photo that is gone.
Future<bool> deleteCoachPhoto(WidgetRef ref, String doc) async {
  final String? uid = ref.read(userProvider).value?.uid;
  if (uid == null) return false;
  final PhotoStore photos = ref.read(photoStoreProvider);
  final CoachStore store = ref.read(coachStoreProvider);
  try {
    await store.update(uid, (CoachState s) => s.withoutPhoto(doc));
    await photos.delete(doc);
  } on CoachStateRefused {
    return false;
  } on FirebaseException {
    return false;
  }
  if (ref.context.mounted) ref.invalidate(coachPhotoProvider(doc));
  return true;
}
