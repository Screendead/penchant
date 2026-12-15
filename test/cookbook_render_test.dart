// Renders the cookbook, a recipe of it, the empty book and the week's meals
// and the kitchen with the ways in to PNGs on invented data, 390x844 in light, dark and at
// twice the text size, and at full height where they scroll, in the theme
// THEME names (Paper by default) under main.dart's SkinHost. Skipped unless
// a directory is given:
//   flutter test test/cookbook_render_test.dart --dart-define=RENDER_DIR=<dir> [--dart-define=THEME=lava]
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
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/kitchen/cookbook.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/ui/cookbook_page.dart';
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/model.dart';

import 'cookbook_fixtures.dart';
import 'fake_sealer.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'kitchen_fixtures.dart' show kitchenCoach, kitchenItems;
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
final PenchantTheme _theme = PenchantTheme.byId(
  const String.fromEnvironment('THEME'),
);

List<Override> _overrides({List<LoggedMealPlan>? plans}) => <Override>[
  savedThemeProvider.overrideWithValue(_theme),
  userProvider.overrideWith(
    (ref) => Stream<FakeUser>.value(FakeUser(cookbookSelf)),
  ),
  todayProvider.overrideWith(() => FixedToday(cookbookToday)),
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  sealerProvider.overrideWithValue(FakeSealer()),
  trainingProfileProvider.overrideWithValue(
    AsyncData<TrainingProfile?>(
      TrainingProfile(
        weekSetAt: cookbookToday,
        startedOn: cookbookToday,
        birthYear: 1988,
      ),
    ),
  ),
  bodyKgProvider.overrideWithValue(80),
  coachStateProvider.overrideWithValue(AsyncData<CoachState?>(kitchenCoach())),
  cookbookPlansProvider.overrideWithValue(
    AsyncData<List<LoggedMealPlan>>(plans ?? cookbookPlans()),
  ),
  mealPlansProvider.overrideWithValue(
    AsyncData<List<LoggedMealPlan>>(plans ?? cookbookPlans()),
  ),
  kitchenItemsProvider.overrideWithValue(
    AsyncData<List<LoggedKitchenItem>>(kitchenItems()),
  ),
];

class _Scene {
  const _Scene(this.build, {this.overrides});

  final Widget Function() build;
  final List<Override> Function()? overrides;
}

CookbookRecipe _recipe(String name) => cookbook(
  cookbookPlans(),
  cookbookToday,
).singleWhere((CookbookRecipe r) => r.name == name);

final Map<String, _Scene> _scenes = <String, _Scene>{
  'cookbook': _Scene(() => const CookbookPage()),
  'cookbook-empty': _Scene(
    () => const CookbookPage(),
    overrides: () => _overrides(plans: const <LoggedMealPlan>[]),
  ),
  'recipe': _Scene(
    () => CookbookRecipePage(recipe: _recipe('Chicken and chickpea traybake')),
  ),
  'recipe-planned': _Scene(
    () => CookbookRecipePage(recipe: _recipe('Tofu and vegetable stir-fry')),
  ),
  'meals': _Scene(() => const MealsPage()),
  'kitchen': _Scene(() => const KitchenPage()),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness, double scale)
        in <(String, Brightness, double)>[
          ('light', Brightness.light, 1),
          ('dark', Brightness.dark, 1),
          ('large', Brightness.light, 2),
        ]) {
      testWidgets('cookbook, ${scene.key}, $look', (WidgetTester tester) async {
        await withClock(Clock.fixed(cookbookNow), () async {
          const Size size = Size(390, 844);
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
              overrides: scene.value.overrides?.call() ?? _overrides(),
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light, _theme),
                  darkTheme: appTheme(Brightness.dark, _theme),
                  builder: (BuildContext context, Widget? child) =>
                      SkinHost(child: child!),
                  home: scene.value.build(),
                ),
              ),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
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
