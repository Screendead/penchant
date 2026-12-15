// Renders Your year's cards at 390x844 in light and dark, each at large text,
// and two frame sequences at 30 fps (the cover's dial drawing in, and a step
// to the next card). Skipped unless a directory is given:
//   flutter test test/year_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/skins/themes/lava.dart';
import 'package:tracker/design/skins/themes/neon.dart';
import 'package:tracker/design/skins/themes/terminal.dart';
import 'package:tracker/design/themes.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights_page.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/year/year_page.dart';

import 'fakes.dart';
import 'insights_harness.dart';
import 'render_fonts.dart';
import 'render_theme.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _today = DateTime(2026, 12, 14, 20);

Vice _vice(
  String id,
  String name,
  Unit unit,
  int order, {
  bool archived = false,
}) => Vice(
  id: id,
  name: name,
  unit: unit,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2025, 1, order)),
  archived: archived,
);

final List<Vice> _habits = <Vice>[
  _vice('coffee', 'Coffee', Unit.drink, 1),
  _vice('takeaway', 'Takeaway', Unit.item, 2),
  _vice('alcohol', 'Alcohol', Unit.drink, 3),
  _vice('late', 'Late nights', Unit.time, 4),
];

// A year with seasons: coffee heavier in the dark months and easing through
// spring, drinks on weekends with a summer lull and a December rise,
// takeaway a couple of times a week, late nights now and then.
List<ViceActivity> _journal(DateTime from) {
  final Random rng = Random(2026);
  final List<ViceActivity> out = <ViceActivity>[];
  for (
    DateTime day = from;
    !day.isAfter(_today);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    final double season = cos(2 * pi * (day.month - 1 + day.day / 31) / 12);
    final bool weekend = day.weekday >= DateTime.friday;
    void add(String id, int n, int hour) {
      if (n > 0) {
        out.add(
          fakeActivity(id, n, DateTime(day.year, day.month, day.day, hour)),
        );
      }
    }

    add('coffee', (1.3 + 1.3 * season + rng.nextDouble() * 1.9).floor(), 9);
    if (weekend || rng.nextDouble() < 0.12) {
      final double lull = day.month >= 6 && day.month <= 8 ? 0.45 : 1;
      final double rise = day.month == 12 ? 1.8 : 1;
      add('alcohol', (rng.nextDouble() * 3.2 * lull * rise).round(), 21);
    }
    if (rng.nextDouble() < 0.27) add('takeaway', 1 + rng.nextInt(2), 19);
    if (rng.nextDouble() < (weekend ? 0.3 : 0.06)) add('late', 1, 1);
  }
  return out;
}

// Four more habits, one archived in the summer, for a crowded cover.
final List<Vice> _many = <Vice>[
  ..._habits,
  _vice('tea', 'Tea', Unit.drink, 5),
  _vice('sweets', 'Sweets', Unit.item, 6, archived: true),
  _vice('energy', 'Energy drinks', Unit.drink, 7),
  _vice('scroll', 'Doomscrolling', Unit.minute, 8),
];

List<ViceActivity> _more() {
  final Random rng = Random(8);
  final List<ViceActivity> out = <ViceActivity>[];
  for (
    DateTime day = _start;
    !day.isAfter(_today);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    DateTime at(int hour) => DateTime(day.year, day.month, day.day, hour);
    if (rng.nextDouble() < 0.5) {
      out.add(fakeActivity('tea', 1 + rng.nextInt(2), at(15)));
    }
    if (day.month < 7 && rng.nextDouble() < 0.4) {
      out.add(fakeActivity('sweets', 1 + rng.nextInt(3), at(16)));
    }
    if (rng.nextDouble() < 0.15) out.add(fakeActivity('energy', 1, at(11)));
    if (rng.nextDouble() < 0.7) {
      out.add(fakeActivity('scroll', 10 + rng.nextInt(50), at(23)));
    }
  }
  return out;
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

// Three a week from late October, with a missed one now and then.
final List<SessionLog> _sessions = <SessionLog>[
  for (int d = 0; d < 56; d++)
    if (<int>[0, 2, 4].contains(d % 7) && d % 11 != 5)
      SessionLog(
        id: 's$d',
        sessionKey: _served.key,
        plannedFor: DateTime(2026, 10, 20 + d),
        outcome: SessionOutcome.done,
        served: _served,
        startedAt: DateTime(2026, 10, 20 + d, 7),
        loggedAt: DateTime(2026, 10, 20 + d, 7, 28 + d % 5 * 4),
      ),
];

final List<LoggedWeighIn> _weighIns = <LoggedWeighIn>[
  for (final (int d, double kg) in <(int, double)>[
    (0, 86.4),
    (7, 86.1),
    (14, 85.8),
    (19, 85.9),
    (26, 85.2),
    (33, 84.9),
    (40, 84.6),
    (47, 84.7),
    (53, 84.1),
  ])
    LoggedWeighIn(
      WeighIn(at: DateTime(2026, 10, 21 + d, 7, 30), kg: kg),
      id: 'w$d',
      createdAt: DateTime(2026, 10, 21 + d, 7, 30),
    ),
];

Future<GlobalKey> _pump(
  WidgetTester tester, {
  required Brightness brightness,
  double textScale = 1,
  bool reduced = false,
  DateTime? journalFrom,
  List<Vice>? habits,
  PenchantTheme? theme,
}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(390 * 2, 844 * 2);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduced);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final GlobalKey frame = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...habitOverrides(habits ?? _habits),
        todayProvider.overrideWith(() => FixedToday(_today)),
        viceActivityRangeProvider(insightsRange(_today)).overrideWithValue(
          AsyncData(<ViceActivity>[
            ..._journal(journalFrom ?? _start),
            if (habits != null) ..._more(),
          ]),
        ),
        everySessionLogProvider.overrideWithValue(AsyncData(_sessions)),
        weighInsProvider.overrideWithValue(AsyncData(_weighIns)),
        trainingProfileProvider.overrideWithValue(const AsyncData(null)),
      ],
      child: RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light, theme ?? renderTheme),
          darkTheme: appTheme(Brightness.dark, theme ?? renderTheme),
          builder: (BuildContext context, Widget? child) =>
              SkinHost(child: child!),
          home: const YearPage(),
        ),
      ),
    ),
  );
  return frame;
}

final DateTime _start = DateTime(2026, 1, 1);

Future<void> _write(
  WidgetTester tester,
  GlobalKey frame,
  String path,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  final File file = File(path)..parent.createSync(recursive: true);
  await file.writeAsBytes(png!.buffer.asUint8List());
});

const List<String> _cards = <String>[
  'cover',
  'coffee',
  'takeaway',
  'alcohol',
  'late-nights',
  'training',
  'weigh-ins',
];

Future<void> _next(WidgetTester tester) async {
  await tester.tapAt(const Offset(370, 500));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRenderFonts);

  for (final Brightness brightness in Brightness.values) {
    testWidgets('every card, ${brightness.name}', (WidgetTester tester) async {
      final GlobalKey frame = await _pump(tester, brightness: brightness);
      await tester.pumpAndSettle();
      for (int i = 0; i < _cards.length; i++) {
        if (i > 0) await _next(tester);
        await _write(
          tester,
          frame,
          '$_dir/year-${_cards[i]}-${brightness.name}.png',
        );
      }
    }, skip: _dir.isEmpty);
  }

  for (final (PenchantTheme theme, Brightness brightness)
      in <(PenchantTheme, Brightness)>[
        (terminalTheme, Brightness.dark),
        (lavaTheme, Brightness.dark),
        (neonTheme, Brightness.dark),
      ]) {
    testWidgets('every card under ${theme.name}', (WidgetTester tester) async {
      final GlobalKey frame = await _pump(
        tester,
        brightness: brightness,
        theme: theme,
      );
      await tester.pumpAndSettle();
      for (int i = 0; i < _cards.length; i++) {
        if (i > 0) await _next(tester);
        await _write(tester, frame, '$_dir/year-${_cards[i]}-${theme.id}.png');
      }
    }, skip: _dir.isEmpty);
  }

  testWidgets('every card at large text', (WidgetTester tester) async {
    final GlobalKey frame = await _pump(
      tester,
      brightness: Brightness.light,
      textScale: 2,
    );
    await tester.pumpAndSettle();
    for (int i = 0; i < _cards.length; i++) {
      if (i > 0) await _next(tester);
      await _write(tester, frame, '$_dir/year-${_cards[i]}-large.png');
    }
  }, skip: _dir.isEmpty);

  testWidgets('a journal begun in October', (WidgetTester tester) async {
    final GlobalKey frame = await _pump(
      tester,
      brightness: Brightness.light,
      journalFrom: DateTime(2026, 10, 14),
    );
    await tester.pumpAndSettle();
    await _write(tester, frame, '$_dir/year-cover-since-october-light.png');
    await _next(tester);
    await _write(tester, frame, '$_dir/year-coffee-since-october-light.png');
  }, skip: _dir.isEmpty);

  testWidgets('a crowded cover: eight habits, one archived', (
    WidgetTester tester,
  ) async {
    final GlobalKey frame = await _pump(
      tester,
      brightness: Brightness.light,
      habits: _many,
    );
    await tester.pumpAndSettle();
    await _write(tester, frame, '$_dir/year-cover-eight-habits-light.png');
  }, skip: _dir.isEmpty);

  for (final (String name, Brightness brightness, double scale)
      in <(String, Brightness, double)>[
        ('light', Brightness.light, 1),
        ('dark', Brightness.dark, 1),
        ('large', Brightness.light, 2),
      ]) {
    testWidgets('the Insights row in December, $name', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final GlobalKey frame = GlobalKey();
      final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: insightsOverrides(
            health: FakeHealthSource(
              read: HealthValues(insightsJournal().health),
            ),
            today: _today,
          ),
          child: RepaintBoundary(
            key: frame,
            child: MaterialApp(
              navigatorKey: navigator,
              debugShowCheckedModeBanner: false,
              theme: appTheme(Brightness.light),
              darkTheme: appTheme(Brightness.dark),
              home: const Scaffold(),
            ),
          ),
        ),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const InsightsPage()),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(InsightsPage.foot),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await _write(tester, frame, '$_dir/insights-row-$name.png');
    }, skip: _dir.isEmpty);
  }

  for (final Brightness brightness in Brightness.values) {
    testWidgets('frames: the dial drawing in, then a step to the next card, '
        '${brightness.name}', (WidgetTester tester) async {
      final GlobalKey frame = await _pump(tester, brightness: brightness);
      const Duration tick = Duration(microseconds: 33333);
      int n = 0;
      Future<void> shoot(String name) => _write(
        tester,
        frame,
        '$_dir/frames-$name-${brightness.name}/'
        '${(n++).toString().padLeft(3, '0')}.png',
      );
      for (int i = 0; i < 60; i++) {
        await tester.pump(i == 0 ? Duration.zero : tick);
        await shoot('draw-in');
      }
      n = 0;
      for (int i = 0; i < 6; i++) {
        await tester.pump(tick);
        await shoot('next-card');
      }
      await tester.tapAt(const Offset(370, 500));
      for (int i = 0; i < 72; i++) {
        await tester.pump(tick);
        await shoot('next-card');
      }
    }, skip: _dir.isEmpty);
  }

  testWidgets('frames: under reduce motion the dial fades in', (
    WidgetTester tester,
  ) async {
    final GlobalKey frame = await _pump(
      tester,
      brightness: Brightness.light,
      reduced: true,
    );
    const Duration tick = Duration(microseconds: 33333);
    for (int i = 0; i < 9; i++) {
      await tester.pump(i == 0 ? Duration.zero : tick);
      await _write(
        tester,
        frame,
        '$_dir/frames-reduced-fade/${i.toString().padLeft(3, '0')}.png',
      );
    }
  }, skip: _dir.isEmpty);
}
