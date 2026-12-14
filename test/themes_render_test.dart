// Every theme on Today, Training and Food, in light and dark, Settings ›
// Appearance's picker (also at twice the text size), and two frame
// sequences at 30 fps: Midwinter's snow, and the picker cross-fading from
// Paper to Midwinter. Skipped unless a directory is given:
//   flutter test test/themes_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/appearance_settings.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'render_fonts.dart';
import 'shell_harness.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A Wednesday afternoon in December.
final DateTime _now = DateTime(2026, 12, 9, 15, 30);
final DateTime _today = startOfDay(_now);

final List<Vice> _habits = <Vice>[
  fakeVice('coffee', name: 'Coffee', unit: Unit.drink),
  fakeVice('takeaway', name: 'Takeaway'),
  fakeVice('alcohol', name: 'Alcohol', unit: Unit.drink),
  fakeVice('late', name: 'Late nights', unit: Unit.time),
  fakeVice('scroll', name: 'Doomscrolling', unit: Unit.minute),
];

// Habit, minute of the day, quantity: a morning and an afternoon so far.
const List<(int, int, int)> _day = <(int, int, int)>[
  (3, 40, 1),
  (0, 425, 1),
  (4, 440, 15),
  (0, 580, 1),
  (0, 595, 1),
  (4, 750, 20),
  (1, 770, 2),
  (0, 795, 1),
  (4, 870, 10),
];

List<ViceActivity> _entries(DateTime day) => day == _today
    ? <ViceActivity>[
        for (final (int h, int minute, int q) in _day)
          fakeActivity(_habits[h].id, q, day.add(Duration(minutes: minute))),
      ]
    : const <ViceActivity>[];

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 12, 7, 8),
  startedOn: DateTime(2026, 11, 2),
  birthYear: 1990,
  startWeek: 6,
  weekdays: const <int>{1, 2, 3, 5, 6},
  equipment: const <Equipment>{Equipment.dumbbells},
);

final List<LoggedMeal> _meals = <LoggedMeal>[
  for (final (String text, int hour, int protein, int kcal)
      in <(String, int, int, int)>[
        ('Porridge with berries and yoghurt', 8, 18, 420),
        ('Chicken and rice bowl', 13, 42, 640),
        ('Apple and a handful of almonds', 16, 7, 260),
      ])
    LoggedMeal(
      plainMeal(
        day: _today,
        text: text,
        at: _today.add(Duration(hours: hour)),
        proteinG: protein,
        kcal: kcal,
      ),
      createdAt: _today.add(Duration(hours: hour)),
      id: text,
    ),
];

List<Override> _overrides(TrainPlace place) {
  final User user = FakeUser('someone');
  return <Override>[
    userProvider.overrideWith((ref) => Stream<User?>.value(user)),
    offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
    memoryJournal(),
    ...shellOverrides(place: place, habits: _habits, days: _entries),
    sealerProvider.overrideWithValue(FakeSealer()),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(_profile),
    ),
    sessionLogsProvider.overrideWithValue(
      const AsyncData<List<SessionLog>>(<SessionLog>[]),
    ),
    everySessionLogProvider.overrideWithValue(
      const AsyncData<List<SessionLog>>(<SessionLog>[]),
    ),
    coachStateProvider.overrideWithValue(const AsyncData<CoachState?>(null)),
    mealsProvider.overrideWithValue(AsyncData<List<LoggedMeal>>(_meals)),
    coachMessagesProvider.overrideWithValue(
      const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
    ),
    coachCallProvider.overrideWithValue(null),
    readinessProvider.overrideWithValue(const Readiness.unknown()),
    claudeAllowedProvider.overrideWithValue(false),
    watchWorkoutsProvider.overrideWithValue(null),
    liveWorkoutProvider.overrideWithValue(null),
  ];
}

void _frame(WidgetTester tester, Brightness brightness, double textScale) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

// The app as main.dart builds it: the chosen theme, cross-fading on a change.
Widget _app(GlobalKey frame, Widget home) => RepaintBoundary(
  key: frame,
  child: Consumer(
    builder: (BuildContext context, WidgetRef ref, _) {
      final PenchantTheme theme = ref.watch(themeChoiceProvider);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light, theme),
        darkTheme: appTheme(Brightness.dark, theme),
        themeAnimationDuration: DialMotion.fadeThrough,
        home: home,
      );
    },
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

Future<void> _choose(WidgetTester tester, PenchantTheme theme) async {
  final ProviderContainer container = ProviderScope.containerOf(
    tester.element(find.byType(Consumer).first),
  );
  await container.read(themeChoiceProvider.notifier).choose(theme);
}

void main() {
  setUpAll(loadRenderFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final PenchantTheme theme in PenchantTheme.all) {
    for (final Brightness brightness in Brightness.values) {
      for (final TrainPlace place in <TrainPlace>[
        TrainPlace.today,
        TrainPlace.training,
        TrainPlace.food,
      ]) {
        testWidgets('${theme.name}, ${place.label}, ${brightness.name}', (
          WidgetTester tester,
        ) async {
          SharedPreferences.setMockInitialValues(<String, Object>{
            ThemeChoice.key: theme.id,
          });
          _frame(tester, brightness, 1);
          final GlobalKey frame = GlobalKey();
          await withClock(Clock.fixed(_now), () async {
            await tester.pumpWidget(
              ProviderScope(
                overrides: _overrides(place),
                child: _app(frame, const Homepage()),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(seconds: 2));
            await tester.pump(const Duration(seconds: 1));
            await _shoot(
              tester,
              frame,
              '${theme.id}-${place.name}-${brightness.name}',
            );
          });
        }, skip: _dir.isEmpty);
      }
    }
  }

  for (final (String look, Brightness brightness, double scale)
      in <(String, Brightness, double)>[
        ('light', Brightness.light, 1),
        ('dark', Brightness.dark, 1),
        ('large', Brightness.light, 2),
        ('large-dark', Brightness.dark, 2),
      ]) {
    for (final PenchantTheme theme in <PenchantTheme>[
      PenchantTheme.paper,
      PenchantTheme.midwinter,
    ]) {
      testWidgets('the picker, ${theme.name}, $look', (
        WidgetTester tester,
      ) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          ThemeChoice.key: theme.id,
        });
        _frame(tester, brightness, scale);
        final GlobalKey frame = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(child: _app(frame, const AppearanceSettings())),
        );
        await tester.pumpAndSettle();
        await _shoot(tester, frame, 'picker-${theme.id}-$look');
      }, skip: _dir.isEmpty);
    }
  }

  testWidgets('Midwinter Today at twice the text size', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      ThemeChoice.key: PenchantTheme.midwinter.id,
    });
    _frame(tester, Brightness.dark, 2);
    final GlobalKey frame = GlobalKey();
    await withClock(Clock.fixed(_now), () async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(TrainPlace.today),
          child: _app(frame, const Homepage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      await _shoot(tester, frame, 'midwinter-today-large-dark');
    });
  }, skip: _dir.isEmpty);

  // Two seconds of snow on Today, 30 frames a second.
  testWidgets('Midwinter snow, frames', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      ThemeChoice.key: PenchantTheme.midwinter.id,
    });
    _frame(tester, Brightness.dark, 1);
    final GlobalKey frame = GlobalKey();
    // The afternoon's clock, running with the test's time so the snow moves.
    final Clock fake = tester.binding.clock;
    final DateTime start = fake.now();
    await withClock(
      Clock(() => _now.add(fake.now().difference(start))),
      () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(TrainPlace.today),
            child: _app(frame, const Homepage()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        for (int i = 0; i < 60; i++) {
          await _shoot(tester, frame, 'frames-snow/${'$i'.padLeft(3, '0')}');
          await tester.pump(const Duration(microseconds: 1000000 ~/ 30));
        }
      },
    );
  }, skip: _dir.isEmpty);

  // The picker as Midwinter is tapped: a beat on Paper, the cross-fade, and
  // a beat on Midwinter, 30 frames a second.
  for (final Brightness brightness in Brightness.values) {
    testWidgets('the cross-fade, frames, ${brightness.name}', (
      WidgetTester tester,
    ) async {
      _frame(tester, brightness, 1);
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(child: _app(frame, const AppearanceSettings())),
      );
      await tester.pumpAndSettle();
      const Duration step = Duration(microseconds: 1000000 ~/ 30);
      int n = 0;
      Future<void> shot() => _shoot(
        tester,
        frame,
        'frames-crossfade-${brightness.name}/${'${n++}'.padLeft(3, '0')}',
      );
      for (int i = 0; i < 8; i++) {
        await shot();
        await tester.pump(step);
      }
      await tester.tap(find.text(PenchantTheme.midwinter.name));
      await _choose(tester, PenchantTheme.midwinter);
      await tester.pump();
      for (int i = 0; i < 22; i++) {
        await shot();
        await tester.pump(step);
      }
    }, skip: _dir.isEmpty);
  }
}
