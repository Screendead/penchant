// The Flutter reference set the Swift themes are proved against
// (docs/rebuild/plan/themes-and-design.md section 12): Paper, Terminal and
// Neon at 390x844 and pixel ratio 2, on Wednesday 15:30 with five habits.
// Every place and dressed control at rest in each brightness a theme offers;
// the press, the pushed page, the place switch and the three moments (launch,
// theme chosen, entry saved) as frames at fixed times; the coach thread in
// Terminal. Skipped unless a directory is given; THEME picks one by id.
//   flutter test test/theme_reference_test.dart \
//       --dart-define=REFERENCE_DIR=$PWD/docs/rebuild/themes
// Renders of a licensed face are never committed, so with a private face in
// assets/private_fonts/ the run writes nothing and fails, unless
// PRIVATE_FACE=true says the directory is outside the repository.
@Tags(<String>['render'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/appearance_settings.dart';
import 'package:tracker/authenticate.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/private_fonts.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/home/home_sheets.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/place_bar.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/widgets/tally_row.dart';

import 'fake_account.dart';
import 'render_fonts.dart';
import 'skin_controls.dart';
import 'skin_today.dart';

const String _dir = String.fromEnvironment('REFERENCE_DIR');
const String _only = String.fromEnvironment('THEME');
const bool _privateFaceAllowed = bool.fromEnvironment('PRIVATE_FACE');

final List<PenchantTheme> _themes = <PenchantTheme>[
  for (final PenchantTheme t in <PenchantTheme>[
    PenchantTheme.paper,
    PenchantTheme.byId('terminal'),
    PenchantTheme.byId('neon'),
  ])
    if (_only.isEmpty || t.id == _only) t,
];

// Frames are 60 a second from the trigger at frame 0; a file named f012 is
// t = 12/60 s. The times bracket each effect's phases in keep-themes.md 4.8
// and 5.9, so Swift frame N is comparable with Flutter frame N.
const List<int> _pressFrames = <int>[0, 2, 3, 5, 8, 12, 16, 24, 36, 54];
const List<int> _pushFrames = <int>[0, 3, 6, 11, 16, 25];
const List<int> _switchFrames = <int>[0, 1, 2, 3, 6, 10, 18];
const List<int> _launchFrames = <int>[0, 12, 24, 36, 48, 58, 72, 96, 120, 140];
const List<int> _chosenFrames = <int>[
  0,
  6,
  12,
  18,
  24,
  34,
  45,
  60,
  78,
  100,
  130,
  170,
];
const List<int> _savedFrames = <int>[0, 4, 8, 14, 22, 34, 50, 70, 100];

const Duration _tick = Duration(microseconds: 1000000 ~/ 60);

void _frame(WidgetTester tester, Brightness brightness) {
  todayFrame(tester, brightness);
  tester.platformDispatcher.textScaleFactorTestValue = 1;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  final File file = File('$_dir/$name.png');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(png!.buffer.asUint8List());
});

// Runs [trigger] at frame 0, then steps at 60 frames a second, shooting each
// frame in [frames] into [dir].
Future<void> _sequence(
  WidgetTester tester,
  GlobalKey frame,
  String dir,
  List<int> frames,
  Future<void> Function() trigger, {
  Future<void> Function(int i)? during,
}) async {
  await trigger();
  for (int i = 0; i <= frames.last; i++) {
    if (i > 0) await tester.pump(_tick);
    await during?.call(i);
    if (frames.contains(i)) {
      await _shoot(tester, frame, '$dir/f${'$i'.padLeft(3, '0')}');
    }
  }
}

// Past the theme's cross-fade and any part still playing in.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

// Lets the last particle fall, so no ticker outlives the test.
Future<void> _drain(WidgetTester tester) async {
  for (int i = 0; i < 8; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

Finder _labelled(String label) => find.textContaining(
  RegExp('^${RegExp.escape(label)}\$', caseSensitive: false),
);

Future<void> _pumpOver(
  WidgetTester tester,
  GlobalKey frame,
  Override opened,
  Widget home, [
  List<Override> overrides = const <Override>[],
]) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[...overrides, opened],
      child: todayApp(frame, home),
    ),
  );
  await _settle(tester);
}

CoachMessage _person(int day, int hour, int minute, String text) =>
    CoachMessage(
      role: MessageRole.person,
      at: DateTime(2026, 12, day, hour, minute),
      text: text,
    );

CoachMessage _coach(int day, int hour, int minute, String text) => CoachMessage(
  role: MessageRole.coach,
  at: DateTime(2026, 12, day, hour, minute),
  text: text,
);

// Oldest first as written; the place reads them newest first.
final List<StoredMessage> _thread = <StoredMessage>[
  for (final (int i, CoachMessage m) in <CoachMessage>[
    _coach(
      7,
      9,
      0,
      'Three sessions done of four, the missed one made up on Sunday. The '
      'loads went up twice.',
    ),
    _person(7, 19, 40, 'Lunges are dull. Can we swap them?'),
    _coach(
      7,
      19,
      41,
      'Split squats replace the lunges, same sets.\n\nThursday is a long day '
      'for you, so Strength B moves to Saturday.',
    ),
    _person(
      9,
      15,
      12,
      'Two coffees already. Is that a problem before lifting?',
    ),
    _coach(
      9,
      15,
      13,
      'No. Caffeine an hour before helps most people lift. Keep the third '
      'for tomorrow.',
    ),
  ].indexed)
    StoredMessage('m$i', m),
].reversed.toList();

void main() {
  setUpAll(() async {
    await loadRenderFonts();
    if (PrivateFonts.terminal && !_privateFaceAllowed && _dir.isNotEmpty) {
      fail(
        'A private face is loaded. Its renders are never committed: move '
        'assets/private_fonts/ aside, or pass PRIVATE_FACE=true with a '
        'REFERENCE_DIR outside the repository.',
      );
    }
  });

  for (final PenchantTheme theme in _themes) {
    void use() => SharedPreferences.setMockInitialValues(<String, Object>{
      ThemeChoice.key: theme.id,
    });
    final Override opened = savedThemeProvider.overrideWithValue(theme);
    final String id = theme.id;

    for (final Brightness brightness in theme.brightnesses) {
      final String b = brightness.name;

      for (final TrainPlace place in TrainPlace.values) {
        testWidgets('$id, ${place.name}, $b', (WidgetTester tester) async {
          use();
          _frame(tester, brightness);
          final GlobalKey frame = GlobalKey();
          await withClock(Clock.fixed(todayNow), () async {
            await pumpToday(
              tester,
              frame,
              opened,
              overrides: todayOverrides(place: place),
            );
            await _shoot(tester, frame, '$id/$b/place-${place.name}');
            await _drain(tester);
          });
        }, skip: _dir.isEmpty);
      }

      testWidgets('$id, a sheet over Training, $b', (
        WidgetTester tester,
      ) async {
        use();
        _frame(tester, brightness);
        final GlobalKey frame = GlobalKey();
        await withClock(Clock.fixed(todayNow), () async {
          await pumpToday(
            tester,
            frame,
            opened,
            overrides: todayOverrides(place: TrainPlace.training),
          );
          unawaited(
            LogOutcomeSheet.show(
              tester.element(find.byType(Homepage)),
              sessionTitle: 'Strength B',
            ),
          );
          await _settle(tester);
          await _shoot(tester, frame, '$id/$b/sheet');
          await _drain(tester);
        });
      }, skip: _dir.isEmpty);

      testWidgets('$id, the controls, $b', (WidgetTester tester) async {
        use();
        _frame(tester, brightness);
        final GlobalKey frame = GlobalKey();
        await _pumpOver(tester, frame, opened, const SkinControls());
        await _shoot(tester, frame, '$id/$b/controls');
      }, skip: _dir.isEmpty);

      testWidgets('$id, the inputs, $b', (WidgetTester tester) async {
        use();
        _frame(tester, brightness);
        final GlobalKey frame = GlobalKey();
        await _pumpOver(tester, frame, opened, const SkinInputs());
        await _shoot(tester, frame, '$id/$b/inputs');
      }, skip: _dir.isEmpty);

      testWidgets('$id, a dialog and a menu, $b', (WidgetTester tester) async {
        use();
        _frame(tester, brightness);
        final GlobalKey frame = GlobalKey();
        await _pumpOver(tester, frame, opened, const SkinControls());
        final BuildContext context = tester.element(find.byType(ListView));
        unawaited(
          showDialog<void>(
            context: context,
            builder: (BuildContext context) => AlertDialog(
              title: const Text('Delete this entry?'),
              content: const Text(
                'It goes from every total. Undo is on the bar for a few '
                'seconds.',
              ),
              actions: <Widget>[
                TextButton(onPressed: () {}, child: const Text('Keep')),
                FilledButton(onPressed: () {}, child: const Text('Delete')),
              ],
            ),
          ),
        );
        await _settle(tester);
        await _shoot(tester, frame, '$id/$b/dialog');
        Navigator.of(context).pop();
        await _settle(tester);
        unawaited(
          showMenu<int>(
            context: context,
            position: const RelativeRect.fromLTRB(40, 200, 40, 0),
            items: const <PopupMenuEntry<int>>[
              PopupMenuItem<int>(value: 0, child: Text('Edit')),
              PopupMenuItem<int>(value: 1, child: Text('Move to yesterday')),
              PopupMenuItem<int>(value: 2, child: Text('Delete')),
            ],
          ),
        );
        await _settle(tester);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved. 2 coffees today.')),
        );
        await _settle(tester);
        await _shoot(tester, frame, '$id/$b/menu');
        await _drain(tester);
      }, skip: _dir.isEmpty);

      testWidgets('$id, sign in, $b', (WidgetTester tester) async {
        use();
        _frame(tester, brightness);
        final GlobalKey frame = GlobalKey();
        await _pumpOver(tester, frame, opened, const Authenticate(), <Override>[
          accountProvider.overrideWithValue(FakeAccount()),
        ]);
        await _shoot(tester, frame, '$id/$b/sign-in');
      }, skip: _dir.isEmpty);

      testWidgets('$id, Appearance, $b', (WidgetTester tester) async {
        use();
        _frame(tester, brightness);
        final GlobalKey frame = GlobalKey();
        await _pumpOver(tester, frame, opened, const AppearanceSettings());
        await _shoot(tester, frame, '$id/$b/appearance');
      }, skip: _dir.isEmpty);
    }

    // Sequences in the theme's first brightness: Paper's light, the only
    // one for the others.
    final Brightness seen = theme.brightnesses.first;
    final String seq = '$id/${seen.name}';

    // A Material button and a Train button pressed at frame 0 and let go at
    // frame 8.
    testWidgets('$id, a press, frames', (WidgetTester tester) async {
      use();
      _frame(tester, seen);
      final GlobalKey frame = GlobalKey();
      await _pumpOver(tester, frame, opened, const SkinControls());
      final List<TestGesture> down = <TestGesture>[];
      await _sequence(
        tester,
        frame,
        '$seq/frames-press',
        _pressFrames,
        () async {
          down
            ..add(
              await tester.startGesture(
                tester.getCenter(find.byType(OutlinedButton).first),
              ),
            )
            ..add(
              await tester.startGesture(
                tester.getCenter(find.byType(TrainButton).first) +
                    const Offset(-60, 0),
                pointer: 9,
              ),
            );
          await tester.pump();
        },
        during: (int i) async {
          if (i != 8) return;
          for (final TestGesture g in down) {
            await g.up();
          }
        },
      );
      await _drain(tester);
    }, skip: _dir.isEmpty);

    testWidgets('$id, a pushed page, frames', (WidgetTester tester) async {
      use();
      _frame(tester, seen);
      final GlobalKey frame = GlobalKey();
      await _pumpOver(tester, frame, opened, const SkinControls());
      final NavigatorState navigator = tester.state<NavigatorState>(
        find.byType(Navigator),
      );
      await _sequence(tester, frame, '$seq/frames-push', _pushFrames, () async {
        unawaited(
          navigator.push(
            DialPageRoute<void>(
              builder: (_) => const CardPage(
                title: 'A pushed page',
                children: <Widget>[
                  CardSectionLabel('Pushed'),
                  DialCard(
                    top: 0,
                    children: <Widget>[CardRow(label: 'A row on it')],
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
      });
      await _drain(tester);
    }, skip: _dir.isEmpty);

    testWidgets('$id, a place switch, frames', (WidgetTester tester) async {
      use();
      _frame(tester, seen);
      final GlobalKey frame = GlobalKey();
      await todayAfternoon(tester, () async {
        await pumpToday(tester, frame, opened);
        await _sequence(
          tester,
          frame,
          '$seq/frames-place-switch',
          _switchFrames,
          () async {
            await tester.tap(
              find.descendant(
                of: find.byWidgetPredicate(
                  (Widget w) => w is PlaceBar || w is PlaceRail,
                ),
                matching: find.text(TrainPlace.food.label),
              ),
            );
            await tester.pump();
          },
        );
        await _drain(tester);
      });
    }, skip: _dir.isEmpty);

    testWidgets('$id, launch, frames', (WidgetTester tester) async {
      use();
      _frame(tester, seen);
      final GlobalKey frame = GlobalKey();
      await todayAfternoon(tester, () async {
        await _sequence(
          tester,
          frame,
          '$seq/frames-launch',
          _launchFrames,
          () => pumpToday(tester, frame, opened, launch: true),
        );
        await _drain(tester);
      });
    }, skip: _dir.isEmpty || identical(theme.skin, Skin.none));

    // Settings › Appearance in Paper, then this theme's tile tapped.
    testWidgets('$id, theme chosen, frames', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      _frame(tester, seen);
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(child: todayApp(frame, const AppearanceSettings())),
      );
      await _settle(tester);
      await _sequence(
        tester,
        frame,
        '$seq/frames-theme-chosen',
        _chosenFrames,
        () async {
          await tester.tap(_labelled(theme.name));
          await tester.pump();
        },
      );
      await _drain(tester);
    }, skip: _dir.isEmpty || identical(theme.skin, Skin.none));

    // The moment as logOne marks it, from the first tally tile.
    testWidgets('$id, entry saved, frames', (WidgetTester tester) async {
      use();
      _frame(tester, seen);
      final GlobalKey frame = GlobalKey();
      await todayAfternoon(tester, () async {
        await pumpToday(tester, frame, opened);
        final Finder tile = find.byType(TallyRow).first;
        await _sequence(
          tester,
          frame,
          '$seq/frames-entry-saved',
          _savedFrames,
          () async {
            SkinHost.mark(
              tester.element(tile),
              SkinOccasion.entrySaved,
              at: tester.getCenter(tile),
            );
            await tester.pump();
          },
        );
        await _drain(tester);
      });
    }, skip: _dir.isEmpty || identical(theme.skin, Skin.none));
  }

  testWidgets('terminal, the coach thread, dark', (WidgetTester tester) async {
    final PenchantTheme theme = PenchantTheme.byId('terminal');
    SharedPreferences.setMockInitialValues(<String, Object>{
      ThemeChoice.key: theme.id,
    });
    _frame(tester, Brightness.dark);
    final GlobalKey frame = GlobalKey();
    await withClock(Clock.fixed(todayNow), () async {
      await pumpToday(
        tester,
        frame,
        savedThemeProvider.overrideWithValue(theme),
        overrides: todayOverrides(
          place: TrainPlace.coach,
          messages: _thread,
          coachOn: true,
        ),
      );
      await _settle(tester);
      await _shoot(tester, frame, 'terminal/dark/coach-thread');
      await _drain(tester);
    });
  }, skip: _dir.isEmpty || (_only.isNotEmpty && _only != 'terminal'));
}
