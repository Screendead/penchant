// The stills of the one-app pitch (docs/pitch/round-26): the two Todays as
// they are, the join, and three ways to put the two halves together. Every
// screen is made of the app's own widgets over one invented day
// (test/pitch_one_app/); nothing here ships. Skipped unless a directory is
// given:
//   flutter test test/pitch_one_app_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/widgets/log_fan.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'pitch_one_app/day.dart';
import 'pitch_one_app/join.dart';
import 'pitch_one_app/log_b.dart';
import 'pitch_one_app/today_b.dart';
import 'pitch_one_app/today_c.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

class _Scene {
  _Scene(
    this.home, {
    DateTime? now,
    this.size = const Size(390, 844),
    this.meals,
    this.drink = true,
    this.second = false,
    this.act,
    this.phone = true,
  }) : now = now ?? afternoon;

  final Widget home;
  final DateTime now;
  final Size size;

  /// What the coach's own food log holds; the whole day's when null.
  final List<Eaten>? meals;
  final bool drink;
  final bool second;
  final Future<void> Function(WidgetTester tester)? act;
  final bool phone;
}

// Thirty days of each habit for the Trends strip, the same on every run.
List<ViceActivity> _history(String id, DateTime from, DateTime to) {
  int seed = id.length * 7919;
  int next(int bound) =>
      (seed = (seed * 1103515245 + 12345) & 0x7fffffff) ~/ 65536 % bound;
  return <ViceActivity>[
    for (
      DateTime d = from;
      d.isBefore(to) && d.isBefore(today);
      d = DateTime(d.year, d.month, d.day + 1)
    )
      for (int i = 0, n = 1 + next(3); i < n; i++)
        fakeActivity(id, 1, d.add(Duration(hours: 8 + 3 * i))),
    for (final ViceActivity a in activitiesAt(afternoon))
      if (a.viceID == id) a,
  ];
}

List<Override> _overrides(_Scene s) {
  final User user = FakeUser(ownerID);
  return <Override>[
    userProvider.overrideWith((ref) => Stream<User?>.value(user)),
    offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
    memoryJournal(),
    viceListProvider.overrideWith((ref) => AsyncData<List<Vice>>(habits)),
    unarchivedViceListProvider.overrideWith(
      (ref) => AsyncData<List<Vice>>(habits),
    ),
    viceActivityDayProvider.overrideWith(
      (ref, DateTime day) => AsyncData<List<ViceActivity>>(
        day == today
            ? activitiesAt(s.now, drink: s.drink, second: s.second)
            : <ViceActivity>[],
      ),
    ),
    viceActivityGraphProvider.overrideWith(
      (ref, ViceActivityGraphQuery q) =>
          AsyncData<List<ViceActivity>>(_history(q.viceID, q.start, q.end)),
    ),
    sealerProvider.overrideWithValue(FakeSealer()),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(profile),
    ),
    sessionLogsProvider.overrideWithValue(
      AsyncData<List<SessionLog>>(earlierSessions),
    ),
    everySessionLogProvider.overrideWithValue(
      AsyncData<List<SessionLog>>(earlierSessions),
    ),
    coachStateProvider.overrideWithValue(
      AsyncData<CoachState?>(
        CoachState(
          intake: IntakeState(finishedAt: DateTime(2026, 11, 20)),
          closedThrough: DateTime(2026, 12, 8),
        ),
      ),
    ),
    mealsProvider.overrideWithValue(
      AsyncData<List<LoggedMeal>>(<LoggedMeal>[
        for (final Eaten e in s.meals ?? eaten) e.meal,
      ]),
    ),
    coachMessagesProvider.overrideWithValue(
      AsyncData<List<StoredMessage>>(<StoredMessage>[
        StoredMessage(
          'm1',
          CoachMessage(
            role: MessageRole.coach,
            at: at(9, 30),
            trigger: CoachTrigger.message,
            text: coachWords,
          ),
        ),
      ]),
    ),
    coachCallProvider.overrideWithValue(
      (Map<String, Object?> data, Duration timeout) async => null,
    ),
    readinessProvider.overrideWithValue(const Readiness.unknown()),
    claudeAllowedProvider.overrideWithValue(true),
    watchWorkoutsProvider.overrideWithValue(null),
    liveWorkoutProvider.overrideWithValue(FakeLiveWorkout()),
  ];
}

const Size _mac = Size(1280, 800);

final Map<String, _Scene> _scenes = <String, _Scene>{
  // What the coach has not been told is not in its log: the coffees and the
  // drink are entries on the dial and nowhere else.
  'now-tracker': _Scene(const Homepage()),
  'now-train': _Scene(
    const TrainPage(place: TrainPlace.today),
    meals: <Eaten>[porridge, lunch],
  ),
  'tap-fan': _Scene(
    const Homepage(),
    now: drinkAt,
    drink: false,
    act: (WidgetTester t) async {
      await t.tap(find.byType(LogButton));
      await _settle(t);
    },
  ),
  'tap-bar': _Scene(
    const Homepage(),
    now: drinkAt,
    act: (WidgetTester t) => _bar(
      t,
      joinBar(
        what: '1 can of Energy drinks',
        detail: 'Your usual: $drinkKcal, $drinkCaffeine. Also 1 Junk food.',
        steps: const <String>['Change', 'What was going on?'],
      ),
    ),
  ),
  'tap-entry': _Scene(
    const Homepage(),
    act: (WidgetTester t) => _sheet(t, const EntryWithFood()),
  ),
  'food-day': _Scene(const FoodDayCounted()),
  'ask-once': _Scene(
    const Homepage(),
    now: drinkAt,
    act: (WidgetTester t) => _sheet(t, const CountsAs()),
  ),
  'coach-told': _Scene(const CoachTold(matched: false), now: drinkAt),
  'coach-matched': _Scene(const CoachTold(matched: true), now: at(14, 25)),
  'tap-second': _Scene(
    const Homepage(),
    now: at(14, 20),
    second: true,
    act: (WidgetTester t) => _bar(
      t,
      joinBar(
        what: '1 can of Energy drinks',
        detail: 'Your coach has one at 14:10.',
        steps: const <String>['Same one', 'What was going on?'],
      ),
    ),
  ),
  'a-train': _Scene(
    const TrainPage(place: TrainPlace.today),
    act: (WidgetTester t) async {
      await t.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -372),
      );
      await _settle(t);
    },
  ),
  'b-today': _Scene(const TodayB()),
  'b-today-end': _Scene(
    const TodayB(),
    act: (WidgetTester t) async {
      await t.drag(find.byType(ListView).first, const Offset(0, -600));
      await t.pump(const Duration(seconds: 1));
    },
  ),
  'b-today-mac': _Scene(const TodayB(), size: _mac, phone: false),
  'b-log': _Scene(const LogOpen()),
  'b-log-food': _Scene(
    const TodayB(),
    act: (WidgetTester t) => _sheet(t, const FoodPicker()),
  ),
  'c-today': _Scene(const TodayC()),
};

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _bar(WidgetTester tester, SnackBar bar) async {
  ScaffoldMessenger.of(
    tester.element(find.byType(LogButton)),
  ).showSnackBar(bar);
  await _settle(tester);
}

// A sheet over the screen, as the amount sheet opens.
Future<void> _sheet(WidgetTester tester, Widget sheet) async {
  showModalBottomSheet<void>(
    context: tester.element(find.byType(Scaffold).first),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => sheet,
  ).ignore();
  await _settle(tester);
}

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
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final MapEntry<String, _Scene>(key: name, value: scene)
      in _scenes.entries) {
    for (final Brightness look in Brightness.values) {
      testWidgets('one app, $name, ${look.name}', (WidgetTester tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = scene.size * 2;
        if (scene.phone) {
          tester.view.padding = const FakeViewPadding(
            top: 47 * 2,
            bottom: 34 * 2,
          );
        }
        tester.platformDispatcher.platformBrightnessTestValue = look;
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
          for (int i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await scene.act?.call(tester);
          expect(tester.takeException(), isNull);
          await _shoot(tester, frame, '$name-${look.name}');
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 10));
        });
      }, skip: _dir.isEmpty);
    }
  }
}
