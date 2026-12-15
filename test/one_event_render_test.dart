// Renders "one event, logged once" (docs/fitness/one-event.md) beside the
// stills Jack picked: the bar after a tap, the question asked once, the
// entry's sheet, the coach's rows, the Food page, the food sheet, the
// settings and the habit form. Skipped unless a directory is given:
//   flutter test test/one_event_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:async';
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
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/one_event/event_change.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/food/ui/food_sheet.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/settings/coach_settings_page.dart';
import 'package:tracker/vice_activity_editor_page.dart';
import 'package:tracker/vice_form.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/log_one.dart';
import 'package:tracker/writes/what_was_going_on.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'one_event_fixtures.dart';
import 'render_fonts.dart';
import 'render_theme.dart';
import 'train_food_ui_fixtures.dart' show foodOverrides;

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _only = String.fromEnvironment('ONLY');

class _Scene {
  _Scene(
    this.home, {
    DateTime? now,
    this.state,
    this.meals,
    this.messages = const <CoachMessage>[],
    this.bare = false,
    this.second = false,
    this.act,
  }) : now = now ?? at(15, 30);

  final Widget home;
  final DateTime now;
  final CoachState? state;
  final List<LoggedMeal>? meals;
  final List<CoachMessage> messages;

  /// The energy drink's entry went with no food.
  final bool bare;
  final bool second;
  final Future<void> Function(WidgetTester tester)? act;
}

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

// What logging shows, as log_one.dart does.
Future<void> _bar(
  WidgetTester t, {
  LoggedMeal? meal,
  CoachHas? coachHas,
}) async {
  final BuildContext context = t.element(find.byType(LogButton).first);
  final EventBar bar = tapBar(
    context,
    FakeLogged(meal, coachHas),
    vice: energy,
    coachHas: coachHas,
    ask: (label: whatWasGoingOnLabel, onPressed: () {}),
  );
  showUndoBar(
    ScaffoldMessenger.of(context),
    bar.message ??
        loggedMessage(energy, 1, clock.now(), alwaysUse24HourFormat: true),
    detail: bar.detail,
    steps: bar.steps,
    onUndo: () {},
  );
  await _settle(t);
}

Future<void> _over(
  WidgetTester t,
  void Function(BuildContext context) open,
) async {
  open(t.element(find.byType(Scaffold).first));
  await _settle(t);
}

Future<void> _entry(WidgetTester t) => _over(
  t,
  (BuildContext context) => unawaited(
    Navigator.of(context).push(
      ViceActivityEditorPage.route(
        const RouteSettings(),
        ViceActivityEditorPage(
          viceID: energy.id,
          activityID: entryId(energy, drinkAt),
        ),
      ),
    ),
  ),
);

CoachMessage _said(DateTime when, String text) =>
    CoachMessage(role: MessageRole.person, at: when, text: text);

CoachMessage _coach(
  DateTime when,
  String text, {
  List<MatchedEntry> matched = const <MatchedEntry>[],
  String meal = 'drink',
}) => CoachMessage(
  role: MessageRole.coach,
  at: when,
  trigger: CoachTrigger.message,
  text: text,
  outcomes: <ActionOutcome>[
    ActionOutcome(
      type: 'log_meal',
      applied: true,
      summary: 'Logged Energy drink: 235 kcal, 0 g protein',
      undo: 'u1',
      day: eventDay,
      meal: meal,
      matched: matched,
    ),
  ],
);

final Widget _chat = Scaffold(
  body: CoachPlace(
    shell: TrainShell(onPlace: (_) {}, onSettings: () {}),
  ),
);

final Map<String, _Scene> _scenes = <String, _Scene>{
  'tap-bar': _Scene(
    const Homepage(),
    now: drinkAt,
    act: (WidgetTester t) => _bar(t, meal: drinkMeal()),
  ),
  'tap-second': _Scene(
    const Homepage(),
    now: at(14, 20),
    second: true,
    act: (WidgetTester t) => _bar(
      t,
      meal: drinkMeal(),
      coachHas: (entry: 'c', habit: 'energy', at: drinkAt),
    ),
  ),
  'tap-no-usual': _Scene(const Homepage(), now: drinkAt, act: _bar),
  'ask-once': _Scene(
    const Homepage(),
    now: drinkAt,
    state: eventState(
      foods: <Food>[drinkFood],
      usuals: const <String, Usual>{},
    ),
    act: (WidgetTester t) async {
      await _over(
        t,
        (BuildContext c) =>
            unawaited(askCounts(c, drinkFood, tapped: 'energy')),
      );
      await t.tap(find.text('Junk food').last);
      await _settle(t);
    },
  ),
  'ask-later': _Scene(
    const Homepage(),
    state: eventState(unshared: <String>{'junk'}),
    act: (WidgetTester t) =>
        _over(t, (BuildContext c) => unawaited(askCounts(c, countedDrink))),
  ),
  'ask-none': _Scene(
    const Homepage(),
    act: (WidgetTester t) =>
        _over(t, (BuildContext c) => unawaited(askCounts(c, wrap))),
  ),
  'tap-entry': _Scene(const Homepage(), act: _entry),
  'entry-no-food': _Scene(const Homepage(), bare: true, act: _entry),
  'entry-change': _Scene(
    const Homepage(),
    act: (WidgetTester t) async {
      await _entry(t);
      await t.tap(find.text('Energy drink, 500 ml'));
      await _settle(t);
    },
  ),
  'entry-another': _Scene(
    const Homepage(),
    act: (WidgetTester t) async {
      await _entry(t);
      await t.tap(find.text('Energy drink, 500 ml'));
      await _settle(t);
      await t.tap(find.text('Another food'));
      await _settle(t);
    },
  ),
  'coach-told': _Scene(
    _chat,
    now: drinkAt,
    meals: mealsOfDay(drink: drinkMeal(guess: false, via: null)),
    messages: <CoachMessage>[
      _said(drinkAt, 'Having this now'),
      _coach(
        drinkAt,
        '55 g of sugar and no protein. Fine before Strength B, but make it '
        'the last one today.',
      ),
    ],
  ),
  'coach-matched': _Scene(
    _chat,
    now: at(14, 25),
    meals: mealsOfDay(drink: drinkMeal(guess: false, via: null)),
    messages: <CoachMessage>[
      _said(at(14, 25), 'Had one of these'),
      _coach(
        at(14, 25),
        '160 mg of caffeine and no protein in it. Eat something before '
        'Strength B.',
        matched: <MatchedEntry>[
          (entry: entryId(energy, drinkAt), habit: 'energy', at: drinkAt),
        ],
      ),
    ],
  ),
  'coach-habit-matched': _Scene(
    _chat,
    now: at(23, 40),
    state: eventState(
      undos: <UndoRecord>[
        UndoRecord(
          id: 'u1',
          at: at(23, 40),
          until: DateTime(2026, 12, 16),
          summary: 'Logged 2 times of Late nights',
          changes: const <String, Object?>{},
          took: const <String>['tap'],
          logged: EventChange(
            entries: <EntryChange>[
              EntryChange(
                was: EntryRecord(
                  id: 'tap',
                  habit: late.id,
                  quantity: 1,
                  at: at(23, 10),
                  content: const ActivityContent(),
                ),
                now: EntryRecord(
                  id: 'tap',
                  habit: late.id,
                  quantity: 2,
                  at: at(23, 10),
                  content: const ActivityContent(),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
    messages: <CoachMessage>[
      _said(at(23, 40), 'Up late again, past midnight twice this week'),
      CoachMessage(
        role: MessageRole.coach,
        at: at(23, 40),
        trigger: CoachTrigger.message,
        text: 'Logged. Phone down, lights out: Strength B is at 7.',
        outcomes: <ActionOutcome>[
          ActionOutcome(
            type: 'log_habit',
            applied: true,
            summary: 'Logged 2 times of Late nights',
            undo: 'u1',
            matched: <MatchedEntry>[
              (entry: 'tap', habit: late.id, at: at(23, 10)),
            ],
          ),
        ],
      ),
    ],
  ),
  'coach-asks': _Scene(
    _chat,
    now: at(13, 5),
    messages: <CoachMessage>[
      _said(at(13, 5), 'Chicken wrap'),
      _coach(at(13, 5), '26 g of protein.', meal: 'lunch'),
    ],
  ),
  'coach-off': _Scene(_chat),
  'food-day': _Scene(const FoodPage()),
  'food-empty': _Scene(const FoodPage(), meals: const <LoggedMeal>[]),
  'food-sheet': _Scene(
    const Homepage(),
    act: (WidgetTester t) =>
        _over(t, (BuildContext c) => unawaited(showFoodSheet(c))),
  ),
  'food-sheet-empty': _Scene(
    const Homepage(),
    state: const CoachState(),
    meals: const <LoggedMeal>[],
    act: (WidgetTester t) =>
        _over(t, (BuildContext c) => unawaited(showFoodSheet(c))),
  ),
  'food-logged': _Scene(
    const Homepage(),
    act: (WidgetTester t) async {
      await _over(t, (BuildContext c) => unawaited(showFoodSheet(c)));
      await t.tap(find.text('Energy drink'));
      await _settle(t);
    },
  ),
  'saved-food': _Scene(const SavedFoodPage(name: 'Energy drink')),
  'settings': _Scene(
    const TrainCoachSettingsPage(),
    state: eventState(unshared: <String>{'junk'}),
    act: (WidgetTester t) => _foot(t, find.text('Coffee')),
  ),
  'habit-form': _Scene(
    ViceForm(vice: energy),
    act: (WidgetTester t) => _foot(t, find.text(ViceForm.usualFoodLabel)),
  ),
  'habit-form-none': _Scene(
    ViceForm(vice: alcohol),
    act: (WidgetTester t) => _foot(t, find.text(ViceForm.usualFoodLabel)),
  ),
};

Future<void> _foot(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f), alignment: 0.3);
  await _settle(t);
}

List<Override> _overrides(_Scene s) {
  final CoachState state =
      s.state ??
      eventState(
        undos: <UndoRecord>[
          UndoRecord(
            id: 'u1',
            at: s.now,
            until: DateTime(2026, 12, 16),
            summary: 'Logged a meal',
            changes: const <String, Object?>{},
          ),
        ],
      );
  final List<LoggedMeal> meals = <LoggedMeal>[
    for (final LoggedMeal m in s.meals ?? mealsOfDay())
      if (!s.bare || m.id != 'drink') m,
  ];
  final List<ViceActivity> entries = entriesAt(s.now, second: s.second);
  return <Override>[
    ...foodOverrides(log: meals, state: state),
    intakeCoachStateProvider.overrideWithValue(AsyncData<CoachState>(state)),
    oneEventProvider.overrideWithValue(FakeOneEvent(logged: drinkMeal())),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
    ...habitOverrides(habits),
    viceActivityDayProvider.overrideWith(
      (ref, DateTime day) => AsyncData<List<ViceActivity>>(
        day == eventDay ? entries : <ViceActivity>[],
      ),
    ),
    viceActivityProvider.overrideWith(
      (ref, String id) => AsyncData<ViceActivity?>(
        entries.where((ViceActivity a) => a.id == id).firstOrNull,
      ),
    ),
    viceActivityGraphProvider.overrideWith(
      (ref, ViceActivityGraphQuery q) =>
          const AsyncData<List<ViceActivity>>(<ViceActivity>[]),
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
      identical(s, _scenes['coach-off'])
          ? null
          : (Map<String, Object?> data, Duration t) async => null,
    ),
    claudeAllowedProvider.overrideWithValue(true),
  ];
}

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
                  theme: appTheme(Brightness.light, renderTheme),
                  darkTheme: appTheme(Brightness.dark, renderTheme),
                  builder: (BuildContext context, Widget? child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(alwaysUse24HourFormat: true),
                    child: renderSkinned(context, child),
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
