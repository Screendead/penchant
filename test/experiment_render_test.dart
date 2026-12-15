// Renders the self-experiment's parts under Paper (light) and Terminal to
// PNGs, to set beside docs/pitch/round-17/self-experiments/optionC.html: the
// button under a finding, the suggestion at the top of Insights, the plan
// screen for each kind, Today's strip over a shaded dial and the running
// plan, a clear result and a "can't tell" one, and results run on
// (docs/pitch/round-18/built/self-experiments/):
//   flutter test test/experiment_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/skins/themes/terminal.dart';
import 'package:tracker/insights/experiment_copy.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/experiment_page.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_file.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights_page.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/insights/stats.dart' as stats;
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/experiment_widgets.dart';
import 'package:tracker/widgets/settings_card.dart';

import 'fake_sealer.dart';
import 'insights_harness.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _today = DateTime(2026, 11, 13);

final HabitFinding _wine = HabitFinding(
  habitId: 'wine',
  metricId: 'sleepDeep',
  lagDays: 1,
  usableDays: 212,
  exposedDays: 61,
  raw: null,
  effect: -14,
  interval: const stats.Interval(-22, -6),
  standardized: -0.5,
  pValue: 0.001,
);

const UnitWords _cups = UnitWords(Unit.drink, 'cups', 'cup');

// A finding on Coffee: less deep sleep after days it runs past 14:00.
const HabitFinding _coffeeLink = HabitFinding(
  habitId: 'coffee',
  metricId: 'sleepDeep',
  lagDays: 1,
  usableDays: 34,
  exposedDays: 17,
  raw: null,
  kind: InsightKind.lastUseLine,
  cut: 14 * 60,
  effect: -15,
  interval: stats.Interval(-27, -3),
  standardized: -0.5,
  pValue: 0.004,
);

ExperimentIdea _coffee(ExperimentKind kind) => ExperimentIdea(
  habitId: 'coffee',
  metricId: 'sleepDeep',
  lagDays: 1,
  kind: kind,
  fromMinutes: 14 * 60,
  limit: kind == ExperimentKind.less ? 2 : null,
  effect: -15,
  low: -27,
  high: -3,
  share: 0.6,
  shrink: 0.7,
  source: _coffeeLink,
);

// [f] as a "none from 18:00" plan, its estimate as it stands.
ExperimentIdea _ideaOf(HabitFinding f) => ExperimentIdea(
  habitId: f.habitId,
  metricId: f.metricId,
  lagDays: f.lagDays,
  kind: ExperimentKind.none,
  effect: f.effect,
  low: f.interval.low,
  high: f.interval.high,
  source: f,
);

ExperimentPlan _plan(String metric, {int seed = 3}) => ExperimentPlan.start(
  _ideaOf(
    HabitFinding(
      habitId: 'wine',
      metricId: metric,
      lagDays: 1,
      usableDays: 212,
      exposedDays: 61,
      raw: null,
      effect: -14,
      interval: const stats.Interval(-22, -6),
      standardized: -0.5,
      pValue: 0.001,
    ),
  ),
  today: addDays(_today, -50),
  weeks: 6,
  seed: seed,
);

ExperimentResult _result(ExperimentPlan plan, double effect, int seed) {
  final Random r = Random(seed);
  double normal() =>
      sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());
  final List<({DateTime day, bool none})> days = plan.schedule;
  return analyseExperiment(
    plan,
    outcomes: <DateTime, double>{
      for (final (int i, ({DateTime day, bool none}) d) in days.indexed)
        if (i != 5 && i != 30)
          addDays(d.day, 1): 60 + 16 * normal() + (d.none ? effect : 0),
    },
    uses: <ExperimentUse>[
      for (final ({DateTime day, bool none}) d
          in days.where((d) => d.none).skip(4).take(3))
        (at: d.day.add(const Duration(hours: 20)), amount: 4),
    ],
  );
}

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 3);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  await File('$_dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
});

typedef _Look = ({String name, ThemeData theme});

final List<_Look> _looks = <_Look>[
  (name: 'paper', theme: appTheme(Brightness.light)),
  (name: 'terminal', theme: appTheme(Brightness.dark, terminalTheme)),
];

void main() {
  setUpAll(loadRenderFonts);

  Future<GlobalKey> pump(
    WidgetTester tester,
    Widget home, {
    required ThemeData theme,
    double height = 844,
  }) async {
    debugDisableShadows = false;
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = Size(390 * 3, height * 3);
    tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);
    final GlobalKey frame = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          todayProvider.overrideWith(() => FixedToday(_today)),
          experimentSpreadProvider.overrideWith((Ref ref, String _) => 16),
          experimentCoverageProvider.overrideWith((Ref ref, String _) => 0.9),
        ],
        child: RepaintBoundary(
          key: frame,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            home: home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return frame;
  }

  Widget page(List<Widget> children) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(DialSpace.gutter),
        children: children,
      ),
    ),
  );

  for (final _Look look in _looks) {
    final String n = look.name;
    final ThemeData theme = look.theme;

    testWidgets('$n: finding card button', (WidgetTester tester) async {
      final GlobalKey frame = await pump(
        tester,
        theme: theme,
        page(<Widget>[
          DialCard(
            top: 0,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                child: ExperimentButton(onPressed: () {}),
              ),
            ],
          ),
        ]),
        height: 300,
      );
      await _shoot(tester, frame, 'experiment-button-$n');
      debugDisableShadows = true;
    }, skip: _dir.isEmpty);

    testWidgets('$n: Insights suggestion', (WidgetTester tester) async {
      final GlobalKey frame = await pump(
        tester,
        theme: theme,
        page(<Widget>[
          const CardSectionLabel(ExperimentWords.suggestionHeading),
          ExperimentSuggestionCard(
            suggestion: (
              idea: _coffee(ExperimentKind.cutoff),
              weeks: 8,
              power: 0.52,
            ),
            habit: 'Coffee',
            units: _cups,
            mark: const HabitMark(2),
            locale: 'en',
            onPlan: () {},
            onNotNow: () {},
          ),
        ]),
        height: 480,
      );
      await _shoot(tester, frame, 'experiment-suggestion-$n');
      debugDisableShadows = true;
    }, skip: _dir.isEmpty);

    for (final (String kind, ExperimentIdea idea, String habit)
        in <(String, ExperimentIdea, String)>[
          ('none', _ideaOf(_wine), 'Wine'),
          ('cutoff', _coffee(ExperimentKind.cutoff), 'Coffee'),
          ('less', _coffee(ExperimentKind.less), 'Coffee'),
        ]) {
      testWidgets('$n: plan screen, $kind', (WidgetTester tester) async {
        final GlobalKey frame = await pump(
          tester,
          theme: theme,
          ExperimentPage.plan(idea: idea, habit: habit, units: _cups),
          height: 1150,
        );
        await _shoot(tester, frame, 'experiment-plan-$kind-$n');
        debugDisableShadows = true;
      }, skip: _dir.isEmpty);
    }

    testWidgets('$n: running, Today strip and shaded dial', (
      WidgetTester tester,
    ) async {
      final ExperimentPlan plan = ExperimentPlan.start(
        _coffee(ExperimentKind.cutoff),
        today: addDays(_today, -9),
        weeks: 8,
        seed: 1,
      ).copyWith(notifyMinutes: () => 8 * 60);
      DateTime day = _today;
      while (plan.noneOn(day) != true) {
        day = addDays(day, 1);
      }
      final GlobalKey frame = await pump(
        tester,
        theme: theme,
        page(<Widget>[
          ExperimentStrip(
            plan: plan,
            habit: 'Coffee',
            day: day,
            locale: 'en',
            units: _cups,
          ),
          Center(
            child: SizedBox.square(
              dimension: DialSize.dialDiameter,
              child: DayDial(
                day: day,
                today: day,
                entries: const <DialEntry>[],
                semanticsLabel: 'Today',
                shadeFromMinute: plan.fromMinutes,
              ),
            ),
          ),
        ]),
        height: 600,
      );
      await _shoot(tester, frame, 'experiment-today-cutoff-$n');
      final GlobalKey running = await pump(
        tester,
        theme: theme,
        ExperimentPage.running(running: plan, habit: 'Coffee', units: _cups),
        height: 900,
      );
      await _shoot(tester, running, 'experiment-running-cutoff-$n');
      debugDisableShadows = true;
    }, skip: _dir.isEmpty);

    testWidgets('$n: result cards', (WidgetTester tester) async {
      final ExperimentPlan clear = _plan('sleepDeep');
      final ExperimentPlan less = ExperimentPlan.start(
        _coffee(ExperimentKind.less),
        today: addDays(_today, -50),
        weeks: 6,
        seed: 9,
      );
      final GlobalKey frame = await pump(
        tester,
        theme: theme,
        page(<Widget>[
          const CardSectionLabel('Your experiment'),
          ExperimentResultCard(
            plan: clear,
            result: _result(clear, 20, 4),
            habit: 'Wine',
            mark: const HabitMark(1),
            locale: 'en',
            top: 0,
          ),
          ExperimentResultCard(
            plan: less,
            result: _result(less, 18, 5),
            habit: 'Coffee',
            units: _cups,
            mark: const HabitMark(2),
            locale: 'en',
            top: DialSpace.xs,
          ),
          ExperimentResultCard(
            plan: _plan('sleepAsleep', seed: 9),
            result: _result(_plan('sleepAsleep', seed: 9), 0, 5),
            habit: 'Coffee',
            mark: const HabitMark(0),
            locale: 'en',
            top: DialSpace.xs,
            onRunOn: () {},
          ),
        ]),
        height: 1300,
      );
      await _shoot(tester, frame, 'experiment-results-$n');
      debugDisableShadows = true;
    }, skip: _dir.isEmpty);

    testWidgets('$n: run-on results', (WidgetTester tester) async {
      final ExperimentPlan once = _plan(
        'sleepDeep',
        seed: 11,
      ).extended(experimentExtendWeeks, today: addDays(_today, 43));
      final ExperimentPlan twice = once.extended(
        experimentExtendWeeks,
        today: once.lastOutcomeDay,
      );
      final GlobalKey frame = await pump(
        tester,
        theme: theme,
        page(<Widget>[
          const CardSectionLabel('Your experiment'),
          ExperimentResultCard(
            plan: once,
            result: _result(once, 4, 6),
            habit: 'Wine',
            mark: const HabitMark(1),
            locale: 'en',
            top: 0,
            onRunOn: once.canRunOn ? () {} : null,
          ),
          ExperimentResultCard(
            plan: twice,
            result: _result(twice, 16, 7),
            habit: 'Wine',
            mark: const HabitMark(1),
            locale: 'en',
            top: DialSpace.xs,
            onRunOn: twice.canRunOn ? () {} : null,
          ),
        ]),
        height: 1000,
      );
      await _shoot(tester, frame, 'experiment-runon-$n');
      debugDisableShadows = true;
    }, skip: _dir.isEmpty);

    testWidgets('$n: Insights top with no suggestion', (
      WidgetTester tester,
    ) async {
      String? top(ExperimentOutlook o) =>
          ExperimentWhyNot.top(o, nameOf: (String _) => 'Wine', locale: 'en');
      final List<ExperimentOutlook> outlooks = <ExperimentOutlook>[
        ExperimentOutlook(
          findings: 9,
          testable: 3,
          block: ExperimentBlock.tooWeak,
          lead: (idea: _ideaOf(_wine), weeks: 23),
        ),
        const ExperimentOutlook(findings: 4, testable: 0),
        const ExperimentOutlook(findings: 0, testable: 0),
      ];
      final GlobalKey frame = await pump(
        tester,
        theme: theme,
        page(<Widget>[
          for (final ExperimentOutlook o in outlooks)
            ExperimentOutlookNote(
              line: top(o),
              count: ExperimentWhyNot.count(o),
            ),
        ]),
        height: 330,
      );
      await _shoot(tester, frame, 'experiment-top-lines-$n');
      debugDisableShadows = true;
    }, skip: _dir.isEmpty);

    // The whole page on the harness's year, with the key ([key]) and
    // without: the top's line and count, and each finding card's reason.
    for (final bool key in <bool>[true, false]) {
      testWidgets('$n: Insights top and finding cards, key $key', (
        WidgetTester tester,
      ) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          healthConnectedKey: true,
        });
        debugDisableShadows = false;
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(390 * 3, 1700 * 3);
        tester.view.padding = const FakeViewPadding(
          top: 47 * 3,
          bottom: 34 * 3,
        );
        addTearDown(tester.view.reset);
        final GlobalKey frame = GlobalKey();
        final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              ...insightsOverrides(
                health: FakeHealthSource(
                  read: HealthValues(insightsJournal().health),
                ),
              ),
              if (key) ...<Override>[
                experimentFileProvider.overrideWithValue(
                  ExperimentFile(
                    DeviceFiles(
                      caches: () async => Directory.systemTemp,
                      support: () async => Directory.systemTemp,
                    ).keptForUser('render', FakeFileSealer()),
                  ),
                ),
                experimentProvider.overrideWith(_NoPlans.new),
              ],
            ],
            child: RepaintBoundary(
              key: frame,
              child: MaterialApp(
                navigatorKey: navigator,
                debugShowCheckedModeBanner: false,
                theme: theme,
                home: const Scaffold(),
              ),
            ),
          ),
        );
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const InsightsPage()),
        );
        await tester.pumpAndSettle();
        await _shoot(
          tester,
          frame,
          'insights-why-not-${key ? 'key' : 'nokey'}-$n',
        );
        await tester.tap(find.text(InsightsPage.moreCosts));
        await tester.pumpAndSettle();
        await _shoot(
          tester,
          frame,
          'insights-why-not-costs-${key ? 'key' : 'nokey'}-$n',
        );
        debugDisableShadows = true;
      }, skip: _dir.isEmpty);
    }
  }
}

// The key loaded and no plan yet.
class _NoPlans extends Experiments {
  @override
  Future<ExperimentStore> build() async => ExperimentStore.empty;
}
