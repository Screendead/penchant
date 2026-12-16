// Renders the streams family on the Insights page, in both themes: its
// section under a run with Health, the page of what is not shown, and a run
// on the journal alone, and at 320 pt with the largest text, failing on any
// overflow.
//   flutter test test/insights/links/link_cards_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Interval;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart' show InsightKind;
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights_page.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/widgets/link_cards.dart';

import '../../insights_harness.dart';
import '../../render_fonts.dart';
import '../../render_theme.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A comparison standing in for the pieces', with a card's worth of words.
List<Link> _run(LinkContext c) => <Link>[
  for (final String id in c.habitIds)
    if (id == 'coffee')
      const Link(
        test: 'render.mood',
        habitId: 'coffee',
        subject: 'valence',
        direction: LinkDirection.afterHabit,
        units: 64,
        exposed: 31,
        effect: -0.21,
        interval: Interval(-0.33, -0.09),
        pValue: 1e-5,
        floor: 0.12,
      )
    else
      Link(
        test: 'render.mood',
        habitId: id,
        subject: 'valence',
        direction: LinkDirection.afterHabit,
        units: id == 'tea' ? 9 : 40,
        exposed: 4,
        effect: id == 'tea' ? null : 0.03,
        pValue: id == 'tea' ? null : 0.6,
        floor: 0.12,
        refusal: id == 'tea' ? LinkRefusal.tooFewDays : LinkRefusal.withinNoise,
      ),
];

LinkWords _words(Link link, LinkNames names) => link.found
    ? LinkWords(
        headline:
            'The day after ${names.habit}, your mood at check-ins was a '
            'little less pleasant.',
        detail:
            'Over ${link.units} days with a check-in mood, ${link.exposed} '
            'of them after ${names.habit}, with your other habits, the '
            'weekday and the month held fixed.',
      )
    : LinkWords(
        headline: 'Mood the day after ${names.habit}',
        detail: linkRefusalReason(link, need: 21),
      );

const LinkTest _test = LinkTest(
  id: 'render.mood',
  run: _run,
  words: _words,
  echoes: <LinkEcho>[
    (
      subject: 'valence',
      metricId: 'sleepDeep',
      kind: InsightKind.use,
      source: 'your State of Mind logs in Apple Health',
    ),
  ],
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
                health: FakeHealthSource(
                  read: HealthValues(insightsJournal().health),
                ),
                runner: (InsightsInput input) async =>
                    computeInsights(input, tests: const <LinkTest>[_test]),
                mood: true,
                streams: const InsightStreams(),
              ),
              calendarSourceProvider.overrideWithValue(null),
              linkTestsProvider.overrideWithValue(const <LinkTest>[_test]),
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
        if (!journalOnly) {
          // At the largest text the card fills the screen: bring its own
          // words up, then the row under it for the drill-in.
          await tester.scrollUntilVisible(
            find.textContaining('your State of Mind logs in Apple Health'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          if (scene == 'why') {
            await tester.scrollUntilVisible(
              find.text(StreamsWords.whyNot),
              300,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
          }
        }
        if (scene == 'why') {
          await tester.tap(find.text(StreamsWords.whyNot));
          await tester.pumpAndSettle();
        }
        if (journalOnly) {
          expect(find.text(StreamsWords.journalOnly), findsOneWidget);
        } else if (scene == 'section') {
          expect(
            find.textContaining('your State of Mind logs in Apple Health'),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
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
            '$_dir/streams-$scene-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty);
    }
  }
}
