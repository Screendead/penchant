// Renders photos in the coach's chat: the composer holding some, the
// iPhone's choice, a message's grid of one to six, one loading, one deleted
// and one that did not load, the full-screen viewer, and the Progress photos
// page comparing two. Skipped unless a directory is given:
//   flutter test test/train_coach_photos_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/photos/body_photos_page.dart';
import 'package:tracker/train/photos/photo_source.dart';
import 'package:tracker/train/photos/photo_store.dart';
import 'package:tracker/train/photos/photo_view.dart';

import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
final DateTime _now = DateTime(2026, 12, 9, 21, 20);

final Map<String, Uint8List> _art = <String, Uint8List>{};

/// A stand-in photograph: a figure, a plate or a label on a soft ground.
Future<Uint8List> _draw(int kind, Color a, Color b, Size size) async {
  final ui.PictureRecorder r = ui.PictureRecorder();
  final Canvas c = Canvas(r);
  final Rect all = Offset.zero & size;
  c.drawRect(
    all,
    Paint()
      ..shader = ui.Gradient.linear(all.topLeft, all.bottomRight, <Color>[
        a,
        b,
      ]),
  );
  final double w = size.width, h = size.height;
  final Paint pale = Paint()..color = const Color(0xFFF3E9DC);
  final Paint dark = Paint()..color = const Color(0xFF3A2E28);
  switch (kind) {
    case 0:
      c
        ..drawCircle(Offset(w / 2, h * 0.24), w * 0.1, dark)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.34, h * 0.35, w * 0.32, h * 0.34),
            Radius.circular(w * 0.09),
          ),
          dark,
        )
        ..drawRect(Rect.fromLTWH(w * 0.37, h * 0.66, w * 0.1, h * 0.3), dark)
        ..drawRect(Rect.fromLTWH(w * 0.53, h * 0.66, w * 0.1, h * 0.3), dark);
    case 1:
      c
        ..drawCircle(all.center, w * 0.36, pale)
        ..drawCircle(all.center.translate(-w * 0.1, 0), w * 0.13, dark)
        ..drawCircle(
          all.center.translate(w * 0.12, -h * 0.06),
          w * 0.1,
          Paint()..color = const Color(0xFF6C8F3C),
        );
    default:
      final Rect label = Rect.fromLTWH(w * 0.2, h * 0.14, w * 0.6, h * 0.72);
      c.drawRect(label, pale);
      for (int i = 0; i < 9; i++) {
        c.drawRect(
          Rect.fromLTWH(
            label.left + 24,
            label.top + 30 + i * label.height / 10,
            label.width * (i.isEven ? 0.8 : 0.55),
            12,
          ),
          dark,
        );
      }
  }
  final ui.Image image = await r.endRecording().toImage(w.round(), h.round());
  return (await image.toByteData(
    format: ui.ImageByteFormat.png,
  ))!.buffer.asUint8List();
}

class _Store implements PhotoStore {
  @override
  String newId() => 'new';

  @override
  Future<void> add(String uid, String id, Uint8List jpeg) async {}

  @override
  Future<void> delete(String id) async {}

  @override
  Future<Uint8List?> read(String id) => switch (id) {
    'gone' => Future<Uint8List?>.value(),
    'slow' => Completer<Uint8List?>().future,
    'broken' => Future<Uint8List?>.error(StateError('offline')),
    _ => Future<Uint8List?>.value(_art[id]),
  };
}

class _Source implements PhotoSource {
  _Source(this.picks, {this.mac = false});

  final List<String> picks;
  final bool mac;

  @override
  bool get hasCamera => !mac;

  @override
  bool get takesDrops => mac;

  @override
  Stream<PhotoPick> get dropped => const Stream<PhotoPick>.empty();

  @override
  Future<PhotoPick> camera() => choose(limit: 1);

  @override
  Future<PhotoPick> choose({required int limit}) async => PhotoPick(
    PhotoPickStatus.picked,
    photos: <PickedPhoto>[
      for (final String p in picks)
        PickedPhoto(bytes: _art[p]!, width: 600, height: 800),
    ],
  );

  @override
  Future<PhotoPick> paste({required int limit}) async =>
      const PhotoPick(PhotoPickStatus.cancelled);

  @override
  Future<bool> share(Uint8List jpeg, Rect from) async => true;
}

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

CoachMessage _sent(DateTime at, String? text, List<String> photos) =>
    CoachMessage(role: MessageRole.person, at: at, text: text, photos: photos);

CoachMessage _reply(DateTime at, String text) =>
    CoachMessage(role: MessageRole.coach, at: at, text: text, cost: 0.043);

List<StoredMessage> _thread(List<CoachMessage> oldest) => <StoredMessage>[
  for (final (int i, CoachMessage m) in oldest.indexed) StoredMessage('m$i', m),
].reversed.toList();

final List<CoachMessage> _grids = <CoachMessage>[
  _sent(DateTime(2026, 12, 8, 8, 2), 'Breakfast', <String>['meal']),
  _sent(DateTime(2026, 12, 8, 9, 30), null, <String>['label', 'meal']),
  _sent(DateTime(2026, 12, 8, 11), 'What I have here.', <String>[
    'body1',
    'label',
    'meal',
  ]),
  _sent(DateTime(2026, 12, 8, 13), null, <String>[
    'meal',
    'slow',
    'gone',
    'broken',
  ]),
  _sent(DateTime(2026, 12, 8, 15), null, <String>[
    'meal',
    'label',
    'body1',
    'body2',
    'body3',
  ]),
  _sent(DateTime(2026, 12, 8, 17), null, <String>[
    'meal',
    'label',
    'body1',
    'body2',
    'body3',
    'meal',
  ]),
];

final List<CoachMessage> _short = <CoachMessage>[
  _sent(DateTime(2026, 12, 9, 19, 2), 'Dinner, all of it.', <String>[
    'meal',
    'label',
  ]),
  _reply(
    DateTime(2026, 12, 9, 19, 3),
    'Logged: chicken, rice and greens, about 640 kcal and 48 g of protein. '
    'That puts you in range for today.',
  ),
];

final CoachState _state = CoachState(
  runsPlan: true,
  album: <AlbumPhoto>[
    for (final (int i, (String doc, DateTime at)) in <(String, DateTime)>[
      ('body1', DateTime(2026, 9, 14, 8)),
      ('body2', DateTime(2026, 10, 12, 8)),
      ('body3', DateTime(2026, 12, 7, 8)),
    ].indexed)
      AlbumPhoto(
        id: 'f${i + 1}',
        doc: doc,
        at: at,
        kind: PhotoKind.body,
        note: 'Front, relaxed, morning light',
      ),
    AlbumPhoto(
      id: 'f4',
      doc: 'meal',
      at: DateTime(2026, 12, 9, 19, 2),
      kind: PhotoKind.meal,
      note: 'Chicken thigh, white rice and greens on a dinner plate',
    ),
  ],
);

enum _Act { attach, sheet, send, keyboard, viewer }

class _Scene {
  const _Scene({
    this.messages = const <CoachMessage>[],
    this.picks = const <String>['meal', 'label'],
    this.act,
    this.page,
    this.talk,
    this.height = 844,
  });

  final List<CoachMessage> messages;
  final List<String> picks;
  final _Act? act;
  final Widget? page;
  final TalkResult? talk;
  final double height;
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'composer': _Scene(messages: _short, act: _Act.attach),
  'composer-six': _Scene(
    messages: _short,
    act: _Act.attach,
    picks: <String>['meal', 'label', 'body1', 'body2', 'body3', 'meal'],
  ),
  'composer-keyboard': _Scene(messages: _short, act: _Act.keyboard),
  'choice': _Scene(messages: _short, act: _Act.sheet),
  'sending': _Scene(messages: _short, act: _Act.send),
  'not-sent': _Scene(
    messages: _short,
    act: _Act.send,
    talk: const TalkResult.failed(TalkFailure.timeout),
  ),
  'grids': _Scene(messages: _grids, height: 2450),
  'viewer': _Scene(messages: _short, act: _Act.viewer),
  'compare': _Scene(page: BodyPhotosPage(today: DateTime(2026, 12, 9))),
};

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    // The image codec answers outside the test's clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    await loadRenderFonts();
    if (_dir.isEmpty) return;
    const Size tall = Size(600, 800);
    _art['meal'] = await _draw(
      1,
      const Color(0xFFC79A6B),
      const Color(0xFF8A5A3C),
      const Size(800, 600),
    );
    _art['label'] = await _draw(
      2,
      const Color(0xFF6E8CA0),
      const Color(0xFF2F4858),
      tall,
    );
    _art['body1'] = await _draw(
      0,
      const Color(0xFFD8CFC4),
      const Color(0xFFA79B8E),
      tall,
    );
    _art['body2'] = await _draw(
      0,
      const Color(0xFFC9D3CF),
      const Color(0xFF8FA39B),
      tall,
    );
    _art['body3'] = await _draw(
      0,
      const Color(0xFFE2D2B8),
      const Color(0xFFB79A70),
      tall,
    );
  });

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness, double scale, bool wide)
        in <(String, Brightness, double, bool)>[
          ('light', Brightness.light, 1, false),
          ('dark', Brightness.dark, 1, false),
          ('large', Brightness.light, 2, false),
          ('wide', Brightness.light, 1, true),
        ]) {
      testWidgets('renders coach photos, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final _Scene s = scene.value;
        SharedPreferences.setMockInitialValues(<String, Object>{});
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize =
            (wide ? const Size(1280, 800) : Size(390, s.height)) * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final GlobalKey frame = GlobalKey();

        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                userProvider.overrideWith((Ref ref) => Stream.value(null)),
                offlineProvider.overrideWith((Ref ref) => Stream.value(false)),
                coachMessagesProvider.overrideWithValue(
                  AsyncData<List<StoredMessage>>(_thread(s.messages)),
                ),
                coachTalkProvider.overrideWith((Ref ref) => _Talk(ref, s.talk)),
                coachStateProvider.overrideWithValue(
                  AsyncData<CoachState?>(_state),
                ),
                coachCallProvider.overrideWithValue(
                  (Map<String, Object?> data, Duration t) async => null,
                ),
                claudeAllowedProvider.overrideWithValue(true),
                sessionLogsProvider.overrideWithValue(
                  const AsyncData<List<SessionLog>>(<SessionLog>[]),
                ),
                trainingProfileProvider.overrideWithValue(
                  const AsyncData<TrainingProfile?>(null),
                ),
                coachSpeechProvider.overrideWithValue(null),
                coachCanListenProvider.overrideWith((Ref ref) async => true),
                photoStoreProvider.overrideWithValue(_Store()),
                photoSourceProvider.overrideWithValue(
                  _Source(s.picks, mac: wide),
                ),
              ],
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light),
                  darkTheme: appTheme(Brightness.dark),
                  home:
                      s.page ??
                      CoachPlace(
                        shell: TrainShell(
                          onPlace: (_) {},
                          onSettings: () {},
                          onBack: () {},
                        ),
                      ),
                ),
              ),
            ),
          );
          await _settle(tester);
          if (s.act case final _Act act when act == _Act.viewer) {
            await tester.ensureVisible(find.byType(CoachPhoto).first);
            await _settle(tester);
            await tester.tap(find.byType(CoachPhoto).first);
            await _settle(tester);
          } else if (s.act != null) {
            await tester.tap(find.byTooltip(CoachChatPage.attach));
            await _settle(tester);
            if (s.act != _Act.sheet && !wide) {
              await tester.tap(find.text('Choose photos'));
              await _settle(tester);
            }
            if (s.act == _Act.keyboard) {
              await tester.enterText(
                find.byType(TextField),
                'This is what is in the fridge, what should I have?',
              );
              tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 2);
            }
            if (s.act == _Act.send) {
              await tester.tap(find.byTooltip(CoachChatPage.send));
            }
            await _settle(tester);
          }
        });

        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await Directory(_dir).create(recursive: true);
          await File(
            '$_dir/photos-${scene.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty);
    }
  }
}
