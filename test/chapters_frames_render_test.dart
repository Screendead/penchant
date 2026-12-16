// Chapters for Jack's call: stills of the page and a chapter's detail at
// 390x844 (light, dark, Terminal, twice the text, too little history, no
// key), and the demo played frame by frame at 60 fps from the Penchant menu.
// A synthetic 18 months: Gym, Wine and Coffee, Train sessions and weigh-ins,
// with planted eras. Skipped unless a directory is given:
//   flutter test test/chapters_frames_render_test.dart --dart-define=RENDER_DIR=<dir>
// Stills land in <dir>/, the demo's frames in <dir>/demo/frame-NNNN.png.
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/chapters/chapters_page.dart';
import 'package:tracker/chapters/chapters_preview.dart';
import 'package:tracker/chapters/chapters_provider.dart';
import 'package:tracker/chapters/chapters_math.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/skins/themes/terminal.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/main.dart' show generateRoute;
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/watch_workouts.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'render_fonts.dart';
import 'shell_harness.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _today = DateTime(2026, 12, 16);

Vice _habit(String id, String name, Unit unit, int order, {String? many}) =>
    Vice(
      id: id,
      name: name,
      unit: unit,
      unitLabel: many,
      ownerID: ownerID,
      createdAt: Timestamp.fromDate(DateTime.utc(2025, 6, order)),
      archived: false,
    );

final List<Vice> _habits = <Vice>[
  _habit('gym', 'Gym', Unit.time, 1),
  _habit('wine', 'Wine', Unit.drink, 2),
  _habit('coffee', 'Coffee', Unit.drink, 3, many: 'cups'),
];

// Each era's weekly levels: Gym visits, glasses of wine, cups of coffee,
// Train sessions done, and weight.
typedef _Era = ({
  DateTime from,
  double gym,
  double wine,
  double coffee,
  double sessions,
  double kg,
});

final List<_Era> _eras = <_Era>[
  (
    from: DateTime(2025, 6, 30),
    gym: 1.1,
    wine: 11,
    coffee: 14,
    sessions: 0,
    kg: 84.6,
  ),
  // Autumn: a little more coffee and wine, the faintest change.
  (
    from: DateTime(2025, 10, 13),
    gym: 1.0,
    wine: 12,
    coffee: 16.5,
    sessions: 0,
    kg: 84.9,
  ),
  // A training block.
  (
    from: DateTime(2026, 2, 2),
    gym: 1.1,
    wine: 8,
    coffee: 14,
    sessions: 3,
    kg: 83.7,
  ),
  // The block tails off into summer.
  (
    from: DateTime(2026, 5, 4),
    gym: 1.2,
    wine: 10,
    coffee: 15,
    sessions: 2.4,
    kg: 84.0,
  ),
  // A new job.
  (
    from: DateTime(2026, 8, 31),
    gym: 4,
    wine: 5,
    coffee: 17,
    sessions: 0.6,
    kg: 83.1,
  ),
  // December.
  (
    from: DateTime(2026, 11, 2),
    gym: 0.8,
    wine: 17,
    coffee: 12,
    sessions: 0.3,
    kg: 83.2,
  ),
];

_Era _eraOn(DateTime day) =>
    _eras.lastWhere((_Era e) => !day.isBefore(e.from), orElse: () => _eras[0]);

int _poisson(Random rng, double rate) {
  final double limit = exp(-rate);
  double p = rng.nextDouble();
  int k = 0;
  while (p > limit) {
    p *= rng.nextDouble();
    k++;
  }
  return k;
}

const SessionSnapshot _served = SessionSnapshot(
  key: 'n-w03-easy',
  spec: SessionSpec(
    kind: SessionKind.easy,
    title: 'Easy 30',
    groups: <GroupSpec>[],
  ),
  minutes: 40,
);

final ({
  List<ViceActivity> journal,
  List<SessionLog> sessions,
  List<LoggedWeighIn> weighIns,
})
_person = _build();

({
  List<ViceActivity> journal,
  List<SessionLog> sessions,
  List<LoggedWeighIn> weighIns,
})
_build() {
  final Random rng = Random(10);
  final List<ViceActivity> journal = <ViceActivity>[];
  final List<SessionLog> sessions = <SessionLog>[];
  final List<LoggedWeighIn> weighIns = <LoggedWeighIn>[];
  double kg = _eras.first.kg;
  for (
    DateTime day = _eras.first.from;
    !day.isAfter(_today);
    day = addDays(day, 1)
  ) {
    final _Era e = _eraOn(day);
    DateTime at(int hour, [int minute = 0]) =>
        DateTime(day.year, day.month, day.day, hour, minute);
    final bool weekend = day.weekday >= DateTime.friday;
    if (rng.nextDouble() < e.gym / 7) {
      journal.add(fakeActivity('gym', 1, at(18)));
    }
    final int wine = _poisson(rng, e.wine / 7 * (weekend ? 1.6 : 0.55));
    if (wine > 0) journal.add(fakeActivity('wine', wine, at(20, 30)));
    final int coffee = _poisson(rng, e.coffee / 7);
    if (coffee > 0) journal.add(fakeActivity('coffee', coffee, at(8, 15)));
    if (<int>[
          DateTime.monday,
          DateTime.wednesday,
          DateTime.friday,
        ].contains(day.weekday) &&
        rng.nextDouble() < e.sessions / 3) {
      sessions.add(
        SessionLog(
          id: 's-${day.toIso8601String()}',
          sessionKey: _served.key,
          plannedFor: day,
          outcome: SessionOutcome.done,
          served: _served,
          startedAt: at(7),
          loggedAt: at(7, 42),
        ),
      );
    }
    // Weight eases towards its era's level over about a week.
    kg += (e.kg - kg) * 0.2;
    final bool holiday =
        day.isAfter(DateTime(2025, 8, 9)) &&
        day.isBefore(DateTime(2025, 8, 25));
    if (!holiday &&
        (day.weekday == DateTime.tuesday || day.weekday == DateTime.saturday) &&
        rng.nextDouble() < 0.8) {
      final double reading = kg + (rng.nextDouble() - 0.5) * 0.8;
      weighIns.add(
        LoggedWeighIn(
          WeighIn(at: at(7, 30), kg: (reading * 10).round() / 10),
          id: 'w-${day.toIso8601String()}',
          createdAt: at(7, 30),
        ),
      );
    }
  }
  return (journal: journal, sessions: sessions, weighIns: weighIns);
}

class _MemoryNames implements ChapterNameStore {
  _MemoryNames([Map<DateTime, String>? names])
    : names = names ?? <DateTime, String>{};

  Map<DateTime, String> names;

  @override
  Future<Map<DateTime, String>> load() async => Map.of(names);

  @override
  Future<void> save(Map<DateTime, String> next) async => names = Map.of(next);
}

List<Override> _chapterOverrides({
  ChapterNameStore? names,
  bool noKey = false,
  List<ViceActivity>? journal,
  bool offline = false,
}) => <Override>[
  todayProvider.overrideWith(() => FixedToday(_today)),
  viceActivityRangeProvider(
    insightsRange(_today),
  ).overrideWithValue(AsyncData(journal ?? _person.journal)),
  everySessionLogProvider.overrideWithValue(
    AsyncData(journal == null ? _person.sessions : const <SessionLog>[]),
  ),
  weighInsProvider.overrideWithValue(
    AsyncData(journal == null ? _person.weighIns : const <LoggedWeighIn>[]),
  ),
  trainingProfileProvider.overrideWithValue(const AsyncData(null)),
  segmenterProvider.overrideWithValue(
    (List<List<double?>> series) async => segmentWeeks(series),
  ),
  chapterNameStoreProvider.overrideWithValue(
    noKey ? null : names ?? _MemoryNames(),
  ),
  offlineProvider.overrideWithValue(AsyncData(offline)),
];

Future<GlobalKey> _pumpPage(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
  PenchantTheme theme = PenchantTheme.paper,
  List<Override> extra = const <Override>[],
  bool noKey = false,
  List<ViceActivity>? journal,
  bool offline = false,
}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(390 * 2, 844 * 2);
  tester.view.padding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final GlobalKey frame = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...habitOverrides(_habits),
        userProvider.overrideWith(
          (Ref ref) => Stream<User?>.value(FakeUser(ownerID)),
        ),
        ..._chapterOverrides(noKey: noKey, journal: journal, offline: offline),
        ...extra,
      ],
      child: RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light, theme),
          darkTheme: appTheme(Brightness.dark, theme),
          builder: (BuildContext context, Widget? child) =>
              theme == PenchantTheme.paper ? child! : SkinHost(child: child!),
          home: const ChaptersPage(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(seconds: 2));
  return frame;
}

Future<Uint8List> _png(
  WidgetTester tester,
  GlobalKey frame, {
  double ratio = 2,
}) async => (await tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: ratio);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}))!;

Future<void> _still(WidgetTester tester, GlobalKey frame, String name) async {
  final Uint8List bytes = await _png(tester, frame);
  await tester.runAsync(
    () => File(
      '$_dir/$name.png',
    ).create(recursive: true).then((File f) => f.writeAsBytes(bytes)),
  );
}

// A whole page, however long, as one still.
Future<void> _tall(WidgetTester tester, GlobalKey frame, String name) async {
  final double more = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .fold(
        0,
        (double most, ScrollableState s) =>
            max(most, s.position.maxScrollExtent),
      );
  tester.view.physicalSize = Size(390 * 2, (844 + more + 40) * 2);
  await tester.pump(const Duration(seconds: 1));
  await _still(tester, frame, name);
  tester.view.physicalSize = const Size(390 * 2, 844 * 2);
  await tester.pump(const Duration(seconds: 1));
}

/// The September chapter's card, by its first line.
Finder _september() => find.textContaining('Aug 31 to');

class _Reel {
  _Reel(this.tester, this.frame);

  final WidgetTester tester;
  GlobalKey frame;
  int _n = 0;
  Uint8List? _last;

  static const Duration tick = Duration(microseconds: 16667);

  Future<void> shoot() async {
    _last = await _png(tester, frame, ratio: 1);
    await _write(_last!);
  }

  Future<void> _write(Uint8List bytes) => tester
      .runAsync(
        () => File(
          '$_dir/demo/frame-${(_n++).toString().padLeft(4, '0')}.png',
        ).create(recursive: true).then((File f) => f.writeAsBytes(bytes)),
      )
      .then((_) {});

  /// [seconds] of motion, a frame every 60th of a second.
  Future<void> play(double seconds) async {
    for (int i = 0; i < (seconds * 60).round(); i++) {
      await tester.pump(tick);
      await shoot();
    }
  }

  /// [seconds] still: the last frame again.
  Future<void> hold(double seconds) async {
    await tester.pump(const Duration(milliseconds: 600));
    await shoot();
    for (int i = 1; i < (seconds * 60).round(); i++) {
      await _write(_last!);
    }
  }
}

List<Override> _homeOverrides() => <Override>[
  userProvider.overrideWith(
    (Ref ref) => Stream<User?>.value(FakeUser(ownerID)),
  ),
  trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
  memoryJournal(),
  sealerProvider.overrideWithValue(FakeSealer()),
  ...shellOverrides(
    habits: _habits,
    days: (DateTime day) => <ViceActivity>[
      for (final ViceActivity a in _person.journal)
        if (startOfDay(a.createdAt.toDate()) == startOfDay(day)) a,
    ],
  ),
  sessionLogsProvider.overrideWithValue(AsyncData(_person.sessions)),
  bodyHealthProvider.overrideWith((Ref ref) async => BodyHealth.none),
  claudeAllowedProvider.overrideWithValue(false),
  watchWorkoutsProvider.overrideWithValue(null),
  liveWorkoutProvider.overrideWithValue(null),
  ..._chapterOverrides(),
];

void main() {
  setUpAll(loadRenderFonts);
  setUp(
    () => SharedPreferences.setMockInitialValues(<String, Object>{
      ChaptersPreview.enabledKey: true,
    }),
  );

  for (final (String look, Brightness b, double scale, PenchantTheme theme)
      in <(String, Brightness, double, PenchantTheme)>[
        ('light', Brightness.light, 1, PenchantTheme.paper),
        ('dark', Brightness.dark, 1, PenchantTheme.paper),
        ('large', Brightness.light, 2, PenchantTheme.paper),
        ('large-dark', Brightness.dark, 2, PenchantTheme.paper),
        ('terminal', Brightness.dark, 1, terminalTheme),
      ]) {
    testWidgets('chapters and a chapter, $look', (WidgetTester tester) async {
      final GlobalKey frame = await _pumpPage(
        tester,
        brightness: b,
        textScale: scale,
        theme: theme,
      );
      await _still(tester, frame, 'chapters-$look');
      await _tall(tester, frame, 'chapters-all-$look');
      await tester.ensureVisible(_september());
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(_september());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await _still(tester, frame, 'chapter-$look');
      await _tall(tester, frame, 'chapter-all-$look');
    }, skip: _dir.isEmpty);
  }

  testWidgets('narrow, at twice the text', (WidgetTester tester) async {
    final GlobalKey frame = await _pumpPage(tester, textScale: 2);
    tester.view.physicalSize = const Size(320 * 2, 700 * 2);
    await tester.pump(const Duration(seconds: 1));
    await _still(tester, frame, 'chapters-320-large');
  }, skip: _dir.isEmpty);

  testWidgets('too little history, offline, and no key', (
    WidgetTester tester,
  ) async {
    final GlobalKey frame = await _pumpPage(
      tester,
      journal: <ViceActivity>[
        for (final ViceActivity a in _person.journal)
          if (a.createdAt.toDate().isAfter(DateTime(2026, 10, 1))) a,
      ],
    );
    await _still(tester, frame, 'chapters-too-soon-light');
    final GlobalKey dark = await _pumpPage(
      tester,
      brightness: Brightness.dark,
      offline: true,
      noKey: true,
    );
    await _still(tester, dark, 'chapters-offline-dark');
    await tester.ensureVisible(_september());
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(_september());
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await _still(tester, dark, 'chapter-no-key-dark');
  }, skip: _dir.isEmpty);

  testWidgets('the demo, frame by frame', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.padding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final GlobalKey frame = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: _homeOverrides(),
        child: RepaintBoundary(
          key: frame,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme(Brightness.light),
            darkTheme: appTheme(Brightness.dark),
            onGenerateRoute: generateRoute,
            home: const Homepage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 2));
    final _Reel reel = _Reel(tester, frame);

    // 0-3 s: the menu opens; Chapters is tapped.
    await reel.hold(0.6);
    await tester.tap(find.byKey(Homepage.menuKey));
    await reel.play(0.6);
    await reel.hold(1.2);
    await tester.tap(find.text(ChaptersPage.menuItem));
    // 3-10 s: the timeline draws in, newest first.
    await reel.play(1.6);
    await reel.hold(5.4);
    // 10-16 s: down to an older chapter and its dashed maybe.
    final Finder scroll = find.byType(Scrollable).last;
    final TestGesture drag = await tester.startGesture(
      tester.getCenter(scroll),
    );
    for (int i = 0; i < 40; i++) {
      await drag.moveBy(const Offset(0, -24));
      await tester.pump(_Reel.tick);
      await reel.shoot();
    }
    await drag.up();
    await reel.play(1.2);
    await reel.hold(2.6);
    // Back up to the September chapter.
    final double back = tester.getTopLeft(_september()).dy - 160;
    final TestGesture up = await tester.startGesture(tester.getCenter(scroll));
    for (int i = 0; i < 30; i++) {
      await up.moveBy(Offset(0, -back / 30));
      await tester.pump(_Reel.tick);
      await reel.shoot();
    }
    await up.up();
    await reel.play(0.8);
    await reel.hold(0.6);
    // 16-24 s: its detail; it is named, and the card takes the name.
    await tester.tap(_september());
    await reel.play(0.7);
    await reel.hold(1.4);
    await tester.tap(find.byType(TextField));
    await reel.play(0.3);
    const String typed = 'New job';
    for (int i = 1; i <= typed.length; i++) {
      await tester.enterText(find.byType(TextField), typed.substring(0, i));
      await reel.play(0.14);
    }
    await reel.hold(0.8);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await reel.play(0.3);
    await tester.tap(find.byTooltip('Back'));
    await reel.play(0.7);
    await reel.hold(2);

    // 24-28 s: the same page in dark, at twice the text.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    final GlobalKey second = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey<String>('dark, twice the text'),
        overrides: <Override>[
          ...habitOverrides(_habits),
          userProvider.overrideWith(
            (Ref ref) => Stream<User?>.value(FakeUser(ownerID)),
          ),
          ..._chapterOverrides(
            names: _MemoryNames(<DateTime, String>{
              DateTime(2026, 8, 31): typed,
            }),
          ),
        ],
        child: RepaintBoundary(
          key: second,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme(Brightness.light),
            darkTheme: appTheme(Brightness.dark),
            home: const ChaptersPage(),
          ),
        ),
      ),
    );
    reel.frame = second;
    await reel.play(1.4);
    await reel.hold(2.6);
  }, skip: _dir.isEmpty);
}
