// Renders the session player at chosen moments, at 390x844 in light and
// dark and again at twice the text size, plus a wide window, to PNGs for a
// look at the real fonts and colours. Train's home has its own
// (train_home_render_test.dart). Skipped unless a directory is given:
//   flutter test test/train_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_effects.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/programme.dart';

import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 8, 9, 30);
final int _hrMax = hrMax(1996, _now);

void main() {
  setUpAll(loadRenderFonts);

  for (final (String look, Brightness brightness, double textScale)
      in <(String, Brightness, double)>[
        ('light', Brightness.light, 1),
        ('dark', Brightness.dark, 1),
        ('large', Brightness.light, 2),
      ]) {
    for (final MapEntry<String, _Player> scene in _players.entries) {
      testWidgets('renders Train, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final Size size = scene.value.size;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final GlobalKey frame = GlobalKey();
        DateTime t = _now;
        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: appTheme(Brightness.light),
              darkTheme: appTheme(Brightness.dark),
              home: SessionPlayerPage(
                plan: scene.value.plan,
                hrMax: _hrMax,
                now: () => t,
                effects: PlayerEffects.none,
                lastSets: scene.value.lastSets,
                inPounds: scene.value.inPounds,
              ),
            ),
          ),
        );
        await tester.pump();
        for (final (String? tap, Duration wait) in scene.value.script) {
          if (tap != null) {
            final Finder text = find.text(tap);
            await tester.tap(
              text.evaluate().isEmpty ? find.byTooltip(tap) : text,
            );
          }
          t = t.add(wait);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
        }

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/train-${scene.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox.shrink());
      }, skip: _dir.isEmpty);
    }
  }
}

// The session player at a moment: a plan, then taps (or none) each followed
// by a jump of the clock.
class _Player {
  const _Player(
    this.plan,
    this.script, {
    this.size = const Size(390, 844),
    this.lastSets = const <String, LastSet>{},
    this.inPounds = false,
  });

  final SessionPlan plan;
  final List<(String?, Duration)> script;
  final Size size;
  final Map<String, LastSet> lastSets;
  final bool inPounds;
}

SessionPlan _playerPlan(SessionKind kind, int week) => weekSessions(
  week,
  equipment: const <Equipment>{Equipment.dumbbells},
  cardio: CardioActivity.running,
).firstWhere((SessionPlan p) => p.kind == kind);

final Map<String, _Player> _players = <String, _Player>{
  'player-ready': _Player(
    _playerPlan(SessionKind.strength, 9),
    const <(String?, Duration)>[],
  ),
  'player-set': _Player(
    _playerPlan(SessionKind.strength, 9),
    const <(String?, Duration)>[
      (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
    ],
  ),
  'player-rest':
      _Player(_playerPlan(SessionKind.strength, 9), const <(String?, Duration)>[
        (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
        (SessionPlayerPage.doneLabel, Duration(seconds: 47)),
      ]),
  'player-rest-paused':
      _Player(_playerPlan(SessionKind.strength, 9), const <(String?, Duration)>[
        (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
        (SessionPlayerPage.doneLabel, Duration(seconds: 20)),
        (SessionPlayerPage.pauseTooltip, Duration(minutes: 2)),
      ]),
  'player-set-last-lb': _Player(
    _playerPlan(SessionKind.strength, 9),
    const <(String?, Duration)>[
      (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
    ],
    lastSets: <String, LastSet>{'goblet-squat-db': (reps: 12, kg: 16)},
    inPounds: true,
  ),
  'player-cardio': _Player(
    _playerPlan(SessionKind.intervals, 10),
    const <(String?, Duration)>[
      (SessionPlayerPage.startLabel, Duration(minutes: 11, seconds: 72)),
    ],
  ),
  'player-wide': _Player(
    _playerPlan(SessionKind.strength, 9),
    const <(String?, Duration)>[
      (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
    ],
    size: Size(1100, 760),
  ),
};
