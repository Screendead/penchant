// What's still in you, on a synthetic day: stills of Today, its sheet and the
// Preview switch in Paper light and dark, Terminal, larger text and 320 pt,
// Today with the bands in their own rings and in one shared lane, side by side
// (today-<layout>-<look>.png), and the demo's scenes captured every 16 ms for
// tools/in-your-system-video.sh:
//   flutter test test/in_your_system_frames_render_test.dart --dart-define=RENDER_DIR=<dir>
// Stills go to <dir>/<name>.png, each scene to <dir>/<scene>/frame-NNN.png.
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/body_load/body_load_band.dart';
import 'package:tracker/body_load/body_load_preview.dart';
import 'package:tracker/body_load/body_load_settings.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/main.dart';
import 'package:tracker/mood/mood_prompt_settings.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/package_info_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/settings.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/vice_tracker.dart';

import 'check_in_test.dart' show FakeCheckInScheduler;
import 'fake_account.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'render_fonts.dart';
import 'trends_harness.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 15, 21, 30);
final DateTime _today = DateTime(2026, 12, 15);

final Vice _coffee = Vice(
  id: 'coffee',
  name: 'Coffee',
  unit: Unit.item,
  unitLabel: 'cups',
  unitSingular: 'cup',
  ownerID: ownerID,
  createdAt: Timestamp.fromMillisecondsSinceEpoch(0),
  archived: false,
  strength: const HabitStrength.caffeine(caffeineMg: 95),
);

final Vice _wine = Vice(
  id: 'wine',
  name: 'Wine',
  unit: Unit.drink,
  unitLabel: 'glasses',
  unitSingular: 'glass',
  ownerID: ownerID,
  createdAt: Timestamp.fromMillisecondsSinceEpoch(1000),
  archived: false,
  strength: const HabitStrength.alcohol(
    unit: StrengthUnit.ukUnit,
    servingMl: 175,
    abv: 12.5,
  ),
);

final List<Vice> _vices = <Vice>[_coffee, _wine];

// Three coffees and two glasses of wine.
List<ViceActivity> _entries(DateTime day) => day != _today
    ? const <ViceActivity>[]
    : <ViceActivity>[
        for (final (Vice v, int minute, int n) in <(Vice, int, int)>[
          (_coffee, 8 * 60 + 10, 1),
          (_coffee, 10 * 60 + 30, 1),
          (_coffee, 15 * 60 + 45, 1),
          (_wine, 19 * 60 + 30, 1),
          (_wine, 20 * 60 + 45, 1),
        ])
          fakeActivity(v.id, n, day.add(Duration(minutes: minute))),
      ];

// The month before: three or four coffees a day, wine on some evenings.
final AsyncValue<List<ViceActivity>> Function(ViceActivityGraphQuery) _graph =
    inRange(<ViceActivity>[
      ..._entries(_today),
      for (int ago = 1; ago <= 400; ago++) ...<ViceActivity>[
        for (int i = 0; i < 3 + ago % 2; i++)
          fakeActivity(
            _coffee.id,
            1,
            _today
                .subtract(Duration(days: ago))
                .add(Duration(hours: 8 + i * 3)),
          ),
        if (ago % 3 == 0)
          fakeActivity(
            _wine.id,
            1 + ago % 2,
            _today.subtract(Duration(days: ago)).add(const Duration(hours: 20)),
          ),
      ],
    ]);

List<Override> _overrides() => <Override>[
  ...habitOverrides(_vices),
  userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
  userProfileProvider.overrideWith(
    (ref) => Stream<User?>.value(FakeUser(ownerID)),
  ),
  accountProvider.overrideWithValue(FakeAccount()),
  exportShareProvider.overrideWithValue(FakeExportShare()),
  packageInfoProvider.overrideWith(
    (ref) async => PackageInfo(
      appName: 'Penchant',
      packageName: 'penchant',
      version: '0.2.0',
      buildNumber: '212',
    ),
  ),
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
  memoryJournal(),
  viceActivityDayProvider.overrideWith(
    (ref, DateTime day) => AsyncData(_entries(day)),
  ),
  viceActivityGraphProvider.overrideWith(
    (ref, ViceActivityGraphQuery query) => _graph(query),
  ),
  trainingProfileProvider.overrideWithValue(
    const AsyncData<TrainingProfile?>(null),
  ),
  sessionLogsProvider.overrideWithValue(
    const AsyncData<List<SessionLog>>(<SessionLog>[]),
  ),
  everySessionLogProvider.overrideWithValue(
    const AsyncData<List<SessionLog>>(<SessionLog>[]),
  ),
  weighInsProvider.overrideWithValue(
    const AsyncData<List<LoggedWeighIn>>(<LoggedWeighIn>[]),
  ),
  bodyHealthProvider.overrideWith((ref) async => BodyHealth.none),
  coachStateProvider.overrideWithValue(const AsyncData<CoachState?>(null)),
  claudeAllowedProvider.overrideWithValue(true),
  calendarSourceProvider.overrideWithValue(null),
  watchWorkoutsProvider.overrideWithValue(null),
  liveWorkoutProvider.overrideWithValue(null),
  moodEntriesPerWeekProvider.overrideWithValue(14),
  nudgeSchedulerProvider.overrideWithValue(FakeCheckInScheduler()),
];

typedef _Look = ({
  String name,
  PenchantTheme theme,
  Brightness brightness,
  double width,
  double text,
});

final List<_Look> _looks = <_Look>[
  (
    name: 'light',
    theme: PenchantTheme.paper,
    brightness: Brightness.light,
    width: 390,
    text: 1,
  ),
  (
    name: 'dark',
    theme: PenchantTheme.paper,
    brightness: Brightness.dark,
    width: 390,
    text: 1,
  ),
  (
    name: 'terminal',
    theme: PenchantTheme.byId('terminal'),
    brightness: Brightness.dark,
    width: 390,
    text: 1,
  ),
  (
    name: 'text2x',
    theme: PenchantTheme.paper,
    brightness: Brightness.light,
    width: 390,
    text: 2,
  ),
  (
    name: '320-text2x',
    theme: PenchantTheme.paper,
    brightness: Brightness.light,
    width: 320,
    text: 2,
  ),
];

Future<GlobalKey> _pump(
  WidgetTester tester,
  Widget home, {
  required _Look look,
  bool on = true,
  bool reduced = false,
  BandLayout layout = BandLayout.rings,
}) async {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(look.width * 2, 844 * 2);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{
    BodyLoadPreview.enabledKey: on,
  });
  final bool skinned = look.theme.id != PenchantTheme.paper.id;
  final GlobalKey frame = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: <Override>[
        ..._overrides(),
        bandLayoutProvider.overrideWithValue(layout),
      ],
      child: RepaintBoundary(
        key: frame,
        child: MediaQuery(
          data: MediaQueryData(
            size: Size(look.width, 844),
            devicePixelRatio: 2,
            disableAnimations: reduced,
            alwaysUse24HourFormat: true,
            textScaler: TextScaler.linear(look.text),
            platformBrightness: look.brightness,
          ),
          child: MaterialApp(
            onGenerateRoute: generateRoute,
            debugShowCheckedModeBanner: false,
            theme: appTheme(look.brightness, look.theme),
            builder: skinned
                ? (BuildContext context, Widget? child) =>
                      SkinHost(child: child!)
                : null,
            home: home,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return frame;
}

const Widget _todayPage = Scaffold(body: SafeArea(child: ViceTracker()));

Future<void> _still(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  await Directory(_dir).create(recursive: true);
  await File('$_dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
});

Future<void> Function() _recorder(
  WidgetTester tester,
  GlobalKey frame,
  String scene,
) {
  final Directory out = Directory('$_dir/$scene')..createSync(recursive: true);
  int n = 0;
  return () => tester.runAsync(() async {
    final ui.Image image =
        await (frame.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
    final ByteData? png = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    await File(
      '${out.path}/frame-${(n++).toString().padLeft(3, '0')}.png',
    ).writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _frames(
  WidgetTester tester,
  Future<void> Function() capture,
  int count,
) async {
  for (int i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await capture();
  }
}

Finder get _coffeeLine =>
    find.byKey(const ValueKey<String>('body-load-coffee'));

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Future<void> _scrollToPreview(WidgetTester tester) async {
  final Finder label = find.textContaining(
    RegExp(BodyLoadSettingsCopy.label, caseSensitive: false),
  );
  await tester.scrollUntilVisible(
    label,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(label), alignment: 0.45);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRenderFonts);

  for (final _Look look in _looks) {
    testWidgets('Today and its sheet, ${look.name}', (
      WidgetTester tester,
    ) async {
      await withClock(Clock.fixed(_now), () async {
        final GlobalKey frame = await _pump(tester, _todayPage, look: look);
        expect(_coffeeLine, findsOneWidget);
        expect(tester.takeException(), isNull);
        await _still(tester, frame, 'today-${look.name}');
        await tester.tap(_coffeeLine);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _still(tester, frame, 'sheet-coffee-${look.name}');
        Navigator.of(tester.element(find.text('Coffee still in you'))).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey<String>('body-load-wine')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _still(tester, frame, 'sheet-wine-${look.name}');
      });
    }, skip: _dir.isEmpty);

    testWidgets('Settings Preview, ${look.name}', (WidgetTester tester) async {
      await withClock(Clock.fixed(_now), () async {
        final GlobalKey frame = await _pump(
          tester,
          const Settings(),
          look: look,
        );
        await _scrollToPreview(tester);
        expect(tester.takeException(), isNull);
        await _still(tester, frame, 'settings-${look.name}');
      });
    }, skip: _dir.isEmpty);
  }

  for (final BandLayout layout in BandLayout.values) {
    for (final _Look look in _looks.take(3)) {
      testWidgets('Today, ${layout.name} bands, ${look.name}', (
        WidgetTester tester,
      ) async {
        await withClock(Clock.fixed(_now), () async {
          final GlobalKey frame = await _pump(
            tester,
            _todayPage,
            look: look,
            layout: layout,
          );
          expect(tester.takeException(), isNull);
          await _still(tester, frame, 'today-${layout.name}-${look.name}');
        });
      }, skip: _dir.isEmpty);
    }
  }

  testWidgets('Today under reduce motion, the band fades in', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(_now), () async {
      final GlobalKey frame = await _pump(
        tester,
        _todayPage,
        look: _looks.first,
        on: false,
        reduced: true,
      );
      final Future<void> Function() capture = _recorder(
        tester,
        frame,
        'reduced',
      );
      await capture();
      await _container(tester).read(bodyLoadPreviewProvider.notifier).set(true);
      await _frames(tester, capture, 14);
      await tester.pumpAndSettle();
    });
  }, skip: _dir.isEmpty);

  // The demo: the switch in Settings, the bands sweeping in on Today, the
  // readout, the sheet, then Today in dark.
  testWidgets('demo scenes', (WidgetTester tester) async {
    await withClock(Clock.fixed(_now), () async {
      GlobalKey frame = await _pump(
        tester,
        const Settings(),
        look: _looks.first,
        on: false,
      );
      await _scrollToPreview(tester);
      Future<void> Function() capture = _recorder(tester, frame, 'a-settings');
      await capture();
      await tester.tap(
        find.textContaining(
          RegExp(BodyLoadSettingsCopy.label, caseSensitive: false),
        ),
      );
      await _frames(tester, capture, 30);
      await tester.pumpAndSettle();
      await capture();

      frame = await _pump(tester, _todayPage, look: _looks.first, on: false);
      capture = _recorder(tester, frame, 'b-today');
      await capture();
      await _container(tester).read(bodyLoadPreviewProvider.notifier).set(true);
      await _frames(tester, capture, 100);
      await tester.pumpAndSettle();
      await capture();

      capture = _recorder(tester, frame, 'c-sheet');
      await tester.tap(_coffeeLine);
      await _frames(tester, capture, 45);
      await tester.pumpAndSettle();
      await capture();

      frame = await _pump(tester, _todayPage, look: _looks[1]);
      capture = _recorder(tester, frame, 'd-dark');
      await capture();
    });
  }, skip: _dir.isEmpty);
}
