// Renders the session player at each of its states, at 390x844 in light and
// dark, the dense ones again at twice the text size and with motion
// reduced, plus a wide window, to PNGs for a look at the real fonts and
// colours. Train's home has its own (train_home_render_test.dart), and the
// coach's sheet over the player is in train_player_coach_test.dart. Skipped
// unless a directory is given:
//   flutter test test/train_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/shares.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/breach_overlay.dart';
import 'package:tracker/train/player/player_frame.dart';
import 'package:tracker/train/player/player_views.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_actions.dart';

import 'fake_writes.dart';
import 'render_fonts.dart';
import 'train_player_harness.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

const Size _phone = Size(390, 844);
const Size _wide = Size(1100, 760);

typedef _Look = (String name, Brightness brightness, double text, bool still);

const _Look _light = ('light', Brightness.light, 1, false);
const _Look _dark = ('dark', Brightness.dark, 1, false);
const _Look _large = ('large', Brightness.light, 2, false);
const _Look _still = ('still', Brightness.light, 1, true);

SessionPlan _table(SessionKind kind, int week) => weekSessions(
  week,
  equipment: const <Equipment>{Equipment.dumbbells},
  cardio: CardioActivity.running,
).firstWhere((SessionPlan p) => p.kind == kind);

final SessionPlan _strength = _table(SessionKind.strength, 9);
final SessionPlan _intervals = _table(SessionKind.intervals, 10);

// The session before this one: every strength step done at 10 reps and
// 12 kg, for "last time".
List<SessionLog> _lastTime(SessionPlan plan) {
  final DateTime before = playerT0.subtract(const Duration(days: 2));
  final List<SetLog> results = <SetLog>[
    for (final PlayerStep s in playerSteps(plan))
      if (s.kind == PlayerStepKind.set && s.set == 1)
        SetLog(step: s.specStep, reps: 10, kg: 12),
  ];
  return <SessionLog>[
    loggedRun(
      id: 'earlier',
      session: ScheduledSession(plan: plan, at: before),
      run: (
        outcome: SessionOutcome.done,
        results: results,
        breaches: const <BreachRecord>[],
        startedAt: before,
        timeline: const <StepMark>[],
      ),
      now: before,
    ),
  ];
}

// The first player step of [plan] that [test] picks.
int _stepWhere(SessionPlan plan, bool Function(PlayerStep s) test) =>
    playerSteps(plan).indexWhere(test);

// One scene: the player's state after [act], in each of [looks].
class _Scene {
  const _Scene(
    this.name,
    this.plan,
    this.act, {
    this.looks = const <_Look>[_light, _dark],
    this.size = _phone,
    this.watch = LiveAvailability.ready,
    this.pounds = false,
    this.lastTime = true,
    this.unsaved = false,
    this.settle = true,
    this.shareHeart = false,
    this.call,
  });

  final String name;
  final SessionPlan plan;
  final Future<void> Function(_Stage stage) act;
  final List<_Look> looks;
  final Size size;
  final LiveAvailability watch;
  final bool pounds;
  final bool lastTime;

  /// No journal key: the save at the end fails.
  final bool unsaved;

  /// False for a picture mid-motion: no wait for it to run out.
  final bool settle;

  /// The coach may be told the heart rate, so a heart-rate breach asks it.
  final bool shareHeart;

  /// The coach's answer to a turn; none answers nothing.
  final CoachCall? call;
}

// The coach never answers while the picture is taken.
Future<Object?> _silent(Map<String, Object?> _, Duration _) =>
    Completer<Object?>().future;

Future<Object?> _rests(Map<String, Object?> _, Duration _) async =>
    <String, Object?>{
      'reason': 'ok',
      'reply': <String, Object?>{
        'message': 'Walk it down, then start the next one a little slower.',
        'actions': <Object?>[
          <String, Object?>{
            'type': 'decide',
            'verdict': 'rest',
            'restSec': 120,
            'why':
                'That effort ran past the top of its range and stayed '
                'there. Two minutes brings it back.',
          },
        ],
      },
    };

// Into the first hard effort, then over its range for long enough to break
// it.
Future<void> _overRange(_Stage s) async {
  await _toWork(s, into: 70);
  await s.run(30, bpm: (int since) => 178);
  expect(find.byType(BreachOverlay), findsOneWidget);
}

// A scene under way: its rig, and the moves a scene is made of.
class _Stage {
  _Stage(this.tester, this.rig);

  final WidgetTester tester;
  final PlayerRig rig;

  int get _since => rig.t.difference(playerT0).inSeconds;

  Future<void> tap(String what) => rig.tap(tester, what);

  /// [seconds] pass, a reading from the Watch every 5 s when [bpm] gives
  /// one for the seconds since Start.
  Future<void> run(int seconds, {int Function(int since)? bpm}) async {
    int left = seconds;
    while (left > 0) {
      final int stride = math.min(5, left);
      left -= stride;
      rig.t = rig.t.add(Duration(seconds: stride));
      // The step first, so the reading is judged against the right one.
      await tester.pump(const Duration(milliseconds: 250));
      if (bpm != null) rig.live.addVital(bpm(_since), at: rig.t);
    }
    await tester.pump(const Duration(milliseconds: 250));
  }

  /// Skips on until the player is at step [index].
  Future<void> skipTo(int index, {int from = 0}) async {
    for (int i = from; i < index; i++) {
      await tester.tap(find.byTooltip(PlayerActions.skipTooltip));
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> start() => tap(PlayerViews.startLabel);
}

// A heart rate that climbs from [from] to [to] over [over] seconds and
// then wanders a beat or two around it.
int Function(int since) _climb(int from, int to, {int over = 240}) =>
    (int since) {
      final double t = (since / over).clamp(0, 1).toDouble();
      final double eased = 1 - (1 - t) * (1 - t);
      return (from + (to - from) * eased + 2 * math.sin(since / 17)).round();
    };

final int _firstSet = _stepWhere(
  _strength,
  (PlayerStep s) => s.kind == PlayerStepKind.set,
);
final int _hold = _stepWhere(
  _strength,
  (PlayerStep s) => s.kind == PlayerStepKind.timed && s.set != null,
);
final int _lastStep = playerSteps(_strength).length - 1;
final int _firstWork = _stepWhere(
  _intervals,
  (PlayerStep s) =>
      s.place == StepPlace.main && s.block.target.type == TargetType.hrPctMax,
);

// Start, then through the warm-up to the first set, the Watch reading.
Future<void> _toFirstSet(_Stage s) async {
  await s.start();
  final Duration warmUp = playerSteps(_strength).take(_firstSet).fold(
    Duration.zero,
    (Duration a, PlayerStep p) {
      return a + (p.duration ?? Duration.zero) + SessionRun.leadIn;
    },
  );
  await s.run(warmUp.inSeconds + 2, bpm: _climb(92, 118));
}

// Start, then into the first hard effort and [into] seconds of it, the
// heart rate climbing to [to].
Future<void> _toWork(_Stage s, {int into = 80, int to = 164}) async {
  await s.start();
  final Duration before = playerSteps(_intervals).take(_firstWork).fold(
    Duration.zero,
    (Duration a, PlayerStep p) {
      return a + (p.duration ?? Duration.zero) + SessionRun.leadIn;
    },
  );
  final int warm = before.inSeconds;
  await s.run(warm, bpm: _climb(96, 128, over: warm));
  await s.run(
    SessionRun.leadIn.inSeconds + into,
    bpm: (int since) => _climb(128, to, over: 60)(since - warm),
  );
}

final List<_Scene> _scenes = <_Scene>[
  _Scene(
    'ready',
    _strength,
    (_Stage s) async {},
    looks: const <_Look>[_light, _dark, _large],
  ),
  _Scene('ready-cardio', _intervals, (_Stage s) async {}),
  _Scene(
    'ready-wide',
    _strength,
    (_Stage s) async {},
    size: _wide,
    looks: const <_Look>[_light],
  ),
  _Scene('lead-in', _strength, (_Stage s) async {
    await s.start();
    await s.run(1);
  }, looks: const <_Look>[_light]),
  _Scene('moves', _strength, (_Stage s) async {
    await s.start();
    await s.run(98, bpm: _climb(92, 108, over: 98));
  }, looks: const <_Look>[_light, _dark, _large, _still]),
  _Scene(
    'moves-wide',
    _strength,
    (_Stage s) async {
      await s.start();
      await s.run(98, bpm: _climb(92, 108, over: 98));
    },
    size: _wide,
    looks: const <_Look>[_light],
  ),
  _Scene(
    'set',
    _strength,
    _toFirstSet,
    looks: const <_Look>[_light, _dark, _large, _still],
  ),
  _Scene(
    'set-wide',
    _strength,
    _toFirstSet,
    size: _wide,
    looks: const <_Look>[_light, _dark],
  ),
  _Scene(
    'set-no-watch',
    _strength,
    (_Stage s) async {
      await s.start();
      await s.skipTo(_firstSet);
    },
    watch: LiveAvailability.noWatch,
    lastTime: false,
    looks: const <_Look>[_light, _dark, _large],
  ),
  _Scene(
    'set-pounds',
    _strength,
    (_Stage s) async {
      await s.start();
      await s.skipTo(_firstSet);
    },
    watch: LiveAvailability.noWatch,
    pounds: true,
    looks: const <_Look>[_light],
  ),
  _Scene(
    'set-filling',
    _strength,
    (_Stage s) async {
      await _toFirstSet(s);
      await s.tester.tap(find.text(PlayerViews.doneLabel));
      await s.tester.pump();
      await s.tester.pump(const Duration(milliseconds: 260));
    },
    looks: const <_Look>[_light],
    settle: false,
  ),
  _Scene('rest', _strength, (_Stage s) async {
    await _toFirstSet(s);
    await s.tap(PlayerViews.doneLabel);
    await s.run(19, bpm: (int since) => 124 + (since % 3));
  }, looks: const <_Look>[_light, _dark, _large, _still]),
  _Scene(
    'rest-wide',
    _strength,
    (_Stage s) async {
      await _toFirstSet(s);
      await s.tap(PlayerViews.doneLabel);
      await s.run(19, bpm: (int since) => 124 + (since % 3));
    },
    size: _wide,
    looks: const <_Look>[_light],
  ),
  _Scene(
    'rest-last-three',
    _strength,
    (_Stage s) async {
      await _toFirstSet(s);
      await s.tap(PlayerViews.doneLabel);
      final PlayerStep rest = playerSteps(_strength)[_firstSet + 1];
      await s.run(rest.duration!.inSeconds - 2, bpm: (int since) => 110);
      await s.tester.pump(const Duration(milliseconds: 500));
    },
    looks: const <_Look>[_light],
    settle: false,
  ),
  _Scene('rest-paused', _strength, (_Stage s) async {
    await _toFirstSet(s);
    await s.tap(PlayerViews.doneLabel);
    await s.run(19, bpm: (int since) => 124 + (since % 3));
    await s.tap(PlayerFrame.pauseTooltip);
    await s.run(10, bpm: (int since) => 118);
  }),
  _Scene('set-paused', _strength, (_Stage s) async {
    await _toFirstSet(s);
    await s.tap(PlayerFrame.pauseTooltip);
    await s.run(10, bpm: (int since) => 112);
  }, looks: const <_Look>[_light]),
  _Scene(
    'hold',
    _strength,
    (_Stage s) async {
      await s.start();
      await s.skipTo(_hold);
      await s.run(SessionRun.leadIn.inSeconds + 14);
    },
    watch: LiveAvailability.noApp,
    looks: const <_Look>[_light, _dark, _large],
  ),
  _Scene('stretch', coachedPlan(), (_Stage s) async {
    await s.start();
    await s.run(40, bpm: _climb(78, 90, over: 30));
    await s.skipTo(playerSteps(coachedPlan()).length - 1);
    await s.run(SessionRun.leadIn.inSeconds + 20, bpm: (int since) => 88);
  }, looks: const <_Look>[_light]),
  _Scene('timed', _intervals, (_Stage s) async {
    await s.start();
    await s.skipTo(playerSteps(_intervals).length - 1);
    await s.run(SessionRun.leadIn.inSeconds + 50);
  }, watch: LiveAvailability.unsupported),
  _Scene(
    'heart',
    _intervals,
    _toWork,
    looks: const <_Look>[_light, _dark, _large, _still],
  ),
  _Scene(
    'heart-wide',
    _intervals,
    _toWork,
    size: _wide,
    looks: const <_Look>[_light, _dark],
  ),
  _Scene('heart-above', _intervals, (_Stage s) async {
    await _toWork(s, into: 70);
    await s.run(10, bpm: (int since) => 178);
  }, looks: const <_Look>[_light]),
  _Scene('heart-below', _intervals, (_Stage s) async {
    await _toWork(s, into: 40, to: 150);
  }, looks: const <_Look>[_light]),
  _Scene('heart-quiet', _intervals, (_Stage s) async {
    await _toWork(s, into: 60);
    await s.run(40);
  }, looks: const <_Look>[_light, _dark]),
  _Scene('heart-out-of-reach', _intervals, (_Stage s) async {
    await _toWork(s, into: 60);
    s.rig.live.linked = false;
    await s.run(45);
  }, looks: const <_Look>[_light]),
  _Scene(
    'cardio-no-watch',
    _intervals,
    (_Stage s) async {
      await s.start();
      await s.skipTo(_firstWork);
      await s.run(SessionRun.leadIn.inSeconds + 80);
    },
    watch: LiveAvailability.noWatch,
    looks: const <_Look>[_light, _large],
  ),
  _Scene('cardio-paused', _intervals, (_Stage s) async {
    await _toWork(s);
    await s.tap(PlayerViews.pauseLabel);
    await s.run(10, bpm: (int since) => 150);
  }, looks: const <_Look>[_light]),
  _Scene('how-to', _strength, (_Stage s) async {
    await _toFirstSet(s);
    await s.tester.ensureVisible(find.text(PlayerViews.howToLabel).last);
    await s.tester.pump(const Duration(milliseconds: 300));
    await s.tester.tap(find.text(PlayerViews.howToLabel).last);
    await s.tester.pump(const Duration(milliseconds: 600));
  }),
  _Scene('sets-so-far', _strength, (_Stage s) async {
    await _toFirstSet(s);
    await s.tap(PlayerViews.doneLabel);
    await s.tap(PlayerViews.skipRestLabel);
    await s.tap(PlayerViews.doneLabel);
    await s.tap(PlayerViews.skipRestLabel);
    await s.tester.ensureVisible(find.text(PlayerViews.allSetsLabel).last);
    await s.tester.pump(const Duration(milliseconds: 300));
    await s.tester.tap(find.text(PlayerViews.allSetsLabel).last);
    await s.tester.pump(const Duration(milliseconds: 600));
  }),
  _Scene('fix', _strength, (_Stage s) async {
    await _toFirstSet(s);
    await s.tap(PlayerViews.doneLabel);
    await s.tap(PlayerViews.fixLabel);
    await s.tester.pump(const Duration(milliseconds: 600));
  }, looks: const <_Look>[_light]),
  _Scene('leave', _strength, (_Stage s) async {
    await _toFirstSet(s);
    await s.tap(PlayerViews.doneLabel);
    await s.tap(PlayerFrame.closeTooltip);
    await s.tester.pump(const Duration(milliseconds: 400));
  }),
  // A breach over the real player: the panel covers it at every stage.
  _Scene('breach-stop', _intervals, (_Stage s) async {
    await _toWork(s, into: 70);
    s.rig.live.send(RemoteCommand.stopCeiling(191, at: s.rig.t));
    await s.run(1);
    expect(find.byType(BreachOverlay), findsOneWidget);
  }),
  _Scene('breach-not-shared', _intervals, _overRange),
  _Scene(
    'breach-asking',
    _intervals,
    _overRange,
    shareHeart: true,
    call: _silent,
  ),
  _Scene(
    'breach-coach',
    _intervals,
    (_Stage s) async {
      await _overRange(s);
      // The coach's answer lands and the rest it called is under way.
      await s.run(8);
    },
    shareHeart: true,
    call: _rests,
    looks: const <_Look>[_light, _dark, _large],
  ),
  _Scene('saving', _strength, (_Stage s) async {
    // The server does not answer while the picture is taken.
    s.rig.writes.respond = (Write _) => Completer<void>().future;
    await s.start();
    await s.skipTo(_lastStep + 1);
    await s.tester.pump(const Duration(milliseconds: 500));
  }, watch: LiveAvailability.noWatch),
  _Scene(
    'not-saved',
    _strength,
    (_Stage s) async {
      await s.start();
      await s.skipTo(_lastStep + 1);
      await s.tester.pump(const Duration(milliseconds: 500));
    },
    watch: LiveAvailability.noWatch,
    unsaved: true,
    looks: const <_Look>[_light, _dark, _large],
  ),
];

void main() {
  setUpAll(loadRenderFonts);

  for (final _Scene scene in _scenes) {
    for (final (String look, Brightness brightness, double text, bool still)
        in scene.looks) {
      testWidgets('renders the player, ${scene.name}, $look', (
        WidgetTester tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = text;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: still);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final PlayerRig rig = PlayerRig(
          plan: scene.plan,
          profile: playerProfile(
            liftsInPounds: scene.pounds,
            coachSeesHealth: scene.shareHeart,
          ),
          logs: scene.lastTime ? _lastTime(scene.plan) : const <SessionLog>[],
          coach: true,
          more: <Override>[
            coachCallProvider.overrideWithValue(
              scene.call ?? (Map<String, Object?> _, Duration _) async => null,
            ),
            coachMessagesProvider.overrideWithValue(
              const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
            ),
            // No Health here: a turn does not wait on reading it.
            coachHealthShareProvider.overrideWith((ref) async => null),
          ],
        );
        rig.live.available = scene.watch;
        rig.writes.canCreate = !scene.unsaved;
        await rig.open(tester, size: scene.size, pixelRatio: 2);
        await scene.act(_Stage(tester, rig));
        if (scene.settle) {
          // Whatever cross-fade the last tap began has run out.
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(tester.takeException(), isNull);

        await tester.runAsync(() async {
          final ui.Image image =
              await (rig.frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await Directory(_dir).create(recursive: true);
          await File(
            '$_dir/player-${scene.name}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
        // Past the wait for the server, so no timer outlives the page.
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 40));
      }, skip: _dir.isEmpty);
    }
  }

  // A set with no Watch, every 33 ms: its clock turns each second, Done
  // fills the set, and the rest's ring sweeps from the tap. Writes
  // <dir>/player-set-frames/NNN.png.
  testWidgets('frames of a set without a Watch, Done and the rest', (
    WidgetTester tester,
  ) async {
    final PlayerRig rig = PlayerRig(plan: _strength, logs: _lastTime(_strength))
      ..live.available = LiveAvailability.noWatch;
    await rig.open(tester, pixelRatio: 2);
    final _Stage s = _Stage(tester, rig);
    await s.start();
    await s.skipTo(_firstSet);
    await tester.pump(const Duration(milliseconds: 800));
    final Directory out = Directory('$_dir/player-set-frames')
      ..createSync(recursive: true);
    int n = 0;
    Future<void> capture() => tester.runAsync(() async {
      final ui.Image image =
          await (rig.frame.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final ByteData? png = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      await File(
        '${out.path}/${(n++).toString().padLeft(3, '0')}.png',
      ).writeAsBytes(png!.buffer.asUint8List());
    });
    Future<void> frames(int count) async {
      for (int i = 0; i < count; i++) {
        rig.t = rig.t.add(const Duration(milliseconds: 33));
        await tester.pump(const Duration(milliseconds: 33));
        await capture();
      }
    }

    await capture();
    await frames(75);
    await tester.tap(find.text(PlayerViews.doneLabel));
    await frames(75);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  }, skip: _dir.isEmpty);
}
