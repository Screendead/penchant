// Renders the Food place's empty tabs (a day with nothing logged, no meal
// plan, an empty kitchen, no shops) with their drawings, a sheet of every
// drawing in both styles, and the kitchen's drawing drawing on at 30 fps.
// 390x844 in light and dark, at twice the text size, and 320x568 at the
// largest. The coach's empty view renders in train_coach_render_test.dart.
// Skipped unless a directory is given:
//   flutter test test/empty_states_render_test.dart --dart-define=RENDER_DIR=<dir>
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
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/skins/themes/lava.dart';
import 'package:tracker/design/skins/themes/neon.dart';
import 'package:tracker/design/skins/themes/terminal.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/food/spend/food_spend_store.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/model.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A Monday morning in a new household: nothing in any of the Food tabs.
final DateTime _now = DateTime(2026, 12, 14, 8, 10);
final DateTime _today = DateTime(2026, 12, 14);

final List<Override> _overrides = <Override>[
  userProvider.overrideWith((ref) => Stream<FakeUser>.value(FakeUser('u'))),
  todayProvider.overrideWith(() => FixedToday(_today)),
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  sealerProvider.overrideWithValue(FakeSealer()),
  trainingProfileProvider.overrideWithValue(
    const AsyncData<TrainingProfile?>(null),
  ),
  coachStateProvider.overrideWithValue(const AsyncData<CoachState?>(null)),
  foodLogProvider.overrideWithValue(
    const AsyncData<List<LoggedMeal>>(<LoggedMeal>[]),
  ),
  savedFoodsProvider.overrideWithValue(const AsyncData<List<Food>>(<Food>[])),
  foodSpendProvider.overrideWithValue(
    const AsyncData<List<LoggedFoodSpend>>(<LoggedFoodSpend>[]),
  ),
  weeklyFoodBudgetProvider.overrideWithValue(null),
  mealPlansProvider.overrideWithValue(
    const AsyncData<List<LoggedMealPlan>>(<LoggedMealPlan>[]),
  ),
  kitchenItemsProvider.overrideWithValue(
    const AsyncData<List<LoggedKitchenItem>>(<LoggedKitchenItem>[]),
  ),
];

final Map<String, FoodTab> _tabs = <String, FoodTab>{
  'food-day': FoodTab.day,
  'meals': FoodTab.meals,
  'kitchen': FoodTab.kitchen,
  'spend': FoodTab.spend,
};

const List<(String, Size, Brightness, double)> _looks =
    <(String, Size, Brightness, double)>[
      ('light', Size(390, 844), Brightness.light, 1),
      ('dark', Size(390, 844), Brightness.dark, 1),
      ('large', Size(390, 844), Brightness.light, 2),
      ('320-largest', Size(320, 568), Brightness.light, 3.1),
    ];

// Every drawing in both styles, side by side, as the choice between them.
class _Sheet extends StatelessWidget {
  const _Sheet();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    Widget head(String text) => Expanded(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TrainTypeScale.eyebrow.copyWith(color: dial.muted),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: DialSpace.gutter),
          child: Column(
            children: <Widget>[
              const SizedBox(height: DialSpace.m),
              Row(children: <Widget>[head('QUIET INK'), head('SOFT WASH')]),
              for (final InkArt art in InkArt.values)
                Expanded(
                  child: Row(
                    children: <Widget>[
                      for (final InkArtStyle style in InkArtStyle.values)
                        Expanded(
                          child: Center(
                            child: InkArtView(
                              art,
                              style: style,
                              size: 112,
                              wash: art == InkArt.talk
                                  ? train.accent.wash
                                  : train.sun.wash,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              Text(
                'Food, meals, kitchen, spend, coach',
                style: DialTypeScale.bodyS.copyWith(color: scheme.onSurface),
              ),
              const SizedBox(height: DialSpace.s),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _pose(
  WidgetTester tester,
  Size size,
  Brightness brightness,
  double scale,
) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  InkArtView.forgetDrawn();
}

Widget _app(
  GlobalKey frame,
  Widget home, [
  PenchantTheme theme = PenchantTheme.paper,
]) => ProviderScope(
  overrides: _overrides,
  child: RepaintBoundary(
    key: frame,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light, theme),
      darkTheme: appTheme(Brightness.dark, theme),
      builder: (BuildContext context, Widget? child) => SkinHost(child: child!),
      home: home,
    ),
  ),
);

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  final File file = File('$_dir/$name.png');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(png!.buffer.asUint8List());
});

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, FoodTab> tab in _tabs.entries) {
    for (final (String look, Size size, Brightness brightness, double scale)
        in _looks) {
      testWidgets('empty states, ${tab.key}, $look', (
        WidgetTester tester,
      ) async {
        await withClock(Clock.fixed(_now), () async {
          await _pose(tester, size, brightness, scale);
          final GlobalKey frame = GlobalKey();
          await tester.pumpWidget(_app(frame, FoodPage(tab: tab.value)));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          await _shoot(tester, frame, '${tab.key}-$look');
          // At large text the empty state runs below the fold.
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
            expect(tester.takeException(), isNull);
            await _shoot(tester, frame, '${tab.key}-$look-full');
          }
          await tester.pumpWidget(const SizedBox.shrink());
          debugDefaultTargetPlatformOverride = null;
        });
      }, skip: _dir.isEmpty);
    }
  }

  // The skinned themes offer only dark.
  for (final PenchantTheme theme in <PenchantTheme>[
    terminalTheme,
    lavaTheme,
    neonTheme,
  ]) {
    for (final MapEntry<String, FoodTab> tab in _tabs.entries) {
      testWidgets('empty states, ${tab.key}, ${theme.id}', (
        WidgetTester tester,
      ) async {
        await withClock(Clock.fixed(_now), () async {
          await _pose(tester, const Size(390, 844), Brightness.dark, 1);
          final GlobalKey frame = GlobalKey();
          await tester.pumpWidget(_app(frame, FoodPage(tab: tab.value), theme));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          await _shoot(tester, frame, '${tab.key}-${theme.id}');
          await tester.pumpWidget(const SizedBox.shrink());
          debugDefaultTargetPlatformOverride = null;
        });
      }, skip: _dir.isEmpty);
    }
  }

  for (final (String look, Brightness brightness) in <(String, Brightness)>[
    ('light', Brightness.light),
    ('dark', Brightness.dark),
  ]) {
    testWidgets('empty states, sheet, $look', (WidgetTester tester) async {
      await _pose(tester, const Size(390, 844), brightness, 1);
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(_app(frame, const _Sheet()));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await _shoot(tester, frame, 'sheet-$look');
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }, skip: _dir.isEmpty);
  }

  // The kitchen tab opening for the first time, a frame every 1/30 s from
  // the first until a beat after the drawing is complete.
  testWidgets('empty states, kitchen drawing on, frames', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(_now), () async {
      await _pose(tester, const Size(390, 844), Brightness.light, 1);
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(
        _app(frame, const FoodPage(tab: FoodTab.kitchen)),
      );
      const Duration step = Duration(microseconds: 1000000 ~/ 30);
      final int frames =
          DialMotion.daySweep.inMicroseconds ~/ step.inMicroseconds + 10;
      for (int i = 0; i < frames; i++) {
        await _shoot(
          tester,
          frame,
          'frames-kitchen/${i.toString().padLeft(3, '0')}',
        );
        await tester.pump(step);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    });
  }, skip: _dir.isEmpty);
}
