// Blueprint's art as stills and frame sequences, for the eye. Skipped unless
// a directory is given:
//   flutter test test/skin_art/blueprint_art_render_test.dart \
//     --dart-define=RENDER_DIR=<dir>
// Stills land in <dir>; each sequence in <dir>/<name>/f_NNN.png.
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/skin_art/blueprint/blueprint_art.dart';
import 'package:tracker/design/tokens.dart';

import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const Size _screen = Size(390, 844);
// RENDER_RATIO=3 checks the hairlines at an iPhone's density.
const double _ratio =
    int.fromEnvironment('RENDER_RATIO', defaultValue: 2) * 1.0;

const BlueprintTitleData _title = BlueprintTitleData(date: '14.12.26');
const String _stampDate = '14 DEC 2026';

// Today's controls, where the mock lays them out.
const Rect _start = Rect.fromLTWH(36, 520, 118, 40);
const Rect _plan = Rect.fromLTWH(166, 520, 96, 40);
const Rect _seeAll = Rect.fromLTWH(270, 520, 92, 40);
const Rect _gear = Rect.fromLTWH(330, 62, 40, 40);
const Rect _bell = Rect.fromLTWH(282, 62, 40, 40);
const Rect _bar = Rect.fromLTWH(0, 844 - 100, 390, 100);
// Where pages and places change: all but the bar.
const Rect _page = Rect.fromLTWH(0, 0, 390, 844 - 100);
final BlueprintTitleCells _cells = blueprintTitleCells(_bar);
final Rect _log = Rect.fromCenter(
  center: _cells.log.center,
  width: 54,
  height: 54,
);

Future<void> _png(
  WidgetTester tester,
  String name,
  void Function(Canvas) paint, {
  Size size = _screen,
}) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas c = Canvas(rec)..scale(_ratio);
  paint(c);
  final ui.Picture pic = rec.endRecording();
  await tester.runAsync(() async {
    final ui.Image img = await pic.toImage(
      (size.width * _ratio).round(),
      (size.height * _ratio).round(),
    );
    final ByteData? bytes = await img.toByteData(
      format: ui.ImageByteFormat.png,
    );
    File('$_dir/$name')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
    img.dispose();
  });
  pic.dispose();
}

Future<void> _sequence(
  WidgetTester tester,
  String name,
  int frames,
  void Function(Canvas, int) paint,
) async {
  for (int i = 0; i < frames; i++) {
    await _png(
      tester,
      '$name/f_${i.toString().padLeft(3, '0')}.png',
      (Canvas c) => paint(c, i),
    );
  }
}

void _text(
  Canvas c,
  String s,
  Offset at,
  TextStyle style, {
  double opacity = 1,
  bool centred = false,
}) {
  if (opacity <= 0) {
    return;
  }
  final Color col = style.color!;
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: s,
      style: style.copyWith(color: col.withValues(alpha: col.a * opacity)),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, centred ? at - Offset(tp.width / 2, tp.height / 2) : at);
  tp.dispose();
}

TextStyle _display(Color c, double size) => TextStyle(
  fontFamily: DialFonts.display,
  fontSize: size,
  fontWeight: FontWeight.w800,
  color: c,
  height: 1.1,
);

TextStyle _body(Color c, double size, [FontWeight w = FontWeight.w500]) =>
    TextStyle(
      fontFamily: DialFonts.text,
      fontSize: size,
      fontWeight: w,
      color: c,
      height: 1.25,
    );

// A habit's mark as the app draws it: the fill and its rim.
void _bead(
  Canvas c,
  Offset o,
  double r,
  DialPalette p,
  int n, [
  double opacity = 1,
]) {
  if (opacity <= 0) {
    return;
  }
  c.drawCircle(o, r, Paint()..color = p.data[n].withValues(alpha: opacity));
  c.drawCircle(
    o,
    r - 0.75,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = p.dataRim[n].withValues(alpha: p.dataRim[n].a * opacity),
  );
}

// Simple stroke glyphs for the mock's places and buttons.
void _glyph(Canvas c, int kind, Offset o, Color col) {
  final Paint p = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = col;
  switch (kind) {
    case 0: // Today: a dial
      c.drawCircle(o, 8, p);
      c.drawLine(o, o.translate(0, -5), p);
      c.drawLine(o, o.translate(4, 2), p);
    case 1: // Training: a dumbbell
      c.drawLine(o.translate(-6, 0), o.translate(6, 0), p);
      c.drawLine(o.translate(-6, -5), o.translate(-6, 5), p);
      c.drawLine(o.translate(6, -5), o.translate(6, 5), p);
      c.drawLine(o.translate(-9, -3), o.translate(-9, 3), p);
      c.drawLine(o.translate(9, -3), o.translate(9, 3), p);
    case 2: // Food: a bowl
      c.drawArc(
        Rect.fromCircle(center: o.translate(0, -2), radius: 8),
        0,
        math.pi,
        false,
        p,
      );
      c.drawLine(o.translate(-9, -2), o.translate(9, -2), p);
    case 3: // Coach: a speech bubble
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: o.translate(0, -1), width: 18, height: 13),
          const Radius.circular(3),
        ),
        p,
      );
      c.drawLine(o.translate(-3, 5.5), o.translate(-6, 9), p);
    case 4: // a gear-ish settings mark
      c.drawCircle(o, 3.5, p);
      for (int i = 0; i < 6; i++) {
        final double a = i * math.pi / 3;
        c.drawLine(
          o + Offset(math.cos(a), math.sin(a)) * 6,
          o + Offset(math.cos(a), math.sin(a)) * 9,
          p,
        );
      }
    case 5: // a bell
      c.drawArc(
        Rect.fromCircle(center: o.translate(0, 1), radius: 7),
        math.pi,
        math.pi,
        false,
        p,
      );
      c.drawLine(o.translate(-7, 1), o.translate(-7, 5), p);
      c.drawLine(o.translate(7, 1), o.translate(7, 5), p);
      c.drawLine(o.translate(-9, 5), o.translate(9, 5), p);
      c.drawLine(o.translate(-2, 8), o.translate(2, 8), p);
    case 6: // plus
      c.drawLine(o.translate(-9, 0), o.translate(9, 0), p..strokeWidth = 2.6);
      c.drawLine(o.translate(0, -9), o.translate(0, 9), p);
  }
}

const List<String> _places = <String>['Today', 'Training', 'Food', 'Coach'];

void _placeBar(
  Canvas c,
  BlueprintInk ink, {
  double selected = 0,
  double fill = 1,
  double logPress = 0,
}) {
  paintBlueprintTitleBlock(
    c,
    _bar,
    _cells,
    ink,
    _title,
    selected: selected,
    fill: fill,
  );
  final double a = span(fill, 0.6, 1);
  for (int i = 0; i < 4; i++) {
    final Rect r = _cells.places[i];
    final bool on = (selected - i).abs() < 0.5;
    final Color col = on ? ink.line : ink.lineSoft;
    _glyph(c, i, r.center.translate(0, -8), col.withValues(alpha: a));
    _text(
      c,
      _places[i],
      r.center.translate(0, 14),
      _body(col, 11, on ? FontWeight.w700 : FontWeight.w600),
      opacity: a,
      centred: true,
    );
  }
  paintBlueprintLogButton(c, _log, ink, press: logPress, draw: fill);
  _glyph(c, 6, _log.center, ink.onFill.withValues(alpha: span(fill, 0.6, 1)));
}

// Today, mocked: header, the dial and its protractor, the session card with
// three buttons, the tally card, and the bar.
void _today(
  Canvas c,
  BlueprintInk ink, {
  double draw = 1,
  double content = 1,
  double backdrop = 1,
  double titleFill = 1,
  double selected = 0,
  Map<Rect, double> press = const <Rect, double>{},
  bool backdropOn = true,
  double hour = 15.5,
}) {
  final DialPalette p = ink.palette;
  if (backdropOn) {
    paintBlueprintBackdrop(c, _screen, ink, draw: backdrop);
  }
  _text(
    c,
    'FIG. 1 — TODAY',
    const Offset(20, 60),
    annotationStyle(ink.lineSoft),
    opacity: content,
  );
  _text(
    c,
    'Monday 14',
    const Offset(20, 74),
    _display(p.text, 32),
    opacity: content,
  );
  _text(
    c,
    'December · 3 entries',
    const Offset(21, 114),
    _body(p.muted, 15),
    opacity: content,
  );
  paintBlueprintButton(
    c,
    _bell,
    BlueprintButtonKind.icon,
    ink,
    press: press[_bell] ?? 0,
    draw: draw,
    seed: 4,
  );
  _glyph(c, 5, _bell.center, ink.line.withValues(alpha: content));
  paintBlueprintButton(
    c,
    _gear,
    BlueprintButtonKind.circle,
    ink,
    press: press[_gear] ?? 0,
    draw: draw,
    seed: 5,
  );
  _glyph(c, 4, _gear.center, ink.line.withValues(alpha: content));

  // The dial: arcs of the day's habits inside the protractor.
  const Offset o = Offset(195, 290);
  const double rad = 108;
  paintBlueprintProtractor(
    c,
    o,
    rad,
    ink,
    draw: draw,
    angle: hour * 15 * math.pi / 180,
    reading:
        '${hour.floor().toString().padLeft(2, '0')}:'
        '${((hour % 1) * 60).round().toString().padLeft(2, '0')} · '
        '${(hour * 15).toStringAsFixed(1)}°',
    bounds: Offset.zero & _screen,
  );
  c.drawCircle(
    o,
    rad - 2,
    Paint()..color = p.surface.withValues(alpha: span(draw, 0.3, 0.9)),
  );
  final Paint track = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 14
    ..color = ink.lineSoft.withValues(alpha: 0.12 * content);
  c.drawCircle(o, rad - 22, track);
  final Paint arc = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 14
    ..strokeCap = StrokeCap.butt;
  for (final (int n, double from, double len) in <(int, double, double)>[
    (0, 112, 18),
    (1, 150, 9),
    (0, 196, 14),
    (3, 214, 6),
  ]) {
    arc.color = p.data[n].withValues(alpha: content);
    c.drawArc(
      Rect.fromCircle(center: o, radius: rad - 22),
      (from - 90) * math.pi / 180,
      len * math.pi / 180,
      false,
      arc,
    );
  }
  for (final (int n, double at) in <(int, double)>[
    (0, 121),
    (1, 154),
    (0, 203),
  ]) {
    final double a = (at - 90) * math.pi / 180;
    _bead(
      c,
      o + Offset(math.cos(a), math.sin(a)) * (rad - 46),
      6,
      p,
      n,
      content,
    );
  }
  _text(
    c,
    '3',
    o.translate(0, -8),
    _display(p.text, 46),
    opacity: content,
    centred: true,
  );
  _text(
    c,
    'ENTRIES',
    o.translate(0, 24),
    annotationStyle(ink.lineSoft),
    opacity: content,
    centred: true,
  );

  // The session card, dimensioned, with three buttons.
  const Rect session = Rect.fromLTWH(20, 444, 350, 132);
  paintBlueprintCard(
    c,
    session,
    ink,
    draw: draw,
    seed: 21,
    caption: 'FIG. 2 — SESSION',
    dimensioned: true,
  );
  _text(
    c,
    'Tempo run',
    const Offset(36, 462),
    _display(p.text, 21),
    opacity: content,
  );
  _text(
    c,
    'Today · 35 min · zones 2 to 3',
    const Offset(36, 490),
    _body(p.muted, 14),
    opacity: content,
  );
  _button(
    c,
    ink,
    _start,
    BlueprintButtonKind.filled,
    'Start',
    press[_start] ?? 0,
    draw,
    content,
    31,
  );
  _button(
    c,
    ink,
    _plan,
    BlueprintButtonKind.outlined,
    'Plan',
    press[_plan] ?? 0,
    draw,
    content,
    32,
  );
  _button(
    c,
    ink,
    _seeAll,
    BlueprintButtonKind.text,
    'See all',
    press[_seeAll] ?? 0,
    draw,
    content,
    33,
  );

  // The tally card.
  const Rect tally = Rect.fromLTWH(20, 604, 350, 112);
  paintBlueprintCard(
    c,
    tally,
    ink,
    draw: draw,
    seed: 22,
    caption: 'FIG. 3 — TALLY',
  );
  for (final (int i, String name, String v) in <(int, String, String)>[
    (0, 'Coffee', '2'),
    (1, 'Wine', '1'),
    (3, 'Sweets', '0'),
  ]) {
    final double x = 36 + (i == 3 ? 2 : i) * 112.0;
    _bead(c, Offset(x + 8, 640), 7, p, i, content);
    _text(
      c,
      name,
      Offset(x + 22, 630),
      _body(p.text, 15, FontWeight.w600),
      opacity: content,
    );
    _text(c, v, Offset(x, 656), _display(p.dataInk[i], 30), opacity: content);
    _text(
      c,
      'TODAY',
      Offset(x + 24, 672),
      annotationStyle(ink.lineSoft),
      opacity: content,
    );
  }
  _placeBar(
    c,
    ink,
    selected: selected,
    fill: titleFill,
    logPress: press[_log] ?? 0,
  );
}

// Training's Plan, mocked: a second page for the transitions.
void _planPage(
  Canvas c,
  BlueprintInk ink, {
  double draw = 1,
  double content = 1,
  double selected = 1,
  bool backdropOn = true,
}) {
  final DialPalette p = ink.palette;
  if (backdropOn) {
    paintBlueprintBackdrop(c, _screen, ink);
  }
  _text(
    c,
    'FIG. 4 — PLAN',
    const Offset(20, 60),
    annotationStyle(ink.lineSoft),
    opacity: content,
  );
  _text(
    c,
    'This week',
    const Offset(20, 74),
    _display(p.text, 32),
    opacity: content,
  );
  _text(
    c,
    'Week 6 of 12 · 3 sessions',
    const Offset(21, 114),
    _body(p.muted, 15),
    opacity: content,
  );
  const List<(String, String, String)> rows = <(String, String, String)>[
    ('MON', 'Tempo run', '35 min'),
    ('WED', 'Strength A', '50 min'),
    ('FRI', 'Long easy', '70 min'),
    ('SUN', 'Mobility', '20 min'),
  ];
  for (int i = 0; i < rows.length; i++) {
    final Rect r = Rect.fromLTWH(20, 160 + i * 112.0, 350, 88);
    paintBlueprintCard(
      c,
      r,
      ink,
      draw: draw,
      seed: 40 + i,
      caption: 'DET. ${String.fromCharCode(65 + i)}',
      dimensioned: i == 0,
    );
    _text(
      c,
      rows[i].$1,
      r.topLeft.translate(16, 22),
      annotationStyle(ink.lineSoft, 10),
      opacity: content,
    );
    _text(
      c,
      rows[i].$2,
      r.topLeft.translate(16, 38),
      _display(p.text, 20),
      opacity: content,
    );
    _text(
      c,
      rows[i].$3,
      r.topLeft.translate(250, 40),
      _body(p.muted, 15),
      opacity: content,
    );
  }
  _placeBar(c, ink, selected: selected);
}

void _button(
  Canvas c,
  BlueprintInk ink,
  Rect r,
  BlueprintButtonKind kind,
  String word,
  double press,
  double draw,
  double content,
  int seed, {
  bool disabled = false,
}) {
  paintBlueprintButton(
    c,
    r,
    kind,
    ink,
    press: press,
    draw: draw,
    seed: seed,
    disabled: disabled,
  );
  final Rect face = kind == BlueprintButtonKind.filled
      ? blueprintFilledFace(r, press)
      : r;
  final Offset at = kind == BlueprintButtonKind.text
      ? face.center.translate(0, -4)
      : face.center;
  _text(
    c,
    word,
    at,
    _body(
      blueprintButtonForeground(kind, ink, disabled: disabled),
      15,
      FontWeight.w700,
    ),
    opacity: content,
    centred: true,
  );
}

TextStyle annotationStyle(Color c, [double size = 8]) => TextStyle(
  fontFamily: DialFonts.mono,
  fontSize: size,
  fontWeight: FontWeight.w500,
  letterSpacing: size * 0.12,
  color: c,
  height: 1,
);

// The press on a button: down in 80 ms, held to 250 ms, up by 400 ms; the
// retrace over the first 280 ms.
double _pressAt(double s) =>
    s < 0.08 ? easeOutCubic(s / 0.08) : (s < 0.25 ? 1 : 1 - span(s, 0.25, 0.4));

Future<void> _pressSequence(
  WidgetTester tester,
  String name,
  BlueprintInk ink,
  Rect control,
  BlueprintButtonKind kind,
  Offset touch,
) async {
  final List<BlueprintParticle> parts = spawnBlueprintPress(
    control,
    touch,
    Offset.zero & _screen,
    seed: 3,
    round: kind == BlueprintButtonKind.circle,
  );
  await _sequence(tester, name, 60, (Canvas c, int i) {
    final double s = i / 60;
    final double press = _pressAt(s);
    _today(c, ink, press: <Rect, double>{control: press});
    paintBlueprintRetrace(
      c,
      control,
      kind,
      s / 0.28,
      ink,
      touch: touch,
      press: press,
    );
    for (final BlueprintParticle p in parts) {
      paintBlueprintParticle(c, p, s, ink);
    }
  });
}

// Every control in every state, both brightnesses, side by side.
void _sheet(Canvas c) {
  for (final (int col, BlueprintInk ink) in <(int, BlueprintInk)>[
    (0, BlueprintInk.dark),
    (1, BlueprintInk.light),
  ]) {
    c.save();
    c.translate(col * 390.0, 0);
    paintBlueprintBackdrop(c, _screen, ink);
    double y = 40;
    for (final BlueprintButtonKind kind in BlueprintButtonKind.values) {
      _text(
        c,
        kind.name.toUpperCase(),
        Offset(20, y - 14),
        annotationStyle(ink.lineSoft),
      );
      for (final (int i, double press, bool disabled) in <(int, double, bool)>[
        (0, 0, false),
        (1, 1, false),
        (2, 0, true),
      ]) {
        final bool round =
            kind == BlueprintButtonKind.circle ||
            kind == BlueprintButtonKind.icon;
        final Rect r = round
            ? Rect.fromLTWH(40 + i * 120.0, y, 44, 44)
            : Rect.fromLTWH(20 + i * 120.0, y, 104, 40);
        if (round) {
          paintBlueprintButton(
            c,
            r,
            kind,
            ink,
            press: press,
            disabled: disabled,
            seed: i,
          );
          _glyph(
            c,
            kind == BlueprintButtonKind.icon ? 5 : 4,
            r.center,
            blueprintButtonForeground(kind, ink, disabled: disabled),
          );
        } else {
          _button(
            c,
            ink,
            r,
            kind,
            const <String>['Rest', 'Held', 'Off'][i],
            press,
            1,
            1,
            i,
            disabled: disabled,
          );
        }
      }
      y += 78;
    }
    // The Log button at rest and held; a sheet.
    paintBlueprintLogButton(c, Rect.fromLTWH(48, y + 4, 54, 54), ink);
    _glyph(c, 6, Offset(75, y + 31), ink.onFill);
    paintBlueprintLogButton(
      c,
      Rect.fromLTWH(168, y + 4, 54, 54),
      ink,
      press: 1,
    );
    _glyph(c, 6, Offset(195, y + 31), ink.onFill);
    paintBlueprintSheet(c, Rect.fromLTWH(0, y + 96, 390, 844 - y - 96), ink);
    _text(c, 'Log coffee', Offset(20, y + 124), _display(ink.palette.text, 24));
    c.restore();
  }
}

void main() {
  final bool skip = _dir.isEmpty;

  setUpAll(() async {
    if (!skip) {
      await loadRenderFonts();
    }
  });

  testWidgets('stills', (WidgetTester tester) async {
    await _png(
      tester,
      'today_dark.png',
      (Canvas c) => _today(c, BlueprintInk.dark),
    );
    await _png(
      tester,
      'today_light.png',
      (Canvas c) => _today(c, BlueprintInk.light),
    );
    await _png(
      tester,
      'plan_dark.png',
      (Canvas c) => _planPage(c, BlueprintInk.dark),
    );
    await _png(tester, 'controls.png', _sheet, size: const Size(780, 844));
    // The pointer's reading at the screen's edges.
    await _png(
      tester,
      'today_dark_0600.png',
      (Canvas c) => _today(c, BlueprintInk.dark, hour: 6),
    );
    await _png(
      tester,
      'today_light_1800.png',
      (Canvas c) => _today(c, BlueprintInk.light, hour: 18),
    );
  }, skip: skip);

  testWidgets('press', (WidgetTester tester) async {
    await _pressSequence(
      tester,
      'press_filled_dark',
      BlueprintInk.dark,
      _start,
      BlueprintButtonKind.filled,
      const Offset(78, 536),
    );
    await _pressSequence(
      tester,
      'press_outlined_light',
      BlueprintInk.light,
      _plan,
      BlueprintButtonKind.outlined,
      const Offset(230, 548),
    );
    await _pressSequence(
      tester,
      'press_circle_dark',
      BlueprintInk.dark,
      _gear,
      BlueprintButtonKind.circle,
      const Offset(356, 90),
    );
  }, skip: skip);

  testWidgets('page transition', (WidgetTester tester) async {
    const BlueprintInk ink = BlueprintInk.dark;
    final Shader paper = blueprintPaperShader(_screen, ink, _ratio);
    await _sequence(tester, 'page_dark', 32, (Canvas c, int i) {
      final BlueprintPageFrame f = blueprintPageFrame(i / 31);
      if (!f.incoming) {
        _today(c, ink);
        paintBlueprintEraser(
          c,
          Rect.fromLTRB(0, 0, _screen.width, _bar.top),
          f.erase,
          ink,
          paper: paper,
        );
      } else {
        _planPage(c, ink, draw: f.draw, content: f.content, selected: 0);
      }
    });
  }, skip: skip);

  testWidgets('place switch', (WidgetTester tester) async {
    for (final BlueprintInk ink in <BlueprintInk>[
      BlueprintInk.dark,
      BlueprintInk.light,
    ]) {
      await _sequence(tester, 'place_${ink.brightness.name}', 24, (
        Canvas c,
        int i,
      ) {
        final double t = i / 23;
        final double sel = easeInOutCubic(t);
        _today(c, ink, selected: sel);
        c.save();
        c.clipRect(blueprintPlaceSwitchReveal(_page, t));
        _planPage(c, ink, selected: sel);
        c.restore();
        paintBlueprintTSquare(c, _page, t, ink);
      });
    }
  }, skip: skip);

  testWidgets('launch', (WidgetTester tester) async {
    await _sequence(tester, 'launch_dark', 96, (Canvas c, int i) {
      final BlueprintLaunchFrame f = blueprintLaunchFrame(i / 95);
      _today(
        c,
        BlueprintInk.dark,
        backdrop: f.backdrop,
        titleFill: f.titleBlock,
        draw: f.chrome,
        content: span(i / 95, 0.7, 1),
      );
    });
  }, skip: skip);

  testWidgets('theme switched', (WidgetTester tester) async {
    await _sequence(tester, 'theme_switched', 96, (Canvas c, int i) {
      final double t = i / 95;
      _today(c, BlueprintInk.light);
      c.save();
      clipBlueprintPlotted(c, _screen, t);
      _today(c, BlueprintInk.dark);
      c.restore();
      paintBlueprintPlotter(c, _screen, t, BlueprintInk.dark);
    });
  }, skip: skip);

  testWidgets('entry saved', (WidgetTester tester) async {
    for (final BlueprintInk ink in <BlueprintInk>[
      BlueprintInk.dark,
      BlueprintInk.light,
    ]) {
      await _sequence(tester, 'saved_${ink.brightness.name}', 84, (
        Canvas c,
        int i,
      ) {
        final double t = i / 83;
        final double press = t < 0.06 ? 1 - t / 0.06 : 0;
        _today(c, ink, press: <Rect, double>{_log: press});
        paintBlueprintStamp(c, _log, t, ink, date: _stampDate);
      });
    }
  }, skip: skip);

  testWidgets('backdrop', (WidgetTester tester) async {
    await _sequence(tester, 'backdrop_dark', 90, (Canvas c, int i) {
      paintBlueprintBackdrop(
        c,
        _screen,
        BlueprintInk.dark,
        draw: clamp01(i / 36),
      );
    });
    await _sequence(tester, 'backdrop_light', 90, (Canvas c, int i) {
      paintBlueprintBackdrop(
        c,
        _screen,
        BlueprintInk.light,
        draw: clamp01(i / 36),
      );
    });
  }, skip: skip);
}
