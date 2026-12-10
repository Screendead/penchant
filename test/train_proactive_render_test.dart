// Renders the coach's chat while a turn the coach opened runs and after one
// failed, in light, dark, twice the text size, a phone and a wide Mac window.
// Skipped unless a directory is given:
//   flutter test test/train_proactive_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/chat_words.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/coach/talk.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final List<StoredMessage> _chat = <StoredMessage>[
  StoredMessage(
    'b',
    CoachMessage(
      role: MessageRole.coach,
      at: DateTime(2026, 12, 6, 18, 2),
      trigger: CoachTrigger.message,
      text:
          'Fine. Thursday stays. Thirty minutes, and you log it the same '
          'evening.',
    ),
  ),
  StoredMessage(
    'a',
    CoachMessage(
      role: MessageRole.person,
      at: DateTime(2026, 12, 6, 18),
      text: 'Can I move Wednesday to Thursday?',
    ),
  ),
];

class _Fixed extends ProactiveCoach {
  _Fixed(this.view);

  final ProactiveView view;

  @override
  ProactiveView build() => view;
}

typedef _Look = ({String name, Size size, Brightness brightness, double text});

const List<_Look> _looks = <_Look>[
  (name: 'light', size: Size(390, 844), brightness: Brightness.light, text: 1),
  (name: 'dark', size: Size(390, 844), brightness: Brightness.dark, text: 1),
  (name: 'large', size: Size(390, 844), brightness: Brightness.light, text: 2),
  (name: 'wide', size: Size(1100, 760), brightness: Brightness.light, text: 1),
];

final Map<String, ProactiveView> _scenes = <String, ProactiveView>{
  'running': const ProactiveView(running: true),
  'failed': const ProactiveView(
    ask: TurnAsk(triggers: <CoachTrigger>[CoachTrigger.weekStart]),
    failure: TalkFailure.offline,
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

  for (final _Look look in _looks) {
    for (final MapEntry<String, ProactiveView> scene in _scenes.entries) {
      testWidgets('renders the chat, ${scene.key}, ${look.name}', (
        WidgetTester tester,
      ) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = look.size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = look.brightness;
        tester.platformDispatcher.textScaleFactorTestValue = look.text;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GlobalKey frame = GlobalKey();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
              mealsProvider.overrideWithValue(
                const AsyncData<List<LoggedMeal>>(<LoggedMeal>[]),
              ),
              coachMessagesProvider.overrideWithValue(
                AsyncData<List<StoredMessage>>(_chat),
              ),
              proactiveCoachProvider.overrideWith(() => _Fixed(scene.value)),
              coachCallProvider.overrideWithValue(
                (Map<String, Object?> data, Duration timeout) async => null,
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
        // The thinking dot loops, so the page never settles.
        for (int i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        expect(
          find.text(
            scene.key == 'running'
                ? '${thinkingWords(null)}…'
                : failureWords(TalkFailure.offline).title,
          ),
          findsOneWidget,
        );

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/coach-chat-${scene.key}-${look.name}.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty);
    }
  }
}
