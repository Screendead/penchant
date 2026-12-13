// Renders Settings > Food > Children, a child's page, and the week's meals
// and a meal with a child's portion, to PNGs on invented data: 390x844 light
// and dark, and 320x568 at the largest text, at full height where they
// scroll. Skipped unless a directory is given:
//   flutter test test/children_render_test.dart --dart-define=RENDER_DIR=docs/pitch/round-29/children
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
import 'package:tracker/train/kitchen/child_food.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/children_pages.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'kitchen_fixtures.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A 13-month-old with a delayed cow's milk allergy on an oat drink, as a
// parent would record them; invented.
final LoggedDependent _child = LoggedDependent(
  Dependent(
    name: 'Robin',
    born: DateTime(2025, 11, 2),
    at: kitchenNow,
    allergies: const <ChildAllergyEntry>[
      ChildAllergyEntry(name: 'milk', kind: AllergyKind.nonIge),
    ],
    mayContain: MayContain.ask,
    soya: true,
    bakedMilk: false,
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
    checked: const <String>['Dairy-free oat bread'],
  ),
  id: 'child1',
  createdAt: kitchenToday,
);

// The fixtures' week with the child on every meal at a quarter serving, and
// a snack only they eat each day.
List<LoggedMealPlan> _withChild() => <LoggedMealPlan>[
  for (final LoggedMealPlan p in kitchenPlans(next: false))
    LoggedMealPlan(_childPlan(p.plan), id: p.id, createdAt: p.createdAt),
];

// The child eats only what their own checks pass, as the coach's plan
// would hold it.
MealPlan _childPlan(MealPlan plan) {
  final ChildCheck check = _child.entry.check('c1', kitchenNow);
  bool passes(PlannedMeal m) => <String>[
    m.name,
    for (final Ingredient i
        in plan.cookedOf(m)?.ingredients ?? const <Ingredient>[])
      i.name,
  ].every((String n) => childFoodRefusal(n, check) == null);
  final Map<String, Object?> json = plan.toJson();
  for (final (int d, Object? day) in (json['days']! as List<Object?>).indexed) {
    final List<Object?> meals =
        (day! as Map<String, Object?>)['meals']! as List<Object?>;
    for (final (int k, Object? m) in meals.indexed) {
      if (passes(plan.days[d].meals[k])) {
        (m! as Map<String, Object?>)['children'] = <String, Object?>{
          'child1': 0.25,
        };
      }
    }
    meals.add(<String, Object?>{
      'slot': 'snack',
      'time': '15:00',
      'name': 'Banana and oat fingers',
      'servings': 1,
      'per': <String, Object?>{
        'kcal': 110,
        'proteinG': 2,
        'carbG': 22,
        'fatG': 1,
        'fibreG': 2,
      },
      'minutes': 5,
      'ingredients': <Object?>[
        <String, Object?>{'name': 'Banana', 'amount': 1, 'unit': 'item'},
        <String, Object?>{'name': 'Porridge oats', 'amount': 20, 'unit': 'g'},
      ],
      'steps': <String>[
        'Mash the banana.',
        'Stir in the oats.',
        'Bake 12 min at 180 C, cut into fingers.',
      ],
      'children': <String, Object?>{'child1': 1},
      'childOnly': true,
    });
    meals.sort(
      (Object? a, Object? b) =>
          ((a! as Map<String, Object?>)['time'] as String? ?? '').compareTo(
            (b! as Map<String, Object?>)['time'] as String? ?? '',
          ),
    );
  }
  return MealPlan.fromJson(json)!;
}

MealPlan get _thisWeek => _withChild().first.plan;

List<Override> _overrides() => <Override>[
  userProvider.overrideWith((ref) => Stream<FakeUser>.value(FakeUser('u'))),
  todayProvider.overrideWith(() => FixedToday(kitchenToday)),
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  sealerProvider.overrideWithValue(FakeSealer()),
  trainingProfileProvider.overrideWithValue(
    AsyncData<TrainingProfile?>(
      TrainingProfile(
        weekSetAt: kitchenToday,
        startedOn: kitchenToday,
        birthYear: 1993,
      ),
    ),
  ),
  bodyKgProvider.overrideWithValue(66),
  coachStateProvider.overrideWithValue(AsyncData<CoachState?>(kitchenCoach())),
  mealPlansProvider.overrideWithValue(
    AsyncData<List<LoggedMealPlan>>(_withChild()),
  ),
  kitchenItemsProvider.overrideWithValue(
    AsyncData<List<LoggedKitchenItem>>(kitchenItems()),
  ),
  dependentsProvider.overrideWithValue(
    AsyncData<List<LoggedDependent>>(<LoggedDependent>[_child]),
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

final Map<String, _Scene> _scenes = <String, _Scene>{
  'children': _Scene(() => const ChildrenPage()),
  'child': _Scene(() => ChildEditPage(child: _child)),
  'meals': _Scene(() => const MealsPage()),
  'meal-sheet': _Scene(
    () => _SheetGround(
      MealSheet(
        plan: _thisWeek,
        day: _thisWeek.dayOf(kitchenPlanDay(2))!,
        meal: _thisWeek.dayOf(kitchenPlanDay(2))!.meals[1],
      ),
    ),
  ),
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
      testWidgets('children, ${scene.key}, $look', (WidgetTester tester) async {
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
