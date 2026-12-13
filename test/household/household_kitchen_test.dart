import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/writes/tracker_writes.dart';

import '../fake_sealer.dart';
import '../fakes.dart';
import '../kitchen_fixtures.dart';
import 'fake_household_remote.dart';
import 'household_fixtures.dart';

void main() {
  late FakeHouseholdRemote remote;
  late HouseholdService service;
  late HouseholdOpen forAlice;
  late HouseholdOpen forBob;
  final JournalKey alice = JournalKey.generate(Random(1));
  final JournalKey bob = JournalKey.generate(Random(2));

  setUp(() async {
    remote = FakeHouseholdRemote();
    service = HouseholdService(
      remote,
      aes128: AesGcm.with128bits(),
      aes256: AesGcm.with256bits(),
    );
    final HouseholdOpen h = await service.create(
      uid: 'alice',
      journalKey: alice,
    );
    final MadeInvite made = await service.invite(h, uid: 'alice');
    await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
    Future<HouseholdOpen> open(String uid, JournalKey key) async =>
        await service.resolve(
              await remote.householdsOnce(uid),
              uid: uid,
              journalKey: key,
            )
            as HouseholdOpen;
    forAlice = await open('alice', alice);
    forBob = await open('bob', bob);
  });

  KitchenWrite put(String id, KitchenItem entry, {bool creates = false}) =>
      KitchenWrite(
        id,
        createdAt: DateTime(2026, 12, 1),
        creates: creates,
        entry: entry,
      );

  group('the household kitchen store', () {
    test('writes sealed items both members read', () async {
      final HouseholdKitchenStore a = HouseholdKitchenStore(remote, forAlice);
      final HouseholdKitchenStore b = HouseholdKitchenStore(remote, forBob);
      final SentWrite sent = await a.write(
        'alice',
        put('item1', eggs(6), creates: true),
      );
      await sent.done;
      expect(sent.op, WriteOp.create);
      expect(sent.collection, 'households/${forAlice.hid}/kitchenItems');
      expect(isHouseholdShelfPath(sent.collection), isTrue);
      expect(isHouseholdShelfPath(kitchenItemsCollection), isFalse);

      final List<LoggedKitchenItem> seen = await b.watch('bob').first;
      expect(seen.single.id, 'item1');
      expect(seen.single.entry.amount, 6);
      expect(seen.single.createdAt, DateTime(2026, 12, 1));
    });

    test("a write from a copy older than the other member's change is "
        'refused, not written over it', () async {
      final HouseholdKitchenStore a = HouseholdKitchenStore(remote, forAlice);
      final HouseholdKitchenStore b = HouseholdKitchenStore(remote, forBob);
      await (await a.write('alice', put('item1', eggs(6), creates: true))).done;
      await a.watch('alice').first;
      await b.watch('bob').first;

      await (await a.write('alice', put('item1', eggs(5)))).done;
      // Bob's coach still holds rev 1.
      final SentWrite stale = await b.write('bob', put('item1', eggs(4)));
      await expectLater(
        stale.done,
        throwsA(
          isA<FirebaseException>().having(
            (FirebaseException e) => e.code,
            'code',
            'aborted',
          ),
        ),
      );
      final List<LoggedKitchenItem> now = await b.watch('bob').first;
      expect(now.single.entry.amount, 5);

      // Read again, it goes through.
      await (await b.write('bob', put('item1', eggs(4)))).done;
      expect(
        remote.shelf(forAlice.hid, HouseholdShelf.kitchenItems)['item1']!.rev,
        3,
      );
    });

    test('its own writes move its rev on, so an undo goes through', () async {
      final HouseholdKitchenStore a = HouseholdKitchenStore(remote, forAlice);
      await (await a.write('alice', put('item1', eggs(6), creates: true))).done;
      await (await a.write('alice', put('item1', eggs(5)))).done;
      await (await a.write('alice', put('item1', eggs(6)))).done;
      expect(
        remote.shelf(forAlice.hid, HouseholdShelf.kitchenItems)['item1']!.rev,
        3,
      );
    });

    test('a change to an item the other member deleted is refused', () async {
      final HouseholdKitchenStore a = HouseholdKitchenStore(remote, forAlice);
      final HouseholdKitchenStore b = HouseholdKitchenStore(remote, forBob);
      await (await a.write('alice', put('item1', eggs(6), creates: true))).done;
      await b.watch('bob').first;
      await (await a.write(
        'alice',
        KitchenWrite('item1', createdAt: DateTime(2026, 12, 1), creates: false),
      )).done;
      final SentWrite stale = await b.write('bob', put('item1', eggs(3)));
      await expectLater(stale.done, throwsA(isA<FirebaseException>()));
      expect(remote.shelf(forAlice.hid, HouseholdShelf.kitchenItems), isEmpty);
    });
  });

  group('the household meal-plan store', () {
    test(
      "keeps one plan a week under its Monday, whatever the caller's id",
      () async {
        final HouseholdMealPlanStore a = HouseholdMealPlanStore(
          remote,
          forAlice,
        );
        final HouseholdMealPlanStore b = HouseholdMealPlanStore(remote, forBob);
        final List<LoggedMealPlan> plans = kitchenPlans();
        for (final LoggedMealPlan p in plans) {
          final SentWrite sent = await a.write(
            'alice',
            MealPlanWrite(a.newId(), creates: true, plan: p.plan),
          );
          await sent.done;
        }
        expect(
          remote.shelf(forAlice.hid, HouseholdShelf.mealPlans).keys,
          <String>['2026-12-07', '2026-12-14'],
        );
        final List<LoggedMealPlan> fromSecond = await b
            .watch('bob', DateTime(2026, 12, 14))
            .first;
        expect(fromSecond.single.id, '2026-12-14');
        expect(fromSecond.single.createdAt, DateTime(2026, 12, 14));

        // Bob planned that week from what he read: his replaces it.
        final SentWrite again = await b.write(
          'bob',
          MealPlanWrite('other', creates: true, plan: plans.last.plan),
        );
        await again.done;
        expect(again.op, WriteOp.update);
        expect(
          remote
              .shelf(forAlice.hid, HouseholdShelf.mealPlans)['2026-12-14']!
              .rev,
          2,
        );
      },
    );

    test(
      'a week the other member planned unseen is not written over',
      () async {
        final HouseholdMealPlanStore a = HouseholdMealPlanStore(
          remote,
          forAlice,
        );
        final HouseholdMealPlanStore b = HouseholdMealPlanStore(remote, forBob);
        final MealPlan week = kitchenPlans().first.plan;
        await (await a.write(
          'alice',
          MealPlanWrite('x', creates: true, plan: week),
        )).done;
        final SentWrite blind = await b.write(
          'bob',
          MealPlanWrite('y', creates: true, plan: week),
        );
        await expectLater(blind.done, throwsA(isA<FirebaseException>()));
      },
    );
  });

  group('the stores the kitchen providers give', () {
    ProviderContainer container(HouseholdRemote remote, JournalKey key) {
      final ProviderContainer c = ProviderContainer(
        overrides: [
          sealerProvider.overrideWithValue(FakeSealer()),
          userProvider.overrideWith(
            (ref) => Stream<User?>.value(FakeUser('bob')),
          ),
          householdRemoteProvider.overrideWithValue(remote),
          householdServiceProvider.overrideWithValue(service),
          householdJournalKeyProvider.overrideWithValue(key),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<void> settle(ProviderContainer c) async {
      final ProviderSubscription<Object?> s = c.listen(
        householdProvider,
        (_, _) {},
      );
      addTearDown(s.close);
      for (int i = 0; i < 200 && !c.read(householdProvider).hasValue; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test("in a household, the household's", () async {
      final ProviderContainer c = container(remote, bob);
      await settle(c);
      final KitchenStore kitchen = c.read(kitchenStoreProvider);
      final MealPlanStore plans = c.read(mealPlanStoreProvider);
      expect(kitchen, isA<HouseholdKitchenStore>());
      expect(plans, isA<HouseholdMealPlanStore>());
      expect((kitchen as HouseholdKitchenStore).household.hid, forBob.hid);
    });

    test('while the household loads, or its key will not open, none: reads '
        'wait and writes are refused', () async {
      final ProviderContainer loading = container(remote, bob);
      expect(
        loading.read(kitchenStoreProvider),
        isA<UnavailableKitchenStore>(),
      );

      final ProviderContainer locked = container(
        remote,
        JournalKey.generate(Random(5)),
      );
      await settle(locked);
      expect(locked.read(householdProvider).value, isA<HouseholdLocked>());
      final KitchenStore kitchen = locked.read(kitchenStoreProvider);
      expect(kitchen, isA<UnavailableKitchenStore>());
      expect(
        locked.read(mealPlanStoreProvider),
        isA<UnavailableKitchenStore>(),
      );
      await expectLater(
        kitchen.write('bob', put('item1', eggs(1), creates: true)),
        throwsA(isA<CoachStateRefused>()),
      );
    });
  });
}
