import 'package:cloud_firestore/cloud_firestore.dart';

/// The data of [doc], or null when there is no such document.
///
/// A document this device has written but not yet sent is read from the cache:
/// the server does not have it, and under the rules answers a read of a
/// missing document with permission-denied, as though it were deleted.
Future<Map<String, dynamic>?> readDocument(
  DocumentReference<Map<String, dynamic>> doc,
) async {
  try {
    final DocumentSnapshot<Map<String, dynamic>> kept = await doc.get(
      const GetOptions(source: Source.cache),
    );
    if (kept.metadata.hasPendingWrites) return kept.data();
  } on FirebaseException {
    // Not in the cache.
  }
  try {
    return (await doc.get()).data();
  } on FirebaseException catch (e) {
    if (e.code == 'permission-denied' || e.code == 'not-found') return null;
    rethrow;
  }
}
