// Renders Settings > Food's buying and budget rows and pages, and the week's
// meals, a meal and the shopping list with the coach's price estimates, to
// PNGs on invented data: 390x844 light and dark, and 320x568 at the largest
// text, at full height where they scroll. Skipped unless a directory is given:
//   flutter test test/food_budget_render_test.dart --dart-define=RENDER_DIR=docs/pitch/round-29/budget
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/food_budget_provider.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/kitchen/ui/shopping_page.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/food_pages.dart';
import 'package:tracker/widgets/settings_card.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'kitchen_fixtures.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// Wednesday afternoon: lunch eaten, dinner to come.
List<Override> _overrides() => <Override>[
  userProvider.overrideWith((ref) => Stream<FakeUser>.value(FakeUser('u'))),
  todayProvider.overrideWith(() => FixedToday(kitchenToday)),
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  sealerProvider.overrideWithValue(FakeSealer()),
  householdProvider.overrideWithValue(
    const AsyncData<HouseholdState>(NoHousehold()),
  ),
  trainingProfileProvider.overrideWithValue(
    AsyncData<TrainingProfile?>(
      TrainingProfile(
        weekSetAt: kitchenToday,
        startedOn: kitchenToday,
        birthYear: 1988,
        buying: BuyingLevel.few,
        foodBudget: const FoodBudget(amount: 40, currency: 'GBP'),
      ),
    ),
  ),
  bodyKgProvider.overrideWithValue(80),
  coachStateProvider.overrideWithValue(AsyncData<CoachState?>(kitchenCoach())),
  mealPlansProvider.overrideWithValue(
    AsyncData<List<LoggedMealPlan>>(_priced()),
  ),
  kitchenItemsProvider.overrideWithValue(
    AsyncData<List<LoggedKitchenItem>>(kitchenItems()),
  ),
];

class _Scene {
  const _Scene(this.build);

  final Widget Function() build;
}

class _SheetGround extends StatelessWidget {
  const _SheetGround(this.sheet);

  final Widget sheet;

  @override
  Widget build(BuildContext context) => Material(
    color: DialColors.of(context).scrim,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(DialRadius.sheet),
          ),
        ),
        child: sheet,
      ),
    ),
  );
}

// Usual UK supermarket prices for what the fixtures' plan buys, invented.
const List<(String, double)> _prices = <(String, double)>[
  ('Cannellini beans', 1.6),
  ('Cherry tomatoes', 2.2),
  ('Egg noodles', 1.1),
  ('Firm tofu', 2.5),
  ('Greek yoghurt', 3.5),
  ('Lemon', 0.45),
  ('New potatoes', 1.3),
  ('Red onion', 0.9),
  ('Sourdough', 2.4),
  ('Stir-fry vegetables', 1.75),
  ('Tenderstem broccoli', 2.0),
  ('Tuna', 3.8),
];

// The fixtures' plan with the coach's estimates: a price for each thing
// bought, whole packs, in GBP.
List<LoggedMealPlan> _priced() => <LoggedMealPlan>[
  for (final LoggedMealPlan p in kitchenPlans(next: false))
    LoggedMealPlan(
      MealPlan.read(<String, Object?>{
        ...p.plan.toJson(),
        'prices': <Object?>[
          for (final (String name, double price) in _prices)
            <String, Object?>{'name': name, 'price': price},
        ],
      }, p.plan.at)!.inCurrency('GBP'),
      id: p.id,
      createdAt: p.createdAt,
    ),
];

MealPlan get _thisWeek => _priced().first.plan;

class _Rows extends ConsumerWidget {
  const _Rows();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingProfile p = ref.watch(trainingProfileProvider).value!;
    return CardPage(
      title: 'Settings',
      children: <Widget>[
        const CardSectionLabel('Food'),
        DialCard(
          top: 0,
          children: foodBudgetRows(
            context,
            ref,
            FoodSettings(buying: p.buying, budget: p.foodBudget),
          ),
        ),
      ],
    );
  }
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'settings-food': _Scene(() => const _Rows()),
  'buying': _Scene(() => const FoodBuyingPage()),
  'budget': _Scene(() => const FoodBudgetPage()),
  'meals': _Scene(() => const MealsPage()),
  'meal-sheet': _Scene(
    () => _SheetGround(
      MealSheet(
        plan: _thisWeek,
        day: _thisWeek.dayOf(kitchenPlanDay(4))!,
        meal: _thisWeek.dayOf(kitchenPlanDay(4))!.meals[2],
      ),
    ),
  ),
  'shopping': _Scene(() => const ShoppingPage()),
};

const List<(String, Size, Brightness, double)> _looks =
    <(String, Size, Brightness, double)>[
      ('light', Size(390, 844), Brightness.light, 1),
      ('dark', Size(390, 844), Brightness.dark, 1),
      ('320-largest', Size(320, 568), Brightness.light, 3.1),
    ];

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Size size, Brightness brightness, double scale)
        in _looks) {
      testWidgets('food budget, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        await withClock(Clock.fixed(kitchenNow), () async {
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          tester.view.devicePixelRatio = 2;
          tester.view.physicalSize = size * 2;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final GlobalKey frame = GlobalKey();

          Future<void> shoot(String name) => tester.runAsync(() async {
            final ui.Image image =
                await (frame.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final ByteData? png = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final File file = File('$_dir/$name.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(png!.buffer.asUint8List());
          });

          await tester.pumpWidget(
            ProviderScope(
              overrides: _overrides(),
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light),
                  darkTheme: appTheme(Brightness.dark),
                  home: scene.value.build(),
                ),
              ),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          await shoot('${scene.key}-$look');
          final Iterable<ScrollableState> scrolls = tester
              .stateList<ScrollableState>(find.byType(Scrollable))
              .where(
                (ScrollableState s) =>
                    s.position.axis == Axis.vertical &&
                    s.position.maxScrollExtent > 0,
              );
          if (scrolls.isNotEmpty) {
            final double extra = scrolls.first.position.maxScrollExtent;
            tester.view.physicalSize =
                Size(size.width, size.height + extra) * 2;
            await tester.pump(const Duration(seconds: 1));
            await shoot('${scene.key}-$look-full');
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          debugDefaultTargetPlatformOverride = null;
        });
      }, skip: _dir.isEmpty);
    }
  }
}
