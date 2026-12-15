// "I had this" in the kitchen: which items a recipe takes from and what it
// cannot, alone (plain writes that wait offline) and in a household (once
// for everyone, in the cooked transaction), and Undo putting it all back.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/train/kitchen/had_this_kitchen.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/kitchen_take.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'household/fake_household_remote.dart';
import 'kitchen_fixtures.dart';

/// A personal store that keeps each write on the device at once, as the
/// SDK's cache does; the server's answer never comes while [offline].
class _Kitchen implements KitchenStore {
  _Kitchen(Iterable<LoggedKitchenItem> items)
    : items = <String, LoggedKitchenItem>{
        for (final LoggedKitchenItem i in items) i.id: i,
      };

  final Map<String, LoggedKitchenItem> items;
  bool offline = false;
  int writes = 0;

  List<LoggedKitchenItem> get all => items.values.toList();
  double? amountOf(String name) => all
      .where((LoggedKitchenItem i) => i.entry.name == name)
      .firstOrNull
      ?.entry
      .amount;

  @override
  Stream<List<LoggedKitchenItem>> watch(String uid) =>
      Stream<List<LoggedKitchenItem>>.value(all);

  @override
  String newId() => 'new';

  @override
  Future<SentWrite> write(String uid, KitchenWrite change) async {
    writes++;
    final KitchenItem? entry = change.entry;
    if (entry == null) {
      items.remove(change.id);
    } else {
      items[change.id] = LoggedKitchenItem(
        entry,
        id: change.id,
        createdAt: change.createdAt,
      );
    }
    return SentWrite(
      offline ? Completer<void>().future : Future<void>.value(),
      collection: kitchenItemsCollection,
      id: change.id,
      op: entry == null
          ? WriteOp.delete
          : change.creates
          ? WriteOp.create
          : WriteOp.update,
    );
  }
}

class _Plans implements MealPlanStore {
  _Plans(this.plan);

  LoggedMealPlan plan;
  bool offline = false;

  @override
  Stream<List<LoggedMealPlan>> watch(String uid, DateTime since) =>
      Stream<List<LoggedMealPlan>>.value(<LoggedMealPlan>[plan]);

  @override
  String newId() => 'p';

  @override
  Future<SentWrite> write(String uid, MealPlanWrite change) async {
    plan = LoggedMealPlan(
      change.plan,
      id: change.id,
      createdAt: plan.createdAt,
    );
    return SentWrite(
      offline ? Completer<void>().future : Future<void>.value(),
      collection: mealPlansCollection,
      id: change.id,
      op: WriteOp.update,
    );
  }

  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) =>
      throw UnimplementedError();
}

LoggedKitchenItem _item(
  String id,
  String name,
  KitchenPlace place, [
  double? amount,
  KitchenUnit? unit,
  DateTime? useBy,
]) => LoggedKitchenItem(
  KitchenItem(
    name: name,
    place: place,
    amount: amount,
    unit: unit,
    useBy: useBy,
    at: DateTime(2026, 12, 1),
  ),
  id: id,
  createdAt: DateTime(2026, 12, 1),
);

PlannedMeal _recipe(List<Ingredient> ingredients) => PlannedMeal(
  slot: MealSlot.dinner,
  name: 'Rice bowl',
  servings: 2,
  per: const MealFigures(
    kcal: 600,
    proteinG: 40,
    carbG: 70,
    fatG: 15,
    fibreG: 6,
  ),
  ingredients: ingredients,
);

final DateTime _now = DateTime(2026, 12, 9, 12, 40);

void main() {
  group('a recipe’s takes', () {
    test('take the whole recipe by name and measure; a spoonful is a staple '
        'and never taken', () {
      final RecipeTakes t = recipeTakes(
        _recipe(const <Ingredient>[
          Ingredient(name: 'rice', amount: 150, unit: IngredientUnit.g),
          Ingredient(name: 'Rice', amount: 50, unit: IngredientUnit.g),
          Ingredient(name: 'Soy sauce', amount: 2, unit: IngredientUnit.tbsp),
        ]),
        <LoggedKitchenItem>[
          _item('r', 'Rice', KitchenPlace.cupboard, 1000, KitchenUnit.g),
          _item('s', 'Soy sauce', KitchenPlace.cupboard, 500, KitchenUnit.ml),
        ],
      );
      expect(t.uses, <String, double>{'r': 200});
      expect(t.gaps, isEmpty);
    });

    test('a short item gives all it has and is reported; one not held or '
        'held with no amount is reported and left alone', () {
      final RecipeTakes t = recipeTakes(
        _recipe(const <Ingredient>[
          Ingredient(name: 'Rice', amount: 300, unit: IngredientUnit.g),
          Ingredient(name: 'Peas', amount: 100, unit: IngredientUnit.g),
          Ingredient(name: 'Butter', amount: 20, unit: IngredientUnit.g),
        ]),
        <LoggedKitchenItem>[
          _item('r', 'Rice', KitchenPlace.cupboard, 200, KitchenUnit.g),
          _item('b', 'Butter', KitchenPlace.fridge),
        ],
      );
      expect(t.uses, <String, double>{'r': 200});
      expect(
        <(String, KitchenGapKind, double)>[
          for (final KitchenGap g in t.gaps) (g.name, g.kind, g.have),
        ],
        <(String, KitchenGapKind, double)>[
          ('Rice', KitchenGapKind.short, 200),
          ('Peas', KitchenGapKind.missing, 0),
          ('Butter', KitchenGapKind.kept, 0),
        ],
      );
    });

    test('of several items of a name, the soonest use-by goes first, then '
        'the fridge before the freezer', () {
      final RecipeTakes t = recipeTakes(
        _recipe(const <Ingredient>[
          Ingredient(name: 'Chicken', amount: 500, unit: IngredientUnit.g),
        ]),
        <LoggedKitchenItem>[
          _item('frozen', 'Chicken', KitchenPlace.freezer, 1000, KitchenUnit.g),
          _item('fresh', 'Chicken', KitchenPlace.fridge, 300, KitchenUnit.g),
          _item(
            'soon',
            'Chicken',
            KitchenPlace.freezer,
            100,
            KitchenUnit.g,
            DateTime(2026, 12, 10),
          ),
        ],
      );
      expect(t.uses, <String, double>{
        'soon': 100,
        'fresh': 300,
        'frozen': 100,
      });
    });

    test('a take never leaves less than nothing, and putting it back gives '
        'the item as it was', () {
      final KitchenItem rice = _item(
        'r',
        'Rice',
        KitchenPlace.cupboard,
        200,
        KitchenUnit.g,
      ).entry;
      expect(takeFrom(rice, 300, _now), isNull);
      final KitchenItem? left = takeFrom(rice, 150, _now);
      expect(left!.amount, 50);
      final KitchenTook took = KitchenTook.of('r', rice, rice.at, left);
      expect(took.amount, 150);
      expect(identical(putBack(left, took, _now), rice), isTrue);
      expect(putBack(null, took, _now)!.amount, 150);
    });
  });

  group('alone', () {
    late _Kitchen kitchen;
    late _Plans plans;
    late HadThisKitchen had;
    final PlanDay monday = kitchenPlans().first.plan.dayOf(kitchenPlanDay(0))!;
    final PlannedMeal chilli = monday.meals[2];

    setUp(() {
      kitchen = _Kitchen(kitchenItems());
      plans = _Plans(kitchenPlans().first);
      had = HadThisKitchen(uid: 'u', kitchen: kitchen, plans: plans);
    });

    Future<HadThisKitchenResult> take({PlannedMeal? meal}) => had.take(
      plan: plans.plan,
      day: plans.plan.plan.dayOf(kitchenPlanDay(0))!,
      meal: meal ?? chilli,
      items: kitchen.all,
      now: _now,
    );

    test('takes the recipe out, marks the meal cooked, and reports what was '
        'not there', () async {
      final HadThisKitchenResult r = await take();
      expect(r, isA<KitchenTookOut>());
      expect(kitchen.amountOf('Rice'), 900);
      expect(kitchen.amountOf('Kidney beans'), isNull, reason: 'used up');
      expect(kitchen.amountOf('Chilli powder'), isNull);
      expect(
        kitchen.all.where(
          (LoggedKitchenItem i) =>
              i.entry.name ==
              'Chilli '
                  'powder',
        ),
        hasLength(1),
        reason: 'a spoonful leaves its staple as it is',
      );
      final MealMade? made = plans.plan.plan
          .dayOf(kitchenPlanDay(0))!
          .meals[2]
          .made;
      expect(made?.by, 'u');
      expect(
        <String>[
          for (final KitchenGap g in (r as KitchenTookOut).gaps)
            if (g.kind == KitchenGapKind.missing) g.name,
        ],
        <String>['Beef mince', 'Onion', 'Chopped tomatoes'],
      );
    });

    test('a meal marked cooked already only logs', () async {
      await take();
      final int writes = kitchen.writes;
      final HadThisKitchenResult again = await had.take(
        plan: plans.plan,
        day: plans.plan.plan.dayOf(kitchenPlanDay(0))!,
        meal: chilli,
        items: kitchen.all,
        now: _now,
      );
      expect(again, isA<KitchenAlreadyCooked>());
      expect(kitchen.writes, writes);
      expect(kitchen.amountOf('Rice'), 900);
    });

    test('a kitchen not loaded yet takes nothing and marks nothing, so a '
        'later tap or the coach can still take it', () async {
      final HadThisKitchenResult r = await had.take(
        plan: plans.plan,
        day: plans.plan.plan.dayOf(kitchenPlanDay(0))!,
        meal: chilli,
        items: null,
        now: _now,
      );
      expect(r, isA<KitchenNotReached>());
      expect((r as KitchenNotReached).shared, isFalse);
      expect(kitchen.writes, 0);
      expect(plans.plan.plan.dayOf(kitchenPlanDay(0))!.meals[2].made, isNull);
    });

    test('a leftover takes nothing', () async {
      final PlanDay tuesday = plans.plan.plan.dayOf(kitchenPlanDay(1))!;
      final HadThisKitchenResult r = await had.take(
        plan: plans.plan,
        day: tuesday,
        meal: tuesday.meals[1],
        items: kitchen.all,
        now: _now,
      );
      expect(r, isA<KitchenLeftover>());
      expect(kitchen.writes, 0);
    });

    test('Undo puts back exactly what was taken, making a used-up item '
        'again, and unmarks the meal', () async {
      final List<LoggedKitchenItem> before = kitchen.all;
      final KitchenTookOut r = await take() as KitchenTookOut;
      await had.undo(r, items: kitchen.all, plan: plans.plan, now: _now);
      expect(
        <String, String>{
          for (final LoggedKitchenItem i in kitchen.all)
            i.id: '${jsonEncode(i.entry.toJson())} ${i.createdAt}',
        },
        <String, String>{
          for (final LoggedKitchenItem i in before)
            i.id: '${jsonEncode(i.entry.toJson())} ${i.createdAt}',
        },
      );
      expect(plans.plan.plan.dayOf(kitchenPlanDay(0))!.meals[2].made, isNull);
    });

    test('Undo adds back to an item changed since, and leaves a mark that '
        'is no longer this tap’s', () async {
      final KitchenTookOut r = await take() as KitchenTookOut;
      final LoggedKitchenItem rice = kitchen.all.firstWhere(
        (LoggedKitchenItem i) => i.entry.name == 'Rice',
      );
      kitchen.items[rice.id] = LoggedKitchenItem(
        rice.entry.copyWith(measure: () => (400, KitchenUnit.g)),
        id: rice.id,
        createdAt: rice.createdAt,
      );
      final PlanDay day = plans.plan.plan.dayOf(kitchenPlanDay(0))!;
      plans.plan = LoggedMealPlan(
        plans.plan.plan.withMade(
          day,
          2,
          MealMade(at: _now.add(const Duration(hours: 1)), by: 'u'),
        ),
        id: plans.plan.id,
        createdAt: plans.plan.createdAt,
      );
      await had.undo(r, items: kitchen.all, plan: plans.plan, now: _now);
      expect(kitchen.amountOf('Rice'), 700);
      expect(
        plans.plan.plan.dayOf(kitchenPlanDay(0))!.meals[2].made,
        isNotNull,
      );
    });

    test('offline, the writes are made on the device and nothing waits for '
        'the server', () async {
      kitchen.offline = true;
      plans.offline = true;
      final HadThisKitchenResult r = await take().timeout(
        const Duration(seconds: 1),
      );
      expect(r, isA<KitchenTookOut>());
      expect(kitchen.amountOf('Rice'), 900);
      expect(
        plans.plan.plan.dayOf(kitchenPlanDay(0))!.meals[2].made,
        isNotNull,
      );
      await had
          .undo(
            r as KitchenTookOut,
            items: kitchen.all,
            plan: plans.plan,
            now: _now,
          )
          .timeout(const Duration(seconds: 1));
      expect(kitchen.amountOf('Rice'), 1200);
    });
  });

  group('in a household', () {
    late FakeHouseholdRemote remote;
    late HouseholdService service;
    late HouseholdOpen alice;
    late HouseholdOpen bob;
    final DateTime monday = DateTime(2026, 12, 7);
    final DateTime at = DateTime(2026, 12, 7, 19, 5);

    final PlannedMeal stew = PlannedMeal(
      slot: MealSlot.dinner,
      name: 'Bean stew',
      servings: 4,
      per: const MealFigures(
        kcal: 600,
        proteinG: 30,
        carbG: 80,
        fatG: 15,
        fibreG: 14,
      ),
      minutes: 30,
      steps: const <String>['One.', 'Two.', 'Three.'],
      ingredients: const <Ingredient>[
        Ingredient(name: 'Beans', amount: 2, unit: IngredientUnit.item),
        Ingredient(name: 'Rice', amount: 300, unit: IngredientUnit.g),
        Ingredient(name: 'Leeks', amount: 2, unit: IngredientUnit.item),
      ],
      portions: const <String, double>{'alice': 1, 'bob': 1},
    );
    final MealPlan plan = MealPlan(
      weekStart: monday,
      kcal: 2300,
      kcals: const <String, int>{'alice': 2300, 'bob': 1800},
      at: monday,
      days: <PlanDay>[
        PlanDay(day: monday, meals: <PlannedMeal>[stew]),
      ],
    );

    Future<HouseholdOpen> open(String uid, JournalKey key) async =>
        await service.resolve(
              await remote.householdsOnce(uid),
              uid: uid,
              journalKey: key,
            )
            as HouseholdOpen;

    setUp(() async {
      remote = FakeHouseholdRemote();
      service = HouseholdService(
        remote,
        aes128: AesGcm.with128bits(),
        aes256: AesGcm.with256bits(),
      );
      final JournalKey a = JournalKey.generate(Random(1));
      final JournalKey b = JournalKey.generate(Random(2));
      final HouseholdOpen h = await service.create(uid: 'alice', journalKey: a);
      final MadeInvite made = await service.invite(h, uid: 'alice');
      await service.join(uid: 'bob', journalKey: b, invite: made.invite);
      alice = await open('alice', a);
      bob = await open('bob', b);
      await service.changeMealPlan(alice, monday, (_) => plan);
      for (final (String id, String name, double amount, KitchenUnit unit)
          in <(String, String, double, KitchenUnit)>[
            ('beans', 'Beans', 3, KitchenUnit.item),
            ('rice', 'Rice', 200, KitchenUnit.g),
          ]) {
        await service.changeKitchenItem(
          alice,
          id,
          (_) => KitchenItem(
            name: name,
            place: KitchenPlace.cupboard,
            amount: amount,
            unit: unit,
            at: monday,
            via: KitchenVia.person,
          ),
          createdAt: monday,
        );
      }
    });

    Future<Map<String, KitchenItem>> stored() async => <String, KitchenItem>{
      for (final MapEntry<String, SealedRecord> e
          in remote.shelf(alice.hid, HouseholdShelf.kitchenItems).entries)
        e.key: KitchenItem.fromJson(
          await openHouseholdJson(alice, HouseholdShelf.kitchenItems, e.value),
        )!,
    };

    Future<MealMade?> mark() async {
      final SealedRecord r = remote.shelf(
        alice.hid,
        HouseholdShelf.mealPlans,
      )[dayKey(monday)]!;
      return MealPlan.fromJson(
        await openHouseholdJson(alice, HouseholdShelf.mealPlans, r),
      )!.dayOf(monday)!.meals.single.made;
    }

    Future<List<LoggedKitchenItem>> items() async => <LoggedKitchenItem>[
      for (final MapEntry<String, KitchenItem> e in (await stored()).entries)
        LoggedKitchenItem(e.value, id: e.key, createdAt: monday),
    ];

    HadThisKitchen member(String uid, HouseholdOpen h) => HadThisKitchen(
      uid: uid,
      kitchen: _Kitchen(const <LoggedKitchenItem>[]),
      plans: _Plans(
        LoggedMealPlan(plan, id: dayKey(monday), createdAt: monday),
      ),
      household: h,
      remote: remote,
      summaries: HouseholdSummaryWrites(remote),
    );

    Future<HadThisKitchenResult> take(String uid, HouseholdOpen h) async =>
        member(uid, h).take(
          plan: LoggedMealPlan(plan, id: dayKey(monday), createdAt: monday),
          day: plan.days.single,
          meal: stew,
          items: await items(),
          now: at,
        );

    test('the first to log it takes the recipe out once and marks it; the '
        'other only logs', () async {
      final HadThisKitchenResult first = await take('alice', alice);
      expect(first, isA<KitchenTookOut>());
      expect((await stored())['beans']!.amount, 1);
      expect((await stored())['rice'], isNull, reason: 'short: all of it');
      expect((await mark())?.by, 'alice');
      expect(
        <(String, KitchenGapKind)>[
          for (final KitchenGap g in (first as KitchenTookOut).gaps)
            (g.name, g.kind),
        ],
        <(String, KitchenGapKind)>[
          ('Rice', KitchenGapKind.short),
          ('Leeks', KitchenGapKind.missing),
        ],
      );

      // Bob's phone has not seen the mark yet: the transaction finds it.
      final HadThisKitchenResult second = await take('bob', bob);
      expect(second, isA<KitchenAlreadyCooked>());
      expect((await stored())['beans']!.amount, 1);
      expect((await mark())?.by, 'alice');
    });

    test('the uses join the member’s summary, so the other coach does not '
        'take them again', () async {
      await take('alice', alice);
      await pumpEventQueue();
      final SealedRecord r = remote.summaryRecords['${alice.hid}/alice']!;
      final HouseholdSummary s = (await openSummary(alice, 'alice', r))!;
      expect(
        <(String, double?, String?)>[
          for (final KitchenTaken u in s.uses) (u.name, u.amount, u.dish),
        ],
        unorderedEquals(<(String, double?, String?)>[
          ('Beans', 2, 'Bean stew'),
          ('Rice', 200, 'Bean stew'),
        ]),
      );
    });

    test('Undo puts back exactly what was taken and unmarks the meal, so '
        'the other member can then log it as cooked', () async {
      final Map<String, KitchenItem> before = await stored();
      final KitchenTookOut r = await take('alice', alice) as KitchenTookOut;
      await pumpEventQueue();
      Future<HouseholdSummary?> summary() => openSummary(
        alice,
        'alice',
        remote.summaryRecords['${alice.hid}/alice']!,
      );
      await member(
        'alice',
        alice,
      ).undo(r, items: null, plan: null, summary: await summary(), now: at);
      expect((await summary())!.uses, isEmpty);
      expect(
        <String, String>{
          for (final MapEntry<String, KitchenItem> e
              in (await stored()).entries)
            e.key: jsonEncode(e.value.toJson()),
        },
        <String, String>{
          for (final MapEntry<String, KitchenItem> e in before.entries)
            e.key: jsonEncode(e.value.toJson()),
        },
      );
      expect(await mark(), isNull);
      expect(await take('bob', bob), isA<KitchenTookOut>());
      expect((await mark())?.by, 'bob');
    });

    test('known offline, the transaction is not started at all', () async {
      final HadThisKitchen offline = HadThisKitchen(
        uid: 'alice',
        kitchen: _Kitchen(const <LoggedKitchenItem>[]),
        plans: _Plans(
          LoggedMealPlan(plan, id: dayKey(monday), createdAt: monday),
        ),
        household: alice,
        remote: remote,
        offline: true,
      );
      final int attempts = remote.transactionAttempts;
      expect(
        await offline.take(
          plan: LoggedMealPlan(plan, id: dayKey(monday), createdAt: monday),
          day: plan.days.single,
          meal: stew,
          items: await items(),
          now: at,
        ),
        isA<KitchenNotReached>(),
      );
      expect(remote.transactionAttempts, attempts);
      expect(await mark(), isNull);
    });

    test('offline, nothing is taken or marked, and it says so', () async {
      remote.offline = true;
      expect(await take('alice', alice), isA<KitchenNotReached>());
      remote.online();
      expect((await stored())['beans']!.amount, 3);
      expect(await mark(), isNull);
    });
  });
}
