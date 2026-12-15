// Renders the Coach place (lib/train/coach/coach_place.dart) and the pushed
// conversation page in each state that matters: a new person, a long
// thread with changes, refusals, a verdict and a debrief, the coach
// thinking, offline, the daily limit, a timed-out turn, the coach off, the
// keyboard up and Talk listening. 390x844 in light and dark, twice the text
// size where the state is dense, and 1280x800 wide. Skipped unless a
// directory is given:
//   flutter test test/train_coach_render_test.dart --dart-define=RENDER_DIR=<dir>
// THEME=<id> renders every scene in that theme instead, under its skin, at
// default and twice the text size and at XL (3.1, iOS's largest) for the
// dense ones, WIDTH points wide (390 by default; 320 is the smallest
// iPhone).
@Tags(<String>['render'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skin_art/terminal/terminal_art.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/say_it/speech.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart' show Grade, MemoryTopic;
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/chat_words.dart' show decideSummary;
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/coach/voice/voice_widgets.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/home/inbox_card.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/photos/photo_source.dart';

import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _theme = String.fromEnvironment('THEME');
const int _width = int.fromEnvironment('WIDTH', defaultValue: 390);

final DateTime _now = DateTime(2026, 12, 9, 21, 20);

class _Talk extends CoachTalk {
  _Talk(super.ref, this.result);

  final TalkResult? result;

  @override
  Future<TalkResult> turn(
    TurnAsk ask, {
    CoachTrigger? retryOf,
    CoachState? written,
  }) => result == null ? Completer<TalkResult>().future : Future.value(result);
}

class _Speech implements CoachSpeech {
  @override
  Future<bool> available() async => true;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Stream<String> listen({bool talk = false}) =>
      StreamController<String>().stream;

  @override
  Future<void> stop() async {}

  @override
  Future<bool> speak(String text, {bool talk = false}) =>
      Completer<bool>().future;

  @override
  Future<void> stopSpeaking() async {}
}

class _Photos implements PhotoSource {
  @override
  bool get hasCamera => true;

  @override
  bool get takesDrops => false;

  @override
  Stream<PhotoPick> get dropped => const Stream<PhotoPick>.empty();

  @override
  Future<PhotoPick> camera() => choose(limit: 1);

  @override
  Future<PhotoPick> choose({required int limit}) async =>
      const PhotoPick(PhotoPickStatus.cancelled);

  @override
  Future<PhotoPick> paste({required int limit}) async =>
      const PhotoPick(PhotoPickStatus.cancelled);

  @override
  Future<bool> share(Uint8List jpeg, Rect from) async => true;
}

CoachMessage _person(DateTime at, String text) =>
    CoachMessage(role: MessageRole.person, at: at, text: text);

CoachMessage _coach(
  DateTime at,
  String text, [
  List<ActionOutcome> outcomes = const <ActionOutcome>[],
  CoachTrigger? trigger,
]) => CoachMessage(
  role: MessageRole.coach,
  at: at,
  text: text,
  outcomes: outcomes,
  trigger: trigger,
  cost: trigger == null ? 0.043 : 0.128,
);

const IntakeQuestion _asked = IntakeQuestion(
  id: 'c1',
  section: IntakeSection.goals,
  kind: IntakeKind.choice,
  text: 'Which matters more this block?',
  choices: <String>['Strength', 'Fitness', 'Both'],
);

final SessionLog _log = SessionLog(
  id: 'l1',
  sessionKey: 'n-w03-str',
  plannedFor: DateTime(2026, 12, 8),
  outcome: SessionOutcome.done,
  loggedAt: DateTime(2026, 12, 8, 19, 2),
  served: const SessionSnapshot(
    key: 'n-w03-str',
    minutes: 40,
    spec: SessionSpec(
      kind: SessionKind.strength,
      title: 'Strength B',
      groups: <GroupSpec>[
        GroupSpec(
          steps: <StepSpec>[
            StepSpec(variant: 'goblet_squat', name: 'Goblet squat'),
            StepSpec(variant: 'one_arm_row', name: 'One-arm row'),
          ],
        ),
      ],
    ),
  ),
  feedback: const SessionFeedback(
    enjoy: 4,
    load: LoadFeel.right,
    steps: <StepFeedback>[(step: 0, feel: StepFeel.hard)],
    next: NextWish.same,
  ),
  breaches: const <BreachRecord>[
    BreachRecord(
      kind: BreachKind.hrHigh,
      step: 0,
      value: 172,
      verdict: BreachVerdict.rest,
      by: BreachBy.device,
    ),
  ],
);

/// Oldest first, as written; the place takes them newest first.
final List<CoachMessage> _conversation = <CoachMessage>[
  CoachMessage(
    role: MessageRole.coach,
    at: DateTime(2026, 12, 7, 9, 0),
    text:
        'Three sessions done of four, the missed one made up on Sunday. The '
        'loads went up twice.',
    verdictWeek: DateTime(2026, 11, 30),
    verdictGrade: Grade.b,
  ),
  _person(DateTime(2026, 12, 7, 19, 40), 'Lunges are dull. Can we swap them?'),
  _coach(
    DateTime(2026, 12, 7, 19, 41),
    'Split squats replace the lunges, same sets.\n\nThursday is a long day '
    'for you, so Strength B moves to Saturday.',
    <ActionOutcome>[
      const ActionOutcome(
        type: 'swap_exercise',
        applied: true,
        summary: 'Swapped Reverse lunge for Split squat in Strength A',
        undo: 'u1',
      ),
      ActionOutcome(
        type: 'move_session',
        applied: true,
        summary: 'Moved Strength B to Saturday',
        undo: 'u2',
        what: 'Strength B',
        was: 'Thursday',
        now: 'Saturday',
      ),
    ],
  ),
  _coach(
    DateTime(2026, 12, 8, 18, 41),
    'Your heart rate is high for this part. Take a longer rest, then carry '
    'on at the same load.',
    <ActionOutcome>[
      ActionOutcome(
        type: 'decide',
        applied: true,
        summary: decideSummary(
          BreachVerdict.rest,
          'the heart rate is above its range for this part',
          restSec: 120,
        ),
      ),
    ],
    CoachTrigger.breach,
  ),
  _coach(
    DateTime(2026, 12, 8, 19, 6),
    'Solid. The goblet squat went fine at 12 kg, so it goes up: four sets of '
    '6 to 8 next time.',
    const <ActionOutcome>[
      ActionOutcome(
        type: 'adjust_dose',
        applied: true,
        summary: 'Changed Goblet squat in Strength A',
        undo: 'u3',
        what: 'Goblet squat',
        was: '3 × 8–12, 12 kg',
        now: '4 × 6–8, 16 kg',
      ),
      ActionOutcome(
        type: 'adjust_dose',
        applied: false,
        reason: 'load',
        summary:
            'One-arm row: 15 kg is not a load the kit makes; nearest 14 or '
            '16 kg',
      ),
      ActionOutcome(type: 'set_pace', applied: false, reason: 'unknown_type'),
    ],
    CoachTrigger.afterSession,
  ),
  CoachMessage(
    role: MessageRole.event,
    at: DateTime(2026, 12, 8, 19, 30),
    text: 'Medal: four weeks running',
    medal: 'four_weeks',
  ),
  _person(DateTime(2026, 12, 9, 7, 40), 'Skipping today, work is busy.'),
  _coach(
    DateTime(2026, 12, 9, 7, 41),
    'It’s a 40 minute walk and it isn’t until 18:30. Keep it. One question '
    'while you’re here.',
    const <ActionOutcome>[
      ActionOutcome(
        type: 'ask_intake',
        applied: true,
        summary: 'Asked: Which matters more this block?',
      ),
      ActionOutcome(
        type: 'commit',
        applied: true,
        summary: 'Promised: four sessions by Sunday',
      ),
      ActionOutcome(type: 'move_session', applied: false, reason: 'past'),
    ],
  ),
  _person(DateTime(2026, 12, 9, 21, 14), 'Should I buy a kettlebell?'),
  _coach(
    DateTime(2026, 12, 9, 21, 15),
    'Yes. A 16 kg bell moves the goblet squat on.',
    const <ActionOutcome>[
      ActionOutcome(
        type: 'suggest_purchase',
        applied: true,
        summary: 'Suggested: a 16 kg kettlebell at shop.example.com',
        undo: 'u4',
        link: 'https://shop.example.com/kettlebell-16kg',
      ),
      ActionOutcome(
        type: 'remember',
        applied: true,
        summary: 'Noted: prefers training in the evening',
        undo: 'u5',
      ),
    ],
  ),
];

/// A long reply in Markdown, which older messages and the odd new one hold,
/// after the conversation above.
final List<CoachMessage> _markdown = <CoachMessage>[
  ..._conversation,
  _person(
    DateTime(2026, 12, 9, 21, 17),
    'What does the rest of my week look like?',
  ),
  _coach(
    DateTime(2026, 12, 9, 21, 18),
    '## The rest of your week\n\n'
    'You are **two sessions** in, and the third is Thursday. Three things '
    'matter:\n\n'
    '- Keep the goblet squat at `16 kg`, four sets of 6 to 8.\n'
    '- Walk on Wednesday, *easy*, about 40 minutes.\n'
    '- Be in bed before 23:00 the night before Strength B.\n\n'
    '```\n'
    'Thu  Strength B  40 min\n'
    'Sat  Long walk   60 min\n'
    '```\n\n'
    '> Rest days are part of the plan, not a gap in it.\n\n'
    '1. Warm up for five minutes.\n'
    '2. Work sets, resting 90 seconds.\n\n'
    'That is the week. Tell me if Thursday moves.',
    <ActionOutcome>[
      ActionOutcome(
        type: 'move_session',
        applied: true,
        summary: 'Moved Long walk to Saturday',
        undo: 'u6',
        what: 'Long walk',
        was: 'Sunday',
        now: 'Saturday',
      ),
      const ActionOutcome(
        type: 'kitchen_add',
        applied: true,
        summary: 'Added oats and frozen berries to your kitchen',
      ),
      const ActionOutcome(
        type: 'log_weight',
        applied: false,
        reason: 'needs_update',
      ),
    ],
  ),
];

final CoachState _state = CoachState(
  runsPlan: true,
  undos: <UndoRecord>[
    for (final String id in <String>['u2', 'u3', 'u4', 'u5', 'u6'])
      UndoRecord(
        id: id,
        at: DateTime(2026, 12, 9, 21, 15),
        until: DateTime(2026, 12, 16, 21, 15),
        summary: '',
        changes: const <String, Object?>{},
      ),
  ],
  memory: <MemoryNote>[
    MemoryNote(
      id: 'm1',
      note: 'Prefers training in the evening',
      topic: MemoryTopic.preference,
      at: DateTime(2026, 12, 9, 21, 15),
    ),
    MemoryNote(
      id: 'm2',
      note: 'Finds lunges dull',
      topic: MemoryTopic.preference,
      at: DateTime(2026, 12, 7, 19, 41),
    ),
  ],
  commitments: <Commitment>[
    Commitment(
      id: 'k1',
      what: 'Four sessions this week',
      made: DateTime(2026, 12, 9, 7, 41),
      by: DateTime(2026, 12, 13),
      measure: CommitMeasure.sessions,
      target: 4,
    ),
  ],
  intake: IntakeState(
    coachQuestions: const <IntakeQuestion>[_asked],
    finishedAt: DateTime(2026, 11, 20),
    reaskedAt: DateTime(2026, 11, 20),
  ),
);

class _Scene {
  const _Scene({
    this.messages = const <CoachMessage>[],
    this.state,
    this.talk,
    this.tap,
    this.offline = false,
    this.callable = true,
    this.allowed = true,
    this.keyboard = false,
    this.voice = false,
    this.page = false,
    this.full = false,
    this.inbox = false,
    this.device = false,
  });

  final List<CoachMessage> messages;
  final CoachState? state;
  final TalkResult? talk;

  /// A quick reply to tap once the place is up.
  final String? tap;
  final bool offline;
  final bool callable;
  final bool allowed;
  final bool keyboard;
  final bool voice;

  /// As the pushed page rather than the place.
  final bool page;

  /// Also written at the thread's full height.
  final bool full;

  /// With rows waiting in the inbox over the conversation.
  final bool inbox;

  /// As on a phone: photos can be attached and the mic listens.
  final bool device;
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'empty': const _Scene(state: CoachState()),
  'thread': _Scene(messages: _conversation, state: _state, full: true),
  'thinking': _Scene(messages: _conversation, state: _state, tap: 'Too easy'),
  'offline': _Scene(messages: _conversation, state: _state, offline: true),
  'limit': _Scene(
    messages: _conversation,
    state: _state,
    talk: const TalkResult.failed(TalkFailure.enough),
    tap: 'Too easy',
  ),
  'timeout': _Scene(
    messages: _conversation,
    state: _state,
    talk: const TalkResult.failed(TalkFailure.timeout),
    tap: 'Too easy',
  ),
  'off-email': const _Scene(callable: false, allowed: false),
  'off-build': _Scene(messages: _conversation, state: _state, callable: false),
  'keyboard': _Scene(messages: _conversation, state: _state, keyboard: true),
  'voice': _Scene(messages: _conversation, state: _state, voice: true),
  'page': _Scene(messages: _conversation, state: _state, page: true),
  'markdown': _Scene(messages: _markdown, state: _state, full: true),
  'inbox': _Scene(messages: _conversation, state: _state, inbox: true),
  'device': _Scene(messages: _conversation, state: _state, device: true),
};

/// Which scenes also render at twice the text size, and wide.
const Set<String> _large = <String>{
  'device',
  'markdown',
  'inbox',
  'empty',
  'thread',
  'limit',
  'keyboard',
  'off-build',
  'thinking',
};
const Set<String> _wide = <String>{'empty', 'thread', 'thinking', 'off-build'};

const List<InboxItem> _waiting = <InboxItem>[
  InboxItem(
    kind: InboxKind.debrief,
    id: 'debrief',
    title: 'How did Strength B go?',
    detail: 'Yesterday, 40 minutes',
    action: 'Tell',
  ),
  InboxItem(
    kind: InboxKind.owed,
    id: 'owed',
    title: 'Make up Monday’s walk',
    detail: 'Before Sunday',
    action: 'Plan',
  ),
];

List<StoredMessage> _stored(List<CoachMessage> oldestFirst) => <StoredMessage>[
  for (final (int i, CoachMessage m) in oldestFirst.indexed)
    StoredMessage('m$i', m),
].reversed.toList();

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadRenderFonts);

  // A reply arriving under the theme, a third and two thirds typed.
  testWidgets('renders a reply being typed', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = Size(_width * 2.0, 700 * 2);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final GlobalKey frame = GlobalKey();
    final PenchantTheme theme = PenchantTheme.byId(_theme);
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light, theme),
          darkTheme: appTheme(Brightness.dark, theme),
          builder: (BuildContext context, Widget? child) =>
              SkinHost(child: child!),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: TermOutput(_markdown.last.text!, typed: true),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 330));
    await _shoot(tester, frame, '$_theme-coach-typing-1');
    await tester.pump(const Duration(milliseconds: 330));
    await _shoot(tester, frame, '$_theme-coach-typing-2');
    await tester.pump(const Duration(seconds: 1));
  }, skip: _dir.isEmpty || _theme.isEmpty);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness, double scale, Size size)
        in _theme.isNotEmpty
            ? <(String, Brightness, double, Size)>[
                for (final Brightness b in PenchantTheme.byId(
                  _theme,
                ).brightnesses) ...<(String, Brightness, double, Size)>[
                  (b.name, b, 1, Size(_width.toDouble(), 844)),
                  ('${b.name}-large', b, 2, Size(_width.toDouble(), 844)),
                  if (_large.contains(scene.key))
                    ('${b.name}-xl', b, 3.1, Size(_width.toDouble(), 844)),
                ],
              ]
            : <(String, Brightness, double, Size)>[
                ('light', Brightness.light, 1, const Size(390, 844)),
                ('dark', Brightness.dark, 1, const Size(390, 844)),
                if (_large.contains(scene.key))
                  ('large', Brightness.light, 2, const Size(390, 844)),
                if (_wide.contains(scene.key))
                  ('wide', Brightness.light, 1, const Size(1280, 800)),
              ]) {
      testWidgets('renders the Coach place, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final _Scene s = scene.value;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final GlobalKey frame = GlobalKey();

        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                offlineProvider.overrideWith(
                  (Ref ref) => Stream<bool>.value(s.offline),
                ),
                coachMessagesProvider.overrideWithValue(
                  AsyncData<List<StoredMessage>>(_stored(s.messages)),
                ),
                coachTalkProvider.overrideWith((Ref ref) => _Talk(ref, s.talk)),
                coachStateProvider.overrideWithValue(
                  AsyncData<CoachState?>(s.state),
                ),
                coachCallProvider.overrideWithValue(
                  s.callable
                      ? (Map<String, Object?> data, Duration t) async => null
                      : null,
                ),
                claudeAllowedProvider.overrideWithValue(s.allowed),
                sessionLogsProvider.overrideWithValue(
                  AsyncData<List<SessionLog>>(
                    s.messages.isEmpty
                        ? const <SessionLog>[]
                        : <SessionLog>[_log],
                  ),
                ),
                trainingProfileProvider.overrideWithValue(
                  const AsyncData<TrainingProfile?>(null),
                ),
                coachSpeechProvider.overrideWithValue(
                  s.voice || s.device ? _Speech() : null,
                ),
                coachCanListenProvider.overrideWith(
                  (Ref ref) async => s.voice || s.device,
                ),
                if (s.device) photoSourceProvider.overrideWithValue(_Photos()),
              ],
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: _theme.isEmpty
                      ? appTheme(Brightness.light)
                      : appTheme(Brightness.light, PenchantTheme.byId(_theme)),
                  darkTheme: _theme.isEmpty
                      ? appTheme(Brightness.dark)
                      : appTheme(Brightness.dark, PenchantTheme.byId(_theme)),
                  builder: _theme.isEmpty
                      ? null
                      : (BuildContext context, Widget? child) =>
                            SkinHost(child: child!),
                  home: s.page
                      ? const CoachChatPage()
                      : s.inbox
                      ? Scaffold(
                          body: SafeArea(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 380,
                                  ),
                                  child: SingleChildScrollView(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        8,
                                        20,
                                        8,
                                      ),
                                      child: InboxCard(
                                        items: _waiting,
                                        onTap: (_) {},
                                      ),
                                    ),
                                  ),
                                ),
                                const Expanded(child: CoachConversation()),
                              ],
                            ),
                          ),
                        )
                      : Scaffold(
                          body: CoachPlace(
                            shell: TrainShell(
                              onPlace: (_) {},
                              onSettings: () {},
                            ),
                          ),
                        ),
                ),
              ),
            ),
          );
          await _settle(tester);
          if (s.tap case final String label) {
            // A skin may set the label in capitals.
            await tester.tap(
              find.byWidgetPredicate(
                (Widget w) =>
                    w is Text &&
                    w.data?.replaceAll(RegExp(r'[\[\]]'), '').toUpperCase() ==
                        label.toUpperCase(),
              ),
            );
            await _settle(tester);
          }
          if (s.voice) {
            await tester.tap(find.byKey(CoachTalkToggle.buttonKey));
            await _settle(tester);
          }
          if (s.keyboard) {
            await tester.enterText(
              find.byType(TextField),
              'Can Saturday be shorter? I have',
            );
            tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 2);
            await _settle(tester);
          }
        });

        await _shoot(
          tester,
          frame,
          '${_theme.isEmpty ? '' : '$_theme-'}coach-${scene.key}-$look',
        );

        // Under a theme, the thread a screen at a time, newest first (its
        // backdrop cannot be baked at the full thread's height).
        if (s.full && _theme.isNotEmpty && scale < 3) {
          final ScrollableState list = tester.state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(ListView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          final double page = list.position.viewportDimension * 0.85;
          for (int i = 1; i < (scale > 1 ? 5 : 12); i++) {
            final double at = page * i;
            if (at - page >= list.position.maxScrollExtent) break;
            list.position.jumpTo(at.clamp(0, list.position.maxScrollExtent));
            await withClock(Clock.fixed(_now), () => _settle(tester));
            await _shoot(
              tester,
              frame,
              '$_theme-coach-${scene.key}-$look-up$i',
            );
          }
        }

        if (s.full && size.width < 600 && _theme.isEmpty) {
          final ScrollableState list = tester.state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(ListView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          final double extra = list.position.maxScrollExtent;
          if (extra > 0) {
            tester.view.physicalSize =
                Size(size.width, size.height + extra) * 2;
            await withClock(Clock.fixed(_now), () => _settle(tester));
            await _shoot(
              tester,
              frame,
              '${_theme.isEmpty ? '' : '$_theme-'}coach-${scene.key}-$look-full',
            );
          }
        }
      }, skip: _dir.isEmpty);
    }
  }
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
  await Directory(_dir).create(recursive: true);
  await File('$_dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
});
