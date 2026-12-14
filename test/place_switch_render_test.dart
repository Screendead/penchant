// The shell switching from Today to Food: stills mid-switch and after it in
// light, dark and at twice the text size, the rail in a wide window, and frame
// sequences of the switch (60 fps), the bar's pill (4x slow) and the reduce
// motion fade. The slide feel needs --dart-define=PLACE_SWITCH_SLIDE=true.
// Skipped unless a directory is given:
//   flutter test test/place_switch_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/widgets/place_bar.dart';
import 'package:tracker/widgets/place_switch.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'render_fonts.dart';
import 'shell_harness.dart';
import 'train_food_ui_fixtures.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final List<Vice> _habits = <Vice>[
  fakeVice('coffee', name: 'Coffee'),
  fakeVice('tea', name: 'Tea'),
];

List<ViceActivity> _day(DateTime day) => <ViceActivity>[
  for (final (int i, int minute) in <(int, int)>[
    (0, 7 * 60 + 40),
    (1, 10 * 60 + 15),
    (0, 12 * 60 + 50),
    (1, 15 * 60 + 30),
    (0, 17 * 60 + 5),
  ])
    fakeActivity(_habits[i].id, 1, day.add(Duration(minutes: minute))),
];

List<Override> _overrides() => <Override>[
  ...foodOverrides(log: <LoggedMeal>[lunch, breakfast]),
  ...shellOverrides(habits: _habits, days: _day),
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

Future<GlobalKey> _pumpShell(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool reduced = false,
}) async {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  if (reduced) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  }
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final GlobalKey frame = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(),
      child: RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          home: const Homepage(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
  // Food built once, as it is after a first visit, so the frames show the
  // switch and not a first build.
  await _switch(tester, TrainPlace.food);
  await tester.pump(const Duration(seconds: 2));
  await _switch(tester, TrainPlace.today);
  await tester.pump(const Duration(seconds: 2));
  return frame;
}

Future<void> _switch(WidgetTester tester, TrainPlace to) async {
  await tester.tap(
    find.descendant(
      of: find.byWidgetPredicate((Widget w) => w is PlaceBar || w is PlaceRail),
      matching: find.text(to.label),
    ),
  );
  await tester.pump();
}

// [crop], in logical pixels, keeps only that part of the frame.
Future<void> _write(
  WidgetTester tester,
  GlobalKey frame,
  String path, {
  double ratio = 2,
  Rect? crop,
}) => tester.runAsync(() async {
  ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: ratio);
  if (crop != null) {
    final Rect src = Rect.fromLTRB(
      crop.left * ratio,
      crop.top * ratio,
      crop.right * ratio,
      crop.bottom * ratio,
    );
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      src,
      Offset.zero & src.size,
      Paint()..filterQuality = FilterQuality.none,
    );
    image = await recorder.endRecording().toImage(
      src.width.round(),
      src.height.round(),
    );
  }
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  final File file = File('$_dir/$path');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(png!.buffer.asUint8List());
});

// [hold] frames before the tap and after the switch, and every [step] in
// between until [length] has passed.
Future<void> _frames(
  WidgetTester tester,
  GlobalKey frame,
  String name, {
  required Duration length,
  Duration step = const Duration(microseconds: 16667),
  int hold = 15,
  Rect? crop,
  double ratio = 2,
}) async {
  int n = 0;
  Future<void> shoot() => _write(
    tester,
    frame,
    'frames-$name/${(n++).toString().padLeft(3, '0')}.png',
    crop: crop,
    ratio: ratio,
  );
  for (int i = 0; i < hold; i++) {
    await shoot();
  }
  await _switch(tester, TrainPlace.food);
  for (Duration t = Duration.zero; t <= length; t += step) {
    await shoot();
    await tester.pump(step);
  }
  await tester.pump(const Duration(milliseconds: 50));
  for (int i = 0; i < hold; i++) {
    await shoot();
  }
}

void main() {
  setUpAll(loadRenderFonts);

  final String feel = switch (placeSwitchFeel) {
    PlaceSwitchFeel.fadeThrough => 'fade',
    PlaceSwitchFeel.slide => 'slide',
  };

  for (final (String look, Brightness brightness, double scale)
      in <(String, Brightness, double)>[
        ('light', Brightness.light, 1),
        ('dark', Brightness.dark, 1),
        ('large', Brightness.light, 2),
      ]) {
    testWidgets('Today to Food, $feel, $look', (WidgetTester tester) async {
      await withClock(Clock.fixed(foodNow), () async {
        final GlobalKey frame = await _pumpShell(
          tester,
          brightness: brightness,
          textScale: scale,
        );
        await _switch(tester, TrainPlace.food);
        // Today gone, Food coming in, the pill on its way.
        await tester.pump(const Duration(milliseconds: 120));
        await _write(tester, frame, 'switch-$feel-mid-$look.png');
        await tester.pump(const Duration(seconds: 1));
        await _write(tester, frame, 'switch-food-$look.png');
      });
    }, skip: _dir.isEmpty);
  }

  for (final (String look, Brightness brightness) in <(String, Brightness)>[
    ('light', Brightness.light),
    ('dark', Brightness.dark),
  ]) {
    testWidgets('Today to Food in the rail, $feel, $look', (
      WidgetTester tester,
    ) async {
      await withClock(Clock.fixed(foodNow), () async {
        final GlobalKey frame = await _pumpShell(
          tester,
          size: const Size(1280, 800),
          brightness: brightness,
        );
        await _switch(tester, TrainPlace.food);
        await tester.pump(const Duration(milliseconds: 120));
        await _write(tester, frame, 'rail-$feel-mid-$look.png');
        await tester.pump(const Duration(seconds: 1));
        await _write(tester, frame, 'rail-food-$look.png');
      });
    }, skip: _dir.isEmpty);
  }

  testWidgets('Today to Food, $feel, frames', (WidgetTester tester) async {
    await withClock(Clock.fixed(foodNow), () async {
      final GlobalKey frame = await _pumpShell(tester);
      await _frames(
        tester,
        frame,
        'switch-$feel',
        length: DialMotion.placeSwitch,
      );
    });
  }, skip: _dir.isEmpty);

  // The pill alone at three times the size, a frame every quarter of a
  // 60 fps frame, so at 60 fps it plays four times slower.
  testWidgets('the bar pill, frames', (WidgetTester tester) async {
    await withClock(Clock.fixed(foodNow), () async {
      final GlobalKey frame = await _pumpShell(tester);
      await _frames(
        tester,
        frame,
        'pill',
        length: DialMotion.placeSwitch,
        step: const Duration(microseconds: 4167),
        crop: const Rect.fromLTRB(0, 844 - 100, 390, 844),
        ratio: 3,
      );
    });
  }, skip: _dir.isEmpty || placeSwitchFeel != PlaceSwitchFeel.fadeThrough);

  testWidgets('Today to Food under reduce motion, frames and still', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(foodNow), () async {
      final GlobalKey frame = await _pumpShell(tester, reduced: true);
      await _frames(tester, frame, 'reduced', length: DialMotion.reducedFade);
      await _switch(tester, TrainPlace.today);
      await tester.pump(const Duration(seconds: 1));
      await _switch(tester, TrainPlace.food);
      await tester.pump(const Duration(milliseconds: 75));
      await _write(tester, frame, 'reduced-mid-light.png');
    });
  }, skip: _dir.isEmpty || placeSwitchFeel != PlaceSwitchFeel.fadeThrough);
}
