// Renders Train's Food page: a day, an empty one, why the protein aim is what
// it is (breastfeeding, and a baby with feeding not yet said), one that is mostly
// estimates, a meal open, an amount being changed, the calendar, trends, the
// saved foods, one of them, a correction refused, and the coach's chat with
// a meal logged. Skipped unless a directory is given:
//   flutter test test/train_food_render_test.dart --dart-define=RENDER_DIR=<dir>
// THEME=<id> renders the coach's chat alone in that theme, under its skin,
// WIDTH points wide (390 by default), at default and twice the text size.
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
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/ui/change_food_sheet.dart';
import 'package:tracker/train/food/ui/food_figures_page.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/home/train_shell.dart';

import 'render_fonts.dart';
import 'train_food_ui_fixtures.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _theme = String.fromEnvironment('THEME');
const int _width = int.fromEnvironment('WIDTH', defaultValue: 390);

class _Scene {
  const _Scene({
    required this.home,
    this.log = const <LoggedMeal>[],
    this.older = const <MealRecord>[],
    this.height = 844,
    this.act,
    this.messages = const <CoachMessage>[],
    this.intake = const IntakeState(),
  });

  final Widget home;
  final List<LoggedMeal> log;
  final List<MealRecord> older;
  final double height;
  final Future<void> Function(WidgetTester tester)? act;
  final List<CoachMessage> messages;
  final IntakeState intake;
}

IntakeState _baby({String? feeding}) {
  final DateTime at = DateTime(2026, 11, 20);
  IntakeAnswer one(String c) => IntakeAnswer(at: at, choices: <String>[c]);
  return IntakeState(
    answers: <String, IntakeAnswer>{
      sexId: one(sexFemale),
      pregnancyId: one(hadBaby),
      'goals.look': one('More energy'),
      'diet.meals': IntakeAnswer(at: at, number: 3),
      feedingId: ?(feeding == null ? null : one(feeding)),
      babyMonthsId: ?(feeding == null ? null : IntakeAnswer(at: at, number: 3)),
    },
  );
}

Future<void> _why(WidgetTester t) =>
    _tap(t, find.textContaining(RegExp(r'^Why \d')));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

final List<LoggedMeal> _day = <LoggedMeal>[lunch, breakfast];

final Map<String, _Scene> _scenes = <String, _Scene>{
  'day': _Scene(
    home: const FoodPage(),
    log: _day,
    older: <MealRecord>[older],
    height: 2500,
  ),
  'empty': const _Scene(home: FoodPage()),
  'why': _Scene(
    home: const FoodPage(),
    log: _day,
    intake: _baby(feeding: feedingOnly),
    act: _why,
  ),
  'why-all': _Scene(
    home: const FoodPage(),
    log: _day,
    intake: _baby(feeding: feedingOnly),
    height: 2300,
    act: _why,
  ),
  'why-ask': _Scene(
    home: const FoodPage(),
    log: _day,
    intake: _baby(),
    height: 2100,
    act: _why,
  ),
  'estimates': _Scene(
    home: const FoodPage(),
    log: <LoggedMeal>[lunch, dinner],
    height: 2200,
  ),
  'meal-open': _Scene(
    home: const FoodPage(),
    log: _day,
    older: <MealRecord>[older],
    height: 1300,
    act: (WidgetTester t) => _tap(t, find.text('Porridge with skyr')),
  ),
  'meal-older': _Scene(
    home: const FoodPage(),
    log: _day,
    older: <MealRecord>[older],
    height: 1300,
    act: (WidgetTester t) => _tap(t, find.text('Protein bar and a coffee')),
  ),
  'amount': _Scene(
    home: const FoodPage(),
    log: _day,
    act: (WidgetTester t) async {
      await _tap(t, find.text('Porridge with skyr'));
      await _tap(t, find.text('150 g Skyr, plain'));
      await t.enterText(find.byType(TextField), '220');
      await t.pumpAndSettle();
    },
  ),
  'deleted': _Scene(
    home: const FoodPage(),
    log: _day,
    act: (WidgetTester t) async {
      await _tap(t, find.text('Porridge with skyr'));
      await t.tap(find.text(ChangeFoodSheet.deleteMeal));
      // Settling would run out the bar's eight seconds.
      for (int i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    },
  ),
  'calendar': _Scene(
    home: const FoodPage(),
    log: past(),
    act: (WidgetTester t) => _tap(t, find.text('Today')),
  ),
  'trends': _Scene(
    home: const FoodPage(tab: FoodTab.trends),
    log: <LoggedMeal>[..._day, ...past()],
  ),
  'trends-7': _Scene(
    home: const FoodPage(tab: FoodTab.trends),
    log: <LoggedMeal>[..._day, ...past()],
    act: (WidgetTester t) => _tap(t, find.text('7 days')),
  ),
  'trends-90': _Scene(
    home: const FoodPage(tab: FoodTab.trends),
    log: <LoggedMeal>[..._day, ...past()],
    act: (WidgetTester t) => _tap(t, find.text('90 days')),
  ),
  'trends-vitamin': _Scene(
    home: const FoodPage(),
    log: <LoggedMeal>[..._day, ...past()],
    act: (WidgetTester t) => _tap(t, find.text('Vitamin B12')),
  ),
  'foods': const _Scene(home: FoodPage(tab: FoodTab.foods)),
  'food': _Scene(
    home: const FoodPage(tab: FoodTab.foods),
    height: 1000,
    act: (WidgetTester t) => _tap(t, find.text('Skyr, plain')),
  ),
  'food-edit': _Scene(
    home: FoodFiguresPage(food: skyr),
    height: 1100,
    act: (WidgetTester t) async {
      await t.enterText(find.byType(TextField).first, '264');
      await t.pumpAndSettle();
      await _tap(t, find.text(FoodFiguresPage.save));
    },
  ),
  'chat': _Scene(
    home: Scaffold(
      body: CoachPlace(
        shell: TrainShell(onPlace: (_) {}, onSettings: () {}),
      ),
    ),
    messages: <CoachMessage>[
      CoachMessage(
        role: MessageRole.person,
        at: DateTime(2026, 12, 9, 13, 10),
        text: 'Chicken wrap by the station. And it was 220 g of skyr earlier.',
      ),
      CoachMessage(
        role: MessageRole.coach,
        at: DateTime(2026, 12, 9, 13, 11),
        text: 'Both in. 70 g of protein so far, so dinner has 50 to find.',
        outcomes: <ActionOutcome>[
          ActionOutcome(
            type: 'log_meal',
            applied: true,
            summary: 'Logged Chicken wrap: about 560 kcal, 34 g protein',
            undo: 'u1',
            day: foodToday,
            meal: 'lunch',
            est: true,
          ),
          ActionOutcome(
            type: 'fix_meal',
            applied: true,
            summary:
                'Changed a meal to 60 g Rolled oats, 220 g Skyr, plain, 1 '
                'serving Soya milk, unsweetened: 429 kcal, 37 g protein',
            what: 'Porridge with skyr',
            was: '385 kcal, 30 g protein',
            now: '429 kcal, 37 g protein',
            day: foodToday,
            meal: 'breakfast',
          ),
        ],
      ),
    ],
  ),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    if (_theme.isNotEmpty && scene.key != 'chat') continue;
    for (final (String look, Brightness brightness, double scale, bool wide)
        in _theme.isNotEmpty
            ? <(String, Brightness, double, bool)>[
                ('dark', Brightness.dark, 1, false),
                ('dark-large', Brightness.dark, 2, false),
              ]
            : <(String, Brightness, double, bool)>[
                ('light', Brightness.light, 1, false),
                ('dark', Brightness.dark, 1, false),
                ('large', Brightness.light, 2, false),
                ('wide', Brightness.light, 1, true),
              ]) {
      testWidgets('renders Food, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final _Scene s = scene.value;
        SharedPreferences.setMockInitialValues(<String, Object>{});
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize =
            (wide
                ? const Size(1280, 900)
                : Size(
                    _width.toDouble(),
                    s.height == 844 ? 844 : s.height * scale * 0.9,
                  )) *
            2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final GlobalKey frame = GlobalKey();

        await withClock(Clock.fixed(foodNow), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                ...foodOverrides(
                  log: s.log,
                  state: CoachState(
                    intake: s.intake,
                    foods: foods,
                    meals: s.older,
                    undos: <UndoRecord>[
                      UndoRecord(
                        id: 'u1',
                        at: foodNow,
                        until: DateTime(2026, 12, 16),
                        summary: 'Logged a meal',
                        changes: const <String, Object?>{},
                      ),
                    ],
                  ),
                ),
                coachMessagesProvider.overrideWithValue(
                  AsyncData<List<StoredMessage>>(
                    <StoredMessage>[
                      for (final (int i, CoachMessage m) in s.messages.indexed)
                        StoredMessage('m$i', m),
                    ].reversed.toList(),
                  ),
                ),
                coachCallProvider.overrideWithValue(
                  (Map<String, Object?> data, Duration t) async => null,
                ),
                claudeAllowedProvider.overrideWithValue(true),
              ],
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: _theme.isEmpty
                      ? appTheme(Brightness.light)
                      : appTheme(Brightness.light, PenchantTheme.byId(_theme)),
                  darkTheme: _theme.isEmpty
                      ? appTheme(Brightness.dark)
                      : appTheme(Brightness.dark, PenchantTheme.byId(_theme)),
                  builder: _theme.isEmpty
                      ? null
                      : (BuildContext context, Widget? child) =>
                            SkinHost(child: child!),
                  home: s.home,
                ),
              ),
            ),
          );
          for (int i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await s.act?.call(tester);
        });

        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1.5);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await Directory(_dir).create(recursive: true);
          await File(
            '$_dir/${_theme.isEmpty ? '' : '$_theme-'}food-${scene.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      }, skip: _dir.isEmpty);
    }
  }
}
