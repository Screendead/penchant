// The combined wheel's whole flow, and the Log fan with Mood, under Paper,
// Terminal and Lava at 320 and 390 pt, at the default text size and the
// largest. At the largest it fails on any overflow, so those run without
// RENDER_DIR too:
//
//   tools/private-fonts.sh
//   flutter test test/mood/mood_wheel_render_test.dart --dart-define=RENDER_DIR=<dir>

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/mood_wheel_layout.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/mood/mood_sheet.dart';
import 'package:tracker/mood/mood_wheel.dart';
import 'package:tracker/mood/mood_words.dart';
import 'package:tracker/providers/log_zone_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/log_fan.dart';

import '../fake_writes.dart';
import '../fakes.dart';
import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const double _largest = 3.1;

// The prototype's seeded use, so the chips show what a person's would.
const Map<String, int> _uses = <String, int>{
  'anxious': 14,
  'stressed': 11,
  'overwhelmed': 6,
  'nervous': 4,
  'worried': 3,
  'content': 9,
  'happy': 8,
  'proud': 5,
  'calm': 7,
  'relieved': 5,
  'tired': 18,
  'drained': 9,
  'bored': 7,
  'sad': 6,
  'lonely': 4,
  'frustrated': 8,
  'irritable': 7,
  'confused': 3,
};

final List<Vice> _habits = <Vice>[
  fakeVice('coffee', name: 'Coffee'),
  fakeVice('wine', name: 'Wine'),
  fakeVice('vaping', name: 'Vaping'),
  fakeVice('sugar', name: 'Sugar'),
  fakeVice('scroll', name: 'Doomscrolling'),
  fakeVice('late', name: 'Late nights'),
];

const List<String> _states = <String>[
  'empty',
  'touching',
  'saved',
  'armed',
  'two',
  'words',
  'cant-say',
  'about',
  'fan',
];

(Offset, double) _wheel(WidgetTester tester) {
  final Rect box = tester.getRect(
    find.descendant(
      of: find.byType(MoodWheel),
      matching: find.byType(RawGestureDetector),
    ),
  );
  return (box.center, box.width * MoodWheelGeometry.rim);
}

// A point in family [i]'s band [k] (1 to 5), a little off the middle.
Offset _point(WidgetTester tester, int i, int k) {
  final (Offset c, double r) = _wheel(tester);
  final double hub = r * 39 / 148;
  final double d = hub + (r - hub) / 5 * (k - 0.4);
  final double a = i * 2 * math.pi / 7 + 0.12;
  return c + Offset(math.sin(a), -math.cos(a)) * d;
}

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(loadRenderFonts);
  setUp(() => LogZone.read = () async => 'Europe/London');

  for (final String id in <String>['paper', 'terminal', 'lava']) {
    final PenchantTheme theme = PenchantTheme.byId(id);
    final Brightness brightness = theme.resolve(Brightness.light);
    for (final double width in <double>[320, 390]) {
      for (final double text in <double>[1, _largest]) {
        for (final String state in _states) {
          final String name =
              '$state-$id-${brightness.name}-w${width.round()}'
              '-t${text == 1 ? 1 : 'max'}';
          testWidgets('renders $name', (WidgetTester tester) async {
            tester.view.devicePixelRatio = 2;
            tester.view.physicalSize = Size(width, width < 390 ? 568 : 844) * 2;
            tester.view.padding = const FakeViewPadding(
              top: 47 * 2,
              bottom: 34 * 2,
            );
            tester.platformDispatcher.platformBrightnessTestValue = brightness;
            tester.platformDispatcher.textScaleFactorTestValue = text;
            addTearDown(tester.view.reset);
            addTearDown(
              tester.platformDispatcher.clearPlatformBrightnessTestValue,
            );
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
            addTearDown(() => debugDefaultTargetPlatformOverride = null);
            final GlobalKey frame = GlobalKey();
            final Map<String, HabitMark> marks = habitMarks(_habits);
            await withClock(Clock.fixed(DateTime(2026, 12, 15, 21)), () async {
              await tester.pumpWidget(
                ProviderScope(
                  overrides: [
                    trackerWritesProvider.overrideWithValue(
                      FakeTrackerWrites(),
                    ),
                    memoryJournal(),
                    userProvider.overrideWith(
                      (ref) => Stream.value(FakeUser(ownerID)),
                    ),
                    unarchivedViceListProvider.overrideWithValue(
                      AsyncData<List<Vice>>(_habits.take(3).toList()),
                    ),
                    moodWordUsesProvider.overrideWith((ref, _) => _uses),
                  ],
                  child: RepaintBoundary(
                    key: frame,
                    child: MaterialApp(
                      debugShowCheckedModeBanner: false,
                      theme: appTheme(Brightness.light, theme),
                      darkTheme: appTheme(Brightness.dark, theme),
                      builder: (BuildContext context, Widget? child) =>
                          SkinHost(child: child!),
                      home: Scaffold(
                        body: Builder(
                          builder: (BuildContext context) => Align(
                            alignment: const Alignment(0, 0.86),
                            child: LogButton(
                              habits: <FanHabit>[
                                for (final Vice v in _habits)
                                  (vice: v, mark: marks[v.id]!),
                              ],
                              onLog: (_, _) {},
                              onRecord: (_) {},
                              onFood: () {},
                              onWorkout: () {},
                              onWeight: () {},
                              onMood: () => showMoodSheet(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await tester.pump();
              await tester.tap(find.byType(LogButton));
              await _settle(tester);
              TestGesture? held;
              if (state != 'fan') {
                await tester.tap(find.text(LogButton.mood));
                await _settle(tester);
                if (state != 'empty' && state != 'cant-say') {
                  await tester.ensureVisible(find.byType(MoodWheel));
                  await _settle(tester);
                }
                switch (state) {
                  case 'touching':
                    held = await tester.startGesture(_point(tester, 5, 1));
                    await held.moveTo(_point(tester, 5, 4));
                  case 'saved' || 'armed' || 'two' || 'words' || 'about':
                    await tester.tapAt(_point(tester, 5, 4));
                    await _settle(tester);
                    await tester.tap(find.byKey(MoodSheet.wordKey('anxious')));
                    await _settle(tester);
                    if (state == 'armed' || state == 'two') {
                      // At the largest text the row scrolls sideways to it.
                      await tester.ensureVisible(
                        find.byKey(MoodSheet.mixedKey),
                      );
                      await _settle(tester);
                      await tester.tap(find.byKey(MoodSheet.mixedKey));
                      await _settle(tester);
                    }
                    if (state == 'two') {
                      await tester.tapAt(_point(tester, 3, 2));
                      await _settle(tester);
                    }
                    if (state == 'words') {
                      await tester.ensureVisible(
                        find.byKey(MoodSheet.allWordsKey),
                      );
                      await _settle(tester);
                      await tester.tap(find.byKey(MoodSheet.allWordsKey));
                    }
                    if (state == 'about') {
                      await tester.ensureVisible(
                        find.byKey(MoodSheet.aboutKey('work')),
                      );
                      await tester.tap(find.byKey(MoodSheet.aboutKey('work')));
                      await _settle(tester);
                      await tester.ensureVisible(
                        find.byKey(MoodSheet.habitKey),
                      );
                      await tester.tap(find.byKey(MoodSheet.habitKey));
                      await _settle(tester);
                      final Finder wine = find.byKey(
                        MoodSheet.aboutKey(moodHabitTag('wine')),
                      );
                      await tester.ensureVisible(wine);
                      await tester.tap(wine);
                      await _settle(tester);
                      await tester.drag(
                        find.byType(SingleChildScrollView).last,
                        const Offset(0, -2000),
                      );
                    }
                  case 'cant-say':
                    await tester.ensureVisible(
                      find.byKey(MoodSheet.cantSayKey),
                    );
                    await _settle(tester);
                    await tester.tap(find.byKey(MoodSheet.cantSayKey));
                }
                await _settle(tester);
              }
              // Each state is what it says, so a missed tap fails here.
              switch (state) {
                case 'touching':
                  expect(find.text(MoodWheelCopy.letGo1), findsNothing);
                  expect(find.text(MoodSheetCopy.title), findsOneWidget);
                  expect(find.text(MoodWheelCopy.outIsStronger1), findsNothing);
                case 'saved' || 'about':
                  expect(find.byKey(MoodSheet.feelingKey(0)), findsOneWidget);
                  expect(find.byKey(MoodSheet.undoKey), findsOneWidget);
                case 'armed':
                  expect(find.text(MoodWheelCopy.second1), findsOneWidget);
                case 'two':
                  expect(find.byKey(MoodSheet.feelingKey(1)), findsOneWidget);
                case 'words':
                  expect(find.text('Fear words'), findsOneWidget);
                case 'cant-say':
                  expect(find.text(MoodSheetCopy.cantSayHint), findsOneWidget);
                case 'fan':
                  expect(find.text(LogButton.mood), findsOneWidget);
              }
              expect(tester.takeException(), isNull);
              if (_dir.isNotEmpty) {
                await tester.runAsync(() async {
                  final ui.Image image =
                      await (frame.currentContext!.findRenderObject()!
                              as RenderRepaintBoundary)
                          .toImage(pixelRatio: 2);
                  final ByteData? png = await image.toByteData(
                    format: ui.ImageByteFormat.png,
                  );
                  await Directory(_dir).create(recursive: true);
                  await File(
                    '$_dir/$name.png',
                  ).writeAsBytes(png!.buffer.asUint8List());
                });
              }
              await held?.up();
              await _settle(tester);
            });
          }, skip: _dir.isEmpty && text != _largest);
        }
      }
    }
  }
}
