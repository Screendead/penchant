// Renders the coach's chat (lib/train/coach/chat_page.dart) empty, mid
// conversation, while the coach writes and after a failed turn, at 390 pt in
// light, dark and twice the text size, and at 1100 pt in light and dark, to
// PNGs. Skipped unless a directory is given:
//   flutter test test/coach_chat_render_test.dart --dart-define=RENDER_DIR=<dir>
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
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/train/coach/actions.dart' show Grade;
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 9, 21, 20);

/// Answers every turn with [result], or never when it is null.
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

CoachMessage _person(DateTime at, String text) =>
    CoachMessage(role: MessageRole.person, at: at, text: text);

CoachMessage _coach(
  DateTime at,
  String text, [
  List<ActionOutcome> outcomes = const <ActionOutcome>[],
]) => CoachMessage(
  role: MessageRole.coach,
  at: at,
  text: text,
  outcomes: outcomes,
);

/// Oldest first, as written; the page takes them newest first.
final List<CoachMessage> _conversation = <CoachMessage>[
  _person(DateTime(2026, 12, 7, 19, 40), 'Done. Lunges are dull.'),
  _coach(
    DateTime(2026, 12, 7, 19, 41),
    'Dull is a reason to change the exercise, not to go easy. Split squats '
    'replace the lunges on Friday, same sets.',
    const <ActionOutcome>[
      ActionOutcome(
        type: 'swap_exercise',
        applied: true,
        summary: 'Swapped Reverse lunge for Split squat in Strength A',
      ),
    ],
  ),
  CoachMessage(
    role: MessageRole.coach,
    at: DateTime(2026, 12, 7, 19, 41),
    text:
        'One full session, one cut short, Wednesday skipped on an excuse you '
        'told me not to accept. This week you do every session.',
    verdictWeek: DateTime(2026, 11, 30),
    verdictGrade: Grade.d,
  ),
  CoachMessage(
    role: MessageRole.coach,
    at: DateTime(2026, 12, 7, 19, 42),
    text: 'Four sessions in a row after two missed weeks, the last one heavy.',
    commendation: 'Back on it',
  ),
  CoachMessage(
    role: MessageRole.event,
    at: DateTime(2026, 12, 8, 7, 0),
    text: 'Medal: four weeks running',
  ),
  _person(
    DateTime(2026, 12, 9, 7, 40),
    'Skipping today. Slept badly and work is mental.',
  ),
  _coach(
    DateTime(2026, 12, 9, 7, 41),
    'No. Bad sleep and a busy day is the excuse you told me not to accept, and '
    'the session isn’t until 18:30. It’s a 40 minute walk; it clears your head. '
    'Miss it and it joins 2 December on the owed list.',
    const <ActionOutcome>[
      ActionOutcome(
        type: 'schedule_check_in',
        applied: true,
        summary: 'Check-in set for Wednesday at 20:00',
      ),
      ActionOutcome(type: 'move_session', applied: false, reason: 'past'),
    ],
  ),
  _person(
    DateTime(2026, 12, 9, 21, 10),
    'Had a chicken curry, rice and naan, and two pints.',
  ),
  _coach(
    DateTime(2026, 12, 9, 21, 11),
    'About 40 g of protein against a floor of 134. The pints and the naan '
    'filled the gap with nothing useful. Double the chicken next time.',
    const <ActionOutcome>[
      ActionOutcome(type: 'log_meal', applied: true, summary: 'Logged a meal'),
      ActionOutcome(
        type: 'remember',
        applied: true,
        summary: 'Noted: drinks about ten a week; aiming under five',
        undo: 'u3',
      ),
    ],
  ),
  _person(DateTime(2026, 12, 9, 21, 14), 'Should I buy a kettlebell?'),
  _coach(
    DateTime(2026, 12, 9, 21, 15),
    'Yes. Your last three goblet squat sessions ended at zero reps in reserve '
    'with the 12 kg, so the dumbbells cap you. A 16 kg bell moves you on.',
    const <ActionOutcome>[
      ActionOutcome(
        type: 'suggest_purchase',
        applied: true,
        summary: 'Suggested: A 16 kg kettlebell, £54.99 at shop.example.com',
        undo: 'u4',
        link: 'https://shop.example.com/kettlebell-16kg',
      ),
    ],
  ),
  CoachMessage(
    role: MessageRole.event,
    at: DateTime(2026, 12, 9, 21, 18),
    text: 'Undid: Noted: drinks about ten a week; aiming under five',
    undid: 'u3',
  ),
];

/// The undo records the page offers: the purchase's, still live.
final CoachState _undoable = CoachState(
  undos: <UndoRecord>[
    UndoRecord(
      id: 'u4',
      at: DateTime(2026, 12, 9, 21, 15),
      until: DateTime(2026, 12, 16, 21, 15),
      summary: 'Suggested: A 16 kg kettlebell, £54.99 at shop.example.com',
      changes: const <String, Object?>{
        'purchases': <String, Object?>{'add': <Object?>[], 'drop': <Object?>[]},
      },
    ),
  ],
);

List<StoredMessage> _stored(List<CoachMessage> oldestFirst) => <StoredMessage>[
  for (final (int i, CoachMessage m) in oldestFirst.indexed)
    StoredMessage('m$i', m),
].reversed.toList();

class _Scene {
  const _Scene(this.messages, {this.talk, this.tap});

  final List<CoachMessage> messages;
  final TalkResult? talk;

  /// A quick reply to tap once the page is up.
  final String? tap;
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'empty': const _Scene(<CoachMessage>[]),
  'conversation': _Scene(_conversation),
  'writing': _Scene(_conversation, tap: 'Too easy'),
  'failed': _Scene(
    _conversation,
    talk: const TalkResult.failed(TalkFailure.offline),
    tap: 'Too easy',
  ),
};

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

  for (final (String look, Brightness brightness, double scale, double width)
      in <(String, Brightness, double, double)>[
        ('light', Brightness.light, 1, 390),
        ('dark', Brightness.dark, 1, 390),
        ('large', Brightness.light, 2, 390),
        ('wide-light', Brightness.light, 1, 1100),
        ('wide-dark', Brightness.dark, 1, 1100),
      ]) {
    for (final MapEntry<String, _Scene> scene in _scenes.entries) {
      testWidgets('renders the coach chat, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(width * 2, 844 * 2);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GlobalKey frame = GlobalKey();
        final _Scene s = scene.value;

        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                offlineProvider.overrideWith(
                  (ref) => Stream<bool>.value(false),
                ),
                coachMessagesProvider.overrideWithValue(
                  AsyncData<List<StoredMessage>>(_stored(s.messages)),
                ),
                coachTalkProvider.overrideWith((ref) => _Talk(ref, s.talk)),
                coachStateProvider.overrideWithValue(
                  AsyncData<CoachState?>(_undoable),
                ),
              ],
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light),
                  darkTheme: appTheme(Brightness.dark),
                  home: const CoachChatPage(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (s.tap case final String label) {
            await tester.tap(find.text(label));
            await tester.pumpAndSettle();
          }
          // As tall as the conversation, so one PNG shows all of it.
          if (s.messages.isNotEmpty) {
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
              tester.view.physicalSize = Size(width * 2, (844 + extra) * 2);
              await tester.pumpAndSettle();
            }
          }
        });

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/coach-chat-${scene.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty);
    }
  }
}
