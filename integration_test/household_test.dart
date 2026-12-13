// A household from pairing to a move to a fresh key, against the emulators'
// rules, through the real remote, service, stores and native AES. Both
// members run in this one process; the signed-in account switches between
// them, so every read and write is checked as the member who makes it.

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/sealed.dart' show sealContext;
import 'package:tracker/firebase_init.dart';
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';

import 'support.dart';

const String _emailA = 'e2e-household-a@example.com';
const String _emailB = 'e2e-household-b@example.com';
const String _password = 'e2e-household-password';

const String _dinner = 'Beef chilli with rice';
const String _lunch = 'Chicken, rice and peas';

Map<String, Object?> _meal(String slot, String time, String name) =>
    <String, Object?>{
      'slot': slot,
      'time': time,
      'name': name,
      'servings': 2,
      'per': <String, Object?>{
        'kcal': 700,
        'proteinG': 50,
        'carbG': 70,
        'fatG': 20,
        'fibreG': 10,
      },
      'minutes': 20,
      'ingredients': <Object?>[
        <String, Object?>{'name': 'Rice', 'amount': 150, 'unit': 'g'},
        <String, Object?>{'name': 'Kidney beans', 'amount': 1, 'unit': 'item'},
      ],
      'steps': <String>['Get everything out.', 'Cook it through.', 'Eat.'],
    };

MealPlan _week(DateTime monday) => MealPlan.fromJson(<String, Object?>{
  'v': 1,
  'weekStart': dayKey(monday),
  'kcal': 2300,
  'why': 'Built around what is in the kitchen.',
  'days': <Object?>[
    for (int i = 0; i < 7; i++)
      <String, Object?>{
        'day': dayKey(addDays(monday, i)),
        'meals': <Object?>[
          _meal('lunch', '12:30', _lunch),
          _meal('dinner', '19:00', _dinner),
        ],
      },
  ],
  'at': DateTime.now().millisecondsSinceEpoch,
})!;

// [plan] with [slot] on [day] marked cooked by [made], as the coach's reply
// writes it before its cook.
MealPlan _marked(MealPlan plan, DateTime day, MealSlot slot, MealMade made) =>
    MealPlan(
      weekStart: plan.weekStart,
      kcal: plan.kcal,
      why: plan.why,
      avoid: plan.avoid,
      kcals: plan.kcals,
      at: plan.at,
      prices: plan.prices,
      currency: plan.currency,
      days: <PlanDay>[
        for (final PlanDay d in plan.days)
          d.day == day
              ? PlanDay(
                  day: d.day,
                  kcal: d.kcal,
                  offTarget: d.offTarget,
                  meals: <PlannedMeal>[
                    for (final PlannedMeal m in d.meals)
                      m.slot == slot ? m.copyWith(made: () => made) : m,
                  ],
                )
              : d,
      ],
    );

MealMade? _madeOf(MealPlan plan, DateTime day, MealSlot slot) =>
    plan.dayOf(day)?.meals.firstWhere((PlannedMeal m) => m.slot == slot).made;

KitchenItem _rice(double grams) => KitchenItem(
  name: 'Rice',
  place: KitchenPlace.cupboard,
  amount: grams,
  unit: KitchenUnit.g,
  at: DateTime.now(),
);

Future<String> _as(String email) async {
  final FirebaseAuth auth = FirebaseAuth.instance;
  if (auth.currentUser?.email == email) return auth.currentUser!.uid;
  await auth.signOut();
  await auth.signInWithEmailAndPassword(email: email, password: _password);
  return auth.currentUser!.uid;
}

Future<HouseholdOpen> _resolve(
  HouseholdService service,
  String uid,
  JournalKey key,
) async {
  final HouseholdState state = await service.resolve(
    await service.remote.householdsOnce(uid),
    uid: uid,
    journalKey: key,
  );
  expect(state, isA<HouseholdOpen>(), reason: '$state');
  return state as HouseholdOpen;
}

// A listener may first deliver what the SDK cached before a transaction wrote
// past it, so a read waits for the [rev] it expects.
Future<LoggedKitchenItem> _item(
  HouseholdOpen h,
  String uid,
  String id, {
  int? rev,
}) async {
  final List<LoggedKitchenItem> items =
      await HouseholdKitchenStore(
            FirestoreHouseholdRemote(FirebaseFirestore.instance),
            h,
          )
          .watch(uid)
          .firstWhere(
            (List<LoggedKitchenItem> l) =>
                l.any((i) => i.id == id && (rev == null || i.rev == rev)),
          )
          .timeout(timeout);
  return items.firstWhere((LoggedKitchenItem i) => i.id == id);
}

Future<LoggedMealPlan> _plan(
  HouseholdOpen h,
  String uid,
  DateTime monday, {
  bool Function(LoggedMealPlan p)? until,
}) async {
  final List<LoggedMealPlan> plans =
      await HouseholdMealPlanStore(
            FirestoreHouseholdRemote(FirebaseFirestore.instance),
            h,
          )
          .watch(uid, monday)
          .firstWhere(
            (List<LoggedMealPlan> l) => l.any(
              (LoggedMealPlan p) =>
                  p.id == dayKey(monday) && (until?.call(p) ?? true),
            ),
          )
          .timeout(timeout);
  return plans.firstWhere((LoggedMealPlan p) => p.id == dayKey(monday));
}

Matcher _refusedWith(String code) => isA<FirebaseException>().having(
  (FirebaseException e) => e.code,
  'code',
  code,
);

void main() {
  ensureE2EBinding();

  setUpAll(() async {
    requireEmulators();
    await initializeFirebase();
    await clearEmulators();
  });

  testWidgets('two accounts pair, share a kitchen and a plan under the rev '
      'check, and the one left moves to a fresh key', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final HouseholdService service = container.read(householdServiceProvider);
    final HouseholdRemote remote = service.remote;
    final FirebaseFirestore firestore = FirebaseFirestore.instance;
    final FirebaseAuth auth = FirebaseAuth.instance;
    final JournalKey keyA = JournalKey(List<int>.filled(32, 11));
    final JournalKey keyB = JournalKey(List<int>.filled(32, 23));

    await auth.signOut();
    for (final String email in <String>[_emailB, _emailA]) {
      await auth.createUserWithEmailAndPassword(
        email: email,
        password: _password,
      );
    }
    final String uidA = auth.currentUser!.uid;
    final String uidB = await _as(_emailB);
    final String uidA2 = await _as(_emailA);
    expect(uidA2, uidA);

    // Pairing: A creates the household and an invite; B joins with its code.
    final HouseholdOpen created = await service.create(
      uid: uidA,
      journalKey: keyA,
    );
    final String hid = created.hid;
    final MadeInvite made = await service.invite(
      created,
      uid: uidA,
      sent: true,
    );
    debugPrint('household e2e: created and invited');

    await _as(_emailB);
    final HouseholdInvite typed = HouseholdInvite.parse(made.invite.text)!;
    expect(await service.join(uid: uidB, journalKey: keyB, invite: typed), hid);
    expect(await remote.invite(typed.inviteId), isNull);
    await expectLater(
      service.join(uid: uidB, journalKey: keyB, invite: typed),
      throwsA(
        isA<HouseholdRefused>().having(
          (HouseholdRefused r) => r.code,
          'code',
          'invite_gone',
        ),
      ),
    );
    final HouseholdOpen openB = await _resolve(service, uidB, keyB);
    expect(openB.hid, hid);
    expect(openB.record.keyID, created.record.keyID);
    expect(openB.key.sameAs(created.key), isTrue);
    expect(openB.members, unorderedEquals(<String>[uidA, uidB]));
    expect(openB.needsMove, isFalse);
    debugPrint('household e2e: joined');

    await _as(_emailA);
    final HouseholdOpen openA = await _resolve(service, uidA, keyA);
    expect(openA.members, unorderedEquals(<String>[uidA, uidB]));
    expect(openA.needsMove, isFalse);

    // A adds rice to the shared kitchen; B reads it.
    final HouseholdKitchenStore kitchenA = HouseholdKitchenStore(remote, openA);
    final String rice = kitchenA.newId();
    await (await kitchenA.write(
      uidA,
      KitchenWrite(
        rice,
        createdAt: DateTime.now(),
        creates: true,
        entry: _rice(1000),
      ),
    )).done.timeout(timeout);
    final LoggedKitchenItem staleA = await _item(openA, uidA, rice);
    expect(staleA.rev, 1);

    await _as(_emailB);
    final LoggedKitchenItem staleB = await _item(openB, uidB, rice);
    expect(staleB.entry.name, 'Rice');
    expect(staleB.entry.amount, 1000);
    expect(staleB.rev, 1);
    debugPrint('household e2e: kitchen shared');

    // Both change the rice from the same copy: A's lands, B's is refused
    // and B re-applies its change on A's.
    await _as(_emailA);
    await (await kitchenA.write(
      uidA,
      KitchenWrite(
        rice,
        createdAt: staleA.createdAt,
        creates: false,
        baseRev: staleA.rev,
        entry: staleA.entry.copyWith(measure: () => (800, KitchenUnit.g)),
      ),
    )).done.timeout(timeout);

    await _as(_emailB);
    final HouseholdKitchenStore kitchenB = HouseholdKitchenStore(remote, openB);
    await expectLater(
      (await kitchenB.write(
        uidB,
        KitchenWrite(
          rice,
          createdAt: staleB.createdAt,
          creates: false,
          baseRev: staleB.rev,
          entry: staleB.entry.copyWith(measure: () => (900, KitchenUnit.g)),
        ),
      )).done.timeout(timeout),
      throwsA(_refusedWith('aborted')),
    );
    final LoggedKitchenItem? reapplied = await service.changeKitchenItem(
      openB,
      rice,
      (KitchenItem? current) => current!.copyWith(
        measure: () => (current.amount! - 100, current.unit!),
      ),
      createdAt: staleB.createdAt,
    );
    expect(reapplied?.rev, 3);
    expect(reapplied?.entry.amount, 700);
    final LoggedKitchenItem fresh = await _item(openB, uidB, rice, rev: 3);
    expect(fresh.rev, 3);
    expect(fresh.entry.amount, 700);

    // The rules refuse a stale rev on their own, without the store's check.
    await expectLater(
      firestore
          .collection(householdShelfPath(hid, HouseholdShelf.kitchenItems))
          .doc(rice)
          .update(
            shelfUpdateFields(
              await sealHouseholdJson(
                openB,
                HouseholdShelf.kitchenItems,
                rice,
                _rice(1).toJson(),
              ),
              rev: 3,
            ),
          )
          .timeout(timeout),
      throwsA(_refusedWith('permission-denied')),
    );
    debugPrint('household e2e: rev check held');

    // A plans the week; B ticks the shopping list without moving the rev.
    await _as(_emailA);
    final DateTime today = startOfDay(DateTime.now());
    final DateTime monday = addDays(today, -(today.weekday - 1));
    final HouseholdMealPlanStore plansA = HouseholdMealPlanStore(remote, openA);
    await (await plansA.write(
      uidA,
      MealPlanWrite(plansA.newId(), creates: true, plan: _week(monday)),
    )).done.timeout(timeout);
    final String planId = dayKey(monday);

    await _as(_emailB);
    final LoggedMealPlan planned = await _plan(openB, uidB, monday);
    expect(planned.rev, 1);
    final ShoppingTicks ticks = ShoppingTicks(
      planAt: planned.plan.at.millisecondsSinceEpoch,
      lines: <String, ShopTick>{
        'rice': ShopTick(item: rice, added: 500, unit: KitchenUnit.g),
      },
    );
    await (await HouseholdMealPlanStore(
      remote,
      openB,
    ).writeTicks(planId, ticks)).done.timeout(timeout);

    await _as(_emailA);
    final LoggedMealPlan ticked = await _plan(
      openA,
      uidA,
      monday,
      until: (LoggedMealPlan p) => p.storedTicks != null,
    );
    expect(ticked.rev, 1);
    expect(ticked.storedTicks!.lines.keys, <String>['rice']);
    expect(ticked.storedTicks!.lines['rice']!.item, rice);
    debugPrint('household e2e: ticks shared');

    // A cooks today's dinner, taking rice; B's coach hears of the same
    // dinner and is refused.
    final DateTime cookedAt = DateTime.now();
    expect(
      await cookInHousehold(
        remote,
        openA,
        CookWrite(
          slot: (
            week: monday,
            day: today,
            slot: MealSlot.dinner,
            name: _dinner,
          ),
          uses: <String, double?>{rice: 150},
          by: uidA,
          at: cookedAt,
        ),
      ),
      isNull,
    );
    final LoggedMealPlan cooked = await _plan(
      openA,
      uidA,
      monday,
      until: (LoggedMealPlan p) => p.rev == 2,
    );
    expect(cooked.rev, 2);
    expect(_madeOf(cooked.plan, today, MealSlot.dinner)?.by, uidA);
    expect(cooked.storedTicks?.lines.keys, <String>['rice']);
    expect((await _item(openA, uidA, rice, rev: 4)).entry.amount, 550);

    await _as(_emailB);
    expect(
      await cookInHousehold(
        remote,
        openB,
        CookWrite(
          slot: (
            week: monday,
            day: today,
            slot: MealSlot.dinner,
            name: _dinner,
          ),
          uses: <String, double?>{rice: 150},
          by: uidB,
          at: DateTime.now(),
        ),
      ),
      'already_cooked',
    );
    final LoggedKitchenItem afterRefused = await _item(
      openB,
      uidB,
      rice,
      rev: 4,
    );
    expect(afterRefused.entry.amount, 550);
    expect(afterRefused.rev, 4);
    debugPrint('household e2e: cooked once');

    // A reply's own plan write already carries its cook's mark: the cook
    // then counts it as its own and still takes what the meal used.
    final MealMade own = MealMade(at: DateTime.now(), by: uidB);
    final LoggedMealPlan beforeOwn = await _plan(
      openB,
      uidB,
      monday,
      until: (LoggedMealPlan p) => p.rev == 2,
    );
    await (await HouseholdMealPlanStore(remote, openB).write(
      uidB,
      MealPlanWrite(
        planId,
        creates: false,
        baseRev: beforeOwn.rev,
        plan: _marked(beforeOwn.plan, today, MealSlot.lunch, own),
      ),
    )).done.timeout(timeout);
    expect(
      await cookInHousehold(
        remote,
        openB,
        CookWrite(
          slot: (week: monday, day: today, slot: MealSlot.lunch, name: _lunch),
          uses: <String, double?>{rice: 50},
          by: uidB,
          at: own.at,
        ),
      ),
      isNull,
    );
    expect((await _item(openB, uidB, rice, rev: 5)).entry.amount, 500);
    debugPrint('household e2e: own mark counted');

    // B leaves; A's phone moves the household to a fresh key.
    final HouseholdOpen leaving = await _resolve(service, uidB, keyB);
    await service.leave(leaving, uid: uidB);
    expect(await remote.householdsOnce(uidB), isEmpty);
    await expectLater(
      remote.list(hid, HouseholdShelf.kitchenItems),
      throwsA(_refusedWith('permission-denied')),
    );
    debugPrint('household e2e: left');

    await _as(_emailA);
    final HouseholdOpen alone = await _resolve(service, uidA, keyA);
    expect(alone.members, <String>[uidA]);
    expect(alone.needsMove, isTrue);
    final String movedHid = await service.finishMove(
      alone,
      uid: uidA,
      journalKey: keyA,
    );
    expect(movedHid, isNot(hid));
    final List<HouseholdRecord> mine = await remote.householdsOnce(uidA);
    expect(mine.map((HouseholdRecord h) => h.hid), <String>[movedHid]);
    final HouseholdOpen moved = await _resolve(service, uidA, keyA);
    expect(moved.hid, movedHid);
    expect(moved.needsMove, isFalse);
    expect(moved.record.keyID, isNot(created.record.keyID));
    final LoggedKitchenItem kept = await _item(moved, uidA, rice);
    expect(kept.entry.amount, 500);
    expect(
      _madeOf(
        (await _plan(moved, uidA, monday)).plan,
        today,
        MealSlot.dinner,
      )?.by,
      uidA,
    );
    expect(await existsBypassingRules(householdsCollection, hid), isFalse);
    final Uint8List movedEnvelope = (await remote.list(
      movedHid,
      HouseholdShelf.kitchenItems,
    )).firstWhere((SealedRecord r) => r.id == rice).sealed;
    debugPrint('household e2e: moved');

    // B, holding the old key, can neither read the moved kitchen nor open
    // what it holds.
    await _as(_emailB);
    await expectLater(
      remote.list(movedHid, HouseholdShelf.kitchenItems),
      throwsA(_refusedWith('permission-denied')),
    );
    await expectLater(
      openB.sealer.openFile(
        movedEnvelope,
        context: sealContext(
          householdShelfPath(movedHid, HouseholdShelf.kitchenItems),
          rice,
        ),
      ),
      throwsA(anything),
    );
    debugPrint('household e2e: shut out');

    await auth.signOut();
  });
}
