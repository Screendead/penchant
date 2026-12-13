// The children a household cooks for (docs/fitness/coach-kitchen.md,
// "Children"): the sealed body's guard, what the coach is sent of them, a
// plan keeping them by id, and the breastfeeding parent who cuts out dairy.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/kitchen_apply.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/reference_intakes.dart';
import 'package:tracker/train/kitchen/coach_kitchen.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';

final DateTime _now = DateTime(2026, 12, 9, 18);

Dependent _child({String name = 'Robin', bool toCoach = false}) => Dependent(
  name: name,
  born: DateTime(2025, 11, 2),
  at: _now,
  allergies: const <ChildAllergyEntry>[
    ChildAllergyEntry(
      name: 'milk',
      kind: AllergyKind.nonIge,
      aliases: <String>['moo'],
    ),
  ],
  mayContain: MayContain.ask,
  soya: true,
  ladder: LadderStep(
    step: 0,
    at: DateTime(2026, 11, 20),
    by: LadderBy.dietitian,
  ),
  mainMilk: const MainMilk(
    kind: MilkKind.plant,
    plant: PlantDrink.oat,
    ml: 350,
  ),
  supplements: const <String>['Vitamin D drops'],
  texture: FoodTexture.soft,
  nameToCoach: toCoach,
);

LoggedDependent _logged(
  String id,
  DateTime createdAt, {
  String name = 'Robin',
}) => LoggedDependent(
  _child(name: name),
  id: id,
  createdAt: createdAt,
);

void main() {
  group('a child as stored', () {
    test('reads back what it wrote, and nothing out of bounds', () {
      final Map<String, Object?> json = _child().toJson();
      expect(Dependent.fromJson(json)!.toJson(), json);
      expect(Dependent.fromJson(<String, Object?>{...json, 'v': 2}), isNull);
      expect(
        Dependent.fromJson(<String, Object?>{...json, 'born': '2025-13-01'}),
        isNull,
      );
      expect(
        Dependent.fromJson(<String, Object?>{
          ...json,
          'ladder': <String, Object?>{'step': 7},
        }),
        isNull,
      );
      expect(
        Dependent.fromJson(<String, Object?>{
          ...json,
          'mainMilk': <String, Object?>{'kind': 'plant', 'plant': 'rice'},
        }),
        isNull,
      );
      expect(
        Dependent.fromJson(<String, Object?>{
          ...json,
          'allergies': <Object?>[
            for (int i = 0; i < DependentBounds.allergies + 1; i++)
              <String, Object?>{'name': 'a$i', 'kind': 'unknown'},
          ],
        }),
        isNull,
      );
    });

    test('snacks a day: the parent\'s 0 to 2, else 2 from 12 months', () {
      final Map<String, Object?> json = _child().toJson();
      expect(json.containsKey('snacks'), isFalse);
      final Dependent d = Dependent.fromJson(json)!;
      expect(d.snacks, isNull);
      expect(d.snacksADay(DateTime(2026, 12, 2)), 2);
      expect(d.snacksADay(DateTime(2026, 11, 1)), 0);
      final Dependent none = Dependent.fromJson(<String, Object?>{
        ...json,
        'snacks': 0,
      })!;
      expect(none.snacksADay(_now), 0);
      expect(none.toJson()['snacks'], 0);
      for (final Object bad in <Object>[3, -1, 1.5, '2']) {
        expect(
          Dependent.fromJson(<String, Object?>{...json, 'snacks': bad}),
          isNull,
        );
      }
    });

    test('its age is whole months, to the day', () {
      final Dependent d = _child();
      expect(d.ageMonths(DateTime(2026, 12, 1)), 12);
      expect(d.ageMonths(DateTime(2026, 12, 2)), 13);
      expect(d.ageMonths(DateTime(2025, 10, 1)), 0);
    });
  });

  group('what the coach is sent', () {
    test(
      'age in months, never the date of birth; the name only when chosen',
      () {
        final Map<String, Object?> sent = _child().toRequestJson('c1', _now);
        expect(sent['ageMonths'], 13);
        expect(sent['snacks'], 2);
        expect(sent.containsKey('born'), isFalse);
        expect(sent.containsKey('name'), isFalse);
        expect(sent.containsKey('at'), isFalse);
        expect(
          _child(toCoach: true).toRequestJson('c1', _now)['name'],
          'Robin',
        );
        expect(sent['allergies'], <Object?>[
          <String, Object?>{
            'name': 'milk',
            'kind': 'non_ige',
            'aliases': <String>['moo'],
          },
        ]);
      },
    );

    test('handles are c1 to c4, oldest first, and a fifth is not sent', () {
      final (
        List<Object?> json,
        Map<String, String> handles,
        _,
      ) = coachDependentsJson(<LoggedDependent>[
        for (int i = 4; i >= 0; i--) _logged('id$i', DateTime(2026, 1, 1 + i)),
      ], _now);
      expect(handles, <String, String>{
        'c1': 'id0',
        'c2': 'id1',
        'c3': 'id2',
        'c4': 'id3',
      });
      expect(json, hasLength(4));
    });
  });

  group('a plan with children', () {
    Map<String, Object?> meal({
      Map<String, Object?>? children,
      bool only = false,
    }) => <String, Object?>{
      'slot': 'snack',
      'time': '15:00',
      'name': 'Banana fingers',
      'servings': 2,
      'per': <String, Object?>{
        'kcal': 90,
        'proteinG': 1,
        'carbG': 21,
        'fatG': 0,
        'fibreG': 2,
      },
      'minutes': 2,
      'ingredients': <Object?>[
        <String, Object?>{'name': 'Banana', 'amount': 2, 'unit': 'item'},
      ],
      'steps': <String>['Peel.', 'Cut into fingers.', 'Serve.'],
      'children': ?children,
      if (only) 'childOnly': true,
    };

    test(
      'an action names them c1 to c4, a quarter to 4 servings in quarters',
      () {
        expect(
          PlannedMeal.read(meal(children: <String, Object?>{'c1': 0.25})),
          isNotNull,
        );
        expect(
          PlannedMeal.read(meal(children: <String, Object?>{'c5': 1})),
          isNull,
        );
        expect(
          PlannedMeal.read(meal(children: <String, Object?>{'c1': 0.3})),
          isNull,
        );
        expect(
          PlannedMeal.read(meal(children: <String, Object?>{'c1': 0})),
          isNull,
        );
        expect(
          PlannedMeal.read(meal(children: <String, Object?>{'c1': 4.25})),
          isNull,
        );
        expect(PlannedMeal.read(meal(only: true)), isNull);
        expect(
          PlannedMeal.read(
            meal(children: <String, Object?>{'c1': 1}, only: true),
          )!.childOnly,
          isTrue,
        );
      },
    );

    test('a meal only the children eat is no meal of the adult\'s day', () {
      final MealPlan plan = MealPlan.read(<String, Object?>{
        'weekStart': '2026-12-14',
        'kcal': 2000,
        'days': <Object?>[
          <String, Object?>{
            'day': '2026-12-14',
            'meals': <Object?>[
              meal(),
              meal(children: <String, Object?>{'c1': 1}, only: true),
            ],
          },
        ],
      }, _now)!;
      expect(plan.totalOf(plan.days.single).kcal, 90);
    });

    test(
      'a reply stores them by id, and the next request names them again',
      () {
        final MealPlan given = MealPlan.read(<String, Object?>{
          'weekStart': '2026-12-14',
          'kcal': 2000,
          'days': <Object?>[
            <String, Object?>{
              'day': '2026-12-14',
              'meals': <Object?>[
                meal(children: <String, Object?>{'c1': 0.5}),
              ],
            },
          ],
        }, _now)!;
        final KitchenLog log = KitchenLog(
          items: const [],
          handles: const <String, String>{},
          plans: const [],
          newItemId: () => 'item',
          newPlanId: () => 'plan',
          children: const <String, String>{'c1': 'child-doc'},
        );
        log.apply(SetMealPlan(given), _now);
        final MealPlan stored = log.planWrites.single.plan;
        expect(stored.days.single.meals.single.children, <String, double>{
          'child-doc': 0.5,
        });
        final MealPlan again = MealPlan.fromJson(stored.toJson())!;
        expect(again.days.single.meals.single.children['child-doc'], 0.5);
        expect(
          again
              .rekeyedChildren(const <String, String>{'child-doc': 'c2'})
              .days
              .single
              .meals
              .single
              .children,
          <String, double>{'c2': 0.5},
        );
      },
    );
  });

  group('a breastfeeding parent who cuts out dairy', () {
    IntakeState said({String? feeding, String? dairyFree}) => IntakeState(
      answers: <String, IntakeAnswer>{
        pregnancyId: IntakeAnswer(at: _now, choices: const <String>[hadBaby]),
        feedingId: ?(feeding == null
            ? null
            : IntakeAnswer(at: _now, choices: <String>[feeding])),
        dairyFreeId: ?(dairyFree == null
            ? null
            : IntakeAnswer(at: _now, choices: <String>[dairyFree])),
        'diet.way': IntakeAnswer(
          at: _now,
          choices: const <String>['Vegetarian'],
        ),
      },
    );

    test('is asked only while breastfeeding', () {
      final IntakeQuestion q = intakeBank.singleWhere(
        (IntakeQuestion q) => q.id == dairyFreeId,
      );
      expect(q.askIf!(said(feeding: feedingPartly), 33), isTrue);
      expect(q.askIf!(said(feeding: feedingNo), 33), isFalse);
      expect(q.askIf!(said(), 33), isFalse);
      expect(
        intakeDairyFree(said(feeding: feedingNo, dairyFree: dairyFreeYes)),
        isFalse,
      );
    });

    test('gets calcium and iodine in the meal guide, inside its ten items, '
        'and in the food page\'s references', () {
      final NutritionGuide guide = nutritionFor(
        TrainingProfile(
          weekSetAt: _now,
          startedOn: _now,
          birthYear: 1993,
          bodyKg: 66,
        ),
        strengthDay: true,
        intake: said(feeding: feedingOnly, dairyFree: dairyFreeYes),
        now: _now,
      );
      final GuideItem item = guide.items.singleWhere(
        (GuideItem i) => i.topic == GuideTopic.dairyFree,
      );
      expect(item.what, contains('1,250 mg of calcium'));
      expect(item.what, contains('200 µg'));
      expect(guide.items.length, lessThanOrEqualTo(10));
      for (final GuideItem i in guide.items) {
        for (final Object? v in i.toJson().values) {
          expect((v! as String).length, lessThanOrEqualTo(300));
        }
      }
      expect(
        guide.items
            .singleWhere((GuideItem i) => i.topic == GuideTopic.sources)
            .what,
        isNot(contains('yoghurt')),
      );
      expect(
        referenceIntake(Nutrient.calciumMg, age: 33, dairyFree: true)!.amount,
        1250,
      );
      expect(
        referenceIntake(Nutrient.iodineUg, age: 33, dairyFree: true)!.amount,
        200,
      );
      expect(referenceIntake(Nutrient.iodineUg, age: 33)!.amount, 140);
    });
  });
}
