// Renders the streams family on the Insights page, in both themes, from a
// made-up person run through the family's own comparisons: its section under
// a run with Health, the page of what is not shown, and a run on the journal
// alone, each screenful to its end, and at 320 pt with the largest text,
// failing on any overflow.
//   flutter test test/insights/links/link_cards_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Interval;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/daily_series.dart'
    show DailyHabitSeries, HabitUse, daysFrom;
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/urge_before_day.dart';
import 'package:tracker/insights_page.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/insights_provider.dart'
    show healthConnectedKey;
import 'package:tracker/widgets/settings_card.dart';

import '../../fakes.dart';
import '../../insights_harness.dart';
import '../../render_fonts.dart';
import '../../render_theme.dart';
import 'body_support.dart';
import 'mood_people.dart';
import 'synthetic_person.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A made-up person through the family's own comparisons, with a link planted
// for each piece so every kind of card is drawn: a less pleasant mood the day
// after Wine and a more pleasant one on its entries, Snack on days with
// caffeine in a meal, and Wine the day after a noted urge for it.
SyntheticPerson _person() {
  final Random r = Random(20261216);
  SyntheticPerson p = syntheticPerson(r);
  final DailyHabitSeries before = DailyHabitSeries.fromUses(p.uses);
  final Set<DateTime> noted =
      notedUrgeDays(p.streams.urges, p.uses, through: p.through)['wine'] ??
      const <DateTime>{};
  p = personWith(
    p,
    uses: <HabitUse>[
      ...p.uses,
      for (final DateTime day in noted)
        if (!addDays(day, 1).isAfter(p.through) &&
            before.lateDayTotal('wine', addDays(day, 1)) == 0 &&
            r.nextDouble() < 0.5)
          HabitUse(
            habitId: 'wine',
            at: addDays(day, 1).add(const Duration(hours: 22, minutes: 30)),
            amount: 1,
          ),
    ],
  );
  p = plantUse(p, r, <DateTime>{
    for (final FoodItem f in p.streams.food)
      if ((f.caffeineMg ?? 0) > 0) f.day,
  }, chance: 0.6);
  return changed(p, (MoodMoment m, DailyHabitSeries habits) {
    if (m.source == MoodSource.entry) return moved(m, valence: 0.3);
    return habits.lateDayTotal('wine', addDays(m.day, -1)) > 0
        ? moved(m, valence: -0.3)
        : m;
  });
}

final SyntheticPerson _made = _person();

// Sleep onsets, so the last-meal comparison runs, and State of Mind logs from
// outside Penchant that are also less pleasant the day after Wine, so the
// card says the page's own finding agrees.
List<DailyOutcome> _health() {
  final Random r = Random(3);
  final DailyHabitSeries habits = DailyHabitSeries.fromUses(_made.uses);
  return <DailyOutcome>[
    for (final night in nights(_made, r))
      DailyOutcome(night.date, night.metricId, night.value),
    for (final DateTime d in daysFrom(personStart, _made.through))
      DailyOutcome(
        d,
        HealthMetric.moodValence.id,
        0.2 +
            0.15 * normal(r) -
            (habits.lateDayTotal('wine', addDays(d, -1)) > 0 ? 0.3 : 0),
      ),
  ];
}

final List<Vice> _vices = <Vice>[
  fakeVice('coffee', name: 'Coffee'),
  fakeVice('wine', name: 'Wine', unit: Unit.drink),
  fakeVice('snack', name: 'Snack'),
];

final List<ViceActivity> _journal = <ViceActivity>[
  for (final (int i, HabitUse u) in _made.uses.indexed)
    ViceActivity(
      id: 'use-$i',
      viceID: u.habitId,
      quantity: u.amount.ceil(),
      ownerID: ownerID,
      createdAt: Timestamp.fromDate(u.at),
      urge: u.urge,
    ),
];

// By widget, not by text: a skin may redraw a label's letters.
final Finder _heading = find.byWidgetPredicate(
  (Widget w) => w is CardSectionLabel && w.text == StreamsWords.heading,
);
final Finder _whyNot = find.byWidgetPredicate(
  (Widget w) => w is CardRow && w.label == StreamsWords.whyNot,
);

void main() {
  setUpAll(loadRenderFonts);
  for (final (String look, Brightness brightness, double width, double scale)
      in <(String, Brightness, double, double)>[
        ('light', Brightness.light, 390, 1),
        ('dark', Brightness.dark, 390, 1),
        ('320-largest', Brightness.light, 320, 3.1),
      ]) {
    for (final String scene in <String>['section', 'why', 'journal-only']) {
      testWidgets('streams $scene $look', (WidgetTester tester) async {
        final bool journalOnly = scene == 'journal-only';
        SharedPreferences.setMockInitialValues(<String, Object>{
          if (!journalOnly) healthConnectedKey: true,
        });
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(width * 2, 844 * 2);
        tester.view.padding = const FakeViewPadding(
          top: 47 * 2,
          bottom: 34 * 2,
        );
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GlobalKey frame = GlobalKey();
        final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              ...insightsOverrides(
                health: FakeHealthSource(read: HealthValues(_health())),
                vices: AsyncData<List<Vice>>(_vices),
                activities: AsyncData<List<ViceActivity>>(_journal),
                today: addDays(_made.through, 1),
                mood: true,
                streams: _made.streams,
              ),
              calendarSourceProvider.overrideWithValue(null),
            ],
            child: RepaintBoundary(
              key: frame,
              child: MaterialApp(
                navigatorKey: navigator,
                debugShowCheckedModeBanner: false,
                theme: appTheme(Brightness.light, renderTheme),
                darkTheme: appTheme(Brightness.dark, renderTheme),
                builder: renderSkinned,
                home: const Scaffold(),
              ),
            ),
          ),
        );
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const InsightsPage()),
        );
        await tester.pumpAndSettle();
        Future<void> shot(String name) => tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await Directory(_dir).create(recursive: true);
          await File(
            '$_dir/streams-$name-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
        // Every screenful from where the list stands to its end, or to
        // [until] coming into view: a card that overflows anywhere fails.
        // At the largest text only the first two are kept as stills.
        Future<void> walk(String name, {Finder? until}) async {
          for (int i = 1; i < 60; i++) {
            expect(tester.takeException(), isNull);
            if (scale == 1 || i <= 2) await shot('$name-$i');
            if (until != null && until.hitTestable().evaluate().isNotEmpty) {
              return;
            }
            final ScrollPosition position = tester
                .state<ScrollableState>(find.byType(Scrollable).last)
                .position;
            if (position.pixels >= position.maxScrollExtent) return;
            position.jumpTo(
              min(position.pixels + 560, position.maxScrollExtent),
            );
            await tester.pumpAndSettle();
          }
        }

        if (journalOnly) {
          expect(find.text(StreamsWords.journalOnly), findsOneWidget);
          await shot(scene);
        }
        await tester.scrollUntilVisible(
          _heading,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        if (scene == 'why') {
          await tester.scrollUntilVisible(
            _whyNot,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(_whyNot);
          await tester.pumpAndSettle();
          await walk(scene);
        } else {
          await walk(scene, until: _whyNot);
        }
        if (journalOnly) {
          // What the run left out for want of Health, at the page's end.
          await tester.ensureVisible(_whyNot);
          await tester.pumpAndSettle();
          await tester.tap(_whyNot);
          await tester.pumpAndSettle();
          final ScrollPosition position = tester
              .state<ScrollableState>(find.byType(Scrollable).last)
              .position;
          position.jumpTo(position.maxScrollExtent);
          await tester.pumpAndSettle();
          await shot('$scene-needs');
        }
        expect(tester.takeException(), isNull);
      }, skip: _dir.isEmpty);
    }
  }
}
