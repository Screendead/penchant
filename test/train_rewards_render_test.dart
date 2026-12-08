// Renders Train's rewards (lib/train/rewards/) to PNGs: the strip, the owed
// card, every medal earned and locked, the record page in its states and
// frames of the award moment, in light, dark, twice the text size, a narrow
// phone and a wide Mac window. Skipped unless a directory is given:
//   flutter test test/train_rewards_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/train/coach/actions.dart' show Grade;
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart' show SessionKind, SessionOutcome;
import 'package:tracker/train/rewards/award_moment.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/medal_glyph.dart';
import 'package:tracker/train/rewards/rewards_page.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/rewards/rewards_widgets.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 8, 9, 30);
final DateTime _today = startOfDay(_now);

SessionSnapshot _snap(String title, int minutes) => SessionSnapshot(
  key: 'c-${title.hashCode.abs()}',
  minutes: minutes,
  spec: SessionSpec(
    kind: SessionKind.strength,
    title: title,
    groups: const <GroupSpec>[
      GroupSpec(
        steps: <StepSpec>[
          StepSpec(variant: 'goblet-squat-db', sets: 3, reps: '10'),
        ],
      ),
    ],
  ),
);

/// Ten weeks from 28 September: three sessions a week, a bad patch in week
/// 6, three sessions owed.
RewardsInputs _rich() {
  final DateTime start = DateTime(2026, 9, 28);
  final List<LedgerEntry> ledger = <LedgerEntry>[];
  final List<LogFact> logs = <LogFact>[];
  const List<(int, String, int)> week = <(int, String, int)>[
    (0, 'Strength A', 40),
    (2, 'Easy run', 35),
    (4, 'Strength B', 45),
  ];
  for (int w = 0; w < 10; w++) {
    for (final (int day, String title, int min) in week) {
      final DateTime d = addDays(start, w * 7 + day);
      if (!d.isBefore(_today)) continue;
      final SessionRef ref = SessionRef(d, 1);
      ledger.add(
        LedgerEntry(ref: ref, snapshot: _snap(title, min), closedAt: d),
      );
      final bool missed =
          (w == 5 && day != 0) || (w == 8 && day == 2) || (w == 9 && day == 0);
      if (!missed) {
        logs.add(
          LogFact(
            day: d,
            key: 'k',
            outcome: w == 7 && day == 4
                ? SessionOutcome.partial
                : SessionOutcome.done,
            ref: ref,
            minutes: min,
          ),
        );
      }
    }
  }
  logs.add(
    LogFact(
      day: addDays(start, 5 * 7 + 5),
      key: 'k',
      outcome: SessionOutcome.done,
      makesUp: SessionRef(addDays(start, 5 * 7 + 2), 1),
      minutes: 35,
    ),
  );
  final DateTime lastWeek = addDays(weekOf(_today), -7);
  return RewardsInputs(
    state: CoachState(
      ledger: ledger,
      closedThrough: addDays(_today, -1),
      takenOverAt: start,
      longestStreak: 5,
      commitments: <Commitment>[
        Commitment(
          id: 'k1',
          what: 'Three sessions in a row after the bad week.',
          made: addDays(start, 43),
          by: addDays(start, 48),
          measure: CommitMeasure.sessions,
          target: 3,
          status: CommitStatus.kept,
          have: 3,
          settledOn: addDays(start, 46),
        ),
        Commitment(
          id: 'k2',
          what: 'An hour of easy cycling on top of the plan.',
          made: addDays(start, 55),
          by: addDays(start, 61),
          measure: CommitMeasure.minutes,
          target: 60,
          status: CommitStatus.broken,
          have: 25,
          settledOn: addDays(start, 61),
        ),
      ],
      medals: <MedalAward>[
        MedalAward('first-session', start),
        MedalAward('first-full-week', addDays(start, 6)),
        MedalAward('sessions-10', addDays(start, 23)),
        MedalAward('hours-10', addDays(start, 30)),
        MedalAward('streak-4', addDays(start, 27)),
        MedalAward('block-1', addDays(start, 28), detail: 'Block 1'),
        MedalAward(
          'pb-goblet-squat-db',
          addDays(start, 40),
          detail: 'Goblet squat, 12 reps at 16 kg',
        ),
        MedalAward('km-50', addDays(start, 50)),
      ],
      verdicts: <VerdictRecord>[
        for (final (int i, Grade g) in <Grade>[
          Grade.b,
          Grade.a,
          Grade.a,
          Grade.b,
          Grade.a,
          Grade.f,
          Grade.c,
          Grade.b,
          Grade.d,
        ].indexed)
          VerdictRecord(
            week: addDays(start, i * 7),
            grade: g,
            at: addDays(start, i * 7 + 6),
            messageId: i == 8 ? null : 'v$i',
          ),
      ],
      commendations: <CommendationRecord>[
        CommendationRecord(
          week: addDays(start, 14),
          title: 'Showed up in the rain',
          at: addDays(start, 18),
          messageId: 'c1',
        ),
        CommendationRecord(
          week: lastWeek,
          title: 'Back from the hole',
          at: addDays(lastWeek, 3),
          messageId: 'c2',
        ),
      ],
    ),
    logs: logs,
    now: _now,
    workoutKm: 74,
  );
}

const String _paragraph =
    'Two of three, and the one you dropped was the run you said you would '
    'never skip. Strength held: every set done, the last squat set at 16 kg '
    'with a rep in hand. That is the standard. The miss is owed and it stays '
    'owed until you run it. Next week is the same three days. No trade-offs, '
    'no "I\'ll do two longer ones". D.';

List<Override> _overrides(RewardsInputs? inputs) => <Override>[
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  rewardsInputsProvider.overrideWith(
    (ref) => AsyncData<RewardsInputs?>(inputs),
  ),
  coachMessageTextProvider.overrideWith(
    (ref, String id) async => id.startsWith('c')
        ? 'Most people would have called it off. You went, and you kept the '
              'pace honest.'
        : _paragraph,
  ),
];

typedef _Look = ({String name, Brightness brightness, double text, Size size});

const List<_Look> _looks = <_Look>[
  (name: 'light', brightness: Brightness.light, text: 1, size: Size(390, 844)),
  (name: 'dark', brightness: Brightness.dark, text: 1, size: Size(390, 844)),
  (name: 'large', brightness: Brightness.light, text: 2, size: Size(390, 844)),
  (name: 'narrow', brightness: Brightness.light, text: 1, size: Size(320, 640)),
  (name: 'wide', brightness: Brightness.dark, text: 1, size: Size(1100, 760)),
];

class _Scene {
  const _Scene(this.build, {this.page = false, this.act, this.height});

  final Widget Function() build;

  /// A whole screen rather than a card on the page's background.
  final bool page;
  final Future<void> Function(WidgetTester)? act;

  /// The screen's height when [page], tall enough to show everything.
  final double? height;
}

RewardsView _richView() => RewardsView.of(_rich());

final Map<String, _Scene> _scenes = <String, _Scene>{
  'strip': _Scene(() {
    final RewardsView v = _richView();
    return RewardsStrip(stats: v.stats, latest: v.latest, onTap: () {});
  }),
  'strip-empty': _Scene(
    () => RewardsStrip(
      stats: RewardsView.of(
        RewardsInputs(
          state: CoachState(closedThrough: addDays(_today, -1)),
          logs: const <LogFact>[],
          now: _now,
        ),
      ).stats,
      onTap: () {},
    ),
  ),
  'owed': _Scene(() {
    final RewardsView v = _richView();
    final List<OwedSession> many = <OwedSession>[
      ...v.owed,
      ...v.owed,
      OwedSession(
        LedgerEntry(
          ref: SessionRef(addDays(_today, -1), 1),
          snapshot: _snap('Intervals, 4×4', 43),
          closedAt: _today,
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OwedCard(owed: v.owed, today: _today, onMakeUp: (_) {}),
        OwedCard(owed: many, today: _today, onMakeUp: (_) {}),
      ],
    );
  }),
  'block': _Scene(
    () => BlockCard(
      today: _today,
      block: TrainingBlock(
        start: DateTime(2026, 11, 23),
        weeks: 10,
        goal: 'Run 5 km in under 30 minutes and squat 40 kg for 5.',
        phases: const <BlockPhase>[
          BlockPhase(weeks: 4, name: 'Base', focus: 'Easy miles, clean reps.'),
          BlockPhase(
            weeks: 4,
            name: 'Build',
            focus: 'Intervals twice a week; add 2.5 kg when every set hits 8.',
          ),
          BlockPhase(weeks: 2, name: 'Peak', focus: 'Race pace, then test.'),
        ],
        retests: <Retest>[
          Retest(
            id: 't4',
            day: DateTime(2026, 11, 24),
            title: 'Timed 5 km walk-run',
            measure: RetestMeasure.minutes,
          ),
          Retest(
            id: 't5',
            day: DateTime(2026, 11, 26),
            title: 'Goblet squat 5-rep max',
            measure: RetestMeasure.kg,
          ),
          Retest(
            id: 't6',
            day: DateTime(2027, 1, 29),
            title: 'Timed 5 km walk-run',
            measure: RetestMeasure.minutes,
          ),
        ],
        setAt: DateTime(2026, 11, 22),
      ),
      results: <RetestResult>[
        RetestResult(
          retest: 't1',
          title: 'Timed 5 km walk-run',
          measure: RetestMeasure.minutes,
          day: DateTime(2026, 9, 29),
          value: 38.25,
          at: DateTime(2026, 9, 29),
        ),
        RetestResult(
          retest: 't4',
          title: 'Timed 5 km walk-run',
          measure: RetestMeasure.minutes,
          day: DateTime(2026, 11, 24),
          value: 34.5,
          at: DateTime(2026, 11, 24),
        ),
      ],
    ),
  ),
  'medals': _Scene(
    () => Builder(
      builder: (BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final bool earned in <bool>[true, false])
            for (final String id in <String>[
              'first-session',
              'first-full-week',
              'streak-4',
              'streak-12',
              'streak-26',
              'streak-52',
              'sessions-10',
              'sessions-50',
              'sessions-100',
              'hours-10',
              'hours-25',
              'hours-50',
              'hours-100',
              'km-50',
              'km-100',
              'km-250',
              'km-500',
              'block-1',
              'pb-plank',
              'made-good',
              'commend',
            ])
              MedalGlyph.of(id, earned: earned, size: 72),
        ],
      ),
    ),
  ),
  'page': _Scene(
    () => RewardsPage(today: _today, onMakeUp: (_) {}),
    page: true,
    height: 3500,
    act: (WidgetTester tester) async {
      await _tap(tester, find.text(weekWords(DateTime(2026, 11, 16))));
      await _tap(tester, find.text(weekWords(DateTime(2026, 11, 23))));
      await _tap(tester, find.text('Back from the hole'));
    },
  ),
  'page-fresh': _Scene(
    () => RewardsPage(today: _today),
    page: true,
    height: 2000,
  ),
  'page-none': _Scene(() => RewardsPage(today: _today), page: true),
  'sheet': _Scene(
    () => RewardsPage(today: _today),
    page: true,
    act: (WidgetTester tester) async {
      await _tap(tester, find.text('Goblet squat, 12 reps at 16 kg'));
    },
  ),
  for (final double t in <double>[0.12, 0.3, 0.55, 1])
    'award-${(t * 100).round()}': _Scene(
      () => AwardMomentFrame(
        data: AwardMomentData.medal(
          MedalAward(
            'pb-goblet-squat-db',
            _now,
            detail: 'Goblet squat, 12 reps at 16 kg',
          ),
        ),
        t: t,
        onDone: () {},
      ),
      page: true,
    ),
  'award-commendation': _Scene(
    () => AwardMomentFrame(
      data: AwardMomentData.commendation(
        'Back from the hole',
        'Most people would have called it off.',
      ),
      t: 1,
      onDone: () {},
    ),
    page: true,
  ),
};

RewardsInputs? _inputsFor(String scene) => switch (scene) {
  'page-none' => null,
  'page-fresh' => RewardsInputs(
    state: CoachState(closedThrough: addDays(_today, -1)),
    logs: const <LogFact>[],
    now: _now,
  ),
  _ => _rich(),
};

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _loadFonts() async {
  for (final (String family, String file) in <(String, String)>[
    (DialFonts.display, 'RedHatDisplay'),
    (DialFonts.text, 'RedHatText'),
    (DialFonts.mono, 'RedHatMono'),
  ]) {
    await (FontLoader(
      family,
    )..addFont(rootBundle.load('assets/fonts/$file-Variable.ttf'))).load();
  }
}

void main() {
  setUpAll(_loadFonts);

  test('the rich fixture reads as meant', () {
    final RewardsView v = _richView();
    expect(v.owed.length, 3);
    expect(v.stats.points, greaterThan(0));
    expect(v.report.history.length, greaterThan(5));
  });

  for (final _Look look in _looks) {
    for (final MapEntry<String, _Scene> scene in _scenes.entries) {
      testWidgets('renders rewards, ${scene.key}, ${look.name}', (
        WidgetTester tester,
      ) async {
        final _Scene s = scene.value;
        final double height = s.page && s.height != null && look.text == 1
            ? s.height!
            : s.page && s.height != null
            ? s.height! * 1.7
            : look.size.height;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(look.size.width * 2, height * 2);
        tester.platformDispatcher.platformBrightnessTestValue = look.brightness;
        tester.platformDispatcher.textScaleFactorTestValue = look.text;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GlobalKey frame = GlobalKey();

        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(_inputsFor(scene.key)),
            child: RepaintBoundary(
              key: frame,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: appTheme(Brightness.light),
                darkTheme: appTheme(Brightness.dark),
                home: s.page
                    ? Builder(
                        builder: (BuildContext context) => ColoredBox(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          child: s.build(),
                        ),
                      )
                    : Scaffold(
                        body: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(
                            DialSpace.gutter,
                            DialSpace.xl,
                            DialSpace.gutter,
                            DialSpace.xl,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[s.build()],
                          ),
                        ),
                      ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await s.act?.call(tester);
        expect(tester.takeException(), isNull);

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/rewards-${scene.key}-${look.name}.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty);
    }
  }
}
