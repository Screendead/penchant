// Who cooks tonight, set from the card (lib/household/tonight.dart): one
// transaction that changes only that meal's `cook` in the sealed plan, and
// writes nothing when it refuses or changes nothing.

import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/tonight.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

import 'fake_household_remote.dart';

final DateTime _monday = DateTime(2026, 12, 14);
final DateTime _wednesday = DateTime(2026, 12, 16);

Map<String, Object?> _meal(
  String slot,
  String name, {
  List<String>? cook,
}) => <String, Object?>{
  'slot': slot,
  'time': '19:00',
  'name': name,
  'servings': 3,
  'per': <String, Object?>{
    'kcal': 640,
    'proteinG': 42,
    'carbG': 60,
    'fatG': 22,
    'fibreG': 8,
  },
  'minutes': 30,
  'ingredients': <Object?>[
    <String, Object?>{'name': 'Salmon fillets', 'amount': 3, 'unit': 'item'},
  ],
  'steps': <String>['One.', 'Two.', 'Three.'],
  'portions': <String, Object?>{'alice': 1, 'bob': 1},
  'cook': ?cook,
};

MealPlan _plan() => MealPlan.read(
  <String, Object?>{
    'weekStart': dayKey(_monday),
    'kcal': 2300,
    'kcals': <String, Object?>{'alice': 2300, 'bob': 1800},
    'days': <Object?>[
      <String, Object?>{
        'day': dayKey(_wednesday),
        'meals': <Object?>[
          _meal('lunch', 'Chicken and rice', cook: <String>['bob']),
          _meal('dinner', 'Salmon traybake'),
        ],
      },
    ],
  },
  DateTime(2026, 12, 13, 18),
  stored: true,
)!;

final SlotRef _dinner = (
  week: _monday,
  day: _wednesday,
  slot: MealSlot.dinner,
  name: 'Salmon traybake',
);

void main() {
  late FakeHouseholdRemote remote;
  late HouseholdOpen alice;

  Future<SealedRecord> stored() async =>
      remote.shelf(alice.hid, HouseholdShelf.mealPlans)[dayKey(_monday)]!;

  Future<Map<String, Object?>> json() async =>
      (await openHouseholdJson(
            alice,
            HouseholdShelf.mealPlans,
            await stored(),
          ))!
          as Map<String, Object?>;

  setUp(() async {
    remote = FakeHouseholdRemote();
    final HouseholdService service = HouseholdService(
      remote,
      aes128: AesGcm.with128bits(),
      aes256: AesGcm.with256bits(),
    );
    final JournalKey a = JournalKey.generate(Random(1));
    final JournalKey b = JournalKey.generate(Random(2));
    final HouseholdOpen h = await service.create(uid: 'alice', journalKey: a);
    final MadeInvite made = await service.invite(h, uid: 'alice');
    await service.join(uid: 'bob', journalKey: b, invite: made.invite);
    alice =
        await service.resolve(
              await remote.householdsOnce('alice'),
              uid: 'alice',
              journalKey: a,
            )
            as HouseholdOpen;
    await service.changeMealPlan(alice, _monday, (_) => _plan());
  });

  test('a claim changes only that meal\'s cook, and a release removes the '
      'key', () async {
    final Map<String, Object?> before = await json();
    expect(await setCooks(remote, alice, _dinner, <String>{'alice'}), isNull);
    final Map<String, Object?> after = await json();
    List<Object?> meals(Map<String, Object?> plan) =>
        ((plan['days']! as List<Object?>).single!
                as Map<String, Object?>)['meals']!
            as List<Object?>;
    final Map<String, Object?> dinner =
        meals(after)[1]! as Map<String, Object?>;
    expect(dinner['cook'], <String>['alice']);
    expect(<String, Object?>{...dinner}..remove('cook'), meals(before)[1]);
    expect(meals(after)[0], meals(before)[0]);
    expect(
      <String, Object?>{...after}..remove('days'),
      <String, Object?>{...before}..remove('days'),
    );

    expect(await setCooks(remote, alice, _dinner, const <String>{}), isNull);
    expect(meals(await json())[1], meals(before)[1]);
  });

  test('a meal already cooked, a slot gone and no change write '
      'nothing', () async {
    final int? rev = (await stored()).rev;
    expect(await setCooks(remote, alice, _dinner, const <String>{}), isNull);
    expect(
      await setCooks(
        remote,
        alice,
        (
          week: _monday,
          day: _wednesday,
          slot: MealSlot.dinner,
          name: 'Beef chilli',
        ),
        <String>{'alice'},
      ),
      'no_slot',
    );
    expect((await stored()).rev, rev);

    expect(
      await cookInHousehold(
        remote,
        alice,
        CookWrite(
          slot: _dinner,
          uses: const <String, double?>{},
          by: 'bob',
          at: DateTime(2026, 12, 16, 19, 42),
        ),
      ),
      isNull,
    );
    final int? cookedRev = (await stored()).rev;
    expect(
      await setCooks(remote, alice, _dinner, <String>{'alice'}),
      'already_cooked',
    );
    expect((await stored()).rev, cookedRev);
  });
}
