// Renders the intake (lib/train/intake/) to PNGs: its pages on a phone in
// light and dark, at twice the text size, on a narrow phone and in a wide Mac
// window, and the intake card's three states. Skipped unless a directory is
// given:
//   flutter test test/train_intake_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/intake/intake_card.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/intake/intake_prefill.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/model.dart';

import 'fake_intake_store.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 8, 9, 30);
final DateTime _then = DateTime(2026, 10, 6, 8);

Map<String, IntakeAnswer> _skipBefore(IntakeSection s) =>
    <String, IntakeAnswer>{
      for (final IntakeQuestion q in intakeBank)
        if (q.section.index < s.index) q.id: IntakeAnswer.skipped(_now),
    };

IntakeAnswer _t(String t) => IntakeAnswer(at: _now, text: t);
IntakeAnswer _n(num n, [DateTime? at]) =>
    IntakeAnswer(at: at ?? _now, number: n);
IntakeAnswer _c(List<String> c) => IntakeAnswer(at: _now, choices: c);

final Map<String, IntakeAnswer> _full = <String, IntakeAnswer>{
  'goals.main': _t(
    'Get properly fit again. Run a half marathon next autumn and stop '
    'feeling wrecked by four o’clock.',
  ),
  'goals.look': _c(<String>['Lose fat', 'Get stronger', 'More energy']),
  'goals.first': _c(<String>['What I can do']),
  'goals.number': _t('Half marathon under 2 hours by October'),
  'goals.win': IntakeAnswer.skipped(_now),
  'history.yearsOff': _n(6),
  'body.weight': _n(91.5),
  'body.height': _n(183),
  'strength.pushUps': _n(14),
  'push.overall': _n(8),
  'push.cardio': _n(7),
  'style.tone': _c(<String>['Blunt: tell it straight']),
  'style.swearing': IntakeAnswer(at: _now, yes: true),
  'kit.have': _c(<String>[kitDumbbells, kitBand]),
  'schedule.days': _c(<String>['Monday', 'Wednesday', 'Friday', 'Saturday']),
};

const List<IntakeQuestion> _coachAsks = <IntakeQuestion>[
  IntakeQuestion(
    id: 'c1',
    section: IntakeSection.diet,
    kind: IntakeKind.yesNo,
    text: 'Do you eat before morning sessions?',
  ),
  IntakeQuestion(
    id: 'c2',
    section: IntakeSection.strength,
    kind: IntakeKind.number,
    text: 'How many full push-ups now, after three weeks?',
    low: 0,
    high: 200,
    unit: 'reps',
  ),
  IntakeQuestion(
    id: 'c3',
    section: IntakeSection.health,
    kind: IntakeKind.scale,
    text: 'How is the left knee on stairs this week?',
    low: 0,
    high: 10,
    lowWord: 'No pain',
    highWord: 'Can’t',
  ),
];

class _Scene {
  const _Scene(
    this.mode,
    this.intake, {
    this.runsPlan = false,
    this.save = IntakeSave.saved,
    this.act,
    this.suggestions = const <String, IntakeSuggestion>{},
  });

  final IntakeMode mode;
  final IntakeState intake;
  final bool runsPlan;
  final IntakeSave save;
  final Future<void> Function(WidgetTester tester)? act;
  final Map<String, IntakeSuggestion> suggestions;
}

IntakeSuggestion _health(IntakeAnswer a, String source) =>
    IntakeSuggestion(a, PrefillFrom.health, source);

// Invented figures.
final Map<String, IntakeSuggestion> _suggested = <String, IntakeSuggestion>{
  'body.weight': _health(_n(88.2), 'From Apple Health, 2 days ago'),
  'body.height': _health(_n(183), 'From Apple Health'),
  'health.restingHr': _health(_n(58), 'From Apple Health, last 30 days'),
  'activity.steps': _health(
    _c(<String>['6,000 to 10,000']),
    'From Apple Health, last 30 days',
  ),
  'activity.now': _health(
    _t('About 3 workouts a week, about 140 minutes a week, mostly running.'),
    'From Apple Health workouts, last 8 weeks',
  ),
  'diet.alcohol': IntakeSuggestion(
    _n(9),
    PrefillFrom.log,
    'From your Penchant log, last 4 weeks',
  ),
};

final Map<String, _Scene> _scenes = <String, _Scene>{
  'goals': _Scene(
    IntakeMode.full,
    IntakeState(
      answers: <String, IntakeAnswer>{
        for (final MapEntry<String, IntakeAnswer> e in _full.entries)
          if (e.key.startsWith('goals.')) e.key: e.value,
      },
    ),
  ),
  'strength': _Scene(
    IntakeMode.full,
    IntakeState(
      answers: <String, IntakeAnswer>{
        ..._skipBefore(IntakeSection.strength),
        'strength.pushUps': _n(14),
        'strength.plank': _n(50),
        'strength.weak': _c(<String>['Pulling', 'Core', 'Stamina']),
      },
    ),
  ),
  'body': _Scene(
    IntakeMode.full,
    IntakeState(
      answers: <String, IntakeAnswer>{
        ..._skipBefore(IntakeSection.body),
        sexId: _c(<String>[sexFemale]),
      },
    ),
  ),
  // Male: the cycle, pregnancy and the menopause are not asked.
  'body-male': _Scene(
    IntakeMode.full,
    IntakeState(
      answers: <String, IntakeAnswer>{
        ..._skipBefore(IntakeSection.body),
        sexId: _c(<String>[sexMale]),
      },
    ),
  ),
  'style': _Scene(
    IntakeMode.full,
    IntakeState(answers: _skipBefore(IntakeSection.style)),
  ),
  'offline': _Scene(
    IntakeMode.full,
    IntakeState(
      answers: <String, IntakeAnswer>{
        ..._skipBefore(IntakeSection.strength),
        'strength.pushUps': _n(14),
      },
    ),
    save: IntakeSave.offline,
    act: (WidgetTester tester) async {
      await tester.enterText(find.byType(TextField).at(1), '900');
      await tester.tap(find.text('Core'));
      await tester.pumpAndSettle();
    },
  ),
  'review': _Scene(
    IntakeMode.review,
    IntakeState(answers: _full, finishedAt: _then),
    runsPlan: true,
  ),
  'push': _Scene(
    IntakeMode.full,
    IntakeState(
      answers: <String, IntakeAnswer>{
        ..._skipBefore(IntakeSection.push),
        'push.overall': _n(8),
        'push.cardio': _n(7),
        'push.strength': _n(9),
      },
    ),
  ),
  'coach': _Scene(
    IntakeMode.full,
    IntakeState(
      answers: <String, IntakeAnswer>{
        for (final IntakeQuestion q in intakeBank)
          q.id: IntakeAnswer.skipped(_now),
        'c3': _n(3),
      },
      coachQuestions: _coachAsks,
      nextCoachQuestion: 4,
    ),
  ),
  'end': _Scene(
    IntakeMode.full,
    IntakeState(
      answers: <String, IntakeAnswer>{
        for (final IntakeQuestion q in intakeBank)
          q.id: IntakeAnswer.skipped(_now),
        ..._full,
      },
    ),
    runsPlan: true,
  ),
  'prefilled': _Scene(
    IntakeMode.full,
    IntakeState(answers: _skipBefore(IntakeSection.body)),
    suggestions: _suggested,
  ),
  'review-data': _Scene(
    IntakeMode.review,
    IntakeState(answers: _full, finishedAt: _then),
    suggestions: _suggested,
  ),
  'reask': _Scene(
    IntakeMode.reask,
    IntakeState(
      answers: <String, IntakeAnswer>{
        'body.weight': _n(91.5, _then),
        'body.waist': _n(98, _then),
        'health.energy': _n(4, _then),
      },
      history: <String, List<IntakeAnswer>>{
        'body.feel': <IntakeAnswer>[
          IntakeAnswer(at: _then, choices: const <String>['Want to change it']),
        ],
      },
      finishedAt: _then,
    ),
  ),
  // Marked out of date before the 8-week questions are due: those alone, a
  // question of the coach's among them.
  'reask-stale': _Scene(
    IntakeMode.reask,
    IntakeState(
      answers: <String, IntakeAnswer>{
        'sleep.hours': _n(7, DateTime(2026, 11, 2, 8)),
        'c3': _n(6, DateTime(2026, 11, 2, 8)),
      },
      coachQuestions: _coachAsks,
      nextCoachQuestion: 4,
      finishedAt: DateTime(2026, 11, 2, 8),
      stale: <String, DateTime>{
        'sleep.hours': DateTime(2026, 12, 7),
        'c3': DateTime(2026, 12, 7),
      },
    ),
  ),
};

class _Look {
  const _Look(this.size, this.brightness, {this.text = 1});

  final Size size;
  final Brightness brightness;
  final double text;
}

const Map<String, _Look> _looks = <String, _Look>{
  'light': _Look(Size(390, 844), Brightness.light),
  'dark': _Look(Size(390, 844), Brightness.dark),
  'large': _Look(Size(390, 844), Brightness.light, text: 2),
  'narrow': _Look(Size(320, 640), Brightness.light),
  'wide': _Look(Size(1280, 800), Brightness.dark),
  'tall': _Look(Size(390, 3000), Brightness.light),
};

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  await File('$_dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
});

void _view(WidgetTester tester, _Look look) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = look.size * 2;
  tester.platformDispatcher.platformBrightnessTestValue = look.brightness;
  tester.platformDispatcher.textScaleFactorTestValue = look.text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Look> look in _looks.entries) {
    for (final MapEntry<String, _Scene> scene in _scenes.entries) {
      testWidgets('renders the intake, ${scene.key}, ${look.key}', (
        WidgetTester tester,
      ) async {
        _view(tester, look.value);
        final GlobalKey frame = GlobalKey();
        final FakeIntakeStore store =
            FakeIntakeStore(
                CoachState(
                  intake: scene.value.intake,
                  runsPlan: scene.value.runsPlan,
                ),
              )
              ..answer = scene.value.save
              ..suggestions = scene.value.suggestions;
        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ...store.overrides,
                trainingProfileProvider.overrideWithValue(
                  const AsyncData<TrainingProfile?>(null),
                ),
              ],
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: appTheme(Brightness.light),
                darkTheme: appTheme(Brightness.dark),
                builder: (BuildContext context, Widget? child) =>
                    RepaintBoundary(key: frame, child: child),
                home: IntakePage(mode: scene.value.mode),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await scene.value.act?.call(tester);
          if (scene.key == 'reask') {
            await tester.tap(find.text(IntakePage.next));
            await tester.pumpAndSettle();
          }
        });
        await _shoot(tester, frame, 'intake-${scene.key}-${look.key}');
      }, skip: _dir.isEmpty);
    }

    if (look.key == 'wide' || look.key == 'tall') continue;
    testWidgets('renders the intake card, ${look.key}', (
      WidgetTester tester,
    ) async {
      _view(tester, look.value);
      tester.view.physicalSize = Size(look.value.size.width * 2, 2400 * 2);
      final GlobalKey frame = GlobalKey();
      final IntakeState partway = IntakeState(answers: _full);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: SingleChildScrollView(
                child: RepaintBoundary(
                  key: frame,
                  child: ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        DialSpace.gutter,
                        0,
                        DialSpace.gutter,
                        DialSpace.xl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (final IntakeCardState s
                              in IntakeCardState.values)
                            IntakeCard(
                              state: s,
                              intake: s == IntakeCardState.resume
                                  ? partway
                                  : const IntakeState(),
                              onOpen: (_) {},
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _shoot(tester, frame, 'intake-card-${look.key}');
    }, skip: _dir.isEmpty);
  }
}
