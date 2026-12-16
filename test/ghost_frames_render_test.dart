// Race last time, the Preview demo: the player through the second hard
// round of 4×4 intervals with last time's run laid under it, frame by frame
// and as stills. Synthetic data only.
//   flutter test test/ghost_frames_render_test.dart --dart-define=RENDER_DIR=<dir>
// Writes <dir>/frames-ghost/NNNN.png, <dir>/frames-pace/NNNN.png and
// <dir>/ghost-<look>.png. Add --dart-define=THEME=terminal for the skin.
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/mood/mood_preview_settings.dart';
import 'package:tracker/train/ghost/ghost_chip.dart';
import 'package:tracker/train/ghost/ghost_preview.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_views.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/progress/session_workout_heart.dart';
import 'package:tracker/train/session_heart.dart';

import 'render_fonts.dart';
import 'render_theme.dart';
import 'train_player_harness.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final SessionPlan _intervals = weekSessions(
  10,
  equipment: const <Equipment>{Equipment.dumbbells},
  cardio: CardioActivity.running,
).firstWhere((SessionPlan p) => p.kind == SessionKind.intervals);

final List<PlayerStep> _steps = playerSteps(_intervals);

// Where each step began, in seconds from Start, when every step ran to
// time; [slip] seconds are added before step [from] onwards.
List<int> _starts({int slip = 0, int from = 99}) {
  final List<int> out = <int>[];
  int at = 0;
  for (final (int i, PlayerStep s) in _steps.indexed) {
    if (i == from) at += slip;
    out.add(at);
    at += s.duration!.inSeconds + SessionRun.leadIn.inSeconds;
  }
  return out;
}

final List<int> _now = _starts();

// Last time the first easy round ran 38 s long.
final List<int> _then = _starts(slip: 38, from: 3);

// A heart rate through the plan: up towards [peak] in a hard round over
// about [up] seconds, down towards [floor] in an easy one over [down].
double _heart(
  double t,
  List<int> starts, {
  required double peak,
  required double floor,
  required double up,
  required double down,
}) {
  int i = 0;
  while (i + 1 < starts.length && starts[i + 1] <= t) {
    i++;
  }
  final double into = t - starts[i];
  final String name = _steps[i].block.name;
  // What the rate was when this step began.
  double from(int j) => j <= 0
      ? 96
      : _heart(
          starts[j] - 0.01,
          starts,
          peak: peak,
          floor: floor,
          up: up,
          down: down,
        );
  final double start = i == 0 ? 96 : from(i);
  final double target = name.startsWith('Hard')
      ? peak
      : name.startsWith('Easy')
      ? floor
      : name.startsWith('Warm')
      ? 122
      : 105;
  final double eased =
      1 - math.exp(-into / (name.startsWith('Hard') ? up : down));
  return start + (target - start) * eased + 1.6 * math.sin(t / 13);
}

double _live(double t) =>
    _heart(t, _now, peak: 167, floor: 125, up: 10, down: 14);
double _last(double t) =>
    _heart(t, _then, peak: 175, floor: 133, up: 14, down: 22);

final DateTime _before = playerT0.subtract(const Duration(days: 6));

SessionLog _lastTime() => SessionLog(
  id: 'last-time',
  sessionKey: _intervals.key,
  plannedFor: DateTime(_before.year, _before.month, _before.day),
  outcome: SessionOutcome.done,
  loggedAt: _before.add(const Duration(minutes: 45)),
  startedAt: _before,
  timeline: <StepMark>[
    for (final (int i, PlayerStep s) in _steps.indexed)
      StepMark(step: s.stepIndex!, atSec: _then[i]),
  ],
);

WorkoutHeart _lastHeart() {
  final DateTime start = _before.add(const Duration(seconds: 2));
  final int length = _then.last + 300;
  return WorkoutHeart(
    workout: WorkoutSpan(
      start: start,
      end: start.add(Duration(seconds: length)),
      own: true,
    ),
    series: <HeartBucket>[
      for (int i = 0; i * 10 < length; i++)
        (mean: _last(2 + i * 10 + 5.0), max: _last(2 + i * 10 + 5.0) + 2),
    ],
  );
}

class _On extends GhostPreview {
  @override
  bool build() => true;
}

PlayerRig _rig({required bool heart}) => PlayerRig(
  plan: _intervals,
  logs: <SessionLog>[_lastTime()],
  more: <Override>[
    ghostPreviewProvider.overrideWith(_On.new),
    sessionWorkoutHeartProvider.overrideWith(
      (Ref ref, String id) async => heart
          ? _lastHeart()
          : const WorkoutHeart.missing(HeartMissing.noWorkout),
    ),
  ],
);

// [seconds] of session pass in strides of [stride], a reading from the
// Watch at each.
Future<void> _run(
  WidgetTester tester,
  PlayerRig rig,
  int seconds, {
  int stride = 5,
}) async {
  int left = seconds;
  while (left > 0) {
    final int step = math.min(stride, left);
    left -= step;
    rig.t = rig.t.add(Duration(seconds: step));
    await tester.pump(const Duration(milliseconds: 250));
    final double since = rig.t.difference(playerT0).inSeconds.toDouble();
    rig.live.addVital(_live(since).round(), at: rig.t);
  }
  await tester.pump(const Duration(milliseconds: 250));
}

// Start, then on to step 3 (the second hard round) with a minute left.
Future<void> _toRoundTwo(WidgetTester tester, PlayerRig rig) async {
  await rig.tap(tester, PlayerViews.startLabel);
  await _run(tester, rig, _now[4] - 60, stride: 10);
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _png(PlayerRig rig, WidgetTester tester, String path) =>
    tester.runAsync(() async {
      final ui.Image image =
          await (rig.frame.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final ByteData? png = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      await File(path).writeAsBytes(png!.buffer.asUint8List());
    });

// Records frames of the player into [name], [perSecond] seconds of session
// to each second of film, 30 frames a second.
class _Film {
  _Film(this.tester, this.rig, String name)
    : out = Directory('$_dir/$name')..createSync(recursive: true);

  final WidgetTester tester;
  final PlayerRig rig;
  final Directory out;
  int _n = 0;
  double _since = 0;

  Future<void> roll(double seconds, {double perSecond = 5}) async {
    final int frames = (seconds * 30).round();
    for (int i = 0; i < frames; i++) {
      final int ms = (perSecond * 1000 / 30).round();
      rig.t = rig.t.add(Duration(milliseconds: ms));
      final double before = _since;
      _since = rig.t.difference(playerT0).inMilliseconds / 1000;
      if ((_since / 5).floor() != (before / 5).floor()) {
        rig.live.addVital(_live(_since).round(), at: rig.t);
      }
      await tester.pump(const Duration(milliseconds: 33));
      await _png(
        rig,
        tester,
        '${out.path}/${(_n++).toString().padLeft(4, '0')}.png',
      );
    }
  }
}

Future<void> _close(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 40));
}

void _look(WidgetTester tester, Brightness b, double text) {
  tester.platformDispatcher.platformBrightnessTestValue = b;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadRenderFonts();
  });

  testWidgets('film: the ghost through round two', (WidgetTester tester) async {
    _look(tester, Brightness.dark, 1);
    final PlayerRig rig = _rig(heart: true);
    await rig.open(tester, pixelRatio: 2);
    await _toRoundTwo(tester, rig);
    final _Film film = _Film(tester, rig, 'frames-ghost');
    await film.roll(18);
    await tester.tap(find.byType(GhostChip));
    await film.roll(6, perSecond: 1);
    expect(tester.takeException(), isNull);
    await _close(tester);
  }, skip: _dir.isEmpty);

  testWidgets('film: pace only', (WidgetTester tester) async {
    _look(tester, Brightness.dark, 1);
    final PlayerRig rig = _rig(heart: false);
    await rig.open(tester, pixelRatio: 2);
    await _toRoundTwo(tester, rig);
    final _Film film = _Film(tester, rig, 'frames-pace');
    await film.roll(4);
    expect(tester.takeException(), isNull);
    await _close(tester);
  }, skip: _dir.isEmpty);

  for (final (String name, Brightness b, double text, bool heart, bool sheet)
      in <(String, Brightness, double, bool, bool)>[
        ('light', Brightness.light, 1, true, false),
        ('dark', Brightness.dark, 1, true, false),
        ('large', Brightness.light, 2, true, false),
        ('sheet', Brightness.dark, 1, true, true),
        ('pace-only', Brightness.dark, 1, false, false),
        ('pace-only-light', Brightness.light, 1, false, false),
      ]) {
    testWidgets('still: $name', (WidgetTester tester) async {
      _look(tester, b, text);
      final PlayerRig rig = _rig(heart: heart);
      await rig.open(tester, pixelRatio: 2);
      await _toRoundTwo(tester, rig);
      await _run(tester, rig, 20);
      if (sheet) {
        await tester.tap(find.byType(GhostChip));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(GhostSheet), findsOneWidget);
      }
      if (text > 1) {
        await tester.ensureVisible(find.byType(GhostChip));
        await tester.pump(const Duration(milliseconds: 600));
      }
      expect(tester.takeException(), isNull);
      await _png(rig, tester, '$_dir/ghost-$name-${renderTheme.id}.png');
      await _close(tester);
    }, skip: _dir.isEmpty);
  }

  for (final Brightness b in Brightness.values) {
    testWidgets('still: the Preview row, ${b.name}', (
      WidgetTester tester,
    ) async {
      _look(tester, b, 1);
      tester.view
        ..physicalSize = const Size(390, 420) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[ghostPreviewProvider.overrideWith(_On.new)],
          child: RepaintBoundary(
            key: frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: appTheme(Brightness.light, renderTheme),
              darkTheme: appTheme(Brightness.dark, renderTheme),
              builder: renderSkinned,
              home: Scaffold(
                body: SafeArea(
                  child: Consumer(
                    builder: (BuildContext context, WidgetRef ref, _) =>
                        ListView(
                          padding: const EdgeInsets.all(16),
                          children: previewSettingsRows(context, ref),
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final ui.Image image =
            await (frame.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final ByteData? png = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        await File(
          '$_dir/ghost-settings-${b.name}-${renderTheme.id}.png',
        ).writeAsBytes(png!.buffer.asUint8List());
      });
    }, skip: _dir.isEmpty);
  }
}
