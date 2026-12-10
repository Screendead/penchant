// The debrief (lib/train/debrief/) in every state, as pictures: 390x844 in
// light and dark, the dense states again at twice the text size, a wide
// frame, and a page that scrolls also at its full height (-full). Skipped
// unless a directory is given:
//   flutter test test/train_debrief_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/debrief/debrief_changes.dart';
import 'package:tracker/train/debrief/debrief_coach.dart';
import 'package:tracker/train/debrief/debrief_done.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/debrief/debrief_feedback.dart';
import 'package:tracker/train/debrief/debrief_page.dart';
import 'package:tracker/train/debrief/debrief_vitals.dart';
import 'package:tracker/train/debrief/debrief_words.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/ui/train_ui.dart';

import 'render_fonts.dart';
import 'train_debrief_fixtures.dart';
import 'train_debrief_harness.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

class _Shot {
  const _Shot(
    this.build, {
    this.dark = true,
    this.large = false,
    this.still = false,
    this.after = const Duration(seconds: 4),
    this.size = const Size(390, 844),
  });

  final Widget Function() build;
  final bool dark;
  final bool large;

  /// With reduce motion on.
  final bool still;

  /// How long after it is first shown the picture is taken.
  final Duration after;
  final Size size;
}

SessionFacts _facts(SessionLog log, {bool inPounds = false}) =>
    SessionFacts.of(log, menu: debriefMenu, inPounds: inPounds);

const DebriefVitals _heart = DebriefVitals(avgBpm: 124, peakBpm: 151);

const DebriefStanding _standing = DebriefStanding(
  points: 660,
  up: 20,
  progress: 0.8,
  nextLevel: 'Solid',
  toNext: 40,
);

Widget _done({
  SessionLog? log,
  bool celebrate = false,
  DebriefVitals vitals = _heart,
  List<MedalAward> medals = const <MedalAward>[],
  List<SessionBest> bests = const <SessionBest>[],
  DebriefStanding? standing = _standing,
  bool inPounds = false,
  String primary = 'Tell your coach how it went',
}) {
  final SessionLog session = log ?? strengthLog();
  final SessionFacts facts = _facts(session, inPounds: inPounds);
  return DebriefDone(
    facts: facts,
    eyebrow: 'Wed 9 Dec · ${facts.title}',
    celebrate: celebrate,
    primary: primary,
    onPrimary: () {},
    onLater: () {},
    onClose: () {},
    vitals: vitals,
    hrMax: 183,
    inPounds: inPounds,
    medals: medals,
    bests: bests,
    standing: standing,
  );
}

final List<MedalAward> _medal = <MedalAward>[
  MedalAward(
    'pb-goblet-squat-db',
    debriefLogged,
    detail: 'Goblet squat, 3 × 10 at 12.5 kg',
  ),
];

List<SessionBest> _bests({bool inPounds = false}) => sessionBests(
  strengthLog(),
  <SessionLog>[earlierStrengthLog()],
  nameOf: (String id) => variantName(id) ?? id,
  inPounds: inPounds,
);

Widget _feedback({
  SessionLog? log,
  SessionFeedback? initial,
  String? note,
  bool toCoach = true,
  bool editing = false,
  String? error,
}) {
  final SessionFacts facts = _facts(log ?? strengthLog());
  return DebriefFeedbackForm(
    title: facts.title,
    exercises: facts.exercises,
    initial: initial,
    initialNote: note,
    toCoach: toCoach,
    editing: editing,
    onSend: (SessionFeedback _, String? _) async => error,
    onLater: editing ? null : () {},
    onClose: () {},
  );
}

const SessionFeedback _filled = SessionFeedback(
  load: LoadFeel.right,
  enjoy: 4,
  steps: <StepFeedback>[
    (step: 1, feel: StepFeel.right),
    (step: 2, feel: StepFeel.hard),
    (step: 4, feel: StepFeel.easy),
  ],
  pain: <PainArea>[PainArea.wrist],
  blockers: <Blocker>[Blocker.time],
  next: NextWish.same,
);

List<String> _answers(SessionFeedback f) => feedbackPhrases(
  f,
  stepName: (int i) => debriefMenu[strengthSpec.steps[i].variant]?.name,
);

const DebriefNext _next = DebriefNext(
  title: '4 × 4 intervals',
  when: 'Fri 11 · 18:00 · 43 min',
  segments: <TrainStepSegment>[
    TrainStepSegment(TrainPhase.warmUp, 600),
    TrainStepSegment(TrainPhase.work, 240),
    TrainStepSegment(TrainPhase.rest, 180),
    TrainStepSegment(TrainPhase.work, 240),
    TrainStepSegment(TrainPhase.rest, 180),
    TrainStepSegment(TrainPhase.work, 240),
    TrainStepSegment(TrainPhase.rest, 180),
    TrainStepSegment(TrainPhase.work, 240),
    TrainStepSegment(TrainPhase.coolDown, 480),
  ],
);

Widget _coach(
  DebriefStage stage, {
  SessionLog? log,
  List<DebriefChange>? changes,
  int refused = 0,
  TalkFailure? failure,
  SessionFeedback? feedback = _filled,
  String? note = 'The last push-up set was a grind.',
  bool justSaved = true,
  bool canUndo = true,
  String? undoError,
  String message = coachWords,
}) => DebriefCoach(
  stage: stage,
  facts: _facts(log ?? strengthLog()),
  day: 'Wed 9 Dec',
  message: message,
  changes: stage != DebriefStage.reply
      ? const <DebriefChange>[]
      : changes ?? debriefChanges(debriefMessage()),
  refused: refused,
  failure: failure,
  answers: feedback == null ? const <String>[] : _answers(feedback),
  note: note,
  justSaved: justSaved,
  next: _next,
  canUndo: canUndo,
  undoError: undoError,
  onAsk: () {},
  onUndo: () {},
  onReply: () {},
  onChangeAnswers: () {},
  onDone: () {},
  onClose: () {},
);

// The harnesses a test made, disposed when it ends.
final List<DebriefHarness> _made = <DebriefHarness>[];

Widget _page(DebriefHarness harness, Widget page) {
  _made.add(harness);
  return debriefScope(harness, page);
}

final Map<String, _Shot> _shots = <String, _Shot>{
  // What was done.
  'done-burst': _Shot(
    () => _done(celebrate: true, medals: _medal),
    after: const Duration(milliseconds: 1150),
  ),
  'done': _Shot(() => _done(celebrate: true, medals: _medal), large: true),
  'done-still': _Shot(
    () => _done(celebrate: true, medals: _medal),
    still: true,
    dark: false,
    after: const Duration(milliseconds: 300),
  ),
  'done-reopened': _Shot(
    () => _done(medals: _medal, primary: 'Next'),
    dark: false,
  ),
  'done-no-heart': _Shot(
    () => _done(
      celebrate: true,
      vitals: const DebriefVitals(),
      bests: _bests(),
      standing: null,
    ),
  ),
  'done-pounds': _Shot(
    () => _done(inPounds: true, bests: _bests(inPounds: true)),
    dark: false,
  ),
  'done-early': _Shot(
    () => _done(
      celebrate: true,
      log: strengthLog(
        outcome: SessionOutcome.partial,
        results: strengthSets.sublist(0, 5),
      ),
      vitals: const DebriefVitals(avgBpm: 118, peakBpm: 139),
      standing: const DebriefStanding(
        points: 650,
        up: 10,
        progress: 0.75,
        nextLevel: 'Solid',
        toNext: 50,
      ),
    ),
  ),
  'done-walk': _Shot(
    () => _done(
      log: walkLog(),
      celebrate: true,
      vitals: const DebriefVitals(avgBpm: 112, peakBpm: 127, km: 3.2),
    ),
    dark: false,
  ),
  'done-wide': _Shot(
    () => _done(celebrate: true, medals: _medal),
    dark: false,
    size: const Size(1280, 800),
  ),
  // The questions.
  'feedback-empty': _Shot(_feedback),
  'feedback': _Shot(
    () => _feedback(initial: _filled, note: 'The last push-up set was hard.'),
    large: true,
  ),
  'feedback-walk': _Shot(() => _feedback(log: walkLog()), dark: false),
  'feedback-no-coach': _Shot(
    () => _feedback(toCoach: false, initial: _filled),
    dark: false,
  ),
  'feedback-editing': _Shot(
    () => _feedback(editing: true, initial: _filled),
    dark: false,
  ),
  // The coach.
  'coach-waiting': _Shot(() => _coach(DebriefStage.waiting)),
  'coach-waiting-still': _Shot(
    () => _coach(DebriefStage.waiting),
    still: true,
    dark: false,
  ),
  'coach-reply': _Shot(() => _coach(DebriefStage.reply), large: true),
  'coach-reply-undone': _Shot(
    () => _coach(
      DebriefStage.reply,
      canUndo: false,
      changes: <DebriefChange>[
        for (final DebriefChange c in debriefChanges(debriefMessage()))
          DebriefChange(what: c.what, was: c.was, now: c.now, undone: true),
      ],
    ),
    dark: false,
  ),
  'coach-reply-undo-refused': _Shot(
    () => _coach(
      DebriefStage.reply,
      undoError: debriefUndoWords('changed'),
      refused: 1,
    ),
    dark: false,
  ),
  'coach-reply-no-changes': _Shot(
    () => _coach(
      DebriefStage.reply,
      changes: const <DebriefChange>[],
      message:
          'A steady one. Nothing needs to change: the same again on '
          'Saturday.',
      feedback: null,
      note: null,
      justSaved: false,
    ),
    dark: false,
  ),
  'coach-ask': _Shot(() => _coach(DebriefStage.ask)),
  for (final TalkFailure f in TalkFailure.values)
    'coach-failed-${f.name}': _Shot(
      () => _coach(DebriefStage.failed, failure: f),
      dark: f == TalkFailure.offline,
    ),
  'coach-off': _Shot(() => _coach(DebriefStage.none)),
  'coach-off-reopened': _Shot(
    () => _coach(DebriefStage.none, justSaved: false),
    dark: false,
  ),
  'coach-wide': _Shot(
    () => _coach(DebriefStage.reply),
    dark: false,
    size: const Size(1280, 800),
  ),
  // The page itself, wired to providers.
  'page-celebrate': _Shot(
    () => _page(
      DebriefHarness(logs: <SessionLog>[strengthLog(), earlierStrengthLog()]),
      const DebriefPage(logId: 'log-1', celebrate: true),
    ),
    dark: false,
  ),
  'page-feedback': _Shot(
    () => _page(
      DebriefHarness(logs: <SessionLog>[strengthLog()]),
      const DebriefPage(logId: 'log-1'),
    ),
    dark: false,
  ),
  'page-reopened': _Shot(
    () => _page(
      DebriefHarness(
        logs: <SessionLog>[
          strengthLog(feedback: someFeedback, note: 'Short on time today.'),
        ],
        messages: <CoachMessage>[debriefMessage()],
        undos: liveUndos(<String>['u1', 'u2', 'u3']),
      ),
      const DebriefPage(logId: 'log-1'),
    ),
    dark: false,
  ),
  'page-missing': _Shot(
    () => _page(
      DebriefHarness(logs: const <SessionLog>[]),
      const DebriefPage(logId: 'log-1'),
    ),
    dark: false,
    after: const Duration(seconds: 8),
  ),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Shot> shot in _shots.entries) {
    for (final (String look, Brightness brightness, double textScale)
        in <(String, Brightness, double)>[
          ('light', Brightness.light, 1),
          if (shot.value.dark) ('dark', Brightness.dark, 1),
          if (shot.value.large) ('large', Brightness.light, 2),
        ]) {
      testWidgets('debrief, ${shot.key}, $look', (WidgetTester tester) async {
        final Size size = shot.value.size;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        if (shot.value.still) {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
        }
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final GlobalKey frame = GlobalKey();

        Future<void> shoot(String name) => tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final File file = File('$_dir/debrief-$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        });

        await withDebriefClock(() async {
          await tester.pumpWidget(
            RepaintBoundary(
              key: frame,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: appTheme(Brightness.light),
                darkTheme: appTheme(Brightness.dark),
                home: shot.value.build(),
              ),
            ),
          );
          // Steps, so that each animation gets its frames.
          final int steps = shot.value.after.inMilliseconds ~/ 50;
          for (int i = 0; i < steps; i++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
          if (textScale == 1) {
            await shoot('${shot.key}-$look');
          }
          final Iterable<ScrollableState> scrolls = tester
              .stateList<ScrollableState>(find.byType(Scrollable))
              .where(
                (ScrollableState s) =>
                    s.position.axis == Axis.vertical &&
                    s.position.maxScrollExtent > 0,
              );
          if (scrolls.isNotEmpty) {
            final double extra = scrolls.first.position.maxScrollExtent;
            tester.view.physicalSize =
                Size(size.width, size.height + extra) * 2;
            await tester.pump(const Duration(milliseconds: 500));
            await shoot(
              textScale == 1 ? '${shot.key}-$look-full' : '${shot.key}-$look',
            );
          } else if (textScale != 1) {
            await shoot('${shot.key}-$look');
          }
          await tester.pumpWidget(const SizedBox.shrink());
          for (final DebriefHarness h in _made) {
            h.container.dispose();
          }
          _made.clear();
          await tester.pump(const Duration(minutes: 3));
        });
      }, skip: _dir.isEmpty);
    }
  }
}
