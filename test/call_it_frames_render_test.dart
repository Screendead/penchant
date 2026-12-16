// Plays the Call it demo frame by frame, every 16 ms, and its stills:
//   flutter test test/call_it_frames_render_test.dart --dart-define=RENDER_DIR=<dir>
// Scenes write <dir>/<scene>/frame-NNNN.png (tools/call-it-frames.sh joins
// them into one MP4); stills go to <dir>/stills/. THEME=terminal renders the
// Terminal skin, dark only.
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/call_it/call_it_section.dart';
import 'package:tracker/call_it/range_control.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/weekly_review_page.dart';
import 'package:tracker/widgets/settings_card.dart';

import 'call_it_harness.dart';
import 'render_fonts.dart';
import 'render_theme.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _theme = String.fromEnvironment('THEME');

// Where the simulated finger is, drawn over the app.
final ValueNotifier<Offset?> _finger = ValueNotifier<Offset?>(null);

class _Recorder {
  _Recorder(this.tester, this.frame, String scene)
    : out = Directory('$_dir/$scene')..createSync(recursive: true);

  final WidgetTester tester;
  final GlobalKey frame;
  final Directory out;
  int n = 0;
  File? last;

  File _next() =>
      File('${out.path}/frame-${(n++).toString().padLeft(4, '0')}.png');

  Future<void> capture() => tester.runAsync(() async {
    final ui.Image image =
        await (frame.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
    final ByteData? png = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    last = _next()..writeAsBytesSync(png!.buffer.asUint8List());
  });

  /// [ms] of time, a frame each 16 ms.
  Future<void> play(int ms) async {
    for (int t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      await capture();
    }
  }

  /// [ms] of a still screen: the last frame repeated.
  Future<void> hold(int ms) async {
    await capture();
    for (int t = 16; t < ms; t += 16) {
      last!.copySync(_next().path);
    }
  }

  Future<void> tap(Offset at) async {
    _finger.value = at;
    await play(160);
    final TestGesture g = await tester.startGesture(at);
    await play(96);
    await g.up();
    _finger.value = null;
  }

  /// Drags from [from] by [by] over [ms], with the finger held still a
  /// moment at each end so nothing flings.
  Future<void> drag(Offset from, Offset by, int ms) async {
    _finger.value = from;
    await play(160);
    final TestGesture g = await tester.startGesture(from);
    await play(64);
    final int steps = ms ~/ 16;
    Offset at = from;
    for (int i = 1; i <= steps; i++) {
      final double t = Curves.easeInOut.transform(i / steps);
      final Offset next = from + by * t;
      await g.moveBy(next - at);
      at = next;
      _finger.value = at;
      await tester.pump(const Duration(milliseconds: 16));
      await capture();
    }
    await play(96);
    await g.up();
    _finger.value = null;
    await play(64);
  }
}

class _FingerDot extends StatelessWidget {
  const _FingerDot();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Offset?>(
    valueListenable: _finger,
    builder: (BuildContext context, Offset? at, Widget? _) => at == null
        ? const SizedBox.shrink()
        : Positioned(
            left: at.dx - 22,
            top: at.dy - 22,
            child: IgnorePointer(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0x55808080),
                  border: Border.all(color: const Color(0x99FFFFFF), width: 2),
                ),
              ),
            ),
          ),
  );
}

Future<(GlobalKey, GlobalKey<NavigatorState>)> _pumpReview(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  debugDisableShadows = false;
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(390 * 2, 844 * 2);
  addTearDown(tester.view.reset);
  final GlobalKey frame = GlobalKey();
  final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
  final Brightness shown = _theme.isEmpty ? brightness : Brightness.dark;
  await tester.pumpWidget(
    ProviderScope(
      overrides: callItOverrides(),
      child: RepaintBoundary(
        key: frame,
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            devicePixelRatio: 2,
            platformBrightness: shown,
            textScaler: TextScaler.linear(textScale),
            padding: const EdgeInsets.only(top: 47, bottom: 34),
            viewPadding: const EdgeInsets.only(top: 47, bottom: 34),
          ),
          child: Stack(
            textDirection: TextDirection.ltr,
            children: <Widget>[
              MaterialApp(
                navigatorKey: navigator,
                debugShowCheckedModeBanner: false,
                theme: appTheme(Brightness.light, renderTheme),
                darkTheme: appTheme(Brightness.dark, renderTheme),
                themeMode: shown == Brightness.dark
                    ? ThemeMode.dark
                    : ThemeMode.light,
                builder: renderSkinned,
                home: const Scaffold(body: SizedBox.shrink()),
              ),
              const _FingerDot(),
            ],
          ),
        ),
      ),
    ),
  );
  navigator.currentState!.push(
    MaterialPageRoute<void>(builder: (_) => const WeeklyReviewPage()),
  );
  await tester.pumpAndSettle();
  return (frame, navigator);
}

// The heading as a widget, since a skin may restyle its text.
final Finder _history = find.byWidgetPredicate(
  (Widget w) => w is CardSectionLabel && w.text == CallItWords.historyHeading,
);

Finder _control(String id) => find.descendant(
  of: find.byKey(ValueKey<String>('call-$id')),
  matching: find.byType(RangeControl),
);

// The point on [id]'s track at [value], [nudge] beside it to reach an end.
Offset _at(WidgetTester tester, String id, num value, {double nudge = 0}) {
  final Rect box = tester.getRect(_control(id));
  final num top = tester.widget<RangeControl>(_control(id)).max;
  const double inset = 22;
  return Offset(
    box.left + inset + (box.width - 2 * inset) * value / top + nudge,
    box.center.dy,
  );
}

double _perStep(WidgetTester tester, String id) {
  final Rect box = tester.getRect(_control(id));
  final num top = tester.widget<RangeControl>(_control(id)).max;
  return (box.width - 44) / top;
}

Future<void> _scrollTo(
  WidgetTester tester,
  _Recorder rec,
  Finder target,
  double toY,
  int ms,
) async {
  final double dy = tester.getTopLeft(target).dy - toY;
  await rec.drag(const Offset(300, 640), Offset(0, -dy), ms);
}

Future<void> _withMonday(Future<void> Function() body) {
  final DateTime origin = DateTime.now();
  return withClock(
    Clock(() => callNow.add(DateTime.now().difference(origin))),
    body,
  );
}

Future<void> _still(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final Directory out = Directory('$_dir/stills')..createSync(recursive: true);
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 3);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  final String theme = _theme.isEmpty ? '' : '-$_theme';
  File(
    '${out.path}/call-it-$name$theme.png',
  ).writeAsBytesSync(png!.buffer.asUint8List());
});

void main() {
  setUpAll(loadRenderFonts);

  testWidgets('the demo: make this week’s call, then the scores', (
    WidgetTester tester,
  ) async {
    await _withMonday(() async {
      final (GlobalKey frame, _) = await _pumpReview(tester);
      final _Recorder rec = _Recorder(tester, frame, '1-call');
      await rec.hold(1800);
      await rec.tap(tester.getCenter(find.text(CallItWords.make)));
      await rec.play(600);
      await tester.pumpAndSettle();
      await rec.hold(900);
      // Wine: the guess down from its usual 8 to 5, then the low end up to 4.
      await rec.drag(
        _at(tester, 'wine', 8),
        Offset(-3 * _perStep(tester, 'wine'), 0),
        900,
      );
      await rec.hold(300);
      await rec.drag(
        _at(tester, 'wine', 2, nudge: -RangeControl.endGap),
        Offset(2 * _perStep(tester, 'wine'), 0),
        600,
      );
      await rec.hold(400);
      // Sessions: the high end out to 4, the low end in to 3.
      await rec.drag(
        _at(tester, 'sessions', 3, nudge: RangeControl.endGap + 6),
        Offset(_perStep(tester, 'sessions'), 0),
        500,
      );
      await rec.drag(
        _at(tester, 'sessions', 2, nudge: -RangeControl.endGap - 6),
        Offset(_perStep(tester, 'sessions'), 0),
        500,
      );
      await rec.hold(700);
      await rec.tap(tester.getCenter(find.text('Done')));
      await rec.play(500);
      await tester.pumpAndSettle();
      await rec.hold(1600);
      await _scrollTo(tester, rec, _history, 110, 1400);
      await rec.hold(2400);
      await rec.drag(const Offset(300, 640), const Offset(0, -330), 1100);
      await rec.hold(3000);
      rec.last!.copySync('$_dir/poster.png');
      await rec.drag(const Offset(300, 640), const Offset(0, -300), 900);
      await rec.hold(1800);
      debugDisableShadows = true;
    });
  }, skip: _dir.isEmpty || _theme.isNotEmpty);

  testWidgets('the scores in dark at twice the text size', (
    WidgetTester tester,
  ) async {
    await _withMonday(() async {
      final (GlobalKey frame, _) = await _pumpReview(
        tester,
        brightness: Brightness.dark,
        textScale: 2,
      );
      final _Recorder rec = _Recorder(tester, frame, '2-dark-2x');
      await tester.scrollUntilVisible(
        _history,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await rec.hold(1200);
      await rec.drag(const Offset(300, 640), const Offset(0, -420), 1400);
      await rec.hold(2600);
      debugDisableShadows = true;
    });
  }, skip: _dir.isEmpty || _theme.isNotEmpty);

  for (final Brightness brightness in Brightness.values) {
    for (final double scale in <double>[1, 2]) {
      final String name = '${brightness.name}${scale == 2 ? '-2x' : ''}';
      testWidgets('stills $name', (WidgetTester tester) async {
        await _withMonday(() async {
          final (GlobalKey frame, _) = await _pumpReview(
            tester,
            brightness: brightness,
            textScale: scale,
          );
          await _still(tester, frame, 'card-$name');
          await tester.tap(find.text(CallItWords.make));
          await tester.pumpAndSettle();
          await _still(tester, frame, 'sheet-$name');
          await tester.ensureVisible(find.text('Done'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          await _still(tester, frame, 'made-$name');
          await tester.scrollUntilVisible(
            _history,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -40),
          );
          await tester.pumpAndSettle();
          await _still(tester, frame, 'history-$name');
          debugDisableShadows = true;
        });
      }, skip: _dir.isEmpty || (_theme.isNotEmpty && brightness.index == 1));
    }
  }
}
