// Renders a lift's page, the list of every lift, and the Progress trends
// that open them to PNGs on invented data: nine months at fixed dumbbells
// with the reps rising, push-ups rising and lunges level, at 390x844 in light and dark, at twice the text size, and under reduce
// motion; a screen that scrolls is also written at its full height (-full).
// The range change is written frame by frame at 30 fps (frames-<scene>/).
// Skipped unless a directory is given:
//   flutter test test/train_lift_render_test.dart --dart-define=RENDER_DIR=<dir>
// Add --dart-define=SKIN=<theme id> (e.g. terminal) to render under that
// theme and its skin layer, as main.dart builds the app.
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
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/lift_page.dart';
import 'package:tracker/train/progress/lifts_page.dart';
import 'package:tracker/train/progress/progress_place.dart';
import 'package:tracker/train/rewards/ledger_engine.dart' show LogFact;
import 'package:tracker/train/rewards/rewards_source.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _skin = String.fromEnvironment('SKIN');
final PenchantTheme _theme = PenchantTheme.byId(_skin);

final DateTime _now = DateTime(2026, 12, 14, 20);
final DateTime _today = startOfDay(_now);
final DateTime _start = DateTime(2026, 3, 2);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: _start,
  startedOn: _start,
  birthYear: 1990,
  equipment: const <Equipment>{Equipment.dumbbells},
  kit: const KitLoads(db: ListRack(weights: <double>[8, 12.5, 16], count: 2)),
);

const Zone _rir = Zone(ZoneType.rir, 1, 3);

StepSpec _lift(String variant, double? kg, String reps) => StepSpec(
  variant: variant,
  sets: 3,
  reps: reps,
  restSec: 75,
  kg: kg,
  zone: _rir,
);

SessionSpec _strength(String title, List<StepSpec> steps) => SessionSpec(
  kind: SessionKind.strength,
  title: title,
  warmup: const <StepSpec>[StepSpec(variant: 'warm-up', seconds: 300)],
  groups: <GroupSpec>[
    for (final StepSpec s in steps) GroupSpec(steps: <StepSpec>[s]),
  ],
  cooldown: const <StepSpec>[StepSpec(variant: 'stretch', seconds: 180)],
);

final SessionSpec _a = _strength('Strength A', <StepSpec>[
  _lift('goblet-squat-db', 16, '10-20'),
  _lift('one-arm-row', 12.5, '8-15'),
  _lift('push-up', null, '6-12'),
]);

final SessionSpec _b = _strength('Strength B', <StepSpec>[
  _lift('romanian-deadlift-db', 16, '8-15'),
  _lift('overhead-press-db', 8, '6-12'),
  _lift('reverse-lunge', null, '8-12'),
]);

const SessionSpec _walk = SessionSpec(
  kind: SessionKind.walk,
  title: 'Easy 30',
  groups: <GroupSpec>[
    GroupSpec(
      steps: <StepSpec>[
        StepSpec(
          variant: 'brisk-walk',
          seconds: 1800,
          zone: Zone(ZoneType.hr, 60, 70),
        ),
      ],
    ),
  ],
);

SessionSnapshot _snap(SessionSpec spec, int minutes) => SessionSnapshot(
  key: 'c-${spec.title.hashCode.abs()}',
  spec: spec,
  minutes: minutes,
);

// Reps over [weeks]: from [from] to [to], a rep's wobble now and then, and
// the later sets of a session a rep or two short of the first.
int _reps(int w, int weeks, int from, int to) =>
    from + ((to - from) * w / weeks).floor() - (w % 5 == 3 ? 1 : 0);

List<SetLog> _sets(int step, double? kg, int first) => <SetLog>[
  for (final int short in <int>[0, 1, first > 11 ? 2 : 1])
    SetLog(step: step, reps: first - short, kg: kg),
];

// Nine months from 2 March 2026: two strength sessions and a walk a week,
// two weeks off in July, the dumbbells never changed, the reps rising (the
// squat's past 15, as the programme's light-dumbbell range allows).
List<SessionLog> _logs() {
  final List<SessionLog> logs = <SessionLog>[];
  const int weeks = 41;
  for (int w = 0; w < weeks; w++) {
    if (w == 18 || w == 19) continue;
    for (final (int day, SessionSpec spec, int minutes)
        in <(int, SessionSpec, int)>[
          (0, _a, 42),
          (2, _walk, 31),
          (4, _b, 40),
        ]) {
      final DateTime d = addDays(_start, w * 7 + day);
      if (!d.isBefore(_today)) continue;
      if (w % 9 == 4 && day == 2) continue;
      final List<SetLog> results = switch (spec.title) {
        'Strength A' => <SetLog>[
          ..._sets(1, 16, _reps(w, weeks, 10, 20)),
          ..._sets(2, 12.5, _reps(w, weeks, 9, 14)),
          ..._sets(3, null, _reps(w, weeks, 6, 12)),
        ],
        'Strength B' => <SetLog>[
          ..._sets(1, 16, _reps(w, weeks, 10, 15)),
          ..._sets(2, 8, _reps(w, weeks, 7, 11)),
          ..._sets(3, null, 10),
        ],
        _ => const <SetLog>[],
      };
      logs.add(
        SessionLog(
          id: 'l$w-$day',
          sessionKey: 'c-l',
          plannedFor: d,
          outcome: SessionOutcome.done,
          loggedAt: d.add(const Duration(hours: 19)),
          served: _snap(spec, minutes),
          ref: SessionRef(d, 1).toString(),
          results: results,
        ),
      );
    }
  }
  return logs;
}

List<Override> _overrides() {
  final List<SessionLog> all = _logs();
  final CoachState state = CoachState(
    closedThrough: addDays(_today, -1),
    takenOverAt: _start,
    ledger: <LedgerEntry>[
      for (final SessionLog l in all)
        LedgerEntry(
          ref: SessionRef.parse(l.ref)!,
          snapshot: l.served,
          closedAt: addDays(l.plannedFor, 1),
        ),
    ],
  );
  return <Override>[
    savedThemeProvider.overrideWithValue(_theme),
    userProvider.overrideWith((ref) => Stream<FakeUser>.value(FakeUser('u'))),
    offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
    todayProvider.overrideWith(() => FixedToday(_today)),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(_profile),
    ),
    everySessionLogProvider.overrideWithValue(AsyncData<List<SessionLog>>(all)),
    weighInsProvider.overrideWithValue(
      AsyncData<List<LoggedWeighIn>>(<LoggedWeighIn>[
        LoggedWeighIn(
          WeighIn(at: DateTime(2026, 12, 13, 7, 40), kg: 78.6),
          id: 'w1',
          createdAt: DateTime(2026, 12, 13, 7, 40),
        ),
      ]),
    ),
    bodyHealthProvider.overrideWith((ref) async => BodyHealth.none),
    rewardsInputsProvider.overrideWithValue(
      AsyncData<RewardsInputs?>(
        RewardsInputs(
          state: state,
          logs: <LogFact>[for (final SessionLog l in all) logFact(l)],
          now: _now,
        ),
      ),
    ),
    coachMessagesProvider.overrideWithValue(
      const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
    ),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
  ];
}

class _Scene {
  const _Scene(this.build, {this.act, this.frames});

  final Widget Function() build;
  final Future<void> Function(WidgetTester tester)? act;

  /// Taps that start the motion written frame by frame.
  final Future<void> Function(WidgetTester tester)? frames;
}

final TrainShell _shell = TrainShell(onPlace: (_) {}, onSettings: () {});

Widget _squat() =>
    const LiftPage(variant: 'goblet-squat-db', name: 'Goblet squat');

Future<void> _chooseRange(WidgetTester tester, String label) async {
  // A skin may set the chip's label in capitals.
  await tester.tap(
    find.byWidgetPredicate(
      (Widget w) => w is Text && w.data?.toLowerCase() == label.toLowerCase(),
    ),
  );
  await tester.pump();
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'progress': _Scene(() => Scaffold(body: ProgressPlace(shell: _shell))),
  'lift': _Scene(_squat),
  'lifts': _Scene(() => const LiftsPage()),
  // No load: the most reps in a set.
  'lift-push': _Scene(
    () => const LiftPage(variant: 'push-up', name: 'Push-up'),
  ),
  'lift-year': _Scene(
    _squat,
    act: (WidgetTester tester) async {
      await _chooseRange(tester, '1 year');
      await tester.pump(const Duration(seconds: 1));
    },
  ),
  'lift-range': _Scene(
    _squat,
    frames: (WidgetTester tester) => _chooseRange(tester, '1 year'),
  ),
};

void main() {
  setUpAll(loadRenderFonts);

  test('the sample reads as meant: fixed dumbbells, the reps rising', () {
    final List<SessionLog> logs = _logs();
    final List<SetLog> squats = <SetLog>[
      for (final SessionLog l in logs)
        if (l.served!.spec.title == 'Strength A') l.results.first,
    ];
    expect(<double?>{for (final SetLog s in squats) s.kg}, <double>{16});
    expect(squats.first.reps, 10);
    expect(squats.last.reps, 19);
  });

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    final bool motion = scene.value.frames != null;
    for (final (String look, Brightness brightness, double textScale)
        in <(String, Brightness, double)>[
          ('light', Brightness.light, 1),
          if (!motion) ('dark', Brightness.dark, 1),
          if (!motion) ('large', Brightness.light, 2),
          if (!motion) ('still', Brightness.dark, 1),
        ]) {
      testWidgets('Lift page, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final _Scene s = scene.value;
        const Size size = Size(390, 844);
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        final bool still = look == 'still';
        if (still) {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
        }
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GlobalKey frame = GlobalKey();

        Future<void> shoot(String path) => tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final File file = File('$_dir/$path.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(),
            child: RepaintBoundary(
              key: frame,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: appTheme(Brightness.light, _theme),
                darkTheme: appTheme(Brightness.dark, _theme),
                builder: (BuildContext context, Widget? child) =>
                    SkinHost(child: child!),
                home: s.build(),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        if (still) {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
        } else {
          await tester.pump(const Duration(seconds: 2));
          await tester.pump(const Duration(seconds: 2));
        }

        if (s.frames != null) {
          // A still before the tap, then 30 frames a second through the
          // change and a little past it.
          await shoot('frames-${scene.key}/000');
          await s.frames!(tester);
          for (int i = 1; i <= 24; i++) {
            await shoot('frames-${scene.key}/${i.toString().padLeft(3, '0')}');
            await tester.pump(const Duration(microseconds: 33333));
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          return;
        }

        await s.act?.call(tester);
        expect(tester.takeException(), isNull);
        await shoot('${scene.key}-$look');

        final Iterable<ScrollableState> scrolls = tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .where(
              (ScrollableState s) =>
                  s.position.axis == Axis.vertical &&
                  s.position.maxScrollExtent > 0,
            );
        if (scrolls.isNotEmpty) {
          final double extra = scrolls.first.position.maxScrollExtent;
          tester.view.physicalSize = Size(size.width, size.height + extra) * 2;
          await tester.pump(const Duration(milliseconds: 200));
          if (!still) await tester.pump(const Duration(seconds: 2));
          await shoot('${scene.key}-$look-full');
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, skip: _dir.isEmpty);
    }
  }
}
