// Renders Log a shop (empty and after a receipt is read) and the Food page's
// Spend tab (with and without a budget) to PNGs on invented data: 390x844 in
// light and dark, and 320x568 at the largest text. Skipped unless a directory
// is given:
//   flutter test test/food_spend_render_test.dart --dart-define=RENDER_DIR=<dir>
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
import 'package:tracker/label/label_source.dart';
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
import 'package:tracker/train/food/spend/shop_sheet.dart';
import 'package:tracker/train/food/ui/food_list.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/food/ui/food_sheet_view.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/model.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'render_theme.dart';
import 'insights_harness.dart' show FixedToday;
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A Wednesday evening.
final DateTime _now = DateTime(2026, 12, 9, 18, 40);
final DateTime _today = DateTime(2026, 12, 9);

LoggedFoodSpend _shop(
  String id,
  DateTime at,
  double total, {
  String? shop,
  SpendVia via = SpendVia.typed,
}) => LoggedFoodSpend(
  FoodSpend(at: at, total: total, currency: 'GBP', shop: shop, via: via),
  id: id,
  createdAt: at,
);

final List<LoggedFoodSpend> _shops = spendNewestFirst(<LoggedFoodSpend>[
  _shop(
    'a',
    DateTime(2026, 12, 8, 18),
    41.62,
    shop: 'Tesco',
    via: SpendVia.receipt,
  ),
  _shop('b', DateTime(2026, 12, 9, 12), 6.85, shop: 'Co-op'),
  _shop(
    'c',
    DateTime(2026, 12, 1, 19),
    58.3,
    shop: 'Tesco',
    via: SpendVia.receipt,
  ),
  _shop('d', DateTime(2026, 12, 5, 10), 12.4, shop: 'Market'),
  _shop('e', DateTime(2026, 11, 24, 18), 63.1, shop: 'Sainsbury’s'),
  _shop('f', DateTime(2026, 11, 17, 18), 49.75, shop: 'Tesco'),
  _shop('g', DateTime(2026, 11, 12, 18), 71.2, shop: 'Tesco'),
]);

class _Receipt implements LabelSource {
  @override
  Future<LabelScan> scan(LabelPhoto from) async => (
    status: LabelScanStatus.read,
    lines: <String>[
      'TESCO',
      'SUBTOTAL £42.27',
      'Savings -0.65',
      'TOTAL',
      '£41.62',
      'CARD 41.62',
    ],
  );
}

List<Override> _overrides({double? budget}) => <Override>[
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
  foodSpendProvider.overrideWithValue(AsyncData<List<LoggedFoodSpend>>(_shops)),
  labelSourceProvider.overrideWithValue(_Receipt()),
  weeklyFoodBudgetProvider.overrideWithValue(budget),
];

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
        child: SingleChildScrollView(child: sheet),
      ),
    ),
  );
}

class _Scene {
  const _Scene(this.build, {this.budget, this.act});

  final Widget Function() build;
  final double? budget;
  final Future<void> Function(WidgetTester tester)? act;
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'shop-sheet': _Scene(() => const _SheetGround(ShopSheet())),
  'shop-sheet-receipt': _Scene(
    () => const _SheetGround(ShopSheet()),
    act: (WidgetTester t) async {
      await t.tap(find.byKey(const ValueKey<String>('shop-receipt-library')));
      await t.pump(const Duration(seconds: 1));
      await t.enterText(
        find.byKey(const ValueKey<String>('shop-name')),
        'Tesco',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump(const Duration(seconds: 1));
    },
  ),
  'food-sheet': _Scene(
    () => _SheetGround(
      FoodSheetView(
        foods: const <FoodChoice>[],
        onPhoto: () {},
        onSay: () {},
        onShop: () {},
      ),
    ),
  ),
  'spend': _Scene(() => const FoodPage(tab: FoodTab.spend), budget: 60),
  'spend-no-budget': _Scene(() => const FoodPage(tab: FoodTab.spend)),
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
      testWidgets('food spend, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        await withClock(Clock.fixed(_now), () async {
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
              overrides: _overrides(budget: scene.value.budget),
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
