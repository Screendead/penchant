// The Firestore types are @sealed, and a mock is the only way to build one
// without a Firestore instance.
// ignore_for_file: subtype_of_sealed_class

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tracker/crypto/journal_field_sealer.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';

import 'fake_sealer.dart';
import 'household/fake_household_remote.dart';
import 'kitchen_fixtures.dart';

class _Firestore extends Mock implements FirebaseFirestore {}

class _Collection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _Query extends Mock implements Query<Map<String, dynamic>> {}

class _Snapshot extends Mock implements QuerySnapshot<Map<String, dynamic>> {}

class _Metadata extends Mock implements SnapshotMetadata {}

class _Doc extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

// Both envelopes of the app's sealer, counting every one it opens.
class _CountingSealer implements FieldSealer, FileSealer {
  final JournalFieldSealer _real = JournalFieldSealer(
    Sealer(aes: AesGcm.with256bits(), key: List<int>.filled(32, 7)),
  );
  int opens = 0;

  @override
  Future<Uint8List> seal(
    Map<String, Object?> fields, {
    required String context,
  }) => _real.seal(fields, context: context);

  @override
  Future<Map<String, Object?>> open(
    Uint8List envelope, {
    required String context,
  }) {
    opens++;
    return _real.open(envelope, context: context);
  }

  @override
  Future<Uint8List> sealFile(List<int> bytes, {required String context}) =>
      _real.sealFile(bytes, context: context);

  @override
  Future<Uint8List> openFile(List<int> envelope, {required String context}) {
    opens++;
    return _real.openFile(envelope, context: context);
  }
}

// The household key's AES, counting every decryption.
class _CountingAes extends DartAesGcm {
  _CountingAes() : super.with256bits();

  int decrypts = 0;

  @override
  List<int> decryptSync(
    SecretBox secretBox, {
    required SecretKeyData secretKeyData,
    List<int> aad = const <int>[],
  }) {
    decrypts++;
    return super.decryptSync(secretBox, secretKeyData: secretKeyData, aad: aad);
  }
}

KitchenItem _item(int i, {double amount = 1}) => KitchenItem(
  name: 'Item $i',
  place: KitchenPlace.values[i % 3],
  amount: amount,
  unit: KitchenUnit.item,
  at: DateTime(2026, 12, 13, 9),
  via: KitchenVia.person,
);

_Doc _doc(String id, Map<String, dynamic> data, {bool pending = false}) {
  final _Metadata metadata = _Metadata();
  when(() => metadata.hasPendingWrites).thenReturn(pending);
  final _Doc doc = _Doc();
  when(() => doc.id).thenReturn(id);
  // A fresh map and fresh bytes each time, as each snapshot delivers.
  when(() => doc.data()).thenAnswer(
    (_) => <String, dynamic>{
      for (final MapEntry<String, dynamic>(:key, :value) in data.entries)
        key: value is Blob ? Blob(Uint8List.fromList(value.bytes)) : value,
    },
  );
  when(() => doc.metadata).thenReturn(metadata);
  return doc;
}

_Snapshot _snapshot(List<_Doc> docs) {
  final _Snapshot s = _Snapshot();
  when(() => s.docs).thenReturn(docs);
  return s;
}

void main() {
  group('a personal kitchen of 50 items', () {
    late _CountingSealer sealer;
    late StreamController<QuerySnapshot<Map<String, dynamic>>> server;
    late List<List<LoggedKitchenItem>> seen;
    late Map<String, Map<String, dynamic>> stored;

    Future<void> put(int i, {double amount = 1}) async {
      final String id = 'item$i';
      stored[id] = <String, dynamic>{
        'ownerID': 'u',
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
        sealedField: Blob(
          await sealer.sealFile(
            utf8.encode(jsonEncode(_item(i, amount: amount).toJson())),
            context: sealContext(kitchenItemsCollection, id),
          ),
        ),
      };
    }

    Future<int> deliver() async {
      final int before = sealer.opens;
      server.add(
        _snapshot(<_Doc>[
          for (final MapEntry<String, Map<String, dynamic>>(:key, :value)
              in stored.entries)
            _doc(key, value),
        ]),
      );
      await pumpEventQueue();
      return sealer.opens - before;
    }

    setUp(() async {
      sealer = _CountingSealer();
      server = StreamController<QuerySnapshot<Map<String, dynamic>>>();
      seen = <List<LoggedKitchenItem>>[];
      stored = <String, Map<String, dynamic>>{};
      final _Firestore firestore = _Firestore();
      final _Collection collection = _Collection();
      final _Query query = _Query();
      when(
        () => firestore.collection(kitchenItemsCollection),
      ).thenReturn(collection);
      when(() => collection.where('ownerID', isEqualTo: 'u')).thenReturn(query);
      when(query.snapshots).thenAnswer((_) => server.stream);
      for (int i = 0; i < 50; i++) {
        await put(i);
      }
      FirestoreKitchenStore(firestore, sealer).watch('u').listen(seen.add);
    });

    tearDown(() => server.close());

    test('opens only the item an edit changed, and shows the edit', () async {
      final int first = await deliver();
      // The other phone resealed item 7 with a new amount.
      await put(7, amount: 4);
      final int edited = await deliver();
      final int unchanged = await deliver();
      printOnFailure(
        'opens: first $first, one edited $edited, none $unchanged',
      );

      expect(first, 50);
      expect(edited, 1);
      expect(unchanged, 0);
      expect(seen, hasLength(3));
      expect(seen.last, hasLength(50));
      expect(
        seen.last
            .singleWhere((LoggedKitchenItem i) => i.id == 'item7')
            .entry
            .amount,
        4,
      );
    });

    test('a reseal of the same content is opened again', () async {
      await deliver();
      await put(7);
      expect(await deliver(), 1);
    });

    test('an envelope that no longer opens shows nothing for it', () async {
      await deliver();
      final Uint8List bytes = Uint8List.fromList(
        (stored['item7']![sealedField] as Blob).bytes,
      );
      bytes[bytes.length - 1] ^= 1;
      stored['item7']![sealedField] = Blob(bytes);

      expect(await deliver(), 1);
      expect(
        seen.last.map((LoggedKitchenItem i) => i.id),
        isNot(contains('item7')),
      );
    });

    test('an item deleted and written again under its id opens', () async {
      await deliver();
      final Map<String, dynamic> had = stored.remove('item7')!;
      expect(await deliver(), 0);
      stored['item7'] = had;
      expect(await deliver(), 1);
    });
  });

  group('a day of 20 entries', () {
    late FakeSealer sealer;
    late List<_Doc Function({bool pending})> entries;

    setUp(() async {
      sealer = FakeSealer();
      entries = <_Doc Function({bool pending})>[
        for (int i = 0; i < 20; i++)
          await (() async {
            final String id = 'a$i';
            final Map<String, dynamic> data = <String, dynamic>{
              'ownerID': 'u',
              'viceID': 'coffee',
              'quantity': 1,
              'createdAt': Timestamp.fromDate(DateTime(2026, 12, 14, 8, i)),
              sealedField: Blob(
                await sealer.seal(<String, Object?>{
                  'note': 'Cup $i',
                }, context: sealContext('activities', id)),
              ),
            };
            return ({bool pending = false}) => _doc(id, data, pending: pending);
          })(),
      ];
    });

    _Snapshot day({required bool lastPending}) => _snapshot(<_Doc>[
      for (int i = 0; i < entries.length; i++)
        entries[i](pending: lastPending && i == entries.length - 1),
    ]);

    test(
      'an acknowledgement that changes only metadata opens nothing',
      () async {
        final SealedOpener opener = SealedOpener(sealer);
        Future<List<ViceActivity>> open(_Snapshot s) =>
            opener.snapshot(() => ViceActivity.openQuerySnapshot(s, opener));

        final List<ViceActivity> written = await open(day(lastPending: true));
        final int first = sealer.opened.length;
        final List<ViceActivity> acked = await open(day(lastPending: false));
        final int ack = sealer.opened.length - first;

        expect(first, 20);
        expect(ack, 0);
        expect(written.last.pending, isTrue);
        expect(acked.last.pending, isFalse);
        expect(acked.map((ViceActivity a) => a.note), <String>[
          for (int i = 0; i < 20; i++) 'Cup $i',
        ]);
      },
    );

    test('opens outside a snapshot are never remembered', () async {
      final SealedOpener opener = SealedOpener(sealer);
      await ViceActivity.openQuerySnapshot(day(lastPending: true), opener);
      await ViceActivity.openQuerySnapshot(day(lastPending: false), opener);
      expect(sealer.opened, hasLength(40));
    });
  });

  group('this week and next week\'s plans, each with shopping ticks', () {
    test(
      'a tick opens only the ticks it changed, and shows the tick',
      () async {
        final _CountingSealer sealer = _CountingSealer();
        final StreamController<QuerySnapshot<Map<String, dynamic>>> server =
            StreamController<QuerySnapshot<Map<String, dynamic>>>();
        addTearDown(server.close);
        final List<LoggedMealPlan> plans = kitchenPlans();
        final Map<String, Map<String, dynamic>> stored =
            <String, Map<String, dynamic>>{};
        Future<Blob> ticks(LoggedMealPlan p, List<String> keys) async => Blob(
          await sealer.sealFile(
            utf8.encode(
              jsonEncode(
                ShoppingTicks(
                  planAt: p.plan.at.millisecondsSinceEpoch,
                  lines: <String, ShopTick>{
                    for (final String k in keys) k: ShopTick(item: 'i$k'),
                  },
                ).toJson(),
              ),
            ),
            context: ticksContext(p.id),
          ),
        );
        for (final LoggedMealPlan p in plans) {
          stored[p.id] = <String, dynamic>{
            'ownerID': 'u',
            'createdAt': Timestamp.fromDate(p.createdAt),
            sealedField: Blob(
              await sealer.sealFile(
                utf8.encode(jsonEncode(p.plan.toJson())),
                context: sealContext(mealPlansCollection, p.id),
              ),
            ),
            ticksField: await ticks(p, <String>['eggs']),
          };
        }
        final List<List<LoggedMealPlan>> seen = <List<LoggedMealPlan>>[];
        Future<int> deliver() async {
          final int before = sealer.opens;
          server.add(
            _snapshot(<_Doc>[
              for (final MapEntry<String, Map<String, dynamic>>(:key, :value)
                  in stored.entries)
                _doc(key, value),
            ]),
          );
          await pumpEventQueue();
          return sealer.opens - before;
        }

        final _Firestore firestore = _Firestore();
        final _Collection collection = _Collection();
        final _Query query = _Query();
        when(() => firestore.collection('mealPlans')).thenReturn(collection);
        when(
          () => collection.where('ownerID', isEqualTo: 'u'),
        ).thenReturn(query);
        when(
          () => query.where(
            'createdAt',
            isGreaterThanOrEqualTo: any(named: 'isGreaterThanOrEqualTo'),
          ),
        ).thenReturn(query);
        when(
          () => query.orderBy('createdAt', descending: true),
        ).thenReturn(query);
        when(query.snapshots).thenAnswer((_) => server.stream);
        FirestoreMealPlanStore(
          firestore,
          sealer,
        ).watch('u', DateTime(2026, 11, 30)).listen(seen.add);

        final int first = await deliver();
        final LoggedMealPlan next = plans.last;
        stored[next.id]![ticksField] = await ticks(next, <String>[
          'eggs',
          'milk',
        ]);
        final int ticked = await deliver();

        expect(first, 2 * plans.length);
        expect(ticked, 1);
        expect(
          seen.last
              .singleWhere((LoggedMealPlan p) => p.id == next.id)
              .storedTicks
              ?.ticked('milk'),
          isTrue,
        );
      },
    );
  });

  group('a habit\'s history of 50 entries', () {
    test('a note edited on the other phone opens only that entry', () async {
      final FakeSealer sealer = FakeSealer();
      final Map<String, Map<String, dynamic>> stored =
          <String, Map<String, dynamic>>{};
      Future<void> put(int i, String note) async {
        final String id = 'a$i';
        stored[id] = <String, dynamic>{
          'ownerID': 'u',
          'viceID': 'coffee',
          'quantity': 1,
          'createdAt': Timestamp.fromDate(DateTime(2026, 11, 1 + i % 28, i)),
          sealedField: Blob(
            await sealer.seal(<String, Object?>{
              'note': note,
            }, context: sealContext('activities', id)),
          ),
        };
      }

      for (int i = 0; i < 50; i++) {
        await put(i, 'Cup $i');
      }
      // As viceActivityHistoryForUserProvider opens each snapshot.
      final SealedOpener opener = SealedOpener(sealer);
      Future<List<ViceActivity>> open() => opener.snapshot(
        () => ViceActivity.openQuerySnapshot(
          _snapshot(<_Doc>[
            for (final MapEntry<String, Map<String, dynamic>>(:key, :value)
                in stored.entries)
              _doc(key, value),
          ]),
          opener,
        ),
      );

      await open();
      final int first = sealer.opened.length;
      await put(30, 'Decaf');
      final List<ViceActivity> edited = await open();

      expect(first, 50);
      expect(sealer.opened.length - first, 1);
      expect(
        edited.singleWhere((ViceActivity a) => a.id == 'a30').note,
        'Decaf',
      );
    });
  });

  group('a household kitchen of 50 items', () {
    test('opens only the item the other member changed', () async {
      final FakeHouseholdRemote remote = FakeHouseholdRemote();
      final _CountingAes aes = _CountingAes();
      final HouseholdService service = HouseholdService(
        remote,
        aes128: AesGcm.with128bits(),
        aes256: aes,
      );
      final JournalKey alice = JournalKey.generate(Random(1));
      final JournalKey bob = JournalKey.generate(Random(2));
      final HouseholdOpen made = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      final MadeInvite invite = await service.invite(made, uid: 'alice');
      await service.join(uid: 'bob', journalKey: bob, invite: invite.invite);
      Future<HouseholdOpen> open(String uid, JournalKey key) async =>
          await service.resolve(
                await remote.householdsOnce(uid),
                uid: uid,
                journalKey: key,
              )
              as HouseholdOpen;
      final HouseholdKitchenStore a = HouseholdKitchenStore(
        remote,
        await open('alice', alice),
      );
      final HouseholdKitchenStore b = HouseholdKitchenStore(
        remote,
        await open('bob', bob),
      );
      for (int i = 0; i < 50; i++) {
        await (await a.write(
          'alice',
          KitchenWrite(
            'item$i',
            createdAt: DateTime(2026, 12, 1),
            creates: true,
            entry: _item(i),
          ),
        )).done;
      }

      final List<List<LoggedKitchenItem>> seen = <List<LoggedKitchenItem>>[];
      aes.decrypts = 0;
      final StreamSubscription<List<LoggedKitchenItem>> listening = a
          .watch('alice')
          .listen(seen.add);
      await pumpEventQueue();
      final int first = aes.decrypts;
      final LoggedKitchenItem had = seen.last.singleWhere(
        (LoggedKitchenItem i) => i.id == 'item7',
      );
      await (await b.write(
        'bob',
        KitchenWrite(
          'item7',
          createdAt: DateTime(2026, 12, 1),
          baseRev: had.rev,
          creates: false,
          entry: _item(7, amount: 4),
        ),
      )).done;
      await pumpEventQueue();
      final int edited = aes.decrypts - first;
      await listening.cancel();
      printOnFailure('household opens: first $first, one edited $edited');

      expect(first, 50);
      expect(edited, 1);
      expect(
        seen.last
            .singleWhere((LoggedKitchenItem i) => i.id == 'item7')
            .entry
            .amount,
        4,
      );
    });
  });
}
