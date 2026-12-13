import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/food_budget_provider.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/talk.dart' show mealPlanAsk;
import 'package:tracker/train/kitchen/coach_kitchen.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/plan_check.dart';
import 'package:tracker/train/kitchen/shopping.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/food_pages.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/settings_card.dart';

import 'kitchen_fixtures.dart';

// Settings > Food's buying level and budget: kept on the profile, sent with
// the kitchen, and a plan's prices kept, added up and shown as estimates.

final TrainingProfile _base = TrainingProfile(
  weekSetAt: DateTime.utc(2026, 12, 1),
  startedOn: DateTime(2026, 12, 7),
  birthYear: 1990,
);

Map<String, Object?> _content(TrainingProfile p) =>
    jsonDecode(jsonEncode(trainingProfileContent(p))) as Map<String, Object?>;

const MealTargets _targets = MealTargets(
  proteinLowG: 130,
  proteinAimLowG: 150,
  proteinAimHighG: 175,
  fatLowG: 41,
  fatHighG: 122,
);

MealPlan _priced() {
  final MealPlan p = kitchenPlans(next: false).first.plan;
  return MealPlan.read(<String, Object?>{
    ...p.toJson(),
    'prices': <Object?>[
      <String, Object?>{'name': 'Greek yoghurt', 'price': 3.5},
      <String, Object?>{'name': 'Salmon fillets', 'price': 6},
    ],
  }, p.at)!.inCurrency('GBP');
}

void main() {
  test('buying and the budget are kept, read back and cleared alone', () {
    final TrainingProfile set = withFoodBudget(
      const FoodBudget(amount: 40, currency: 'GBP'),
    )(withBuying(BuyingLevel.kitchen)(_base));
    final Map<String, Object?> written = _content(set);
    expect(written[buyingField], 'kitchen');
    expect(written[foodBudgetField], <String, Object?>{
      'amount': 40,
      'currency': 'GBP',
    });
    final TrainingProfile read = readTrainingProfile(written)!;
    expect(read.buying, BuyingLevel.kitchen);
    expect(read.foodBudget, const FoodBudget(amount: 40, currency: 'GBP'));
    final Map<String, Object?> cleared = _content(
      withFoodBudget(null)(withBuying(null)(read)),
    );
    expect(cleared.containsKey(buyingField), isFalse);
    expect(cleared.containsKey(foodBudgetField), isFalse);
    // Anything out of bounds reads as not set.
    for (final Object? bad in <Object?>[
      <String, Object?>{'amount': 0, 'currency': 'GBP'},
      <String, Object?>{'amount': 40, 'currency': 'pounds'},
      40,
    ]) {
      expect(
        readTrainingProfile(<String, Object?>{
          ...written,
          foodBudgetField: bad,
          buyingField: 'loads',
        })!.foodBudget,
        isNull,
      );
    }
  });

  test('the request carries buying, the budget, its currency and prices', () {
    final (Map<String, Object?> json, _) = coachKitchenJson(
      targets: _targets,
      now: kitchenNow,
      currency: 'EUR',
      plans: <LoggedMealPlan>[
        LoggedMealPlan(_priced(), id: 'p', createdAt: _priced().weekStart),
      ],
      buying: BuyingLevel.few,
      budget: const FoodBudget(amount: 45.5, currency: 'GBP'),
    );
    expect(json['currency'], 'GBP');
    expect(json['buying'], 'few');
    expect(json['budget'], 45.5);
    final Map<String, Object?> plan =
        (json['plans']! as List<Object?>).first! as Map<String, Object?>;
    expect(plan['currency'], 'GBP');
    expect((plan['prices']! as List<Object?>).length, 2);

    final KitchenContext k = KitchenContext.fromJson(json)!;
    expect(k.buying, BuyingLevel.few);
    expect(k.budget, 45.5);
    expect(k.currency, 'GBP');
    expect(k.heldNames, isNull);
  });

  test('a plan keeps its prices and currency, and adds them up', () {
    final MealPlan p = _priced();
    expect(p.estimatedCost, 9.5);
    expect(p.priceOf(' greek  YOGHURT'), 3.5);
    final MealPlan back = MealPlan.fromJson(
      jsonDecode(jsonEncode(p.toJson())),
    )!;
    expect(back.currency, 'GBP');
    expect(back.estimatedCost, 9.5);
    // The coach never names the currency; the device stamps it.
    expect(
      CoachAction.read(<String, Object?>{
        ...SetMealPlan(p).toJson(),
        'currency': 'GBP',
      }),
      isA<RefusedAction>(),
    );
    expect(
      MealPlan.read(<String, Object?>{
        ...p.toJson(),
        'prices': <Object?>[
          <String, Object?>{'name': 'Oats', 'price': 501},
        ],
      }, p.at),
      isNull,
    );
  });

  test('the shopping list prices each line to buy and adds them up', () {
    final MealPlan p = _priced();
    final ShoppingList list = shoppingList(
      p,
      const <KitchenItem>[],
      p.days[0].day,
    );
    final ShoppingLine yoghurt = list.buy.firstWhere(
      (ShoppingLine l) => l.name == 'Greek yoghurt',
    );
    expect(yoghurt.price, 3.5);
    expect(list.currency, 'GBP');
    expect(list.estimatedCost, 9.5);
  });

  test('a kitchen set or add earlier in a reply counts for the plan', () {
    final KitchenContext k = KitchenContext.fromJson(<String, Object?>{
      'targets': _targets.toJson(),
      'items': <Object?>[
        <String, Object?>{'id': 'i1', 'name': 'Onion', 'place': 'cupboard'},
      ],
    })!;
    expect(k.heldNames, <String>{'onion'});
    final KitchenContext added = k.after(
      const KitchenAdd(<KitchenEntry>[
        KitchenEntry(name: 'Rice', place: KitchenPlace.cupboard),
      ]),
    );
    expect(added.heldNames, <String>{'onion', 'rice'});
    final KitchenContext set = added.after(
      const KitchenSet(KitchenPlace.cupboard, <KitchenEntry>[
        KitchenEntry(name: 'Oats', place: KitchenPlace.cupboard),
      ]),
    );
    expect(set.heldNames, <String>{'oats'});
  });

  test('spoonfuls and water are never bought', () {
    expect(
      boughtIngredient(
        const Ingredient(name: 'Salt', amount: 1, unit: IngredientUnit.tsp),
      ),
      isFalse,
    );
    expect(
      boughtIngredient(
        const Ingredient(name: 'Water', amount: 300, unit: IngredientUnit.ml),
      ),
      isFalse,
    );
    expect(
      boughtIngredient(
        const Ingredient(name: 'Rice', amount: 300, unit: IngredientUnit.g),
      ),
      isTrue,
    );
  });

  group('Settings > Food', () {
    Widget host(List<Override> overrides, Widget home) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(theme: appTheme(Brightness.light), home: home),
    );
    List<Override> profile(TrainingProfile p) => <Override>[
      trainingProfileProvider.overrideWithValue(AsyncData<TrainingProfile?>(p)),
      householdProvider.overrideWithValue(
        const AsyncData<HouseholdState>(NoHousehold()),
      ),
    ];

    testWidgets('the rows say what is set', (WidgetTester tester) async {
      final TrainingProfile p = withFoodBudget(
        const FoodBudget(amount: 40, currency: 'GBP'),
      )(withBuying(BuyingLevel.few)(_base));
      await tester.pumpWidget(
        host(
          profile(p),
          Consumer(
            builder: (BuildContext c, WidgetRef ref, _) => Scaffold(
              body: Column(
                children: foodBudgetRows(
                  c,
                  ref,
                  FoodSettings(buying: p.buying, budget: p.foodBudget),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(BuyingLevel.few.label), findsOneWidget);
      expect(find.text('£40.00 a week'), findsOneWidget);
      expect(find.byType(CardRow), findsNWidgets(2));

      await tester.pumpWidget(
        host(
          profile(_base),
          Consumer(
            builder: (BuildContext c, WidgetRef ref, _) => Scaffold(
              body: Column(
                children: foodBudgetRows(
                  c,
                  ref,
                  FoodSettings(buying: _base.buying, budget: _base.foodBudget),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(FoodSettingsWords.notSet), findsOneWidget);
      expect(find.text(FoodSettingsWords.none), findsOneWidget);
    });

    testWidgets('the budget page takes an amount in bounds; its ask is no '
        'meal plan', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(profile(_base), const FoodBudgetPage()));
      await tester.pump();
      final Finder save = find.widgetWithText(
        TrainButton,
        FoodSettingsWords.save,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('food-budget-amount')),
        '0',
      );
      await tester.pump();
      expect(find.text(FoodSettingsWords.amountError), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey<String>('food-budget-amount')),
        '42.5',
      );
      await tester.pump();
      expect(find.text(FoodSettingsWords.amountError), findsNothing);
      expect(save, findsOneWidget);
      expect(mealPlanAsk.hasMatch(FoodSettingsWords.askDraft), isFalse);
    });
  });
}
