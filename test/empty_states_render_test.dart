// Renders the Food place's empty tabs (a day with nothing logged, no meal
// plan, an empty kitchen, no shops, no saved foods) with their drawings, every
// other empty screen under Paper, Lava and at the largest text on 320x568, a
// contact sheet of every drawing, and the kitchen's drawing drawing on at
// 30 fps. 390x844 in light and dark, at twice the text size, and 320x568 at
// the largest. The coach's empty view renders in train_coach_render_test.dart.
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
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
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

import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/ui/household_page.dart';
import 'package:tracker/insights_page.dart';
import 'package:tracker/manage_data.dart';
import 'package:tracker/notes/note_meaning.dart';
import 'package:tracker/notes/note_search_page.dart';
import 'package:tracker/notes/tag_tidy.dart';
import 'package:tracker/notes/tag_tidy_page.dart';
import 'package:tracker/providers/day_note_provider.dart';
import 'package:tracker/providers/deleted_habit_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/body/weight_page.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/food/ui/food_list.dart';
import 'package:tracker/train/food/ui/food_sheet_view.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/ui/shopping_page.dart';
import 'package:tracker/train/photos/album_provider.dart';
import 'package:tracker/train/photos/body_photos_page.dart';
import 'package:tracker/train/progress/progress_place.dart';
import 'package:tracker/train/rewards/rewards_page.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/settings/children_pages.dart';
import 'package:tracker/vice_activity_history_page.dart';
import 'package:tracker/widgets/not_yet_box.dart';
import 'package:tracker/widgets/settings_card.dart';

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
  'foods': FoodTab.foods,
};

final TrainShell _shell = TrainShell(onPlace: (_) {}, onSettings: () {});
final Vice _coffee = fakeVice('coffee');

// The other empty screens, each with what makes it empty over the Food
// place's overrides.
final Map<String, (Widget Function(), List<Override>)>
_screens = <String, (Widget Function(), List<Override>)>{
  'shopping': (() => const ShoppingPage(), _overrides),
  'food-sheet': (
    () => const Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: FoodSheetView(foods: <FoodChoice>[]),
        ),
      ),
    ),
    _overrides,
  ),
  'children': (
    () => const ChildrenPage(),
    <Override>[
      ..._overrides,
      dependentsProvider.overrideWithValue(
        const AsyncData<List<LoggedDependent>>(<LoggedDependent>[]),
      ),
    ],
  ),
  'weight': (
    () => WeightPage(today: _today),
    <Override>[
      ..._overrides,
      weighInsProvider.overrideWithValue(
        const AsyncData<List<LoggedWeighIn>>(<LoggedWeighIn>[]),
      ),
      bodyHealthProvider.overrideWith((ref) async => BodyHealth.none),
    ],
  ),
  'body-photos': (
    () => BodyPhotosPage(today: _today),
    <Override>[
      ..._overrides,
      bodyPhotosProvider.overrideWith((ref) => <AlbumPhoto>[]),
    ],
  ),
  'rewards': (
    () => RewardsPage(today: _today),
    <Override>[
      ..._overrides,
      rewardsViewProvider.overrideWithValue(
        const AsyncData<RewardsView?>(null),
      ),
    ],
  ),
  'progress': (
    () => Scaffold(body: ProgressPlace(shell: _shell)),
    <Override>[
      ..._overrides,
      everySessionLogProvider.overrideWithValue(
        const AsyncData<List<SessionLog>>(<SessionLog>[]),
      ),
      rewardsViewProvider.overrideWithValue(
        const AsyncData<RewardsView?>(null),
      ),
      rewardsInputsProvider.overrideWithValue(
        const AsyncData<RewardsInputs?>(null),
      ),
    ],
  ),
  'household': (
    () => const HouseholdPage(),
    <Override>[
      ..._overrides,
      householdProvider.overrideWithValue(
        const AsyncData<HouseholdState>(NoHousehold()),
      ),
    ],
  ),
  'habits': (
    () => const ManageData(),
    <Override>[
      ..._overrides,
      viceListProvider.overrideWithValue(const AsyncData<List<Vice>>(<Vice>[])),
      deletedHabitCountProvider.overrideWithValue(null),
    ],
  ),
  'habit-history': (
    () => ViceActivityHistoryPage(viceID: _coffee.id),
    <Override>[
      ..._overrides,
      viceListProvider.overrideWithValue(
        AsyncData<List<Vice>>(<Vice>[_coffee]),
      ),
      viceActivityHistoryProvider.overrideWith(
        (ref, ViceActivityHistoryQuery q) =>
            const AsyncData<List<ViceActivity>>(<ViceActivity>[]),
      ),
      viceActivityGraphProvider.overrideWith(
        (ref, ViceActivityGraphQuery q) =>
            const AsyncData<List<ViceActivity>>(<ViceActivity>[]),
      ),
    ],
  ),
  'note-search': (
    () => const NoteSearchPage(),
    <Override>[
      ..._overrides,
      viceListProvider.overrideWithValue(const AsyncData<List<Vice>>(<Vice>[])),
      viceActivityRangeProvider.overrideWith(
        (ref, ActivityRange range) =>
            const AsyncData<List<ViceActivity>>(<ViceActivity>[]),
      ),
      allDayNotesProvider.overrideWithValue(
        const AsyncData<List<DayNote>>(<DayNote>[]),
      ),
      meaningAvailableProvider.overrideWith((ref) async => false),
    ],
  ),
  'tag-tidy': (
    () => const TagTidyPage(),
    <Override>[
      ..._overrides,
      tagTidierProvider.overrideWithValue(_Tidier()),
      viceActivityRangeProvider.overrideWith(
        (ref, ActivityRange range) =>
            const AsyncData<List<ViceActivity>>(<ViceActivity>[]),
      ),
      allDayNotesProvider.overrideWithValue(
        const AsyncData<List<DayNote>>(<DayNote>[]),
      ),
    ],
  ),
  // What it costs with no finding yet, as Insights draws its box.
  'insights': (
    () => CardPage(
      title: InsightsPage.title,
      children: <Widget>[
        const CardSectionLabel(InsightsPage.costsHeading),
        Builder(
          builder: (BuildContext context) => NotYetBox(
            InsightsPage.earlyTitle,
            body: InsightsPage.earlyBody(9, 14),
            progress: 9 / 14,
            art: InkArt.chart,
            wash: TrainColors.of(context).tide.wash,
          ),
        ),
      ],
    ),
    _overrides,
  ),
};

class _Tidier implements TagTidier {
  @override
  Future<List<TidySuggestion>> tidy(List<String> labels) async =>
      <TidySuggestion>[];
}

const List<(String, Size, Brightness, double)> _screenLooks =
    <(String, Size, Brightness, double)>[
      ('paper', Size(390, 844), Brightness.light, 1),
      ('lava', Size(390, 844), Brightness.dark, 1),
      ('terminal', Size(390, 844), Brightness.dark, 1),
      ('320-largest', Size(320, 568), Brightness.light, 3.1),
    ];

const List<(String, Size, Brightness, double)> _looks =
    <(String, Size, Brightness, double)>[
      ('light', Size(390, 844), Brightness.light, 1),
      ('dark', Size(390, 844), Brightness.dark, 1),
      ('large', Size(390, 844), Brightness.light, 2),
      ('320-largest', Size(320, 568), Brightness.light, 3.1),
    ];

// Every drawing, each in the wash of the place it stands for, as a contact
// sheet.
class _Sheet extends StatelessWidget {
  const _Sheet();

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final List<InkArt> all = InkArt.values;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(DialSpace.s),
          child: Column(
            children: <Widget>[
              for (int row = 0; row < (all.length + 2) ~/ 3; row++)
                Expanded(
                  child: Row(
                    children: <Widget>[
                      for (int col = 0; col < 3; col++)
                        Expanded(
                          child: row * 3 + col < all.length
                              ? Center(
                                  child: InkArtView(
                                    all[row * 3 + col],
                                    size: 104,
                                    wash: _hueOf(
                                      train,
                                      all[row * 3 + col],
                                    ).wash,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

TrainHue _hueOf(TrainColors train, InkArt art) => switch (art) {
  InkArt.talk ||
  InkArt.dial ||
  InkArt.clipboard ||
  InkArt.notebook ||
  InkArt.tag => train.accent,
  InkArt.flag || InkArt.medal => train.dusk,
  InkArt.scale || InkArt.photo || InkArt.chart => train.tide,
  InkArt.house => train.leaf,
  _ => train.sun,
};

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
  SharedPreferences.setMockInitialValues(<String, Object>{});
}

Widget _app(
  GlobalKey frame,
  Widget home, [
  PenchantTheme theme = PenchantTheme.paper,
  List<Override>? overrides,
]) => ProviderScope(
  overrides: overrides ?? _overrides,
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

  for (final MapEntry<String, (Widget Function(), List<Override>)> screen
      in _screens.entries) {
    for (final (String look, Size size, Brightness brightness, double scale)
        in _screenLooks) {
      testWidgets('empty states, ${screen.key}, $look', (
        WidgetTester tester,
      ) async {
        await withClock(Clock.fixed(_now), () async {
          await _pose(tester, size, brightness, scale);
          final GlobalKey frame = GlobalKey();
          final (Widget Function() build, List<Override> overrides) =
              screen.value;
          await tester.pumpWidget(
            _app(frame, build(), switch (look) {
              'lava' => lavaTheme,
              'terminal' => terminalTheme,
              _ => PenchantTheme.paper,
            }, overrides),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          await _shoot(tester, frame, 'screens/${screen.key}-$look');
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
            await _shoot(tester, frame, 'screens/${screen.key}-$look-full');
          }
          await tester.pumpWidget(const SizedBox.shrink());
          debugDefaultTargetPlatformOverride = null;
        });
      }, skip: _dir.isEmpty);
    }
  }

  for (final (String look, Brightness brightness, PenchantTheme theme)
      in <(String, Brightness, PenchantTheme)>[
        ('light', Brightness.light, PenchantTheme.paper),
        ('dark', Brightness.dark, PenchantTheme.paper),
        ('terminal', Brightness.dark, terminalTheme),
        ('lava', Brightness.dark, lavaTheme),
      ]) {
    testWidgets('empty states, sheet, $look', (WidgetTester tester) async {
      await _pose(tester, const Size(390, 844), brightness, 1);
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(_app(frame, const _Sheet(), theme));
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
