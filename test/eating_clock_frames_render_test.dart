// When you eat, for Jack's call: stills of the page (light, dark, twice the
// text, 320 pt, Terminal, a day open, offline, too few days, the row on
// Trends and the Preview switch) and the demo played every 33 ms, from a
// synthetic 70-day meal log. Skipped unless a directory is given:
//   flutter test test/eating_clock_frames_render_test.dart --dart-define=RENDER_DIR=<dir>
// Stills go to <dir>/stills, frames to <dir>/demo/frame-NNNN.png; ffmpeg
// turns them into the MP4 (tools/eating-clock-frames.sh).
@Tags(<String>['render'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/mood/mood_preview_settings.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/food/clock/eating_clock_page.dart';
import 'package:tracker/train/food/clock/eating_clock_preview.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/ui/food_page.dart';

import 'render_fonts.dart';
import 'train_food_ui_fixtures.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

LoggedMeal _meal(DateTime day, int minute, String text) {
  final DateTime on = minute >= 24 * 60 ? addDays(day, 1) : day;
  final int m = minute % (24 * 60);
  final String time =
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  final DateTime at = on.add(Duration(minutes: m + 2));
  final int kcal = 180 + text.length * 23 % 500;
  return LoggedMeal(
    plainMeal(
      day: on,
      time: time,
      text: text,
      at: at,
      kcal: kcal,
      proteinG: kcal ~/ 22,
    ),
    id: '${_id(on)}-$time',
    createdAt: at,
  );
}

String _id(DateTime d) => '${d.year}-${d.month}-${d.day}';

// Ten weeks: weekday breakfasts near 07:45 and weekend brunches near 10:30,
// a late snack on some Fridays, a looser fortnight and a half at the end
// after eight tighter weeks, one day with a single meal and one with none.
List<LoggedMeal> _log({int days = 70}) {
  final math.Random r = math.Random(7);
  int near(int minute, int spread) =>
      minute + ((r.nextDouble() * 2 - 1) * spread).round();
  final List<LoggedMeal> out = <LoggedMeal>[];
  for (int ago = 0; ago < days; ago++) {
    final DateTime day = addDays(foodToday, -ago);
    if (ago == 23) continue;
    final bool loose = ago < 18;
    final bool weekend =
        day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;
    if (ago == 9) {
      out.add(_meal(day, near(13 * 60, 20), 'Chicken wrap'));
      continue;
    }
    if (weekend) {
      out
        ..add(_meal(day, near(10 * 60 + 30, loose ? 35 : 20), 'Eggs on toast'))
        ..add(_meal(day, near(15 * 60 + 30, 30), 'Apple and cheese'))
        ..add(_meal(day, near(20 * 60 + 15, 25), 'Pasta with tomato'));
    } else {
      out.add(
        _meal(day, near(7 * 60 + 45, loose ? 30 : 10), 'Porridge with skyr'),
      );
      if (ago == 0) continue;
      out.add(_meal(day, near(12 * 60 + 45, 20), 'Chicken wrap'));
      if (ago % 3 == 0) out.add(_meal(day, near(16 * 60, 20), 'Banana'));
      out.add(
        _meal(
          day,
          near(loose ? 20 * 60 + 20 : 19 * 60 + 20, loose ? 30 : 12),
          'Rice and dal',
        ),
      );
      if (day.weekday == DateTime.friday && ago % 2 == 1) {
        out.add(_meal(day, near(23 * 60 + 25, 20), 'Toast with butter'));
      }
      if (day.weekday == DateTime.friday && ago % 2 == 0 && ago < 40) {
        out.add(_meal(day, 24 * 60 + 35, 'Crisps'));
      }
    }
  }
  return out;
}

Future<void> _write(GlobalKey frame, String path, double ratio) async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: ratio);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  await File(path).create(recursive: true);
  await File(path).writeAsBytes(png!.buffer.asUint8List());
}

Future<GlobalKey> _pump(
  WidgetTester tester, {
  required Widget home,
  List<LoggedMeal>? log,
  Brightness brightness = Brightness.light,
  double scale = 1,
  double width = 390,
  double height = 844,
  bool offline = false,
  bool reduced = false,
  PenchantTheme theme = PenchantTheme.paper,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    EatingClockPreview.enabledKey: true,
  });
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(width, height) * 2;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduced);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final GlobalKey frame = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...foodOverrides(
          log: log ?? _log(),
          state: CoachState(foods: foods),
        ),
      ],
      child: ProviderScope(
        overrides: <Override>[
          if (offline)
            offlineProvider.overrideWith((Ref ref) => Stream<bool>.value(true)),
        ],
        child: RepaintBoundary(
          key: frame,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme(Brightness.light, theme),
            darkTheme: appTheme(Brightness.dark, theme),
            builder: theme == PenchantTheme.paper
                ? null
                : (BuildContext context, Widget? child) =>
                      SkinHost(child: child!),
            home: home,
          ),
        ),
      ),
    ),
  );
  for (int i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return frame;
}

// The Saturday [weeks] before the fixtures' today's week.
DateTime _saturday([int weeks = 0]) {
  DateTime d = foodToday;
  while (d.weekday != DateTime.saturday) {
    d = addDays(d, -1);
  }
  return addDays(d, -7 * weeks);
}

Finder _row(DateTime day) => find.byKey(ValueKey<DateTime>(day));

Future<void> _openSaturday(WidgetTester tester) async {
  await Scrollable.ensureVisible(
    tester.element(_row(_saturday())),
    alignment: 0.3,
  );
  await tester.pumpAndSettle();
  await tester.tap(_row(_saturday()));
  await tester.pumpAndSettle();
}

typedef _Still = ({
  Widget home,
  Brightness brightness,
  double scale,
  double width,
  double height,
  bool offline,
  int days,
  PenchantTheme theme,
  Future<void> Function(WidgetTester)? act,
});

_Still _still({
  Widget home = const EatingClockPage(),
  Brightness brightness = Brightness.light,
  double scale = 1,
  double width = 390,
  double height = 844,
  bool offline = false,
  int days = 70,
  PenchantTheme? theme,
  Future<void> Function(WidgetTester)? act,
}) => (
  home: home,
  brightness: brightness,
  scale: scale,
  width: width,
  height: height,
  offline: offline,
  days: days,
  theme: theme ?? PenchantTheme.paper,
  act: act,
);

final Map<String, _Still> _stills = <String, _Still>{
  'light': _still(),
  'dark': _still(brightness: Brightness.dark),
  'large': _still(scale: 2),
  'dark-large': _still(brightness: Brightness.dark, scale: 2),
  'narrow-large': _still(width: 320, scale: 2, height: 700),
  'whole-light': _still(height: 1900),
  'whole-dark': _still(height: 1900, brightness: Brightness.dark),
  'terminal': _still(
    brightness: Brightness.dark,
    theme: PenchantTheme.byId('terminal'),
  ),
  'open': _still(act: _openSaturday),
  'open-dark-large': _still(
    brightness: Brightness.dark,
    scale: 2,
    act: _openSaturday,
  ),
  'offline': _still(offline: true),
  'few-days': _still(days: 6),
  'entry': _still(home: const FoodPage(tab: FoodTab.trends)),
  'switch': _still(
    home: Scaffold(
      body: SafeArea(
        child: Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? _) => ListView(
            padding: const EdgeInsets.all(16),
            children: previewSettingsRows(context, ref),
          ),
        ),
      ),
    ),
  ),
};

class _Recorder {
  _Recorder(this.tester, this.frame);

  final WidgetTester tester;
  GlobalKey frame;
  int n = 0;
  Uint8List? _last;

  String get _path =>
      '$_dir/demo/frame-${(n++).toString().padLeft(4, '0')}.png';

  Future<void> shot() => tester.runAsync(() async {
    final ui.Image image =
        await (frame.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
    final ByteData? png = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    _last = png!.buffer.asUint8List();
    final File f = File(_path);
    await f.create(recursive: true);
    await f.writeAsBytes(_last!);
  });

  /// [seconds] of the screen as it is, at 30 frames a second.
  Future<void> hold(double seconds) async {
    await shot();
    for (int i = 1; i < (seconds * 30).round(); i++) {
      await tester.runAsync(() => File(_path).writeAsBytes(_last!));
    }
  }

  /// [seconds] of frames, the clock running.
  Future<void> run(double seconds) async {
    for (int i = 0; i < (seconds * 30).round(); i++) {
      await tester.pump(const Duration(milliseconds: 33));
      await shot();
    }
  }
}

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Still> s in _stills.entries) {
    testWidgets('When you eat, ${s.key}', (WidgetTester tester) async {
      final _Still v = s.value;
      await withClock(Clock.fixed(foodNow), () async {
        final GlobalKey frame = await _pump(
          tester,
          home: v.home,
          log: _log(days: v.days),
          brightness: v.brightness,
          scale: v.scale,
          width: v.width,
          height: v.height,
          offline: v.offline,
          theme: v.theme,
        );
        await v.act?.call(tester);
        expect(tester.takeException(), isNull);
        await tester.runAsync(
          () => _write(frame, '$_dir/stills/eating-clock-${s.key}.png', 2),
        );
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }, skip: _dir.isEmpty);
  }

  testWidgets('When you eat, the demo', (WidgetTester tester) async {
    await withClock(Clock.fixed(foodNow), () async {
      GlobalKey frame = await _pump(
        tester,
        home: const FoodPage(tab: FoodTab.trends),
      );
      final _Recorder rec = _Recorder(tester, frame);
      // 0-3 s: Food's Trends, then the row is tapped.
      await rec.hold(2.4);
      await tester.tap(find.text(EatingClockCopy.title));
      // 3-10 s: the page comes in and its figures are read.
      await rec.run(0.8);
      await tester.pumpAndSettle();
      await rec.hold(6.2);
      // 10-18 s: the days scroll by.
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(find.byType(Scrollable).first),
      );
      for (int i = 0; i < 6 * 30; i++) {
        await drag.moveBy(const Offset(0, -2.4));
        await tester.pump(const Duration(milliseconds: 33));
        await rec.shot();
      }
      await drag.up();
      await rec.run(0.6);
      await tester.pumpAndSettle();
      await rec.hold(1.4);
      // 18-23 s: a Saturday opens to its meals.
      final Finder saturday = _row(_saturday(4));
      unawaited(
        Scrollable.ensureVisible(
          tester.element(saturday),
          alignment: 0.3,
          duration: const Duration(milliseconds: 500),
        ),
      );
      await rec.run(0.5);
      await tester.pumpAndSettle();
      await tester.tap(saturday);
      await rec.run(0.6);
      await tester.pumpAndSettle();
      await rec.hold(3.4);
      // 23-28 s: dark, at twice the text size.
      await tester.pumpWidget(const SizedBox());
      frame = await _pump(
        tester,
        home: const EatingClockPage(),
        brightness: Brightness.dark,
        scale: 2,
      );
      rec.frame = frame;
      await rec.hold(2.5);
      final TestGesture down = await tester.startGesture(
        tester.getCenter(find.byType(Scrollable).first),
      );
      for (int i = 0; i < 75; i++) {
        await down.moveBy(const Offset(0, -9));
        await tester.pump(const Duration(milliseconds: 33));
        await rec.shot();
      }
      await down.up();
      await tester.pumpAndSettle();
      await rec.hold(0.5);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }, skip: _dir.isEmpty);
}
