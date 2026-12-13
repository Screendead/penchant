import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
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
import 'package:tracker/train/kitchen/shopping_ticks.dart';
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

    test('a change made from an older copy is refused even while the '
        'listener has caught up', () async {
      final HouseholdKitchenStore a = HouseholdKitchenStore(remote, forAlice);
      final HouseholdKitchenStore b = HouseholdKitchenStore(remote, forBob);
      await (await a.write('alice', put('item1', eggs(6), creates: true))).done;
      final List<List<LoggedKitchenItem>> heard = <List<LoggedKitchenItem>>[];
      final StreamSubscription<List<LoggedKitchenItem>> listening = b
          .watch('bob')
          .listen(heard.add);
      addTearDown(listening.cancel);
      await pumpEventQueue();
      // Bob opens the edit sheet on rev 1...
      final LoggedKitchenItem read = heard.last.single;
      expect(read.rev, 1);
      // ...Alice's change lands, and his listener hears it...
      await (await a.write('alice', put('item1', eggs(5)))).done;
      await pumpEventQueue();
      expect(heard.last.single.rev, 2);
      // ...then he saves what he edited from rev 1.
      final SentWrite save = await b.write(
        'bob',
        KitchenWrite(
          'item1',
          createdAt: read.createdAt,
          creates: false,
          entry: eggs(1),
          baseRev: read.rev,
        ),
      );
      await expectLater(save.done, throwsA(isA<FirebaseException>()));
      expect(heard.last.single.entry.amount, 5);
    });

    test(
      'a change to a stored item made from no copy at all is refused',
      () async {
        final HouseholdKitchenStore a = HouseholdKitchenStore(remote, forAlice);
        final HouseholdKitchenStore b = HouseholdKitchenStore(remote, forBob);
        await (await a.write(
          'alice',
          put('item1', eggs(6), creates: true),
        )).done;
        final SentWrite blind = await b.write('bob', put('item1', eggs(2)));
        await expectLater(blind.done, throwsA(isA<FirebaseException>()));
      },
    );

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

    test('a tick is a plain write of the ticks alone: both members read it '
        'and the plan keeps its rev and its next write', () async {
      final HouseholdMealPlanStore a = HouseholdMealPlanStore(remote, forAlice);
      final HouseholdMealPlanStore b = HouseholdMealPlanStore(remote, forBob);
      final MealPlan week = kitchenPlans().last.plan;
      await (await a.write(
        'alice',
        MealPlanWrite('x', creates: true, plan: week),
      )).done;
      final LoggedMealPlan read =
          (await b.watch('bob', week.weekStart).first).single;
      final ShoppingTicks ticks = read.ticks.withTick(
        'eggs|item',
        const ShopTick(item: 'eggs', added: 6, unit: KitchenUnit.item),
      );

      final SentWrite sent = await b.writeTicks(read.id, ticks);
      await sent.done;
      expect(sent.op, WriteOp.update);
      expect(isHouseholdShelfPath(sent.collection), isTrue);
      final SealedRecord stored = remote.shelf(
        forAlice.hid,
        HouseholdShelf.mealPlans,
      )[read.id]!;
      expect(stored.rev, 1);
      expect(stored.ticks, isNotNull);

      final LoggedMealPlan seen =
          (await a.watch('alice', week.weekStart).first).single;
      expect(seen.ticks.ticked('eggs|item'), isTrue);
      expect(seen.ticks.lines['eggs|item']!.added, 6);

      // The tick left rev at 1, so Alice's plan from her copy still lands
      // and keeps the ticks.
      await (await a.write(
        'alice',
        MealPlanWrite(seen.id, creates: false, plan: week, baseRev: seen.rev),
      )).done;
      final SealedRecord after = remote.shelf(
        forAlice.hid,
        HouseholdShelf.mealPlans,
      )[read.id]!;
      expect(after.rev, 2);
      expect(after.ticks, stored.ticks);
    });

    test('ticks on a week with no plan are refused', () async {
      final HouseholdMealPlanStore b = HouseholdMealPlanStore(remote, forBob);
      final SentWrite sent = await b.writeTicks(
        '2026-12-14',
        ShoppingTicks.none(DateTime(2026, 12, 14)),
      );
      await expectLater(sent.done, throwsA(isA<FirebaseException>()));
    });
  });

  group('the stores the kitchen providers give', () {
    final _Personal personal = _Personal();

    ProviderContainer container(HouseholdRemote remote, JournalKey key) {
      final ProviderContainer c = ProviderContainer(
        overrides: [
          personalKitchenStoreProvider.overrideWithValue(personal),
          personalMealPlanStoreProvider.overrideWithValue(personal),
          sealerProvider.overrideWithValue(FakeSealer()),
          userProvider.overrideWith(
            (ref) => Stream<User?>.value(FakeUser('bob')),
          ),
          householdRemoteProvider.overrideWithValue(remote),
          householdServiceProvider.overrideWithValue(
            HouseholdService(
              remote,
              aes128: AesGcm.with128bits(),
              aes256: AesGcm.with256bits(),
            ),
          ),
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
      for (
        int i = 0;
        i < 200 &&
            !c.read(householdProvider).hasValue &&
            !c.read(householdProvider).hasError;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('in none, the personal ones', () async {
      final ProviderContainer c = container(FakeHouseholdRemote(), bob);
      await settle(c);
      expect(c.read(householdProvider).value, const NoHousehold());
      expect(c.read(kitchenStoreProvider), same(personal));
      expect(c.read(mealPlanStoreProvider), same(personal));
    });

    test(
      'when the household cannot be looked up, reads fail with why',
      () async {
        final ProviderContainer c = container(_Failing(), bob);
        await settle(c);
        final KitchenStore kitchen = c.read(kitchenStoreProvider);
        expect(kitchen, isA<UnavailableKitchenStore>());
        await expectLater(
          kitchen.watch('bob'),
          emitsError(isA<FirebaseException>()),
        );
      },
    );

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

class _Personal extends Fake implements KitchenStore, MealPlanStore {
  @override
  Stream<Never> watch(String uid, [DateTime? since]) => const Stream.empty();

  @override
  Future<SentWrite> write(String uid, Object change) =>
      throw UnimplementedError();
}

class _Failing extends FakeHouseholdRemote {
  @override
  Stream<List<HouseholdRecord>> householdsOf(String uid) =>
      Stream<List<HouseholdRecord>>.error(
        FirebaseException(plugin: 'fake', code: 'permission-denied'),
      );
}
