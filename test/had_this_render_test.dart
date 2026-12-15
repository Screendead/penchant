// Renders "I had this" on invented data: today's meals with the button, the
// same once two are had, a meal opened today before and after, a household
// portion, and the bar after a tap on a leftover and on a recipe the
// kitchen partly holds, 390x844 in light and dark and at twice the text
// size; and the tap as frames at 30 fps. Skipped unless a directory is
// given:
//   flutter test test/had_this_render_test.dart --dart-define=RENDER_DIR=<dir>
// Add --dart-define=RENDER_THEME=<id> (terminal, lava, neon...) to render
// under that theme and its skin.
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
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/plan_log.dart';
import 'package:tracker/train/kitchen/ui/had_this.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'kitchen_fixtures.dart';
import 'one_event_fixtures.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A skin may set button labels in capitals.
final Finder _hadThisButton = find.textContaining(
  RegExp('^${HadThisWords.label}\$', caseSensitive: false),
);
final PenchantTheme _theme = PenchantTheme.byId(
  const String.fromEnvironment('RENDER_THEME'),
);

/// The log as the scene has it; a tap on "I had this" adds to it.
class _Log extends Notifier<List<LoggedMeal>> {
  @override
  List<LoggedMeal> build() => const <LoggedMeal>[];

  void add(MealEntry e, DateTime at) => state = <LoggedMeal>[
    LoggedMeal(
      e.copyWith(
        time:
            '${'${at.hour}'.padLeft(2, '0')}:${'${at.minute}'.padLeft(2, '0')}',
      ),
      id: 'had${state.length}',
      createdAt: at,
    ),
    ...state,
  ];
}

final NotifierProvider<_Log, List<LoggedMeal>> _logProvider =
    NotifierProvider<_Log, List<LoggedMeal>>(_Log.new);

class _Logs extends FakeOneEvent {
  _Logs(this.onLog);

  final void Function(MealEntry) onLog;

  @override
  Future<LoggedEvent> logAgain(MealEntry meal, {DateTime? at}) async {
    onLog(meal);
    return event;
  }
}

/// The kitchen and the plan a tap writes to, held in memory.
class _Kitchen implements KitchenStore {
  final Map<String, LoggedKitchenItem> items = <String, LoggedKitchenItem>{
    for (final LoggedKitchenItem i in kitchenItems()) i.id: i,
  };

  @override
  Stream<List<LoggedKitchenItem>> watch(String uid) =>
      Stream<List<LoggedKitchenItem>>.value(items.values.toList());

  @override
  String newId() => 'new';

  @override
  Future<SentWrite> write(String uid, KitchenWrite change) async {
    final KitchenItem? entry = change.entry;
    if (entry == null) {
      items.remove(change.id);
    } else {
      items[change.id] = LoggedKitchenItem(
        entry,
        id: change.id,
        createdAt: change.createdAt,
      );
    }
    return SentWrite(
      Future<void>.value(),
      collection: kitchenItemsCollection,
      id: change.id,
      op: WriteOp.update,
    );
  }
}

class _Plans implements MealPlanStore {
  @override
  Stream<List<LoggedMealPlan>> watch(String uid, DateTime since) =>
      Stream<List<LoggedMealPlan>>.value(kitchenPlans());

  @override
  String newId() => 'p';

  @override
  Future<SentWrite> write(String uid, MealPlanWrite change) async => SentWrite(
    Future<void>.value(),
    collection: mealPlansCollection,
    id: change.id,
    op: WriteOp.update,
  );

  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) =>
      throw UnimplementedError();
}

class _Rejected extends RejectedWrites {
  @override
  List<RejectedWrite> build() => const <RejectedWrite>[];

  @override
  Future<bool> settle(SentWrite write, String what) async => true;

  @override
  void Function(Object) reporter(
    String what, {
    String? creates,
    String? changes,
  }) => (_) {};
}

MealPlan get _plan => kitchenPlans().first.plan;

/// The same week as a household's, this person's portions the larger.
MealPlan get _shared => MealPlan(
  weekStart: _plan.weekStart,
  kcal: _plan.kcal,
  at: _plan.at,
  why: _plan.why,
  kcals: const <String, int>{'u': 2300, 'v': 1900},
  days: <PlanDay>[
    for (final PlanDay d in _plan.days)
      PlanDay(
        day: d.day,
        kcal: d.kcal,
        offTarget: d.offTarget,
        meals: <PlannedMeal>[
          for (final PlannedMeal m in d.meals)
            m.copyWith(portions: <String, double>{'u': 1.5, 'v': 1}),
        ],
      ),
  ],
);

PlanDay get _today => _plan.dayOf(kitchenToday)!;

LoggedMeal _had(PlannedMeal m, int hour, int minute, {String? text}) {
  final DateTime at = kitchenToday.add(Duration(hours: hour, minutes: minute));
  final MealEntry e = plannedEntry(_plan, m, 'u', at)!;
  return LoggedMeal(
    e.copyWith(
      text: text,
      time: '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}',
    ),
    id: '${m.name}$hour',
    createdAt: at,
  );
}

/// Breakfast told to the coach in its own words, lunch had from the plan.
List<LoggedMeal> get _twoHad => <LoggedMeal>[
  _had(_today.meals[1], 12, 40),
  _had(_today.meals[0], 7, 50, text: 'Yoghurt with oats and berries'),
];

List<Override> _overrides({
  List<LoggedMeal> log = const <LoggedMeal>[],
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
    AsyncData<List<LoggedMealPlan>>(kitchenPlans()),
  ),
  kitchenItemsProvider.overrideWithValue(
    AsyncData<List<LoggedKitchenItem>>(kitchenItems()),
  ),
  householdProvider.overrideWithValue(
    const AsyncData<HouseholdState>(NoHousehold()),
  ),
  kitchenStoreProvider.overrideWithValue(_Kitchen()),
  mealPlanStoreProvider.overrideWithValue(_Plans()),
  rejectedWritesProvider.overrideWith(_Rejected.new),
  mealsProvider.overrideWith(
    (ref) => AsyncData<List<LoggedMeal>>(<LoggedMeal>[
      ...ref.watch(_logProvider),
      ...log,
    ]),
  ),
  oneEventProvider.overrideWith(
    (ref) => _Logs(
      (MealEntry e) => ref.read(_logProvider.notifier).add(e, clock.now()),
    ),
  ),
];

class _Scene {
  const _Scene(this.build, {this.log, this.act, this.large = true, this.at});

  final Widget Function() build;
  final List<LoggedMeal> Function()? log;
  final Future<void> Function(WidgetTester tester)? act;

  /// Also at twice the text size.
  final bool large;

  /// The time of day; the fixtures' afternoon when null.
  final DateTime? at;
}

/// Lunch time, for a tap on lunch.
final DateTime _lunch = kitchenToday.add(
  const Duration(hours: 12, minutes: 40),
);

/// Dinner time, for a tap on dinner.
final DateTime _dinner = kitchenToday.add(
  const Duration(hours: 19, minutes: 20),
);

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

Future<void> _tapDinner(WidgetTester t) async {
  final Finder button = _hadThisButton.last;
  await _bringUp(t, button);
  await t.tap(button);
  for (int i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Scrolls [target] to the lower part of the screen, with what is above it
/// in view, when it is not on the screen already.
Future<void> _bringUp(WidgetTester t, Finder target) async {
  if (t.getRect(target).bottom > 760) {
    await Scrollable.ensureVisible(t.element(target), alignment: 0.85);
  }
  await t.pump(const Duration(milliseconds: 400));
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'meals': _Scene(() => const MealsPage()),
  'meals-had': _Scene(() => const MealsPage(), log: () => _twoHad),
  'meal-sheet': _Scene(
    () => _SheetGround(
      MealSheet(plan: _plan, day: _today, meal: _today.meals[2]),
    ),
  ),
  'meal-sheet-had': _Scene(
    () => _SheetGround(
      MealSheet(plan: _plan, day: _today, meal: _today.meals[1]),
    ),
    log: () => _twoHad,
  ),
  'meal-sheet-household': _Scene(
    () => _SheetGround(
      MealSheet(
        plan: _shared,
        day: _shared.dayOf(kitchenToday)!,
        meal: _shared.dayOf(kitchenToday)!.meals[2],
      ),
    ),
    large: false,
  ),
  'undo-bar-kitchen': _Scene(
    () => const MealsPage(),
    at: _lunch,
    act: (WidgetTester t) async {
      final Finder button = _hadThisButton.at(1);
      await _bringUp(t, button);
      await t.tap(button);
      for (int i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    },
  ),
  'undo-bar': _Scene(
    () => const MealsPage(),
    log: () => _twoHad,
    at: _dinner,
    act: (WidgetTester t) async {
      await _tapDinner(t);
    },
  ),
};

Future<void> Function(String) _shooter(WidgetTester tester, GlobalKey frame) =>
    (String name) => tester.runAsync(() async {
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

Future<GlobalKey> _pump(
  WidgetTester tester,
  _Scene scene, {
  required Brightness brightness,
  double textScale = 1,
}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(390, 844) * 2;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final GlobalKey frame = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(log: scene.log?.call() ?? const <LoggedMeal>[]),
      child: RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light, _theme),
          darkTheme: appTheme(Brightness.dark, _theme),
          builder: (BuildContext context, Widget? child) =>
              SkinHost(child: child!),
          home: scene.build(),
        ),
      ),
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 20)),
  );
  await tester.pump(const Duration(seconds: 1));
  return frame;
}

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness, double scale)
        in <(String, Brightness, double)>[
          ('light', Brightness.light, 1),
          ('dark', Brightness.dark, 1),
          if (scene.value.large) ('large', Brightness.light, 2),
        ]) {
      testWidgets('had this, ${scene.key}, $look', (WidgetTester tester) async {
        await withClock(Clock.fixed(scene.value.at ?? kitchenNow), () async {
          final GlobalKey frame = await _pump(
            tester,
            scene.value,
            brightness: brightness,
            textScale: scale,
          );
          await scene.value.act?.call(tester);
          expect(tester.takeException(), isNull);
          final Future<void> Function(String) shoot = _shooter(tester, frame);
          await shoot('${scene.key}-$look');
          final Iterable<ScrollableState> scrolls = tester
              .stateList<ScrollableState>(find.byType(Scrollable))
              .where(
                (ScrollableState s) =>
                    s.position.axis == Axis.vertical &&
                    s.position.maxScrollExtent > 0,
              );
          if (scene.value.act == null && scrolls.isNotEmpty) {
            final double extra = scrolls.first.position.maxScrollExtent;
            tester.view.physicalSize = Size(390, 844 + extra) * 2;
            await tester.pump(const Duration(seconds: 1));
            await shoot('${scene.key}-$look-full');
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 10));
          debugDefaultTargetPlatformOverride = null;
        });
      }, skip: _dir.isEmpty);
    }
  }

  for (final (String look, Brightness brightness) in <(String, Brightness)>[
    ('light', Brightness.light),
    ('dark', Brightness.dark),
  ]) {
    testWidgets('had this, the tap as frames, $look', (
      WidgetTester tester,
    ) async {
      await withClock(Clock.fixed(_dinner), () async {
        final _Scene scene = _scenes['undo-bar']!;
        final GlobalKey frame = await _pump(
          tester,
          scene,
          brightness: brightness,
        );
        final Future<void> Function(String) shoot = _shooter(tester, frame);
        final Finder button = _hadThisButton.last;
        await _bringUp(tester, button);
        int n = 0;
        Future<void> still() =>
            shoot('frames-tap-$look/${'${n++}'.padLeft(3, '0')}');
        for (int i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 33));
          await still();
        }
        await tester.tap(button);
        for (int i = 0; i < 45; i++) {
          await tester.pump(const Duration(milliseconds: 33));
          await still();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 10));
        debugDefaultTargetPlatformOverride = null;
      });
    }, skip: _dir.isEmpty);
  }
}
