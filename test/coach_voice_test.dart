// Speaking with the coach (lib/train/coach/voice/): dictation, Talk's send
// after a pause, the reply read aloud, speaking over it, and leaving the page.
// With a directory, also renders the chat's voice states to PNGs:
//   flutter test test/coach_voice_test.dart --dart-define=RENDER_DIR=<dir>

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/say_it/speech.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/coach/voice/voice_widgets.dart';

import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

class _Speech implements CoachSpeech {
  StreamController<String>? words;
  final List<bool> listens = <bool>[];
  int stops = 0;
  final List<String> spoken = <String>[];
  Completer<bool>? speaking;
  int stoppedSpeaking = 0;

  void hear(String w) => words!.add(w);

  @override
  Future<bool> available() async => true;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Stream<String> listen({bool talk = false}) {
    unawaited(words?.close());
    listens.add(talk);
    return (words = StreamController<String>()).stream;
  }

  @override
  Future<void> stop() async {
    stops++;
    final StreamController<String>? w = words;
    words = null;
    await w?.close();
  }

  @override
  Future<bool> speak(String text, {bool talk = false}) {
    spoken.add(text);
    return (speaking = Completer<bool>()).future;
  }

  @override
  Future<void> stopSpeaking() async {
    stoppedSpeaking++;
    final Completer<bool>? s = speaking;
    speaking = null;
    if (s != null && !s.isCompleted) s.complete(false);
  }
}

StoredMessage _msg(String id, MessageRole role, String text) => StoredMessage(
  id,
  CoachMessage(role: role, at: DateTime(2026, 12, 8, 9), text: text),
);

const String _reply =
    'Good. Do the next set at the same weight and stop two short of failure.';

class _Rig {
  _Rig() {
    voice = CoachVoice(
      speech: speech,
      text: text,
      send: () async {
        sent.add(text.text);
        text.clear();
        return answer;
      },
    )..canListen = true;
    voice.messages(<StoredMessage>[_msg('a', MessageRole.coach, 'Hello.')]);
  }

  final _Speech speech = _Speech();
  final TextEditingController text = TextEditingController();
  final List<String> sent = <String>[];
  bool answer = true;
  late final CoachVoice voice;

  void reply(String words) => voice.messages(<StoredMessage>[
    _msg('c', MessageRole.coach, words),
    _msg('b', MessageRole.person, sent.last),
    _msg('a', MessageRole.coach, 'Hello.'),
  ]);
}

void main() {
  group('the voice', () {
    testWidgets('dictation fills the field and sends nothing', (
      WidgetTester tester,
    ) async {
      final _Rig rig = _Rig();
      rig.text.text = 'Knee’s fine.';
      await rig.voice.toggleDictation();
      expect(rig.voice.dictating, isTrue);
      expect(rig.speech.listens, <bool>[false]);
      rig.speech.hear('Moving on to squats');
      await tester.pump();
      expect(rig.text.text, 'Knee’s fine. Moving on to squats');
      await tester.pump(const Duration(seconds: 3));
      expect(rig.sent, isEmpty);
      await rig.voice.toggleDictation();
      await tester.pump();
      expect(rig.voice.phase, VoicePhase.idle);
      expect(rig.text.text, 'Knee’s fine. Moving on to squats');
    });

    testWidgets('Talk sends after 1.5 s of silence, not before', (
      WidgetTester tester,
    ) async {
      final _Rig rig = _Rig();
      await rig.voice.setTalk(true);
      expect(rig.speech.listens, <bool>[true]);
      expect(rig.voice.phase, VoicePhase.listening);
      rig.speech.hear('I missed Monday');
      await tester.pump(const Duration(seconds: 1));
      rig.speech.hear('I missed Monday, the gym was shut');
      await tester.pump(const Duration(milliseconds: 1400));
      expect(rig.sent, isEmpty);
      expect(rig.text.text, 'I missed Monday, the gym was shut');
      await tester.pump(const Duration(milliseconds: 200));
      expect(rig.speech.stops, 1);
      expect(rig.sent, <String>['I missed Monday, the gym was shut']);
      expect(rig.voice.phase, VoicePhase.thinking);
      rig.voice.dispose();
    });

    testWidgets('the reply is spoken, then it listens again', (
      WidgetTester tester,
    ) async {
      final _Rig rig = _Rig();
      await rig.voice.setTalk(true);
      rig.speech.hear('How many sets left?');
      await tester.pump(const Duration(seconds: 2));
      rig.reply(_reply);
      await tester.pump();
      expect(rig.speech.spoken, <String>[_reply]);
      expect(rig.voice.phase, VoicePhase.speaking);
      // Listening already, so the person can speak over it.
      expect(rig.speech.listens, <bool>[true, true]);
      rig.speech.speaking!.complete(true);
      await tester.pump();
      expect(rig.voice.phase, VoicePhase.listening);
      expect(rig.speech.listens, <bool>[true, true, true]);
      expect(rig.speech.spoken, hasLength(1));
    });

    testWidgets('speaking over the reply stops it and keeps only the '
        'person’s words', (WidgetTester tester) async {
      final _Rig rig = _Rig();
      await rig.voice.setTalk(true);
      rig.speech.hear('Next?');
      await tester.pump(const Duration(seconds: 2));
      rig.reply(_reply);
      await tester.pump();
      // The coach's own voice through the microphone is not an interruption.
      rig.speech.hear('Good do the next set');
      await tester.pump();
      expect(rig.voice.phase, VoicePhase.speaking);
      expect(rig.speech.stoppedSpeaking, 0);
      expect(rig.text.text, isEmpty);
      rig.speech.hear('Good do the next set hang on my shoulder hurts');
      await tester.pump();
      expect(rig.speech.stoppedSpeaking, 1);
      expect(rig.voice.phase, VoicePhase.listening);
      expect(rig.text.text, 'hang on my shoulder hurts');
      await tester.pump(const Duration(seconds: 2));
      expect(rig.sent.last, 'hang on my shoulder hurts');
      rig.voice.dispose();
    });

    testWidgets('a failed turn stops listening until Listen', (
      WidgetTester tester,
    ) async {
      final _Rig rig = _Rig()..answer = false;
      await rig.voice.setTalk(true);
      rig.speech.hear('Swap deadlifts');
      await tester.pump(const Duration(seconds: 2));
      expect(rig.voice.phase, VoicePhase.idle);
      expect(rig.speech.listens, hasLength(1));
      rig.voice.resume();
      expect(rig.speech.listens, hasLength(2));
    });

    testWidgets('leaving the page stops speaking and listening', (
      WidgetTester tester,
    ) async {
      final _Rig rig = _Rig();
      await rig.voice.setTalk(true);
      rig.speech.hear('Done');
      await tester.pump(const Duration(seconds: 2));
      rig.reply(_reply);
      await tester.pump();
      final int stops = rig.speech.stops;
      rig.voice.dispose();
      await tester.pump();
      expect(rig.speech.stoppedSpeaking, greaterThan(0));
      expect(rig.speech.stops, stops + 1);
    });

    testWidgets('with nothing to listen with, Talk reads replies only', (
      WidgetTester tester,
    ) async {
      final _Rig rig = _Rig();
      rig.voice.canListen = false;
      await rig.voice.setTalk(true);
      expect(rig.speech.listens, isEmpty);
      rig.sent.add('typed');
      rig.reply(_reply);
      await tester.pump();
      expect(rig.speech.spoken, <String>[_reply]);
      rig.speech.speaking!.complete(true);
      await tester.pump();
      expect(rig.voice.phase, VoicePhase.idle);
      expect(rig.speech.listens, isEmpty);
    });
  });

  group('the chat page', () {
    testWidgets('the mic dictates into the composer', (
      WidgetTester tester,
    ) async {
      final _Page page = _Page();
      await page.pump(tester);
      await tester.tap(find.byKey(CoachMicButton.buttonKey));
      await tester.pump();
      page.speech.hear('Rest day today');
      await tester.pump();
      expect(find.text('Rest day today'), findsOneWidget);
      await tester.tap(find.byTooltip(CoachChatPage.send));
      await tester.pump();
      expect(page.asked, <String>['Rest day today']);
    });

    testWidgets('Talk sends what was said and reads the reply', (
      WidgetTester tester,
    ) async {
      final _Page page = _Page();
      await page.pump(tester);
      await tester.tap(find.byKey(CoachTalkToggle.buttonKey));
      await tester.pump();
      expect(find.byKey(CoachMicButton.buttonKey), findsNothing);
      expect(find.text(CoachVoiceStrip.listening), findsOneWidget);
      page.speech.hear('Three sets done');
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(page.asked, <String>['Three sets done']);
      expect(page.speech.spoken, <String>[_reply]);
      expect(find.text(CoachVoiceStrip.speaking), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(page.speech.stoppedSpeaking, greaterThan(0));
    });
  });

  group('renders', () {
    setUpAll(loadRenderFonts);
    const Map<String, (Size, Brightness, double)> looks =
        <String, (Size, Brightness, double)>{
          'light': (Size(390, 844), Brightness.light, 1),
          'dark': (Size(390, 844), Brightness.dark, 1),
          'large': (Size(390, 844), Brightness.light, 2),
          'wide': (Size(1280, 800), Brightness.dark, 1),
        };
    for (final MapEntry<String, (Size, Brightness, double)> look
        in looks.entries) {
      testWidgets('the voice states, ${look.key}', (WidgetTester tester) async {
        final (Size size, Brightness brightness, double scale) = look.value;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final GlobalKey frame = GlobalKey();
        final _Page page = _Page();
        await page.pump(tester, frame: frame);
        Future<void> shot(String name) async {
          await tester.pump(const Duration(milliseconds: 300));
          await _shoot(tester, frame, 'coach-voice-$name-${look.key}');
        }

        await tester.tap(find.byKey(CoachMicButton.buttonKey));
        await tester.pump();
        page.speech.hear('Knee feels a bit sore after the lunges');
        await shot('dictating');
        await tester.tap(find.byKey(CoachMicButton.buttonKey));
        await tester.pump();
        await tester.tap(find.byTooltip(CoachChatPage.send));
        await tester.pump();
        page.speech.speaking?.complete(true);
        await tester.tap(find.byKey(CoachTalkToggle.buttonKey));
        await tester.pump();
        page.speech.hear('Three sets of squats done, felt heavy');
        await shot('listening');
        page.hold = Completer<void>();
        await tester.pump(const Duration(seconds: 2));
        await shot('thinking');
        page.hold!.complete();
        await tester.pump();
        await shot('speaking');
        await tester.pumpWidget(const SizedBox());
      }, skip: _dir.isEmpty);
    }
  });
}

class _Thread extends Notifier<List<StoredMessage>> {
  @override
  List<StoredMessage> build() => <StoredMessage>[
    _msg('a', MessageRole.coach, 'Morning. Legs today: squats first.'),
  ];

  void add(StoredMessage m) => state = <StoredMessage>[m, ...state];
}

final NotifierProvider<_Thread, List<StoredMessage>> _thread =
    NotifierProvider<_Thread, List<StoredMessage>>(_Thread.new);

class _Talk extends CoachTalk {
  _Talk(super.ref, this.page);

  final _Page page;

  @override
  Future<TalkResult> turn(
    TurnAsk ask, {
    CoachTrigger? retryOf,
    CoachState? written,
  }) async {
    final _Thread thread = ref.read(_thread.notifier);
    page.asked.add(ask.text!);
    thread.add(_msg('p${page.asked.length}', MessageRole.person, ask.text!));
    await page.hold?.future;
    thread.add(_msg('c${page.asked.length}', MessageRole.coach, _reply));
    return const TalkResult.ok();
  }
}

class _Page {
  final _Speech speech = _Speech();
  final List<String> asked = <String>[];
  Completer<void>? hold;

  Future<void> pump(WidgetTester tester, {GlobalKey? frame}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coachSpeechProvider.overrideWithValue(speech),
          coachCallProvider.overrideWithValue(
            (Map<String, Object?> data, Duration timeout) async => null,
          ),
          coachCanListenProvider.overrideWith((Ref ref) async => true),
          coachMessagesProvider.overrideWith(
            (Ref ref) => AsyncData<List<StoredMessage>>(ref.watch(_thread)),
          ),
          coachTalkProvider.overrideWith((Ref ref) => _Talk(ref, this)),
          offlineProvider.overrideWith((Ref ref) => Stream<bool>.value(false)),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          builder: (BuildContext context, Widget? child) =>
              RepaintBoundary(key: frame, child: child),
          home: const CoachChatPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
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
