import 'package:clock/clock.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/train/coach/chat_page.dart' show coachDraftProvider;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/day_meals.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_edits.dart';
import 'package:tracker/train/food/ui/food_figures_page.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/writes/rejected_writes.dart';

import 'fake_intake_store.dart';
import 'fake_writes.dart';
import 'train_food_ui_fixtures.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  List<LoggedMeal> log = const <LoggedMeal>[],
  CoachState state = const CoachState(),
  FakeMealStore? store,
  FakeIntakeStore? foodStore,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(390, 2400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...foodOverrides(
          log: log,
          state: state,
          store: store,
          foods: foodStore,
        ),
        trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
      ],
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        home: home,
        routes: <String, WidgetBuilder>{
          TrainPage.routeOf(TrainPlace.coach): (_) => const Text('coach place'),
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

// Long enough for a write and its bar, short of the bar's own eight seconds.
Future<void> _beat(WidgetTester tester) async {
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('a trend averages the days that give a figure, never the rest', () {
    MealItem protein(double g) => guess(
      'x',
      1,
      AmountUnit.serving,
      <Nutrient, double>{Nutrient.kcal: 500, Nutrient.proteinG: g},
    );
    final FoodTrend t = FoodTrend.of(
      <LoggedMeal>[
        meal('a', foodToday, 'a', <MealItem>[protein(100)]),
        meal('b', addDays(foodToday, -2), 'b', <MealItem>[protein(50)]),
        // Logged, but nobody knows its protein.
        meal('c', addDays(foodToday, -3), 'c', <MealItem>[
          guess('y', 1, AmountUnit.serving, const <Nutrient, double>{
            Nutrient.kcal: 300,
          }),
        ]),
        // Out of the window.
        meal('d', addDays(foodToday, -7), 'd', <MealItem>[protein(900)]),
      ],
      Nutrient.proteinG,
      days: 7,
      today: foodToday,
    );
    expect(t.average, 75);
    expect(t.loggedDays, 3);
    expect(t.knownDays, 2);
    expect(t.values.whereType<double>(), <double>[50, 100]);
  });

  testWidgets('an amount changed rescales that item and keeps the rest', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(foodNow), () async {
      final FakeMealStore store = FakeMealStore();
      await _pump(
        tester,
        const FoodPage(),
        log: <LoggedMeal>[breakfast],
        store: store,
      );
      await tester.tap(find.text('Porridge with skyr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('150 g Skyr, plain'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '300');
      await tester.pump();
      await tester.tap(find.text(AmountSheet.save));
      await _beat(tester);

      final MealWrite w = store.writes.single;
      expect(w.id, breakfast.id);
      expect(w.creates, isFalse);
      final MealItem skyrNow = w.entry!.items[1];
      expect(skyrNow.amount, 300);
      expect(skyrNow.nutrients[Nutrient.kcal], closeTo(189, 0.01));
      expect(skyrNow.nutrients[Nutrient.calciumMg], closeTo(450, 0.01));
      expect(w.entry!.items.first, same(breakfast.entry.items.first));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('undoing a delete puts the same meal back', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(foodNow), () async {
      final FakeMealStore store = FakeMealStore();
      await _pump(
        tester,
        const FoodPage(),
        log: <LoggedMeal>[breakfast],
        store: store,
      );
      await tester.tap(find.text('Porridge with skyr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(DayMeals.deleteMeal));
      await _beat(tester);
      expect(store.writes.single.entry, isNull);

      await tester.tap(find.text('Undo'));
      await _beat(tester);
      final MealWrite back = store.writes.last;
      expect(store.writes, hasLength(2));
      expect(back.id, breakfast.id);
      expect(back.creates, isTrue);
      expect(back.createdAt, breakfast.createdAt);
      expect(back.entry, same(breakfast.entry));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('a change refused says so and offers no Undo', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(foodNow), () async {
      await _pump(
        tester,
        const FoodPage(),
        log: <LoggedMeal>[breakfast],
        store: FakeMealStore()..refuse = const CoachStateRefused('too_long'),
      );
      await tester.tap(find.text('Porridge with skyr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(DayMeals.deleteMeal));
      await _beat(tester);
      expect(find.text(FoodEdits.tooLong), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      await tester.pumpAndSettle();
    });
  });

  for (final (String moment, Duration after) in const <(String, Duration)>[
    ('at once', Duration(milliseconds: 50)),
    ('after the wait', Duration(seconds: 20)),
  ]) {
    testWidgets('a delete the server refuses $moment is in the banner', (
      WidgetTester tester,
    ) async {
      await withClock(Clock.fixed(foodNow), () async {
        await _pump(
          tester,
          const FoodPage(),
          log: <LoggedMeal>[breakfast],
          store: FakeMealStore()
            ..server = () async {
              await Future<void>.delayed(after);
              throw FirebaseException(
                plugin: 'cloud_firestore',
                code: 'permission-denied',
              );
            },
        );
        final ProviderContainer container = ProviderScope.containerOf(
          tester.element(find.byType(FoodPage)),
        );
        await tester.tap(find.text('Porridge with skyr'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(DayMeals.deleteMeal));
        await _beat(tester);
        await tester.pump(after);
        await tester.pumpAndSettle();
        expect(
          container.read(rejectedWritesProvider).single.what,
          'Not deleted: a meal on Dec 9, 08:10',
        );
        expect(find.text('Undo'), findsNothing);
      });
    });
  }

  testWidgets('a meal opened from the chat is open, on the day it is by now', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(foodNow), () async {
      await _pump(
        tester,
        FoodPage(day: addDays(foodToday, -3), meal: breakfast.id),
        log: <LoggedMeal>[lunch, breakfast],
      );
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('150 g Skyr, plain'), findsOneWidget);
    });
  });

  testWidgets('an empty day leads to the coach, ready to type', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(foodNow), () async {
      await _pump(
        tester,
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => FoodPage.open(context),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(FoodPage)),
      );
      await tester.tap(find.text(FoodPage.tellCoach));
      await tester.pumpAndSettle();
      expect(find.byType(FoodPage), findsNothing);
      expect(find.text('coach place'), findsOneWidget);
      expect(container.read(coachDraftProvider), isNotNull);
    });
  });

  testWidgets('a food corrected changes the food and no meal', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(foodNow), () async {
      final FakeMealStore meals = FakeMealStore();
      final FakeIntakeStore saved = FakeIntakeStore(CoachState(foods: foods));
      await _pump(
        tester,
        FoodFiguresPage(food: skyr),
        log: <LoggedMeal>[breakfast],
        state: saved.state,
        store: meals,
        foodStore: saved,
      );
      final Finder energy = find.byType(TextField).first;
      await tester.enterText(energy, '264');
      await tester.tap(find.text(FoodFiguresPage.save));
      await _beat(tester);
      expect(saved.writes, 0, reason: '264 kcal does not fit the rest');

      await tester.enterText(energy, '65');
      await tester.tap(find.text(FoodFiguresPage.save));
      await _beat(tester);
      final Food now = foodNamed(saved.state.foods, skyr.name)!;
      expect(now.per100[Nutrient.kcal], 65);
      expect(now.per100[Nutrient.calciumMg], 150);
      expect(now.serving, 150);
      expect(meals.writes, isEmpty);
      await tester.pumpAndSettle();
    });
  });
}
