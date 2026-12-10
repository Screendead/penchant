// Renders "one event, logged once" (docs/fitness/one-event.md) beside the
// stills Jack picked: the bar after a tap, the question asked once, the
// entry's sheet, the coach's rows, the Food page, the food sheet, the
// settings and the habit form. Skipped unless a directory is given:
//   flutter test test/one_event_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/counts_sheet.dart';
import 'package:tracker/train/food/ui/food_list.dart';
import 'package:tracker/train/food/ui/food_sheet_view.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/widgets/undo_bar.dart';

import 'fake_writes.dart';
import 'one_event_fixtures.dart';
import 'render_fonts.dart';
import 'train_food_ui_fixtures.dart' show foodOverrides;

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _only = String.fromEnvironment('ONLY');

class _Scene {
  _Scene(this.home, {DateTime? now, this.drink = true, this.act})
    : now = now ?? at(15, 30);

  final Widget home;
  final DateTime now;
  final bool drink;
  final Future<void> Function(WidgetTester tester)? act;
}

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _bar(
  WidgetTester t, {
  required String detail,
  required List<String> steps,
}) async {
  showUndoBar(
    ScaffoldMessenger.of(t.element(find.byType(LogButton).first)),
    const TextSpan(
      children: <InlineSpan>[
        TextSpan(text: 'Logged '),
        TextSpan(text: '1 can of Energy drinks', style: undoBarBold),
      ],
    ),
    detail: detail.isEmpty ? null : detail,
    onUndo: () {},
    steps: <BarStep>[
      for (final String s in steps) (label: s, onPressed: () {}),
    ],
  );
  await _settle(t);
}

Future<void> _sheet(WidgetTester t, Widget sheet) async {
  showModalBottomSheet<void>(
    context: t.element(find.byType(Scaffold).first),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => sheet,
  ).ignore();
  await _settle(t);
}

Widget _asked({Map<String, String> usuals = const <String, String>{}}) =>
    CountsSheet(
      title: 'Energy drink, 500 ml',
      figures: '235 kcal · 55 g sugar · 160 mg caffeine',
      unit: FoodUnit.ml,
      habits: habits,
      usuals: usuals,
      initial: const CountsAnswer(
        size: 500,
        habits: <CountedHabit>[
          (habit: 'energy', amount: 1),
          (habit: 'junk', amount: 1),
        ],
        usual: <String>{'energy'},
      ),
      onSave: (_) {},
    );

final Map<String, _Scene> _scenes = <String, _Scene>{
  'tap-bar': _Scene(
    const Homepage(),
    now: drinkAt,
    act: (WidgetTester t) => _bar(
      t,
      detail: 'Your usual: 235 kcal, 160 mg caffeine. Also 1 Junk food.',
      steps: <String>['Change', 'What was going on?'],
    ),
  ),
  'ask-once': _Scene(
    const Homepage(),
    now: drinkAt,
    act: (WidgetTester t) =>
        _sheet(t, _asked(usuals: const <String, String>{'junk': 'Crisps'})),
  ),
  'food-sheet': _Scene(
    const Homepage(),
    act: (WidgetTester t) => _sheet(
      t,
      FoodSheetView(
        onPhoto: () {},
        onSay: () {},
        foods: <FoodChoice>[
          FoodChoice(
            name: 'Energy drink',
            amount: '500 ml',
            figures: '235 kcal · 160 mg caffeine',
            counts: const <CountedHabit>[
              (habit: 'energy', amount: null),
              (habit: 'junk', amount: null),
            ],
            onTap: () {},
          ),
          FoodChoice(
            name: 'Flat white',
            amount: '200 ml',
            figures: '90 kcal · 5.2 g protein · 80 mg caffeine',
            counts: const <CountedHabit>[(habit: 'coffee', amount: null)],
            onTap: () {},
          ),
          FoodChoice(
            name: 'Porridge with skyr',
            amount: 'as this morning',
            figures: '385 kcal · 30 g protein',
            onTap: () {},
          ),
          FoodChoice(
            name: 'Chicken wrap',
            amount: '220 g',
            figures: '506 kcal · 26 g protein',
            onTap: () {},
          ),
        ],
      ),
    ),
  ),
};

List<Override> _overrides(_Scene s) => <Override>[
  ...foodOverrides(log: const []),
  trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
  viceListProvider.overrideWith((ref) => AsyncData<List<Vice>>(habits)),
  unarchivedViceListProvider.overrideWith(
    (ref) => AsyncData<List<Vice>>(habits),
  ),
  viceActivityDayProvider.overrideWith(
    (ref, DateTime day) => AsyncData<List<ViceActivity>>(
      day == eventDay ? entriesAt(s.now, drink: s.drink) : <ViceActivity>[],
    ),
  ),
  viceActivityGraphProvider.overrideWith(
    (ref, ViceActivityGraphQuery q) =>
        const AsyncData<List<ViceActivity>>(<ViceActivity>[]),
  ),
];

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene>(key: name, value: scene)
      in _scenes.entries) {
    if (_only.isNotEmpty && !_only.split(',').contains(name)) continue;
    for (final (String look, Brightness brightness, double scale, Size size)
        in <(String, Brightness, double, Size)>[
          ('light', Brightness.light, 1, const Size(390, 844)),
          ('dark', Brightness.dark, 1, const Size(390, 844)),
          ('large', Brightness.light, 2, const Size(390, 844)),
          ('wide', Brightness.light, 1, const Size(1280, 800)),
        ]) {
      testWidgets('one event, $name, $look', (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        if (look != 'wide') {
          tester.view.padding = const FakeViewPadding(top: 94, bottom: 68);
        }
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final GlobalKey frame = GlobalKey();
        await withClock(Clock.fixed(scene.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _overrides(scene),
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light),
                  darkTheme: appTheme(Brightness.dark),
                  builder: (BuildContext context, Widget? child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(alwaysUse24HourFormat: true),
                    child: child!,
                  ),
                  home: scene.home,
                ),
              ),
            ),
          );
          for (int i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await scene.act?.call(tester);
        });
        final Object? thrown = tester.takeException();
        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: look == 'wide' ? 1 : 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await Directory(_dir).create(recursive: true);
          await File(
            '$_dir/$name-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        expect(thrown, isNull);
      }, skip: _dir.isEmpty);
    }
  }
}
