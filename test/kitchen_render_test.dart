// Renders the week's meals, a meal opened, the kitchen and its editor, the
// shopping list and the Food page's way in to PNGs on invented data, 390x844
// in light and dark, and at full height where they scroll. Skipped unless a
// directory is given:
//   flutter test test/kitchen_render_test.dart --dart-define=RENDER_DIR=<dir>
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
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/kitchen/ui/shopping_page.dart';
import 'package:tracker/train/model.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'render_theme.dart';
import 'insights_harness.dart' show FixedToday;
import 'kitchen_fixtures.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// Wednesday afternoon: lunch eaten, dinner to come.
List<Override> _overrides({
  List<LoggedMealPlan>? plans,
  List<LoggedKitchenItem>? kitchen,
}) => <Override>[
  userProvider.overrideWith((ref) => Stream<FakeUser>.value(FakeUser('u'))),
  todayProvider.overrideWith(() => FixedToday(kitchenToday)),
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  sealerProvider.overrideWithValue(FakeSealer()),
  trainingProfileProvider.overrideWithValue(
    AsyncData<TrainingProfile?>(
      TrainingProfile(
        weekSetAt: kitchenToday,
        startedOn: kitchenToday,
        birthYear: 1988,
      ),
    ),
  ),
  bodyKgProvider.overrideWithValue(80),
  coachStateProvider.overrideWithValue(AsyncData<CoachState?>(kitchenCoach())),
  mealPlansProvider.overrideWithValue(
    AsyncData<List<LoggedMealPlan>>(plans ?? kitchenPlans()),
  ),
  kitchenItemsProvider.overrideWithValue(
    AsyncData<List<LoggedKitchenItem>>(kitchen ?? kitchenItems()),
  ),
];

class _Scene {
  const _Scene(this.build, {this.overrides, this.act, this.textScale = 1});

  final Widget Function() build;
  final List<Override> Function()? overrides;
  final Future<void> Function(WidgetTester tester)? act;
  final double textScale;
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

MealPlan get _thisWeek => kitchenPlans().first.plan;

final Map<String, _Scene> _scenes = <String, _Scene>{
  'meals': _Scene(() => const MealsPage()),
  'meals-next': _Scene(
    () => const MealsPage(),
    act: (WidgetTester t) async {
      await t.tap(find.text(PlanWeek.nextWeek.label));
      await t.pump(const Duration(seconds: 1));
    },
  ),
  'meals-empty': _Scene(
    () => const MealsPage(),
    overrides: () => _overrides(plans: const <LoggedMealPlan>[]),
  ),
  'meal-sheet': _Scene(
    () => _SheetGround(
      MealSheet(
        plan: _thisWeek,
        day: _thisWeek.dayOf(kitchenPlanDay(0))!,
        meal: _thisWeek.dayOf(kitchenPlanDay(0))!.meals[2],
      ),
    ),
  ),
  'meal-sheet-large': _Scene(
    () => _SheetGround(
      MealSheet(
        plan: _thisWeek,
        day: _thisWeek.dayOf(kitchenPlanDay(0))!,
        meal: _thisWeek.dayOf(kitchenPlanDay(0))!.meals[2],
      ),
    ),
    textScale: 2,
  ),
  'meal-sheet-leftover': _Scene(
    () => _SheetGround(
      MealSheet(
        plan: _thisWeek,
        day: _thisWeek.dayOf(kitchenToday)!,
        meal: _thisWeek.dayOf(kitchenToday)!.meals[2],
      ),
    ),
  ),
  'kitchen': _Scene(() => const KitchenPage()),
  'kitchen-empty': _Scene(
    () => const KitchenPage(),
    overrides: () => _overrides(kitchen: const <LoggedKitchenItem>[]),
  ),
  'kitchen-edit': _Scene(
    () => _SheetGround(KitchenItemSheet(item: kitchenItems()[3])),
  ),
  'shopping': _Scene(() => const ShoppingPage()),
  'shopping-next': _Scene(
    () => const ShoppingPage(),
    act: (WidgetTester t) async {
      await t.tap(find.text(PlanWeek.nextWeek.label));
      await t.pump(const Duration(seconds: 1));
    },
  ),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness) in <(String, Brightness)>[
      ('light', Brightness.light),
      ('dark', Brightness.dark),
    ]) {
      testWidgets('kitchen, ${scene.key}, $look', (WidgetTester tester) async {
        await withClock(Clock.fixed(kitchenNow), () async {
          const Size size = Size(390, 844);
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          tester.view.devicePixelRatio = 2;
          tester.view.physicalSize = size * 2;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          tester.platformDispatcher.textScaleFactorTestValue =
              scene.value.textScale;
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
              overrides: scene.value.overrides?.call() ?? _overrides(),
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light, renderTheme),
                  darkTheme: appTheme(Brightness.dark, renderTheme),
                  builder: renderSkinned,
                  home: scene.value.build(),
                ),
              ),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(seconds: 1));
          await scene.value.act?.call(tester);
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
