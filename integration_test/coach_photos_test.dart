import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_field_sealer.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/firebase_init.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/photos/photo_store.dart';

import 'support.dart';

// Against the emulator, since the rules are what answer a read of a document
// still on its way with permission-denied.
void main() {
  ensureE2EBinding();

  setUpAll(() async {
    requireEmulators();
    await initializeFirebase();
    await clearEmulators();
  });

  testWidgets('a photo and a meal read back before and after they reach the '
      'server, and as gone once deleted', (WidgetTester tester) async {
    final FirebaseFirestore firestore = FirebaseFirestore.instance;
    final String uid =
        (await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: 'e2e-coach-photos@example.com',
          password: 'Passw0rdE2E',
        )).user!.uid;
    final JournalFieldSealer sealer = JournalFieldSealer(
      Sealer(aes: AesGcm.with256bits(), key: List<int>.filled(32, 7)),
    );
    final PhotoStore photos = FirestorePhotoStore(firestore, sealer);
    final MealStore meals = FirestoreMealStore(firestore, sealer);
    final Uint8List jpeg = Uint8List.fromList(<int>[
      0xFF, 0xD8, 0xFF, 0xE0, //
      ...utf8.encode('a photo'),
    ]);
    final String photo = photos.newId();
    final String meal = meals.newId();
    final DateTime now = DateTime.now();
    final MealWrite write = MealWrite(
      meal,
      createdAt: now,
      creates: true,
      entry: MealEntry(
        day: DateTime(now.year, now.month, now.day),
        text: 'Skyr',
        items: const <MealItem>[],
        at: now,
      ),
    );

    // The network stays on: offline the read falls back to the cache, and it
    // is the server's answer that must not be taken for a deletion.
    await photos.add(uid, photo, jpeg);
    expect(await photos.read(photo), jpeg);
    await meals.write(uid, write);
    expect((await meals.read(meal))?.entry.text, 'Skyr');

    await firestore.waitForPendingWrites().timeout(timeout);
    expect(await photos.read(photo), jpeg);
    expect((await meals.read(meal))?.entry.text, 'Skyr');

    await photos.delete(photo);
    await firestore.waitForPendingWrites().timeout(timeout);
    expect(await photos.read(photo), isNull);
    expect(await photos.read(photos.newId()), isNull);

    await FirebaseAuth.instance.signOut();
  });
}
