// Terminal's art, composed on mock screens at 390x844: Today, a pushed page,
// a sheet, every button state, and frame sequences of a press, the page
// transition, the place switch, the three occasions and the backdrop.
// Skipped unless a directory is given:
//   flutter test test/skin_art/terminal_art_render_test.dart \
//     --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/fan_layout.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/skin_art/terminal/terminal_art.dart';
import 'package:tracker/design/skin_art/terminal/terminal_skin.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/skins/themes/terminal.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/widgets/undo_bar.dart';

import '../palette_names.dart';
import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const Size _phone = Size(390, 844);
const TermInk _ink = TermInk.standard;
final List<Color> _habits = terminalDark.data;

final TermTextCache _text = TermTextCache(capacity: 400);
final TermBackdrop _backdrop = TermBackdrop(seed: 7);
final CrtVeil _veil = CrtVeil();
final TermRadar _radar = TermRadar();

typedef _Paint = void Function(Canvas canvas, Size size);

class _FnPainter extends CustomPainter {
  _FnPainter(this.fn);
  final _Paint fn;
  @override
  void paint(Canvas canvas, Size size) => fn(canvas, size);
  @override
  bool shouldRepaint(_FnPainter old) => true;
}

final GlobalKey _frame = GlobalKey();

Future<void> _shoot(
  WidgetTester tester,
  Size size,
  _Paint paint,
  String name, {
  double ratio = 2,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: _frame,
          child: SizedBox.fromSize(
            size: size,
            child: CustomPaint(painter: _FnPainter(paint)),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    final ui.Image image =
        await (_frame.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: ratio);
    final ByteData? png = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    final File file = File('$_dir/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
  });
}

// --- the mock screens -------------------------------------------------------

class _ButtonSpec {
  const _ButtonSpec(this.kind, this.rect, this.label, {this.cursor = false});
  final TermButtonKind kind;
  final Rect rect;
  final String label;
  final bool cursor;
}

const _ButtonSpec _primary = _ButtonSpec(
  TermButtonKind.filled,
  Rect.fromLTWH(28, 588, 214, 44),
  'MOVE A SESSION',
  cursor: true,
);
const _ButtonSpec _skip = _ButtonSpec(
  TermButtonKind.outlined,
  Rect.fromLTWH(254, 588, 108, 44),
  'SKIP',
);
const _ButtonSpec _week = _ButtonSpec(
  TermButtonKind.text,
  Rect.fromLTWH(20, 650, 170, 40),
  'view week',
);
const _ButtonSpec _help = _ButtonSpec(
  TermButtonKind.icon,
  Rect.fromLTWH(262, 650, 44, 40),
  '?',
);
const _ButtonSpec _back = _ButtonSpec(
  TermButtonKind.circle,
  Rect.fromLTWH(318, 650, 40, 40),
  '<',
);

TextStyle _labelStyle(_ButtonSpec b, Color color) =>
    b.kind == TermButtonKind.text
    ? TermType.glow(14, color: color, tracking: 0.4)
    : b.kind == TermButtonKind.icon || b.kind == TermButtonKind.circle
    ? TermType.glow(17, color: color, weight: FontWeight.w700)
    : TermType.command(13.5, color: color);

/// A button with its label, as the app would compose it: the chrome behind,
/// the label in the colour the chrome asks for.
void _button(
  Canvas canvas,
  _ButtonSpec b, {
  double seconds = 0,
  bool held = false,
  double press = -1,
  bool disabled = false,
}) {
  final Color color = termButtonLabel(
    kind: b.kind,
    held: held,
    press: press,
    disabled: disabled,
  );
  final TextStyle style = _labelStyle(
    b,
    color,
  ).copyWith(shadows: color == _ink.tube ? const <Shadow>[] : null);
  final TextPainter tp = _text.painter(b.label, style);
  final double shift = b.kind == TermButtonKind.text ? 12 : 0;
  final double cursorRoom = b.cursor ? 6 : 0;
  final Offset at = Offset(
    (b.rect.center.dx - tp.width / 2 + shift - cursorRoom).roundToDouble(),
    (b.rect.center.dy - tp.height / 2).roundToDouble(),
  );
  paintTermButton(
    canvas,
    b.rect,
    kind: b.kind,
    held: held,
    press: press,
    disabled: disabled,
    cursor: b.cursor,
    seconds: seconds,
    label: at & tp.size,
  );
  tp.paint(canvas, at);
}

void _glitchedButton(
  Canvas canvas,
  _ButtonSpec b,
  double seconds,
  double press,
) {
  final double amount = termGlitchAmount(press);
  paintTermGlitch(
    canvas,
    b.rect,
    amount,
    11,
    (Canvas c) => _button(c, b, seconds: seconds, press: press),
    frame: (press * 30).floor(),
  );
}

const List<(String, int, int, String)> _rows = <(String, int, int, String)>[
  ('coffee', 0, 4, 'drink'),
  ('doomscroll', 4, 45, 'min'),
  ('takeaway', 1, 2, 'item'),
];

void _todayPane(Canvas canvas, Rect r) {
  paintTermPane(
    canvas,
    r,
    title: 'today',
    coord: '0x1F',
    footer: '3 habits',
    text: _text,
  );
  final TextStyle name = TermType.glow(13.5, color: _ink.phosphor);
  final TextStyle count = TermType.glow(
    13.5,
    color: _ink.hot,
    weight: FontWeight.w700,
  );
  final TextStyle unit = TermType.glow(11, color: _ink.dim, bloom: 0);
  for (int i = 0; i < _rows.length; i++) {
    final (String label, int habit, int n, String u) = _rows[i];
    final double cy = r.top + 26 + i * 24;
    final Color c = _habits[habit];
    canvas.drawRect(
      Rect.fromCenter(center: Offset(r.left + 20, cy), width: 7, height: 7),
      Paint()..color = c,
    );
    _text.paintAt(canvas, label, name, r.left + 32, cy);
    // A meter of cells in the habit's colour.
    final int lit = math.min(10, (n / (habit == 4 ? 6 : 0.6)).round());
    for (int k = 0; k < 10; k++) {
      canvas.drawRect(
        Rect.fromLTWH(r.left + 150 + k * 9, cy - 5, 7, 10),
        Paint()..color = k < lit ? c : c.withValues(alpha: 0.16),
      );
    }
    final TextPainter tp = _text.painter('$n', count);
    tp.paint(canvas, Offset(r.right - 56 - tp.width, cy - tp.height / 2));
    _text.paintAt(canvas, u, unit, r.right - 50, cy);
  }
}

void _trainPane(Canvas canvas, Rect r) {
  paintTermPane(
    canvas,
    r,
    title: 'train',
    coord: '0x2A',
    footer: 'wk 06/12',
    text: _text,
    focus: 1,
  );
  _text.paintAt(
    canvas,
    'next  intervals 6x400m',
    TermType.glow(13.5, color: _ink.phosphor),
    r.left + 16,
    r.top + 24,
  );
  _text.paintAt(
    canvas,
    'thu 18:00  ~42 min  z4',
    TermType.glow(11.5, color: _ink.dim, bloom: 0, tracking: 0.3),
    r.left + 16,
    r.top + 44,
  );
}

const List<TermBlip> _blips = <TermBlip>[
  TermBlip(0.18, 0.84, Color(0xFFA973E9)),
  TermBlip(1.85, 0.84, Color(0xFFFFB347)),
  TermBlip(2.53, 0.84, Color(0xFFFFB347)),
  TermBlip(2.6, 0.62, Color(0xFF4D96FF)),
  TermBlip(3.27, 0.62, Color(0xFF4D96FF)),
  TermBlip(3.36, 0.84, Color(0xFFFF7A59)),
  TermBlip(3.47, 0.84, Color(0xFFFFB347)),
  TermBlip(3.79, 0.62, Color(0xFF4D96FF)),
];

/// Today as Terminal draws it, [seconds] into its life.
void _today(
  Canvas canvas,
  Size size,
  double seconds, {
  double heading = 1,
  double primaryPress = -1,
  bool veil = true,
}) {
  _backdrop.paint(canvas, size, seconds);
  final TextStyle prompt = TermType.glow(
    11.5,
    color: _ink.dim,
    bloom: 0.3,
    tracking: 0.3,
  );
  _text.paintAt(canvas, 'penchant:~/today \$ date', prompt, 20, 62);
  paintTermTypedLine(
    canvas,
    const Offset(20, 74),
    'MON 14 DEC',
    heading,
    TermType.glow(28, color: _ink.bright, weight: FontWeight.w700, tracking: 1),
    _text,
    cursorAfter: true,
    seconds: seconds,
  );
  _text.paintAt(
    canvas,
    '15:30  uptime 214d',
    TermType.glow(11.5, color: _ink.dim, bloom: 0, tracking: 0.3),
    20,
    122,
  );
  final Offset dial = const Offset(195, 262);
  canvas.drawCircle(
    dial,
    126,
    Paint()..color = _ink.tube.withValues(alpha: 0.8),
  );
  _radar.paint(
    canvas,
    dial,
    124,
    seconds: seconds + 33,
    text: _text,
    blips: _blips,
  );
  final TextPainter big = _text.painter(
    '12',
    TermType.glow(40, color: _ink.bright, weight: FontWeight.w600),
  );
  big.paint(canvas, dial - Offset(big.width / 2, big.height / 2 + 8));
  final TextPainter cap = _text.painter(
    'ENTRIES',
    TermType.command(10, color: _ink.dim, bloom: 0),
  );
  cap.paint(canvas, dial + Offset(-cap.width / 2, 20));
  _todayPane(canvas, const Rect.fromLTWH(16, 408, 358, 92));
  _trainPane(canvas, const Rect.fromLTWH(16, 518, 358, 128));
  if (primaryPress >= 0) {
    _glitchedButton(canvas, _primary, seconds, primaryPress);
  } else {
    _button(canvas, _primary, seconds: seconds);
  }
  _button(canvas, _skip, seconds: seconds);
  _button(canvas, _week, seconds: seconds);
  _button(canvas, _help, seconds: seconds);
  _button(canvas, _back, seconds: seconds);
  final Rect bar = Rect.fromLTWH(0, size.height - 88, size.width, 88);
  paintTermStatusLine(
    canvas,
    bar,
    places: const <String>['today', 'train', 'food', 'coach'],
    current: 0,
    previous: 1,
    clock: '15:30 14-dec',
    text: _text,
  );
  paintTermLogButton(
    canvas,
    Offset(size.width / 2, bar.top + 26),
    56,
    seconds: seconds,
  );
  if (veil) {
    _veil.paint(canvas, size, seconds);
  }
}

/// A pushed page: a habit's detail.
void _detail(Canvas canvas, Size size, double seconds) {
  _backdrop.paint(canvas, size, seconds, opacity: 0.6);
  _text.paintAt(
    canvas,
    'penchant:~/habits \$ cat coffee',
    TermType.glow(11.5, color: _ink.dim, bloom: 0.3, tracking: 0.3),
    20,
    62,
  );
  _text.paintAt(
    canvas,
    'COFFEE',
    TermType.glow(28, color: _ink.bright, weight: FontWeight.w700, tracking: 1),
    20,
    92,
  );
  final Rect week = const Rect.fromLTWH(16, 130, 358, 190);
  paintTermPane(canvas, week, title: 'last 7 days', coord: '0x07', text: _text);
  const List<int> days = <int>[3, 5, 2, 4, 6, 1, 4];
  const List<String> names = <String>['m', 't', 'w', 't', 'f', 's', 's'];
  for (int i = 0; i < 7; i++) {
    final double x = week.left + 28 + i * 47;
    for (int k = 0; k < days[i]; k++) {
      canvas.drawRect(
        Rect.fromLTWH(x, week.bottom - 42 - k * 20, 26, 16),
        Paint()
          ..color = _habits[0].withValues(alpha: k == days[i] - 1 ? 1 : 0.7),
      );
    }
    _text.paintAt(
      canvas,
      names[i],
      TermType.glow(11, color: _ink.dim, bloom: 0),
      x + 9,
      week.bottom - 16,
    );
  }
  final Rect log = const Rect.fromLTWH(16, 338, 358, 210);
  paintTermPane(
    canvas,
    log,
    title: 'log',
    coord: '0x3C',
    footer: 'tail -5',
    text: _text,
  );
  const List<String> lines = <String>[
    '15:12  coffee   1 drink',
    '13:15  coffee   1 drink',
    '09:55  coffee   1 drink',
    '09:40  coffee   1 drink',
    '07:05  coffee   1 drink',
  ];
  for (int i = 0; i < lines.length; i++) {
    _text.paintAt(
      canvas,
      lines[i],
      TermType.glow(13.5, color: i == 0 ? _ink.hot : _ink.phosphor),
      log.left + 16,
      log.top + 30 + i * 34,
    );
  }
  _button(
    canvas,
    const _ButtonSpec(
      TermButtonKind.filled,
      Rect.fromLTWH(16, 572, 358, 48),
      'LOG ONE NOW',
      cursor: true,
    ),
    seconds: seconds,
  );
  _veil.paint(canvas, size, seconds);
}

/// Today in Paper, as the theme switch leaves it.
void _paperish(Canvas canvas, Size size) {
  canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFF6F4EF));
  final Paint card = Paint()..color = const Color(0xFFFFFFFF);
  canvas.drawCircle(
    const Offset(195, 262),
    124,
    Paint()..color = const Color(0xFFEFECE5),
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(16, 408, 358, 92),
      const Radius.circular(18),
    ),
    card,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(16, 518, 358, 128),
      const Radius.circular(18),
    ),
    card,
  );
  _text.paintAt(
    canvas,
    'Monday 14 December',
    const TextStyle(
      fontFamily: 'Red Hat Display',
      fontSize: 26,
      fontWeight: FontWeight.w900,
      color: Color(0xFF1D1C1A),
    ),
    20,
    92,
  );
  canvas.drawRect(Rect.fromLTWH(0, size.height - 88, size.width, 88), card);
}

void _sheet(Canvas canvas, Size size, double seconds) {
  _today(canvas, size, seconds, veil: false);
  canvas.drawRect(Offset.zero & size, Paint()..color = terminalDark.scrim);
  final Rect sheet = Rect.fromLTWH(0, 430, size.width, size.height - 430);
  paintTermSheet(canvas, sheet, title: 'record', text: _text);
  final TextStyle field = TermType.glow(14, color: _ink.phosphor);
  final TextStyle label = TermType.glow(
    10.5,
    color: _ink.dim,
    bloom: 0,
    tracking: 0.8,
  );
  _text.paintAt(canvas, 'HABIT', label, 22, sheet.top + 44);
  _text.paintAt(canvas, '> coffee', field, 22, sheet.top + 64);
  _text.paintAt(canvas, 'AMOUNT', label, 22, sheet.top + 98);
  _text.paintAt(canvas, '> 2 drinks', field, 22, sheet.top + 118);
  _text.paintAt(canvas, 'WHEN', label, 22, sheet.top + 152);
  paintTermTypedLine(
    canvas,
    Offset(22, sheet.top + 162),
    '> now, 15:30',
    1,
    field,
    _text,
    cursorAfter: true,
    seconds: seconds,
  );
  _button(
    canvas,
    _ButtonSpec(
      TermButtonKind.outlined,
      Rect.fromLTWH(16, sheet.top + 218, 110, 46),
      'CANCEL',
    ),
  );
  _button(
    canvas,
    _ButtonSpec(
      TermButtonKind.filled,
      Rect.fromLTWH(138, sheet.top + 218, 236, 46),
      'SAVE ENTRY',
      cursor: true,
    ),
    seconds: seconds,
  );
  _veil.paint(canvas, size, seconds);
}

void _states(Canvas canvas, Size size) {
  _backdrop.paint(canvas, size, 2, opacity: 0.5);
  final List<String> heads = <String>['rest', 'held', 'press f1', 'disabled'];
  for (int col = 0; col < 4; col++) {
    _text.paintAt(
      canvas,
      heads[col],
      TermType.glow(10, color: _ink.dim, bloom: 0),
      14 + col * 94,
      40,
    );
  }
  final List<_ButtonSpec> kinds = <_ButtonSpec>[
    const _ButtonSpec(TermButtonKind.filled, Rect.zero, 'GO', cursor: true),
    const _ButtonSpec(TermButtonKind.outlined, Rect.zero, 'SKIP'),
    const _ButtonSpec(TermButtonKind.text, Rect.zero, 'more'),
    const _ButtonSpec(TermButtonKind.icon, Rect.zero, '?'),
    const _ButtonSpec(TermButtonKind.circle, Rect.zero, '<'),
  ];
  for (int row = 0; row < kinds.length; row++) {
    for (int col = 0; col < 4; col++) {
      final _ButtonSpec k = kinds[row];
      final _ButtonSpec b = _ButtonSpec(
        k.kind,
        k.kind == TermButtonKind.circle
            ? Rect.fromLTWH(14 + col * 94 + 22, 66 + row * 64, 40, 40)
            : k.kind == TermButtonKind.icon
            ? Rect.fromLTWH(14 + col * 94 + 20, 64 + row * 64, 44, 44)
            : Rect.fromLTWH(10 + col * 94, 64 + row * 64, 86, 44),
        k.label,
        cursor: k.cursor,
      );
      _button(
        canvas,
        b,
        seconds: 0.2,
        held: col == 1,
        press: col == 2 ? 0.01 : -1,
        disabled: col == 3,
      );
    }
  }
  _veil.paint(canvas, size, 4);
}

// --- contrast, as test/contrast_test.dart scores it -------------------------

double _lum(Color c) {
  double l(double s) =>
      s <= 0.04045 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * l(c.r) + 0.7152 * l(c.g) + 0.0722 * l(c.b);
}

Color _over(Color top, Color bottom) => Color.alphaBlend(top, bottom);

double _ratio(Color a, Color b) {
  final double la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

// The skin in a real MaterialApp: a press on a dressed button, a pushed
// page typing itself in, and the launch and entry-saved overlays.
class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SkinGround(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: 200),
              FilledButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(DialPageRoute<void>(builder: (_) => const _Pushed())),
                child: const Text('SAVE ENTRY'),
              ),
              const SizedBox(height: 20),
              OutlinedButton(onPressed: () {}, child: const Text('CANCEL')),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Pushed extends StatelessWidget {
  const _Pushed();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SkinGround(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: <Widget>[
            Text('COFFEE', style: Theme.of(context).textTheme.headlineMedium),
            for (int i = 0; i < 14; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('0${i % 10}:${10 + i}  coffee  1 drink'),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _app(WidgetTester tester, {bool launch = false}) async {
  tester.view
    ..physicalSize = _phone
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.dark, terminalTheme),
        themeMode: ThemeMode.dark,
        darkTheme: appTheme(Brightness.dark, terminalTheme),
        builder: (BuildContext context, Widget? child) =>
            SkinHost(launch: launch, child: child!),
        home: const _Home(),
      ),
    ),
  );
}

Future<void> _snap(WidgetTester tester, String name) =>
    tester.runAsync(() async {
      final ui.Image image =
          await (_frame.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final ByteData? png = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      final File file = File('$_dir/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(png!.buffer.asUint8List());
    });

void main() {
  setUpAll(loadRenderFonts);

  test('the palette clears the contrast pairs it is scored on', () {
    final Map<String, Color> p = paletteByName(terminalDark);
    final List<String> fails = <String>[];
    void need(String name, Color fg, Color bg, double min) {
      final double r = _ratio(_over(fg, bg), bg);
      if (r < min) {
        fails.add('$name ${r.toStringAsFixed(2)} < $min');
      }
    }

    for (final String fg in <String>['text', 'muted']) {
      for (final String bg in <String>[
        'bg',
        'surface',
        'surface2',
        'dangerContainer',
      ]) {
        need('$fg/$bg', p[fg]!, p[bg]!, 4.5);
      }
      for (int n = 1; n <= 5; n++) {
        final Color data = p['data$n']!;
        need(
          '$fg/data$n surface',
          p[fg]!,
          _over(data.withValues(alpha: 0.18), p['surface']!),
          4.5,
        );
        need(
          '$fg/data$n bg',
          p[fg]!,
          _over(data.withValues(alpha: 0.16), p['bg']!),
          4.5,
        );
      }
    }
    need('text/clear', p['text']!, p['clear']!, 4.5);
    need('onAccent/accent', p['onAccent']!, p['accent']!, 4.5);
    need('bg/muted', p['bg']!, p['muted']!, 4.5);
    for (final String bg in <String>[
      'bg',
      'surface',
      'surface2',
      'dangerContainer',
    ]) {
      need('danger/$bg', p['danger']!, p[bg]!, 4.5);
    }
    for (final String bg in <String>['bg', 'surface', 'clear']) {
      need('clearInk/$bg', p['clearInk']!, p[bg]!, 4.5);
    }
    for (int n = 1; n <= 5; n++) {
      for (final String bg in <String>['bg', 'surface', 'surface2']) {
        need('data${n}Ink/$bg', p['data${n}Ink']!, p[bg]!, 4.5);
      }
      need('wedgeInk/data$n', p['wedgeInk']!, p['data$n']!, 4.5);
    }
    for (final String bg in <String>['bg', 'surface', 'surface2']) {
      need('accent/$bg', p['accent']!, p[bg]!, 3);
      need('outline/$bg', p['outline']!, p[bg]!, 3);
      need('spoke/$bg', p['spoke']!, p[bg]!, 3);
    }
    expect(fails, isEmpty);
  });

  group('renders', () {
    testWidgets('stills', (WidgetTester tester) async {
      await _shoot(
        tester,
        _phone,
        (Canvas c, Size s) => _today(c, s, 0.2),
        'today',
      );
      await _shoot(
        tester,
        _phone,
        (Canvas c, Size s) => _detail(c, s, 0.2),
        'detail',
      );
      await _shoot(
        tester,
        _phone,
        (Canvas c, Size s) => _sheet(c, s, 0.2),
        'sheet',
      );
      await _shoot(
        tester,
        const Size(390, 400),
        _states,
        'button_states',
        ratio: 3,
      );
      await _shoot(
        tester,
        const Size(300, 300),
        (Canvas c, Size s) {
          _backdrop.paint(c, s, 1);
          _radar.paint(
            c,
            s.center(Offset.zero),
            130,
            seconds: 33,
            text: _text,
            blips: _blips,
          );
          _veil.paint(c, s, 4);
        },
        'radar',
        ratio: 3,
      );
    });

    testWidgets('press', (WidgetTester tester) async {
      const Rect crop = Rect.fromLTWH(0, 500, 390, 210);
      final TermBurst burst = TermBurst();
      final Offset touch = _primary.rect.center + const Offset(30, 4);
      burst.spawn(_primary.rect, touch, 5);
      for (int f = 0; f < 60; f++) {
        final double t = f / 60;
        await _shoot(
          tester,
          crop.size,
          (Canvas c, Size s) {
            c.translate(-crop.left, -crop.top);
            _today(c, _phone, 0.3 + t, primaryPress: t, veil: false);
            burst.paint(c, t);
            c.translate(crop.left, crop.top);
            _veil.paint(c, s, 0.3 + t);
          },
          'press/f${f.toString().padLeft(3, '0')}',
          ratio: 3,
        );
      }
    });

    testWidgets('page transition', (WidgetTester tester) async {
      for (int f = 0; f < 18; f++) {
        // 180 ms is eleven frames; two before and five after.
        final double p = (f - 2) / 11;
        await _shoot(tester, _phone, (Canvas c, Size s) {
          if (p < 0) {
            _today(c, s, 1 + f / 60);
            return;
          }
          paintTermTypeIn(
            c,
            s,
            p,
            (Canvas c2) => _detail(c2, s, 1 + f / 60),
            outgoing: (Canvas c2) => _today(c2, s, 1 + f / 60, veil: false),
          );
        }, 'page/f${f.toString().padLeft(3, '0')}');
      }
    });

    testWidgets('place switch', (WidgetTester tester) async {
      for (int f = 0; f < 6; f++) {
        final double p = (f - 1.5) / 3;
        await _shoot(tester, _phone, (Canvas c, Size s) {
          paintTermPlaceSwitch(
            c,
            s,
            p.clamp(0, 1),
            (Canvas c2) => _today(c2, s, 1),
            (Canvas c2) => _detail(c2, s, 1),
            seed: 3,
          );
        }, 'place/f${f.toString().padLeft(3, '0')}');
      }
    });

    testWidgets('launch', (WidgetTester tester) async {
      const int frames = 58;
      for (int f = 0; f <= frames; f++) {
        await _shoot(tester, _phone, (Canvas c, Size s) {
          TermBoot.paint(
            c,
            s,
            f / frames,
            _text,
            app: (Canvas c2) => _today(c2, s, f / 60, veil: false),
          );
          _veil.paint(c, s, f / 60);
        }, 'launch/f${f.toString().padLeft(3, '0')}');
      }
    });

    testWidgets('theme switched', (WidgetTester tester) async {
      const int frames = 78;
      for (int f = 0; f <= frames; f++) {
        final double p = f / frames;
        await _shoot(tester, _phone, (Canvas c, Size s) {
          TermPowerCycle.paint(
            c,
            s,
            p,
            (Canvas c2) => _paperish(c2, s),
            (Canvas c2) => _today(c2, s, f / 60, veil: false),
          );
          if (p > 0.6) {
            _veil.paint(c, s, f / 60);
          }
        }, 'theme/f${f.toString().padLeft(3, '0')}');
      }
    });

    testWidgets('entry saved', (WidgetTester tester) async {
      const int frames = 102;
      for (int f = 0; f <= frames; f++) {
        await _shoot(tester, _phone, (Canvas c, Size s) {
          _today(c, s, 2 + f / 60, veil: false);
          final Rect bar = Rect.fromLTWH(0, s.height - 88, s.width, 88);
          TermStatusMessage.paint(
            c,
            bar,
            bar.top + 26,
            f / frames,
            _text,
            gap: 80,
            seed: 9,
          );
          _veil.paint(c, s, 2 + f / 60);
        }, 'saved/f${f.toString().padLeft(3, '0')}');
      }
    });

    testWidgets('backdrop', (WidgetTester tester) async {
      for (int f = 0; f < 90; f++) {
        await _shoot(tester, _phone, (Canvas c, Size s) {
          _backdrop.paint(c, s, f / 30);
          _veil.paint(c, s, f / 30);
        }, 'backdrop/f${f.toString().padLeft(3, '0')}');
      }
    });

    testWidgets('heading types in', (WidgetTester tester) async {
      for (int f = 0; f < 16; f++) {
        await _shoot(tester, const Size(390, 140), (Canvas c, Size s) {
          _backdrop.paint(c, s, f / 60);
          paintTermTypedLine(
            c,
            const Offset(20, 60),
            'MON 14 DEC',
            f / 12,
            TermType.glow(
              28,
              color: _ink.bright,
              weight: FontWeight.w700,
              tracking: 1,
            ),
            _text,
            cursorAfter: true,
            seconds: f / 60,
          );
          _veil.paint(c, s, f / 60);
        }, 'heading/f${f.toString().padLeft(3, '0')}');
      }
    });

    testWidgets('real app: press and push', (WidgetTester tester) async {
      await _app(tester);
      await tester.pump(const Duration(milliseconds: 500));
      final TestGesture g = await tester.startGesture(
        tester.getCenter(find.text('SAVE ENTRY')) + const Offset(40, 0),
      );
      for (int f = 0; f < 40; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        await _snap(tester, 'real-press/f${f.toString().padLeft(3, '0')}');
      }
      await g.up();
      for (int f = 0; f < 24; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        await _snap(tester, 'real-push/f${f.toString().padLeft(3, '0')}');
      }
      final BuildContext context = tester.element(find.byType(_Pushed));
      SkinHost.mark(context, SkinOccasion.entrySaved);
      for (int f = 0; f < 110; f += 1) {
        await tester.pump(const Duration(milliseconds: 16));
        if (f % 3 == 0) {
          await _snap(tester, 'real-saved/f${f.toString().padLeft(3, '0')}');
        }
      }
    });

    testWidgets('real app: launch', (WidgetTester tester) async {
      await _app(tester, launch: true);
      for (int f = 0; f < 62; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        await _snap(tester, 'real-launch/f${f.toString().padLeft(3, '0')}');
      }
    });

    testWidgets('the tmux line at each text size', (WidgetTester tester) async {
      const List<String> names = <String>['Today', 'Training', 'Food', 'Coach'];
      for (final double scale in <double>[1, 1.3, 2]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final double h = (47 + 16 * scale.clamp(1, 1.3)).roundToDouble();
        await _shoot(
          tester,
          Size(390, h + 20),
          (Canvas c, Size size) {
            c.drawRect(Offset.zero & size, Paint()..color = terminalDark.bg);
            for (int i = 0; i < 4; i++) {
              final double x = i < 2 ? i * 78.5 : 233 + (i - 2) * 78.5;
              const TerminalSkin().paintOver(
                c,
                SkinSurface(
                  part: SkinPart.placeButton,
                  rect: Rect.fromLTWH(x, 10, 78.5, h),
                  radius: DialRadius.tile,
                  palette: terminalDark,
                  index: i,
                  label: names[i],
                  states: <WidgetState>{if (i == 1) WidgetState.selected},
                ),
              );
            }
          },
          'tmux-x$scale',
          ratio: 3,
        );
      }
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    testWidgets('real app: the undo bar', (WidgetTester tester) async {
      await _app(tester);
      await tester.pump(const Duration(milliseconds: 500));
      final BuildContext context = tester.element(find.byType(_Home));
      showUndoBar(
        ScaffoldMessenger.of(context),
        const TextSpan(text: 'Logged 1 drink of Water at 11:33'),
        onUndo: () {},
        detail: 'What was going on?',
      );
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await _snap(tester, 'real-undo');
    });

    testWidgets('the fan as a menu window', (WidgetTester tester) async {
      const double scale = 1;
      await _shoot(tester, const Size(390, 390), (Canvas c, Size size) {
        _backdrop.paint(c, size, 1);
        final Offset centre = size.center(Offset.zero);
        for (int k = 0; k < 6; k++) {
          c.drawPath(
            wedgePath(k, 6, scale).shift(centre),
            Paint()..color = k < 3 ? _habits[k] : terminalDark.surface2,
          );
          c.drawPath(
            wedgePath(k, 6, scale).shift(centre),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = _ink.phosphor,
          );
        }
        for (int k = 0; k < 6; k++) {
          final Path wedge = wedgePath(k, 6, scale).shift(centre);
          const TerminalSkin().paintOver(
            c,
            SkinSurface(
              part: SkinPart.fanTile,
              rect: wedge.getBounds(),
              radius: 0,
              palette: terminalDark,
              index: k,
              count: 6,
              shape: wedge,
              label: 'coffee',
              sincePress: k == 1 ? 0.06 : double.infinity,
            ),
          );
        }
        _veil.paint(c, size, 2);
      }, 'fan-menu');
    });
  }, skip: _dir.isEmpty ? 'no RENDER_DIR' : null);
}
