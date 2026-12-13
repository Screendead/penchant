import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_ticks.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/writes/tracker_writes.dart';

import '../kitchen_fixtures.dart';
import 'fake_household_remote.dart';
import 'household_fixtures.dart';

final AesGcm _aes128 = AesGcm.with128bits();
final AesGcm _aes256 = AesGcm.with256bits();

void main() {
  late FakeHouseholdRemote remote;
  late HouseholdService service;
  late HouseholdOpen forAlice;
  late HouseholdOpen forBob;
  late String week;
  late MealPlan plan;
  final JournalKey alice = JournalKey.generate(Random(1));
  final JournalKey bob = JournalKey.generate(Random(2));

  Future<HouseholdOpen> openFor(String uid, JournalKey key) async =>
      await service.resolve(
            await remote.householdsOnce(uid),
            uid: uid,
            journalKey: key,
          )
          as HouseholdOpen;

  setUp(() async {
    remote = FakeHouseholdRemote();
    service = HouseholdService(remote, aes128: _aes128, aes256: _aes256);
    final HouseholdOpen h = await service.create(
      uid: 'alice',
      journalKey: alice,
    );
    final MadeInvite made = await service.invite(h, uid: 'alice');
    await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
    forAlice = await openFor('alice', alice);
    forBob = await openFor('bob', bob);
    plan = kitchenPlans().first.plan;
    final LoggedMealPlan? stored = await service.changeMealPlan(
      forAlice,
      plan.weekStart,
      (_) => plan,
    );
    week = stored!.id;
    await service.changeKitchenItem(
      forAlice,
      'eggs',
      (_) => eggs(6),
      createdAt: DateTime(2026, 12, 1),
    );
  });

  Future<KitchenItem?> item(String id) async {
    final SealedRecord? r = remote.shelf(
      forAlice.hid,
      HouseholdShelf.kitchenItems,
    )[id];
    return r == null
        ? null
        : KitchenItem.fromJson(
            await openHouseholdJson(forAlice, HouseholdShelf.kitchenItems, r),
          );
  }

  Future<ShoppingTicks> ticks() async {
    final SealedRecord r = remote.shelf(
      forAlice.hid,
      HouseholdShelf.mealPlans,
    )[week]!;
    return ShoppingTicks.fromJson(
      jsonDecode(
        utf8.decode(
          await forAlice.sealer.openFile(
            r.ticks!,
            context: householdTicksContext(forAlice.hid, week),
          ),
        ),
      ),
    )!;
  }

  /// What the shopping page writes for a tick in a household: the ticks,
  /// with the kitchen change waiting in them.
  Future<SentWrite> tick(HouseholdOpen h, ShoppingTicks next) =>
      HouseholdMealPlanStore(remote, h).writeTicks(week, next);

  PendingKitchen addEggs(String id, double n) => PendingKitchen(
    id: id,
    item: 'eggs',
    take: false,
    name: 'Eggs',
    place: KitchenPlace.fridge,
    added: n,
    unit: KitchenUnit.item,
  );

  ShoppingTicks base() => ShoppingTicks.none(plan.at);

  test('a tick made offline waits in the ticks, then lands on the item as '
      'the other member left it once the connection returns', () async {
    remote.offline = true;
    final ShoppingTicks next = base()
        .withTick(
          'eggs|item',
          const ShopTick(item: 'eggs', added: 12, unit: KitchenUnit.item),
        )
        .withPending(addEggs('p1', 12));
    final SentWrite sent = await tick(forAlice, next);
    final Future<int> applying = applyPendingTicks(service, forAlice, week);
    await expectLater(
      service.changeKitchenItem(
        forAlice,
        'eggs',
        (KitchenItem? k) => k,
        createdAt: DateTime(2026),
      ),
      throwsA(anything),
      reason: 'a transaction needs the server',
    );
    expect((await item('eggs'))!.amount, 6, reason: 'nothing applied yet');

    // Bob, online meanwhile, cooked with two of them.
    remote.offline = false;
    await service.changeKitchenItem(
      forBob,
      'eggs',
      (KitchenItem? k) => k!.copyWith(measure: () => (4, KitchenUnit.item)),
      createdAt: DateTime(2026),
    );
    remote.online();
    await sent.done;
    expect(await applying, 1);
    expect((await item('eggs'))!.amount, 16);
    final ShoppingTicks after = await ticks();
    expect(after.pending, isEmpty);
    expect(after.ticked('eggs|item'), isTrue);
  });

  test('a change lands once, even when a stale copy writes it back', () async {
    final ShoppingTicks withPending = base()
        .withTick(
          'eggs|item',
          const ShopTick(item: 'eggs', added: 12, unit: KitchenUnit.item),
        )
        .withPending(addEggs('p1', 12));
    await (await tick(forAlice, withPending)).done;
    expect(await applyPendingTicks(service, forBob, week), 1);
    expect((await item('eggs'))!.amount, 18);

    // Alice's phone, still holding the copy with p1 waiting, ticks milk.
    await (await tick(
      forAlice,
      withPending.withTick('milk|ml', const ShopTick(item: 'milk')),
    )).done;
    expect((await ticks()).pending.map((PendingKitchen p) => p.id), <String>[
      'p1',
    ]);
    expect(await applyPendingTicks(service, forAlice, week), 0);
    expect((await item('eggs'))!.amount, 18);
    expect((await ticks()).pending, isEmpty);
    expect((await ticks()).ticked('milk|ml'), isTrue);
  });

  test('a tick and its untick both made offline leave the kitchen as it '
      'was, and a new item made by a tick goes again', () async {
    remote.offline = true;
    const ShopTick milk = ShopTick(
      item: 'milk1',
      added: 1000,
      unit: KitchenUnit.ml,
    );
    const PendingKitchen made = PendingKitchen(
      id: 'p1',
      item: 'milk1',
      take: false,
      name: 'Milk',
      place: KitchenPlace.fridge,
      added: 1000,
      unit: KitchenUnit.ml,
    );
    final ShoppingTicks ticked = base()
        .withTick('milk|ml', milk)
        .withPending(made)
        .withTick(
          'eggs|item',
          const ShopTick(item: 'eggs', added: 6, unit: KitchenUnit.item),
        )
        .withPending(addEggs('p2', 6));
    final ShoppingTicks unticked = ticked
        .without('milk|ml')
        .withPending(
          const PendingKitchen(
            id: 'p3',
            item: 'milk1',
            take: true,
            name: 'Milk',
            place: KitchenPlace.fridge,
            added: 1000,
            unit: KitchenUnit.ml,
          ),
        );
    expect(
      kitchenWithPending(const <LoggedKitchenItem>[], unticked.pending),
      hasLength(1),
      reason: 'the page sees the eggs it ticked, and no milk',
    );
    await tick(forAlice, ticked);
    final SentWrite last = await tick(forAlice, unticked);
    final Future<int> applying = applyPendingTicks(service, forAlice, week);
    remote.online();
    await last.done;
    expect(await applying, 3);
    expect(await item('milk1'), isNull);
    expect((await item('eggs'))!.amount, 12);
    expect((await ticks()).pending, isEmpty);
  });

  test('the shopping list does not count a waiting tick as bought twice', () {
    final ShoppingTicks t = base()
        .withTick(
          'eggs|item',
          const ShopTick(item: 'eggs', added: 6, unit: KitchenUnit.item),
        )
        .withPending(addEggs('p1', 6));
    final List<LoggedKitchenItem> stored = <LoggedKitchenItem>[
      LoggedKitchenItem(eggs(6), id: 'eggs', createdAt: DateTime(2026)),
    ];
    final List<KitchenItem> before = kitchenBeforeTicks(
      kitchenWithPending(stored, t.pending),
      t,
    );
    expect(before.single.amount, 6);
  });

  test("a plan set in the week's place keeps the changes still waiting", () {
    final ShoppingTicks t = base().withPending(addEggs('p1', 6));
    final ShoppingTicks fresh = ShoppingTicks.of(
      ShoppingTicks.fromJson(t.toJson()),
      plan.at.add(const Duration(minutes: 1)),
    );
    expect(fresh.lines, isEmpty);
    expect(fresh.pending.single.id, 'p1');
  });

  test(
    'a move to a fresh key carries the ticks and what waits in them',
    () async {
      await (await tick(forAlice, base().withPending(addEggs('p1', 2)))).done;
      await service.leave(forBob, uid: 'bob');
      final String moved = await service.finishMove(
        await openFor('alice', alice),
        uid: 'alice',
        journalKey: alice,
      );
      expect(moved, movedHouseholdId(alice, forAlice.hid));
      final HouseholdOpen now = await openFor('alice', alice);
      expect(await applyPendingTicks(service, now, week), 1);
      final SealedRecord r = remote.shelf(
        moved,
        HouseholdShelf.kitchenItems,
      )['eggs']!;
      expect(
        KitchenItem.fromJson(
          await openHouseholdJson(now, HouseholdShelf.kitchenItems, r),
        )!.amount,
        8,
      );
    },
  );
}
