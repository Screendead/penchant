import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/coach/read.dart' show instantOut;
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fake_household_remote.dart';
import 'household_fixtures.dart';

final AesGcm _aes128 = AesGcm.with128bits();
final AesGcm _aes256 = AesGcm.with256bits();

Dependent _child(String name) => Dependent(
  name: name,
  born: DateTime(2025, 11, 2),
  at: DateTime(2026, 12, 1),
);

SentWrite _sent(String collection, String id, WriteOp op) =>
    SentWrite(Future<void>.value(), collection: collection, id: id, op: op);

/// One member's own account: its children and kitchen, read as the server
/// holds them and written through its own stores.
class _Own implements PersonalShelves {
  final Map<String, LoggedDependent> children_ = <String, LoggedDependent>{};
  final Map<String, LoggedKitchenItem> items = <String, LoggedKitchenItem>{};
  List<Food> foods = <Food>[];

  /// No journal key on this device.
  bool locked = false;

  late final _OwnKitchen kitchenStore = _OwnKitchen(this);
  late final _OwnChildren childStore = _OwnChildren(this);

  void addChild(String id, String name) => children_[id] = LoggedDependent(
    _child(name),
    id: id,
    createdAt: DateTime(2026, 11, 1),
  );

  void addItem(String id, KitchenItem item) => items[id] = LoggedKitchenItem(
    item,
    id: id,
    createdAt: DateTime(2026, 11, 2),
  );

  List<String> get childNames =>
      <String>[for (final LoggedDependent c in children_.values) c.entry.name]
        ..sort();

  @override
  Future<List<LoggedDependent>> children(String uid) async {
    if (locked) throw const HouseholdRefused('no_key');
    return children_.values.toList();
  }

  @override
  Future<List<LoggedKitchenItem>> kitchen(String uid) async {
    if (locked) throw const HouseholdRefused('no_key');
    return items.values.toList();
  }

  @override
  Future<List<Food>> batches(String uid) async {
    if (locked) throw const HouseholdRefused('no_key');
    return <Food>[
      for (final Food f in foods)
        if (f.batch != null) f,
    ];
  }
}

Food _food(String name, {bool batch = false, int day = 1}) => Food(
  name: name,
  unit: FoodUnit.g,
  per100: const Nutrients(<Nutrient, double>{Nutrient.kcal: 100}),
  source: FoodSource.estimate,
  at: DateTime(2026, 12, day),
  batch: batch
      ? const FoodBatch(items: <BatchItem>[], madeG: 1000, servings: 4)
      : null,
);

class _OwnKitchen implements KitchenStore, MealPlanStore {
  _OwnKitchen(this.own);

  final _Own own;

  @override
  Stream<Never> watch(String uid, [DateTime? since]) => const Stream.empty();

  @override
  String newId() => 'own';

  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) =>
      throw UnimplementedError();

  @override
  Future<SentWrite> write(String uid, Object change) async {
    switch (change) {
      case KitchenWrite(:final String id, :final KitchenItem? entry):
        if (entry == null) {
          own.items.remove(id);
        } else {
          if (!change.creates) expect(own.items.containsKey(id), isTrue);
          own.items[id] = LoggedKitchenItem(
            entry,
            id: id,
            createdAt: change.createdAt,
          );
        }
        return _sent('kitchenItems', id, WriteOp.update);
      case MealPlanWrite(:final String id):
        return _sent('mealPlans', id, WriteOp.create);
    }
    throw ArgumentError(change);
  }
}

class _OwnChildren implements DependentStore {
  _OwnChildren(this.own);

  final _Own own;

  @override
  Stream<List<LoggedDependent>> watch(String uid) => const Stream.empty();

  @override
  String newId() => 'own';

  @override
  Future<SentWrite> write(String uid, DependentWrite change) async {
    final Dependent? entry = change.entry;
    if (entry == null) {
      own.children_.remove(change.id);
    } else {
      if (!change.creates) {
        expect(own.children_.containsKey(change.id), isTrue);
      }
      own.children_[change.id] = LoggedDependent(
        entry,
        id: change.id,
        createdAt: change.createdAt,
      );
    }
    return _sent('dependents', change.id, WriteOp.update);
  }
}

void main() {
  late FakeHouseholdRemote remote;
  late HouseholdService service;
  late _Own bobOwn;
  final JournalKey alice = JournalKey.generate(Random(1));
  final JournalKey bob = JournalKey.generate(Random(2));

  setUp(() {
    final DateTime now = DateTime(2026, 12, 13, 10);
    remote = FakeHouseholdRemote(now: () => now);
    service = HouseholdService(
      remote,
      aes128: _aes128,
      aes256: _aes256,
      now: () => now,
    );
    bobOwn = _Own()
      ..addChild('c1', 'Robin')
      ..addChild('c2', 'Wren')
      ..addItem('k1', eggs(6))
      ..addItem('k2', eggs(1).copyWith(name: 'Butter'));
  });

  Future<HouseholdOpen> openFor(String uid, JournalKey key) async =>
      await service.resolve(
            await remote.householdsOnce(uid),
            uid: uid,
            journalKey: key,
          )
          as HouseholdOpen;

  // Alice starts a household with a kitchen of her own: a dozen eggs.
  Future<HouseholdOpen> bobJoins() async {
    final HouseholdOpen h = await service.create(
      uid: 'alice',
      journalKey: alice,
    );
    await service.changeKitchenItem(
      h,
      'theirs',
      (_) => eggs(12).copyWith(name: 'egg'),
      createdAt: DateTime(2026, 12, 1),
    );
    final MadeInvite made = await service.invite(h, uid: 'alice');
    await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
    return openFor('bob', bob);
  }

  Future<List<String>> childNames(HouseholdOpen h) async => <String>[
    for (final SealedRecord r
        in remote.shelf(h.hid, HouseholdShelf.dependents).values)
      Dependent.fromJson(
        await openHouseholdJson(h, HouseholdShelf.dependents, r),
      )!.name,
  ]..sort();

  Future<List<String>> itemNames(HouseholdOpen h) async => <String>[
    for (final SealedRecord r
        in remote.shelf(h.hid, HouseholdShelf.kitchenItems).values)
      KitchenItem.fromJson(
        await openHouseholdJson(h, HouseholdShelf.kitchenItems, r),
      )!.name,
  ]..sort();

  Future<int> run(HouseholdOpen h, [_Own? own]) =>
      bringInOwnShelves(service, h, uid: 'bob', personal: own ?? bobOwn);

  test('on joining, own children and kitchen come in sealed under the '
      'household key; the eggs the household holds keep its amount', () async {
    final HouseholdOpen h = await bobJoins();
    expect(await run(h), 3);
    expect(await childNames(h), <String>['Robin', 'Wren']);
    expect(await itemNames(h), <String>['Butter', 'egg']);
    expect(
      remote.shelf(h.hid, HouseholdShelf.dependents).keys.toSet(),
      <String>{
        broughtInDocId('bob', 'dependents', 'c1'),
        broughtInDocId('bob', 'dependents', 'c2'),
      },
    );
    // Alice's phone opens them too, and the ledger lists Bob.
    final HouseholdOpen forAlice = await openFor('alice', alice);
    expect(await childNames(forAlice), <String>['Robin', 'Wren']);
    expect(await isBroughtIn(service, forAlice, uid: 'bob'), isTrue);
    expect(await isBroughtIn(service, forAlice, uid: 'alice'), isFalse);
    // His own account is as it was.
    expect(bobOwn.childNames, <String>['Robin', 'Wren']);
    expect(bobOwn.items.keys, <String>['k1', 'k2']);
  });

  test('a household its creator starts brings their own in', () async {
    final HouseholdOpen h = await service.create(uid: 'bob', journalKey: bob);
    expect(await run(h), 4);
    expect(await childNames(h), <String>['Robin', 'Wren']);
  });

  test('a retry after a cut-short run brings nothing in twice', () async {
    final HouseholdOpen h = await bobJoins();
    remote.failAfter = 1;
    await expectLater(run(h), throwsA(anything));
    remote.failAfter = null;
    expect(remote.shelf(h.hid, HouseholdShelf.dependents), hasLength(1));
    expect(await isBroughtIn(service, h, uid: 'bob'), isFalse);
    expect(await run(h), 2);
    expect(await run(h), 0);
    expect(await childNames(h), <String>['Robin', 'Wren']);
    expect(await itemNames(h), <String>['Butter', 'egg']);
  });

  test('a second device of the same member, at once or later, brings '
      'nothing in twice', () async {
    final HouseholdOpen h = await bobJoins();
    final HouseholdOpen other = await openFor('bob', bob);
    final List<int> made = await Future.wait(<Future<int>>[run(h), run(other)]);
    expect(made.fold<int>(0, (int a, int b) => a + b), 3);
    expect(await run(await openFor('bob', bob)), 0);
    expect(remote.shelf(h.hid, HouseholdShelf.dependents), hasLength(2));
    expect(remote.shelf(h.hid, HouseholdShelf.kitchenItems), hasLength(2));
  });

  test(
    'what the household used up or removed afterwards never comes back',
    () async {
      final HouseholdOpen h = await bobJoins();
      await run(h);
      remote
          .shelf(h.hid, HouseholdShelf.kitchenItems)
          .remove(broughtInDocId('bob', 'kitchenItems', 'k2'));
      remote
          .shelf(h.hid, HouseholdShelf.dependents)
          .remove(broughtInDocId('bob', 'dependents', 'c2'));
      expect(await run(await openFor('bob', bob)), 0);
      expect(await itemNames(h), <String>['egg']);
      expect(await childNames(h), <String>['Robin']);
    },
  );

  test('with no journal key nothing is written', () async {
    final HouseholdOpen h = await bobJoins();
    final _Own locked = _Own()
      ..addChild('c1', 'Robin')
      ..locked = true;
    await expectLater(run(h, locked), throwsA(isA<HouseholdRefused>()));
    expect(remote.shelf(h.hid, HouseholdShelf.dependents), isEmpty);
    expect(remote.shelf(h.hid, HouseholdShelf.kitchenItems), hasLength(1));
    expect(remote.shelf(h.hid, HouseholdShelf.settings), isEmpty);
  });

  test('a household waiting on a move is left to the move', () async {
    final HouseholdOpen h = await bobJoins();
    await service.leave(await openFor('alice', alice), uid: 'alice');
    final HouseholdOpen alone = await openFor('bob', bob);
    expect(alone.needsMove, isTrue);
    expect(await run(alone), 0);
    expect(remote.shelf(h.hid, HouseholdShelf.dependents), isEmpty);
  });

  test(
    'the move to a fresh key carries what was brought and the ledger',
    () async {
      final HouseholdOpen h = await bobJoins();
      await run(h);
      await service.leave(await openFor('alice', alice), uid: 'alice');
      final String moved = await service.finishMove(
        await openFor('bob', bob),
        uid: 'bob',
        journalKey: bob,
      );
      final HouseholdOpen fresh = await openFor('bob', bob);
      expect(fresh.hid, moved);
      expect(await childNames(fresh), <String>['Robin', 'Wren']);
      expect(await run(fresh), 0);
    },
  );

  test(
    'own batches come in, never own labels; one the household holds by '
    'name keeps its own; leaving with a copy brings every batch back',
    () async {
      final HouseholdOpen h = await bobJoins();
      await remote.change(h.hid, HouseholdShelf.batches, 'theirs', (_) async {
        return SealedPut(
          await sealHouseholdJson(
            h,
            HouseholdShelf.batches,
            'theirs',
            _food('Soup', batch: true, day: 3).toJson(),
          ),
          createdAt: DateTime(2026, 12, 3),
        );
      });
      bobOwn.foods = <Food>[
        _food('Skyr'),
        _food('Chilli', batch: true),
        _food('soup', batch: true, day: 2),
      ];
      await run(h);
      Future<List<String>> names() async => <String>[
        for (final SealedRecord r
            in remote.shelf(h.hid, HouseholdShelf.batches).values)
          Food.fromJson(
            await openHouseholdJson(h, HouseholdShelf.batches, r),
          )!.name,
      ]..sort();
      expect(await names(), <String>['Chilli', 'Soup']);
      expect(remote.shelf(h.hid, HouseholdShelf.batches).keys.toSet(), <String>{
        'theirs',
        broughtInDocId('bob', 'batches', '${instantOut(DateTime(2026, 12))}'),
      });
      // Alice's phone opens them.
      expect(
        (await HouseholdBatchStore(
          remote,
          await openFor('alice', alice),
        ).list()).map((LoggedBatch b) => b.food.name).toSet(),
        <String>{'Chilli', 'Soup'},
      );
      List<Food> kept = <Food>[];
      await service.copyToOwnAccount(
        h,
        uid: 'bob',
        kitchen: bobOwn.kitchenStore,
        plans: bobOwn.kitchenStore,
        keepBatches: (List<Food> batches) async => kept = batches,
      );
      expect(kept.map((Food f) => f.name).toSet(), <String>{'Chilli', 'Soup'});
    },
  );

  group('leaving afterwards', () {
    test(
      'without a copy, their own children and kitchen are as they were',
      () async {
        final HouseholdOpen h = await bobJoins();
        await run(h);
        await service.leave(h, uid: 'bob');
        expect(bobOwn.childNames, <String>['Robin', 'Wren']);
        expect(bobOwn.items.keys.toSet(), <String>{'k1', 'k2'});
      },
    );

    test('with a copy, each child once (changes kept), and the kitchen as the '
        'household had it', () async {
      final HouseholdOpen h = await bobJoins();
      await run(h);
      // Alice adds a child; Robin is renamed in the household; the butter
      // is used up.
      await remote.change(
        h.hid,
        HouseholdShelf.dependents,
        'aliceChild',
        (_) async => SealedPut(
          await sealHouseholdJson(
            h,
            HouseholdShelf.dependents,
            'aliceChild',
            _child('Ash').toJson(),
          ),
          createdAt: DateTime(2026, 12, 5),
        ),
      );
      final String robin = broughtInDocId('bob', 'dependents', 'c1');
      await remote.change(
        h.hid,
        HouseholdShelf.dependents,
        robin,
        (SealedRecord? current) async => SealedPut(
          await sealHouseholdJson(
            h,
            HouseholdShelf.dependents,
            robin,
            _child('Robin Jay').toJson(),
          ),
          createdAt: current!.createdAt!,
        ),
      );
      remote
          .shelf(h.hid, HouseholdShelf.kitchenItems)
          .remove(broughtInDocId('bob', 'kitchenItems', 'k2'));
      final int wrote = await service.copyToOwnAccount(
        h,
        uid: 'bob',
        kitchen: bobOwn.kitchenStore,
        plans: bobOwn.kitchenStore,
        children: bobOwn.childStore,
        personal: bobOwn,
      );
      await service.leave(h, uid: 'bob');
      expect(bobOwn.childNames, <String>['Ash', 'Robin Jay', 'Wren']);
      expect(bobOwn.children_.keys.toSet(), <String>{
        'c1',
        'c2',
        copiedHouseholdDocId('dependents', 'aliceChild'),
      });
      // His eggs were kept once as the household's dozen; the butter is gone.
      expect(bobOwn.items.keys.toSet(), <String>{
        copiedHouseholdDocId('kitchenItems', 'theirs'),
      });
      expect(bobOwn.items.values.single.entry.amount, 12);
      expect(wrote, 6);
      // Run again, it lands at the same ids.
      await service.copyToOwnAccount(
        h,
        uid: 'bob',
        kitchen: bobOwn.kitchenStore,
        plans: bobOwn.kitchenStore,
        children: bobOwn.childStore,
        personal: bobOwn,
      );
      expect(bobOwn.children_, hasLength(3));
      expect(bobOwn.items, hasLength(1));
    });

    test(
      'leaving, then coming back after the move, brings in what was '
      'added in between and no second copy of the partner\'s child',
      () async {
        final HouseholdOpen h = await bobJoins();
        await remote.change(
          h.hid,
          HouseholdShelf.dependents,
          'aliceChild',
          (_) async => SealedPut(
            await sealHouseholdJson(
              h,
              HouseholdShelf.dependents,
              'aliceChild',
              _child('Ash').toJson(),
            ),
            createdAt: DateTime(2026, 12, 5),
          ),
        );
        await run(h);
        await service.copyToOwnAccount(
          h,
          uid: 'bob',
          kitchen: bobOwn.kitchenStore,
          plans: bobOwn.kitchenStore,
          children: bobOwn.childStore,
          personal: bobOwn,
        );
        await service.leave(h, uid: 'bob');
        final HouseholdOpen forAlice = await openFor('alice', alice);
        expect(await isBroughtIn(service, forAlice, uid: 'bob'), isFalse);
        await service.finishMove(forAlice, uid: 'alice', journalKey: alice);
        final HouseholdOpen moved = await openFor('alice', alice);
        expect(moved.hid, isNot(h.hid));
        // On his own again, Bob adds a child and some rice, then rejoins.
        bobOwn
          ..addChild('c3', 'Ivy')
          ..addItem('k3', eggs(1).copyWith(name: 'Rice'));
        final MadeInvite made = await service.invite(moved, uid: 'alice');
        await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
        final HouseholdOpen again = await openFor('bob', bob);
        expect(await run(again), greaterThan(0));
        expect(await childNames(again), <String>[
          'Ash',
          'Ivy',
          'Robin',
          'Wren',
        ]);
        expect(await itemNames(again), contains('Rice'));
        expect(await run(again), 0);
      },
    );

    test('leaving with a copy, rejoining after the move and leaving with a '
        'copy again leaves one copy of the partner\'s child', () async {
      final HouseholdOpen h = await bobJoins();
      await remote.change(
        h.hid,
        HouseholdShelf.dependents,
        'aliceChild',
        (_) async => SealedPut(
          await sealHouseholdJson(
            h,
            HouseholdShelf.dependents,
            'aliceChild',
            _child('Ash').toJson(),
          ),
          createdAt: DateTime(2026, 12, 5),
        ),
      );
      Future<void> leaveWithCopy(HouseholdOpen from) async {
        await run(from);
        await service.copyToOwnAccount(
          from,
          uid: 'bob',
          kitchen: bobOwn.kitchenStore,
          plans: bobOwn.kitchenStore,
          children: bobOwn.childStore,
          personal: bobOwn,
        );
        await service.leave(from, uid: 'bob');
      }

      await leaveWithCopy(h);
      final HouseholdOpen forAlice = await openFor('alice', alice);
      await service.finishMove(forAlice, uid: 'alice', journalKey: alice);
      final HouseholdOpen moved = await openFor('alice', alice);
      expect(moved.hid, isNot(h.hid));
      final MadeInvite made = await service.invite(moved, uid: 'alice');
      await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
      await leaveWithCopy(await openFor('bob', bob));
      expect(bobOwn.childNames, <String>['Ash', 'Robin', 'Wren']);
      expect(bobOwn.items.keys.toSet(), <String>{
        'k2',
        copiedHouseholdDocId('kitchenItems', 'theirs'),
      });
    });

    test(
      'with a copy before any bring-in, nothing of their own is deleted',
      () async {
        final HouseholdOpen h = await bobJoins();
        await service.copyToOwnAccount(
          h,
          uid: 'bob',
          kitchen: bobOwn.kitchenStore,
          plans: bobOwn.kitchenStore,
          children: bobOwn.childStore,
          personal: bobOwn,
        );
        expect(bobOwn.items.keys.toSet(), <String>{
          'k1',
          'k2',
          copiedHouseholdDocId('kitchenItems', 'theirs'),
        });
        expect(bobOwn.childNames, <String>['Robin', 'Wren']);
      },
    );
  });
}
