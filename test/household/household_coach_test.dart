// The coach's side of a household (docs/fitness/coach-kitchen.md, "In a
// household"): one stored plan read from both members' sides, the request's
// handles and what it never carries, each member's summary under their
// switches, and the cooked mark's one transaction.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/kitchen_apply.dart';
import 'package:tracker/train/kitchen/coach_kitchen.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/plan_check.dart';
import 'package:tracker/train/model.dart';

import 'fake_household_remote.dart';

final DateTime _now = DateTime(2026, 12, 9, 18);
final DateTime _monday = DateTime(2026, 12, 14);

const MealTargets _targets = MealTargets(
  proteinLowG: 130,
  proteinAimLowG: 150,
  proteinAimHighG: 175,
  fatLowG: 41,
  fatHighG: 122,
  meals: 3,
);

Map<String, Object?> _meal(
  String slot,
  String name,
  int servings,
  List<num> per,
  Map<String, Object?> portions, {
  String? cook,
}) => <String, Object?>{
  'slot': slot,
  'name': name,
  'servings': servings,
  'per': <String, Object?>{
    'kcal': per[0],
    'proteinG': per[1],
    'carbG': per[2],
    'fatG': per[3],
    'fibreG': per[4],
  },
  'minutes': 20,
  'ingredients': <Object?>[
    <String, Object?>{'name': 'Chicken thighs', 'amount': 400, 'unit': 'g'},
  ],
  'steps': <String>['One.', 'Two.', 'Three.'],
  'portions': portions,
  'cook': ?cook,
};

Map<String, Object?> _portion(num you, num partner) => <String, Object?>{
  if (you > 0) 'you': <String, Object?>{'servings': you},
  if (partner > 0) 'partner': <String, Object?>{'servings': partner},
};

/// Next week's Monday as a household plan action: the person's 2300 kcal
/// and the partner's 1800.
SetMealPlan _sharedPlan() =>
    CoachAction.read(<String, Object?>{
          'type': 'set_meal_plan',
          'weekStart': dayKey(_monday),
          'kcal': 2300,
          'partnerKcal': 1800,
          'why': 'Each at their own target.',
          'avoid': <String>['peanut'],
          'days': <Object?>[
            <String, Object?>{
              'day': dayKey(_monday),
              'meals': <Object?>[
                _meal('breakfast', 'Yoghurt and oats', 2, <num>[
                  520,
                  40,
                  62,
                  12,
                  8,
                ], _portion(1, 0.75)),
                _meal(
                  'lunch',
                  'Chicken and rice',
                  2,
                  <num>[780, 55, 90, 20, 7],
                  _portion(1, 0.75),
                  cook: 'you',
                ),
                _meal(
                  'dinner',
                  'Beef chilli',
                  4,
                  <num>[950, 62, 85, 38, 16],
                  _portion(1, 0.75),
                  cook: 'partner',
                ),
              ],
            },
          ],
        })
        as SetMealPlan;

void main() {
  group('a household plan', () {
    test('passes the checks for both people, and each check names whose '
        'day fails', () {
      final SetMealPlan a = _sharedPlan();
      const PartnerTargets partner = PartnerTargets(
        MealTargets(
          proteinLowG: 70,
          proteinAimLowG: 80,
          proteinAimHighG: 105,
          fatLowG: 45,
          fatHighG: 90,
          meals: 3,
        ),
      );
      expect(
        mealPlanRefusal(
          a.plan,
          _now,
          targets: _targets,
          avoidAnswered: true,
          household: partner,
        ),
        isNull,
      );
      expect(
        mealPlanRefusal(
          a.plan,
          _now,
          targets: _targets,
          avoidAnswered: false,
        )?.$1,
        'no_household',
      );
      expect(a.toJson()['partnerKcal'], 1800);
      expect(
        ((a.toJson()['days']! as List<Object?>).first! as Map)['meals'],
        isA<List<Object?>>().having(
          (List<Object?> m) => (m[1]! as Map)['cook'],
          'cook',
          'you',
        ),
      );
    });

    test('is stored by uid and read back from the other side swapped', () {
      final KitchenLog alice = KitchenLog(
        items: const <LoggedKitchenItem>[],
        handles: const <String, String>{},
        plans: const <LoggedMealPlan>[],
        newItemId: () => 'item',
        newPlanId: () => 'plan',
        household: const HouseholdTurn(uid: 'alice-uid', partner: 'bob-uid'),
      );
      alice.apply(_sharedPlan(), _now);
      final MealPlan stored = alice.planWrites.single.plan;
      expect(stored.kcals, <String, int>{'alice-uid': 2300, 'bob-uid': 1800});
      expect(stored.days.single.meals[1].cooks, <String>{'alice-uid'});
      expect(stored.days.single.meals[2].portions, <String, double>{
        'alice-uid': 1,
        'bob-uid': 0.75,
      });
      // Stored and read again as the document holds it.
      final MealPlan again = MealPlan.fromJson(
        jsonDecode(jsonEncode(stored.toJson())),
      )!;
      expect(again.kcals, stored.kcals);

      final (
        Map<String, Object?> json,
        _,
        Map<String, SlotRef> slots,
      ) = coachHouseholdJson(
        members: const HouseholdTurn(uid: 'bob-uid', partner: 'alice-uid'),
        now: _now,
        plans: <LoggedMealPlan>[
          LoggedMealPlan(again, id: dayKey(_monday), createdAt: _monday),
        ],
      );
      final String sent = jsonEncode(json);
      expect(sent, isNot(contains('alice-uid')));
      expect(sent, isNot(contains('bob-uid')));
      final Map<String, Object?> plan =
          (json['plans']! as List<Object?>).single! as Map<String, Object?>;
      expect(plan['kcal'], 1800);
      expect(plan['partnerKcal'], 2300);
      final List<Object?> meals =
          ((plan['days']! as List<Object?>).single! as Map)['meals']!
              as List<Object?>;
      final Map<Object?, Object?> lunch = meals[1]! as Map;
      expect(lunch['ref'], 's2');
      expect(lunch['cook'], 'partner');
      expect(lunch['portions'], <String, Object?>{
        'partner': <String, Object?>{
          'servings': 1.0,
          'kcal': 780.0,
          'proteinG': 55.0,
        },
        'you': <String, Object?>{
          'servings': 0.75,
          'kcal': 585.0,
          'proteinG': 41.3,
        },
      });
      expect(slots['s3']?.name, 'Beef chilli');
    });
  });

  test('every key the request\'s household carries is one the server\'s '
      'fixture request has, so validInput takes it', () {
    Set<String> paths(Object? json, [String at = '']) => switch (json) {
      final Map<Object?, Object?> m => <String>{
        for (final MapEntry<Object?, Object?> e in m.entries) ...<String>{
          '$at.${e.key}',
          ...paths(e.value, '$at.${e.key}'),
        },
      },
      final List<Object?> l => <String>{
        for (final Object? x in l) ...paths(x, '$at[]'),
      },
      _ => const <String>{},
    };
    final Map<String, Object?> fixture =
        jsonDecode(File('functions/coach_talk_fixture.json').readAsStringSync())
            as Map<String, Object?>;
    final Set<String> allowed = paths(
      ((fixture['train8']! as Map)['request']! as Map)['household'],
    );
    final KitchenLog log = KitchenLog(
      items: const <LoggedKitchenItem>[],
      handles: const <String, String>{},
      plans: const <LoggedMealPlan>[],
      newItemId: () => 'item',
      newPlanId: () => 'plan',
      household: const HouseholdTurn(uid: 'a', partner: 'b'),
    );
    log.apply(_sharedPlan(), DateTime(2026, 12, 14, 6));
    final MealPlan plan = log.planWrites.single.plan;
    final MealPlan marked = plan.rekeyed(<String, String>{'a': 'a', 'b': 'b'});
    final KitchenItem rice = KitchenItem(
      name: 'Rice',
      place: KitchenPlace.cupboard,
      amount: 1000,
      unit: KitchenUnit.g,
      opened: true,
      useBy: DateTime(2026, 12, 20),
      at: _now,
      via: KitchenVia.person,
    );
    final HouseholdSummary full = summaryOf(
      profile: TrainingProfile(
        weekSetAt: _now,
        startedOn: _now,
        birthYear: 1990,
        householdName: 'Sam',
        householdShareSeen: householdShareWords,
      ),
      intake: IntakeState(
        answers: <String, IntakeAnswer>{
          for (final String id in <String>[
            'diet.way',
            'diet.pattern',
            'diet.avoid',
            'diet.skill',
            'diet.weekday',
            'diet.weekend',
            'diet.leftovers',
          ])
            id: IntakeAnswer(at: _now, text: 'Some'),
          'diet.meals': IntakeAnswer(at: _now, number: 3),
          'diet.cook': IntakeAnswer(at: _now, number: 4),
          'diet.kit': IntakeAnswer(at: _now, choices: <String>['Oven']),
        },
      ),
      targets: _targets,
      kcal: 2300,
      now: _now,
      uses: <KitchenTaken>[
        KitchenTaken(
          item: 'rice',
          name: 'Rice',
          amount: 100,
          unit: KitchenUnit.g,
          dish: 'Chicken and rice',
          at: DateTime(2026, 12, 14, 6),
        ),
        KitchenTaken(
          item: 'gone',
          name: 'Basil',
          at: DateTime(2026, 12, 14, 6),
        ),
      ],
    );
    final (Map<String, Object?> json, _, _) = coachHouseholdJson(
      members: const HouseholdTurn(uid: 'a', partner: 'b'),
      now: DateTime(2026, 12, 14, 7),
      items: <LoggedKitchenItem>[
        LoggedKitchenItem(rice, id: 'rice', createdAt: _now),
      ],
      plans: <LoggedMealPlan>[
        LoggedMealPlan(marked, id: 'w', createdAt: _monday),
      ],
      mine: full,
      theirs: full,
    );
    // Both summaries have one shape.
    Set<String> one(Set<String> p) => <String>{
      for (final String x in p) x.replaceFirst(RegExp(r'^\.you\b'), '.partner'),
    };
    final Set<String> sent = paths(json);
    expect(one(sent).difference(one(allowed)), isEmpty);
    expect(
      sent,
      containsAll(<String>[
        '.plans[].days[].meals[].portions.you.kcal',
        '.recentUses[].all',
      ]),
    );
  });

  group("a member's summary", () {
    final IntakeState intake = IntakeState(
      answers: <String, IntakeAnswer>{
        'diet.avoid': IntakeAnswer(at: _now, text: 'Peanuts: allergic'),
        'diet.way': IntakeAnswer(at: _now, choices: <String>['Anything']),
        'diet.weekday': IntakeAnswer(
          at: _now,
          choices: <String>['15 to 30 minutes'],
        ),
      },
    );
    TrainingProfile profile({
      int seen = householdShareWords,
      Set<HouseholdShare> off = const <HouseholdShare>{},
    }) => TrainingProfile(
      weekSetAt: _now,
      startedOn: _now,
      birthYear: 1990,
      bodyKg: 80,
      householdName: 'Sam',
      householdShares: <HouseholdShare>[
        for (final HouseholdShare s in HouseholdShare.values)
          if (!off.contains(s)) s,
      ],
      householdShareSeen: seen,
    );

    test('holds each part only while its switch is on and its words are '
        'agreed to, and never the weight or anything else', () {
      final HouseholdSummary all = summaryOf(
        profile: profile(),
        intake: intake,
        targets: _targets,
        now: _now,
        kcal: 2300,
      );
      final Map<String, Object?> sent = all.toRequestJson();
      expect(sent.keys.toSet(), <String>{
        'name',
        'diet',
        'targets',
        'cooking',
        'at',
      });
      expect((sent['diet']! as Map)['avoid'], 'Peanuts: allergic');
      expect((sent['cooking']! as Map)['weekday'], '15 to 30 minutes');
      expect(jsonEncode(sent), isNot(contains('80')));

      final HouseholdSummary noTargets = summaryOf(
        profile: profile(off: <HouseholdShare>{HouseholdShare.targets}),
        intake: intake,
        targets: _targets,
        now: _now,
      );
      expect(noTargets.toRequestJson().containsKey('targets'), isFalse);
      expect(noTargets.toRequestJson().containsKey('diet'), isTrue);

      final HouseholdSummary unagreed = summaryOf(
        profile: profile(seen: 0),
        intake: intake,
        targets: _targets,
        now: _now,
      );
      expect(unagreed.toRequestJson().keys.toSet(), <String>{'name', 'at'});
    });

    test(
      "reads a partner's summary bounded, dropping what it does not know",
      () {
        final HouseholdSummary? read = HouseholdSummary.fromJson(
          <String, Object?>{
            'at': '2026-12-08',
            'name': 'Sam',
            'uid': 'leaked',
            'diet': <String, Object?>{'avoid': 'x' * 900, 'weightKg': 70},
            'targets': <String, Object?>{'proteinLowG': 70},
          },
        );
        expect(read, isNotNull);
        final String sent = jsonEncode(read!.toRequestJson());
        expect(sent, isNot(contains('leaked')));
        expect(sent, isNot(contains('weightKg')));
        expect(
          ((read.toRequestJson()['diet']! as Map)['avoid']! as String).length,
          300,
        );
        expect(read.targets, isNull);
      },
    );

    test('keeps the last 48 hours of uses, newest first, and the same '
        'content is not written again', () {
      KitchenTaken use(int hoursAgo) => KitchenTaken(
        item: 'i$hoursAgo',
        name: 'Rice',
        amount: 100,
        unit: KitchenUnit.g,
        at: _now.subtract(Duration(hours: hoursAgo)),
      );
      final List<KitchenTaken> kept = recentUses(
        <KitchenTaken>[use(1)],
        <KitchenTaken>[use(50), use(5)],
        _now,
      );
      expect(kept.map((KitchenTaken u) => u.item), <String>['i1', 'i5']);
      final HouseholdSummary a = summaryOf(
        profile: profile(),
        intake: intake,
        targets: _targets,
        now: _now,
      );
      final HouseholdSummary b = summaryOf(
        profile: profile(),
        intake: intake,
        targets: _targets,
        now: _now.add(const Duration(days: 2)),
      );
      expect(a.sameAs(b), isTrue);
    });
  });

  group('cooked', () {
    late FakeHouseholdRemote remote;
    late HouseholdOpen alice;
    late HouseholdOpen bob;
    late HouseholdService service;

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
      Future<HouseholdOpen> open(String uid, JournalKey key) async =>
          await service.resolve(
                await remote.householdsOnce(uid),
                uid: uid,
                journalKey: key,
              )
              as HouseholdOpen;
      alice = await open('alice', a);
      bob = await open('bob', b);
      final KitchenLog log = KitchenLog(
        items: const <LoggedKitchenItem>[],
        handles: const <String, String>{},
        plans: const <LoggedMealPlan>[],
        newItemId: () => 'item',
        newPlanId: () => 'plan',
        household: const HouseholdTurn(uid: 'alice', partner: 'bob'),
      );
      log.apply(_sharedPlan(), _now);
      await service.changeMealPlan(
        alice,
        _monday,
        (_) => log.planWrites.single.plan,
      );
      await service.changeKitchenItem(
        alice,
        'rice',
        (_) => KitchenItem(
          name: 'Rice',
          place: KitchenPlace.cupboard,
          amount: 1000,
          unit: KitchenUnit.g,
          at: _now,
          via: KitchenVia.person,
        ),
        createdAt: _now,
      );
    });

    CookWrite cook(String by) => CookWrite(
      slot: (
        week: _monday,
        day: _monday,
        slot: MealSlot.lunch,
        name: 'Chicken and rice',
      ),
      uses: const <String, double?>{'rice': 300},
      by: by,
      at: _now,
    );

    Future<double?> rice() async {
      final SealedRecord? r = remote.shelf(
        alice.hid,
        HouseholdShelf.kitchenItems,
      )['rice'];
      return KitchenItem.fromJson(
        await openHouseholdJson(alice, HouseholdShelf.kitchenItems, r!),
      )?.amount;
    }

    test('marks the meal and takes its uses in one transaction; the second '
        'coach finds it cooked and takes nothing', () async {
      expect(await cookInHousehold(remote, alice, cook('alice')), isNull);
      expect(await rice(), 700);
      expect(await cookInHousehold(remote, bob, cook('bob')), 'already_cooked');
      expect(await rice(), 700);
    });

    test('a mark the other member makes between the read and the commit '
        'makes this one already_cooked', () async {
      remote.betweenReadAndCommit = (_, _, _) async {
        expect(await cookInHousehold(remote, bob, cook('bob')), isNull);
      };
      expect(
        await cookInHousehold(remote, alice, cook('alice')),
        'already_cooked',
      );
      expect(await rice(), 700);
    });

    test('a mark the reply\'s own plan write already carries counts as this '
        'cook\'s, though the stored mark keeps only milliseconds', () async {
      final DateTime at = _now.add(const Duration(microseconds: 123456));
      await service.changeMealPlan(alice, _monday, (MealPlan? p) {
        final PlanDay day = p!.dayOf(_monday)!;
        return MealPlan(
          weekStart: p.weekStart,
          kcal: p.kcal,
          why: p.why,
          avoid: p.avoid,
          kcals: p.kcals,
          at: p.at,
          days: <PlanDay>[
            for (final PlanDay d in p.days)
              d != day
                  ? d
                  : PlanDay(
                      day: d.day,
                      kcal: d.kcal,
                      offTarget: d.offTarget,
                      meals: <PlannedMeal>[
                        for (final PlannedMeal m in d.meals)
                          m.slot == MealSlot.lunch
                              ? m.copyWith(
                                  made: () => MealMade(at: at, by: 'alice'),
                                )
                              : m,
                      ],
                    ),
          ],
        );
      });
      final CookWrite own = CookWrite(
        slot: (
          week: _monday,
          day: _monday,
          slot: MealSlot.lunch,
          name: 'Chicken and rice',
        ),
        uses: const <String, double?>{'rice': 300},
        by: 'alice',
        at: at,
      );
      expect(await cookInHousehold(remote, alice, own), isNull);
      expect(await rice(), 700);
    });

    test('a slot the plan no longer holds is no_slot', () async {
      final CookWrite gone = CookWrite(
        slot: (
          week: _monday,
          day: _monday,
          slot: MealSlot.snack,
          name: 'Apple',
        ),
        uses: const <String, double?>{},
        by: 'alice',
        at: _now,
      );
      expect(await cookInHousehold(remote, alice, gone), 'no_slot');
    });
  });

  group('the coach\'s kitchen writes', () {
    test('carry the rev each item was read at, and one reply writes an '
        'item once', () {
      final KitchenItem rice = KitchenItem(
        name: 'Rice',
        place: KitchenPlace.cupboard,
        amount: 1000,
        unit: KitchenUnit.g,
        at: _now,
        via: KitchenVia.person,
      );
      final KitchenLog log = KitchenLog(
        items: <LoggedKitchenItem>[
          LoggedKitchenItem(rice, id: 'rice', createdAt: _now, rev: 4),
        ],
        handles: const <String, String>{'k1': 'rice'},
        plans: const <LoggedMealPlan>[],
        newItemId: () => 'new',
        newPlanId: () => 'plan',
        household: const HouseholdTurn(uid: 'alice', partner: 'bob'),
      );
      log
        ..apply(
          const KitchenUse(<KitchenTake>[KitchenTake('k1', amount: 200)]),
          _now,
        )
        ..apply(
          const KitchenUse(<KitchenTake>[KitchenTake('k1', amount: 300)]),
          _now,
        );
      expect(log.writes, hasLength(1));
      expect(log.writes.single.baseRev, 4);
      expect(log.writes.single.entry?.amount, 500);
      expect(log.taken.map((KitchenTaken t) => t.amount), <double>[200, 300]);
    });
  });
}
