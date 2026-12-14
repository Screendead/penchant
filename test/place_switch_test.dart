// While the shell switches places the old one is still painted. Only the new
// one may take a tap, speak to VoiceOver or run its tickers, and the old one
// goes offstage when the switch ends, under reduce motion too.
import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/vice_tracker.dart';

import 'fake_writes.dart';
import 'shell_harness.dart';
import 'train_food_ui_fixtures.dart';

List<Override> _overrides() => <Override>[
  ...foodOverrides(log: <LoggedMeal>[lunch, breakfast]),
  ...shellOverrides(),
  trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
  sessionLogsProvider.overrideWithValue(
    const AsyncData<List<SessionLog>>(<SessionLog>[]),
  ),
  everySessionLogProvider.overrideWithValue(
    const AsyncData<List<SessionLog>>(<SessionLog>[]),
  ),
  coachMessagesProvider.overrideWithValue(
    const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
  ),
  coachCallProvider.overrideWithValue(null),
  readinessProvider.overrideWithValue(const Readiness.unknown()),
  claudeAllowedProvider.overrideWithValue(false),
  watchWorkoutsProvider.overrideWithValue(null),
  liveWorkoutProvider.overrideWithValue(null),
];

Future<void> _pumpShell(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(390, 844) * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(),
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        home: const Homepage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
}

Future<void> _tapFood(WidgetTester tester) async {
  await tester.tap(find.text(TrainPlace.food.label).last);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 40));
}

bool _inside(RenderObject? object, RenderObject root) {
  for (RenderObject? o = object; o != null; o = o.parent) {
    if (o == root) return true;
  }
  return false;
}

void main() {
  testWidgets('the place left is painted but inert until the switch ends', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await withClock(Clock.fixed(foodNow), () async {
      await _pumpShell(tester);
      await _tapFood(tester);

      final Finder today = find.byType(ViceTracker);
      final Finder food = find.byType(FoodPage);
      // Both on screen: Today fading out, Food on its way in.
      expect(today, findsOneWidget);
      expect(food, findsOneWidget);

      expect(TickerMode.valuesOf(tester.element(today)).enabled, isFalse);
      expect(TickerMode.valuesOf(tester.element(food)).enabled, isTrue);

      // A tap anywhere over the places reaches nothing of Today's.
      final RenderObject todayBox = tester.renderObject(today);
      final RenderObject foodBox = tester.renderObject(food);
      bool reachedFood = false;
      for (final Offset at in <Offset>[
        const Offset(195, 200),
        const Offset(195, 420),
        const Offset(60, 600),
      ]) {
        for (final HitTestEntry entry in tester.hitTestOnBinding(at).path) {
          final HitTestTarget target = entry.target;
          if (target is RenderObject) {
            expect(_inside(target, todayBox), isFalse, reason: 'at $at');
            reachedFood |= _inside(target, foodBox);
          }
        }
      }
      expect(reachedFood, isTrue);

      // VoiceOver hears Food from the first frame, and none of Today.
      expect(find.semantics.byLabel(RegExp('Porridge with skyr')), findsOne);
      expect(find.semantics.byLabel(RegExp('Coffee')), findsNothing);

      await tester.pump(DialMotion.placeSwitch);
      expect(today, findsNothing);
      expect(find.byType(ViceTracker, skipOffstage: false), findsOneWidget);
    });
    semantics.dispose();
  });

  testWidgets('under reduce motion the switch is the 150 ms fade', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await withClock(Clock.fixed(foodNow), () async {
      await _pumpShell(tester);
      await _tapFood(tester);
      expect(find.byType(ViceTracker), findsOneWidget);
      await tester.pump(
        DialMotion.reducedFade - const Duration(milliseconds: 30),
      );
      expect(find.byType(ViceTracker), findsNothing);
      expect(find.byType(FoodPage), findsOneWidget);
    });
  });
}
