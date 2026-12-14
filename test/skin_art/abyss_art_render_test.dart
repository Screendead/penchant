// Abyss's art, painted straight onto a canvas in a Today-like mock: the
// composed screen, the control states, a sheet, the dial rim, a press, both
// transitions, the three occasions and the backdrop. Skipped unless a
// directory is given:
//   flutter test test/skin_art/abyss_art_render_test.dart \
//     --dart-define=RENDER_DIR=<dir>
// Sequences land as numbered PNGs in a folder each, for ffmpeg.
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/abyss/abyss.dart';
import 'package:tracker/design/tokens.dart';

import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const Size _screen = Size(390, 844);
const double _ratio = 2;

const DialPalette _pal = AbyssPalette.dark;

// ---- Drawing helpers ------------------------------------------------------

Offset _text(
  Canvas c,
  String s,
  Offset at, {
  double size = 15,
  FontWeight weight = FontWeight.w500,
  Color color = const Color(0xFFE6F7F8),
  String family = 'Red Hat Text',
  bool centre = false,
  bool right = false,
  double spacing = 0,
}) {
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: family,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        fontFeatures: DialFonts.tabular,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final Offset o = centre
      ? at - Offset(tp.width / 2, tp.height / 2)
      : (right
            ? at - Offset(tp.width, tp.height / 2)
            : at - Offset(0, tp.height / 2));
  tp.paint(c, o);
  return Offset(tp.width, tp.height);
}

void _icon(Canvas c, IconData icon, Offset centre, double size, Color color) {
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontFamily: icon.fontFamily,
        fontSize: size,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, centre - Offset(tp.width / 2, tp.height / 2));
}

void _bead(Canvas c, Offset at, int slot, double r) {
  AbyssChrome.glowOval(
    c,
    Rect.fromCircle(center: at, radius: r * 3.2),
    _pal.data[slot],
    0.75,
  );
  c.drawCircle(at, r, Paint()..color = _pal.data[slot]);
}

// The squish of a pressed control, about its centre.
void _squished(Canvas c, Rect r, double seconds, void Function() draw) {
  final ({double sx, double sy}) s = AbyssPress.squish(seconds);
  c.save();
  c.translate(r.center.dx, r.center.dy);
  c.scale(s.sx, s.sy);
  c.translate(-r.center.dx, -r.center.dy);
  draw();
  c.restore();
}

// ---- The mock screens -----------------------------------------------------

class _Scene {
  final AbyssBackdropArt backdrop = AbyssBackdropArt();
  final AbyssVeilArt veil = AbyssVeilArt();
  final AbyssDialRim rim = AbyssDialRim();
}

final _Scene _scene = _Scene();

const Rect _card1 = Rect.fromLTWH(20, 452, 350, 104);
const Rect _card2 = Rect.fromLTWH(20, 570, 350, 120);
const Rect _start = Rect.fromLTWH(36, 630, 118, 44);
const Rect _swap = Rect.fromLTWH(164, 630, 100, 44);
const Rect _skip = Rect.fromLTWH(272, 630, 84, 44);
const Rect _more = Rect.fromLTWH(322, 584, 36, 36);
const Offset _dialAt = Offset(195, 290);
const Rect _bar = Rect.fromLTWH(0, 760, 390, 84);
const Offset _logAt = Offset(195, 778);
const Offset _prevAt = Offset(40, 70);
const Offset _nextAt = Offset(350, 70);

// Habit, minute of the day.
const List<(int, int)> _day = <(int, int)>[
  (3, 40),
  (0, 425),
  (4, 440),
  (0, 580),
  (0, 595),
  (4, 750),
  (1, 770),
  (0, 795),
  (4, 870),
];

// Anchors for launch, in the order they light.
const List<Rect> _launchAnchors = <Rect>[
  Rect.fromLTWH(63, 158, 264, 264),
  _card1,
  _card2,
  Rect.fromLTWH(20, 50, 40, 40),
  Rect.fromLTWH(168, 751, 54, 54),
  _bar,
];

typedef _Press = ({Rect rect, Offset touch, double seconds});

void _deep(
  Canvas c,
  double t, {
  double light = 1,
  List<AbyssPulse> pulses = const <AbyssPulse>[],
}) {
  _scene.backdrop.paint(c, _screen, t, pulses: pulses, light: light);
}

void _header(
  Canvas c,
  double t,
  String title,
  String sub, {
  double light = 1,
  bool back = false,
}) {
  AbyssChrome.circleButton(c, _prevAt, 40, t: t, light: light);
  _icon(
    c,
    back ? Icons.arrow_back : Icons.chevron_left,
    _prevAt,
    22,
    _pal.text,
  );
  if (!back) {
    AbyssChrome.circleButton(
      c,
      _nextAt,
      40,
      t: t,
      disabled: true,
      light: light,
    );
    _icon(c, Icons.chevron_right, _nextAt, 22, AbyssPalette.disabledInk);
  }
  _text(
    c,
    title,
    const Offset(195, 62),
    size: 28,
    weight: FontWeight.w800,
    family: DialFonts.display,
    centre: true,
  );
  _text(
    c,
    sub,
    const Offset(195, 90),
    size: 13,
    color: _pal.muted,
    centre: true,
  );
}

void _today(
  Canvas c,
  double t, {
  double light = 1,
  _Press? press,
  bool deep = true,
  List<AbyssPulse> pulses = const <AbyssPulse>[],
  double barSelected = 0,
  bool bar = true,
}) {
  if (deep) _deep(c, t, light: light, pulses: pulses);
  _header(c, t, 'Today', 'Wednesday 9 December', light: light);

  // The dial.
  c.drawCircle(
    _dialAt,
    118,
    Paint()
      ..shader = ui.Gradient.radial(
        _dialAt + const Offset(0, -40),
        140,
        const <Color>[Color(0x40103747), Color(0x59061624)],
      ),
  );
  _scene.rim.paint(c, _dialAt, 132, t: t, light: light);
  for (final (int h, int minute) in _day) {
    final double a = minute / 1440 * math.pi * 2 - math.pi / 2;
    _bead(c, _dialAt + Offset(math.cos(a), math.sin(a)) * 104, h, 6.5);
  }
  _text(
    c,
    '9',
    _dialAt + const Offset(0, -10),
    size: 72,
    weight: FontWeight.w800,
    family: DialFonts.display,
    centre: true,
  );
  _text(
    c,
    'entries today',
    _dialAt + const Offset(0, 34),
    size: 13,
    color: _pal.muted,
    centre: true,
  );

  // Tally card.
  AbyssChrome.card(
    c,
    RRect.fromRectAndRadius(_card1, const Radius.circular(24)),
    t: t,
    seed: 1,
    light: light,
  );
  for (final (int i, int slot, String name, String n)
      in <(int, int, String, String)>[
        (0, 0, 'Coffee', '4'),
        (1, 4, 'Doomscrolling', '45 min'),
      ]) {
    final double y = _card1.top + 30 + i * 44;
    _bead(c, Offset(_card1.left + 26, y), slot, 6);
    _text(
      c,
      name,
      Offset(_card1.left + 44, y),
      size: 16,
      weight: FontWeight.w600,
    );
    _text(
      c,
      n,
      Offset(_card1.right - 22, y),
      size: 16,
      weight: FontWeight.w600,
      family: DialFonts.mono,
      right: true,
      color: _pal.dataInk[slot],
    );
    if (i == 0) {
      c.drawLine(
        Offset(_card1.left + 20, y + 22),
        Offset(_card1.right - 20, y + 22),
        Paint()..color = _pal.line,
      );
    }
  }

  // Session card with four kinds of button.
  AbyssChrome.card(
    c,
    RRect.fromRectAndRadius(_card2, const Radius.circular(24)),
    t: t,
    seed: 2,
    light: light,
  );
  _text(
    c,
    'UPPER BODY',
    Offset(_card2.left + 18, _card2.top + 24),
    size: 12,
    weight: FontWeight.w700,
    color: AbyssPalette.glow,
    spacing: 1.4,
  );
  _text(
    c,
    'Week 6 · 40 minutes',
    Offset(_card2.left + 18, _card2.top + 46),
    size: 16,
    weight: FontWeight.w600,
  );
  AbyssChrome.button(
    c,
    _more,
    AbyssButtonKind.icon,
    t: t,
    light: light,
    press: press?.rect == _more ? AbyssPress.glow(press!.seconds) : 0,
  );
  _icon(c, Icons.more_horiz, _more.center, 20, _pal.text);

  void drawButton(Rect r, AbyssButtonKind kind, String label) {
    final bool pressed = press?.rect == r;
    final double s = pressed ? press!.seconds : -1;
    void draw() {
      AbyssChrome.button(
        c,
        r,
        kind,
        t: t,
        light: light,
        press: pressed ? AbyssPress.glow(s) : 0,
      );
      _text(
        c,
        label,
        r.center,
        size: 16,
        weight: FontWeight.w700,
        centre: true,
        color: kind == AbyssButtonKind.filled
            ? AbyssPalette.onBody
            : AbyssPalette.glow,
      );
    }

    pressed ? _squished(c, r, s, draw) : draw();
  }

  drawButton(_start, AbyssButtonKind.filled, 'Start');
  drawButton(_swap, AbyssButtonKind.outlined, 'Swap');
  drawButton(_skip, AbyssButtonKind.text, 'Skip');

  if (bar) _placeBar(c, t, light: light, selected: barSelected);
}

void _placeBar(
  Canvas c,
  double t, {
  double light = 1,
  double selected = 0,
  double logPress = 0,
}) {
  AbyssChrome.placeBar(
    c,
    _bar,
    count: 5,
    selected: selected,
    iconY: 26,
    t: t,
    light: light,
  );
  const List<(IconData, String)> places = <(IconData, String)>[
    (Icons.today, 'Today'),
    (Icons.fitness_center, 'Training'),
    (Icons.add, ''),
    (Icons.restaurant, 'Food'),
    (Icons.chat_bubble_outline, 'Coach'),
  ];
  for (int i = 0; i < places.length; i++) {
    if (i == 2) continue;
    final double x = _bar.width / 5 * (i + 0.5);
    final bool on = (selected - i).abs() < 0.5;
    final Color ink = on ? AbyssPalette.glowPale : _pal.muted;
    _icon(c, places[i].$1, Offset(x, _bar.top + 24), 24, ink);
    _text(
      c,
      places[i].$2,
      Offset(x, _bar.top + 56),
      size: 11,
      weight: FontWeight.w600,
      centre: true,
      color: ink,
    );
  }
  AbyssChrome.logButton(c, _logAt, 54, t: t, light: light, press: logPress);
  _icon(c, Icons.add, _logAt, 30, _pal.onAccent);
}

void _training(Canvas c, double t, {bool deep = true, bool bar = true}) {
  if (deep) _deep(c, t);
  _text(
    c,
    'Training',
    const Offset(24, 70),
    size: 30,
    weight: FontWeight.w800,
    family: DialFonts.display,
  );
  const Rect week = Rect.fromLTWH(20, 116, 350, 132);
  AbyssChrome.card(
    c,
    RRect.fromRectAndRadius(week, const Radius.circular(24)),
    t: t,
    seed: 5,
  );
  _text(
    c,
    'THIS WEEK',
    Offset(week.left + 18, week.top + 24),
    size: 12,
    weight: FontWeight.w700,
    color: AbyssPalette.glow,
    spacing: 1.4,
  );
  for (int i = 0; i < 7; i++) {
    final Offset o = Offset(week.left + 34 + i * 47, week.top + 76);
    AbyssChrome.circleButton(
      c,
      o,
      34,
      t: t,
      disabled: i > 3,
      press: i == 2 ? 0.6 : 0,
    );
    _text(
      c,
      'MTWTFSS'[i],
      o,
      size: 13,
      weight: FontWeight.w700,
      centre: true,
      color: i > 3 ? AbyssPalette.disabledInk : _pal.text,
    );
  }
  const Rect next = Rect.fromLTWH(20, 262, 350, 170);
  AbyssChrome.card(
    c,
    RRect.fromRectAndRadius(next, const Radius.circular(24)),
    t: t,
    seed: 6,
  );
  _text(
    c,
    'NEXT SESSION',
    Offset(next.left + 18, next.top + 24),
    size: 12,
    weight: FontWeight.w700,
    color: AbyssPalette.glow,
    spacing: 1.4,
  );
  _text(
    c,
    'Upper body',
    Offset(next.left + 18, next.top + 54),
    size: 22,
    weight: FontWeight.w800,
    family: DialFonts.display,
  );
  _text(
    c,
    '6 exercises · 40 minutes',
    Offset(next.left + 18, next.top + 82),
    size: 14,
    color: _pal.muted,
  );
  const Rect go = Rect.fromLTWH(38, 372, 314, 46);
  AbyssChrome.button(c, go, AbyssButtonKind.filled, t: t);
  _text(
    c,
    'Start session',
    go.center,
    size: 16,
    weight: FontWeight.w700,
    centre: true,
    color: AbyssPalette.onBody,
  );
  const Rect hist = Rect.fromLTWH(20, 446, 350, 200);
  AbyssChrome.card(
    c,
    RRect.fromRectAndRadius(hist, const Radius.circular(24)),
    t: t,
    seed: 7,
  );
  _text(
    c,
    'PROGRESS',
    Offset(hist.left + 18, hist.top + 24),
    size: 12,
    weight: FontWeight.w700,
    color: AbyssPalette.glow,
    spacing: 1.4,
  );
  final Path line = Path()..moveTo(hist.left + 20, hist.bottom - 40);
  for (int i = 1; i <= 12; i++) {
    line.lineTo(
      hist.left + 20 + i * 26,
      hist.bottom - 40 - 90 * (i / 12) * (0.8 + 0.2 * math.sin(i * 1.3)),
    );
  }
  c.drawPath(
    line,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = AbyssPalette.glow.withValues(alpha: 0.18),
  );
  c.drawPath(
    line,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AbyssPalette.glow,
  );
  if (bar) _placeBar(c, t, selected: 1);
}

void _detail(Canvas c, double t, {bool deep = true}) {
  if (deep) _deep(c, t + 3);
  _header(c, t, 'Coffee', 'Habit 1 · drinks', back: true);
  const Rect stats = Rect.fromLTWH(20, 120, 350, 120);
  AbyssChrome.card(
    c,
    RRect.fromRectAndRadius(stats, const Radius.circular(24)),
    t: t,
    seed: 9,
  );
  for (int i = 0; i < 3; i++) {
    final double x = stats.left + 60 + i * 115;
    _text(
      c,
      <String>['4', '23', '3.1'][i],
      Offset(x, stats.top + 52),
      size: 34,
      weight: FontWeight.w800,
      family: DialFonts.display,
      centre: true,
      color: i == 0 ? _pal.dataInk[0] : _pal.text,
    );
    _text(
      c,
      <String>['today', 'this week', 'a day'][i],
      Offset(x, stats.top + 88),
      size: 13,
      color: _pal.muted,
      centre: true,
    );
  }
  const Rect chart = Rect.fromLTWH(20, 254, 350, 220);
  AbyssChrome.card(
    c,
    RRect.fromRectAndRadius(chart, const Radius.circular(24)),
    t: t,
    seed: 10,
  );
  for (int i = 0; i < 14; i++) {
    final double h = 30 + 110 * abyssHash(i, 900);
    final Rect bar = Rect.fromLTWH(
      chart.left + 22 + i * 22.5,
      chart.bottom - 30 - h,
      13,
      h,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(6)),
      Paint()..color = _pal.data[0].withValues(alpha: i == 13 ? 1 : 0.55),
    );
  }
  const Rect edit = Rect.fromLTWH(20, 492, 350, 50);
  AbyssChrome.button(c, edit, AbyssButtonKind.outlined, t: t);
  _text(
    c,
    'Edit habit',
    edit.center,
    size: 16,
    weight: FontWeight.w700,
    centre: true,
    color: AbyssPalette.glow,
  );
}

// The app as it was before the flood: Paper, ink on warm paper.
void _paper(Canvas c) {
  const DialPalette p = DialPalette.light;
  c.drawRect(Offset.zero & _screen, Paint()..color = p.bg);
  Paint shadow() => Paint()
    ..color = const Color(0x14000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
  for (final Offset o in <Offset>[_prevAt, _nextAt]) {
    c.drawCircle(o, 20, shadow());
    c.drawCircle(o, 20, Paint()..color = p.surface);
  }
  _icon(c, Icons.chevron_left, _prevAt, 22, p.text);
  _icon(c, Icons.chevron_right, _nextAt, 22, p.text.withValues(alpha: 0.35));
  _text(
    c,
    'Today',
    const Offset(195, 62),
    size: 28,
    weight: FontWeight.w800,
    family: DialFonts.display,
    centre: true,
    color: p.text,
  );
  _text(
    c,
    'Wednesday 9 December',
    const Offset(195, 90),
    size: 13,
    color: p.muted,
    centre: true,
  );
  c.drawCircle(
    _dialAt,
    132,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..color = p.surface2,
  );
  for (final (int h, int minute) in _day) {
    final double a = minute / 1440 * math.pi * 2 - math.pi / 2;
    c.drawCircle(
      _dialAt + Offset(math.cos(a), math.sin(a)) * 104,
      6.5,
      Paint()..color = p.data[h],
    );
  }
  _text(
    c,
    '9',
    _dialAt + const Offset(0, -10),
    size: 72,
    weight: FontWeight.w800,
    family: DialFonts.display,
    centre: true,
    color: p.text,
  );
  _text(
    c,
    'entries today',
    _dialAt + const Offset(0, 34),
    size: 13,
    color: p.muted,
    centre: true,
  );
  for (final Rect r in <Rect>[_card1, _card2]) {
    final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(24));
    c.drawRRect(rr.shift(const Offset(0, 2)), shadow());
    c.drawRRect(rr, Paint()..color = p.surface);
  }
  _text(
    c,
    'Coffee',
    Offset(_card1.left + 44, _card1.top + 30),
    size: 16,
    weight: FontWeight.w600,
    color: p.text,
  );
  _text(
    c,
    'Doomscrolling',
    Offset(_card1.left + 44, _card1.top + 74),
    size: 16,
    weight: FontWeight.w600,
    color: p.text,
  );
  c.drawCircle(
    Offset(_card1.left + 26, _card1.top + 30),
    6,
    Paint()..color = p.data[0],
  );
  c.drawCircle(
    Offset(_card1.left + 26, _card1.top + 74),
    6,
    Paint()..color = p.data[4],
  );
  _text(
    c,
    'UPPER BODY',
    Offset(_card2.left + 18, _card2.top + 24),
    size: 12,
    weight: FontWeight.w700,
    color: p.muted,
    spacing: 1.4,
  );
  _text(
    c,
    'Week 6 · 40 minutes',
    Offset(_card2.left + 18, _card2.top + 46),
    size: 16,
    weight: FontWeight.w600,
    color: p.text,
  );
  c.drawRRect(
    RRect.fromRectAndRadius(_start, const Radius.circular(22)),
    Paint()..color = p.accent,
  );
  _text(
    c,
    'Start',
    _start.center,
    size: 16,
    weight: FontWeight.w700,
    centre: true,
    color: p.onAccent,
  );
  c.drawRRect(
    RRect.fromRectAndRadius(_swap, const Radius.circular(22)),
    Paint()
      ..style = PaintingStyle.stroke
      ..color = p.outline,
  );
  _text(
    c,
    'Swap',
    _swap.center,
    size: 16,
    weight: FontWeight.w700,
    centre: true,
    color: p.text,
  );
  _text(
    c,
    'Skip',
    _skip.center,
    size: 16,
    weight: FontWeight.w700,
    centre: true,
    color: p.text,
  );
  c.drawRect(_bar, Paint()..color = p.surface);
  c.drawLine(_bar.topLeft, _bar.topRight, Paint()..color = p.line);
  c.drawCircle(_logAt, 27, Paint()..color = p.accent);
  _icon(c, Icons.add, _logAt, 30, p.onAccent);
  for (int i = 0; i < 5; i++) {
    if (i == 2) continue;
    _icon(
      c,
      <IconData>[
        Icons.today,
        Icons.fitness_center,
        Icons.add,
        Icons.restaurant,
        Icons.chat_bubble_outline,
      ][i],
      Offset(_bar.width / 5 * (i + 0.5), _bar.top + 24),
      24,
      i == 0 ? p.text : p.muted,
    );
  }
}

// ---- Output ---------------------------------------------------------------

Future<void> _write(
  String name,
  Size size,
  void Function(Canvas c) paint,
) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas c = Canvas(rec);
  c.scale(_ratio);
  c.clipRect(Offset.zero & size);
  paint(c);
  final ui.Image img = await rec.endRecording().toImage(
    (size.width * _ratio).round(),
    (size.height * _ratio).round(),
  );
  final ByteData? png = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  final File f = File('$_dir/$name.png');
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(png!.buffer.asUint8List());
}

Future<void> _sequence(
  String name,
  int frames,
  double fps,
  void Function(Canvas c, int i, double secs) paint, {
  Size size = _screen,
}) async {
  for (int i = 0; i < frames; i++) {
    await _write(
      '$name/f${i.toString().padLeft(3, '0')}',
      size,
      (Canvas c) => paint(c, i, i / fps),
    );
  }
}

ui.Picture _record(void Function(Canvas c) paint) {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  paint(Canvas(rec));
  return rec.endRecording();
}

void _posed(Canvas c, ui.Picture pic, AbyssScreenPose pose) {
  if (pose.opacity <= 0) return;
  c.save();
  c.translate(_screen.width / 2 + pose.dx, _screen.height / 2 + pose.dy);
  c.scale(pose.scale);
  c.translate(-_screen.width / 2, -_screen.height / 2);
  if (pose.opacity < 1) {
    c.saveLayer(
      Offset.zero & _screen,
      Paint()..color = Color.fromRGBO(0, 0, 0, pose.opacity),
    );
  }
  c.drawPicture(pic);
  AbyssTransitions.depth(c, Offset.zero & _screen, pose.dim);
  if (pose.opacity < 1) c.restore();
  c.restore();
}

void main() {
  if (_dir.isEmpty) {
    test('Abyss art renders', () {}, skip: 'needs --dart-define=RENDER_DIR');
    return;
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadRenderFonts);

  // Before the first far creature's pass, so the mock is the screen alone.
  const double t0 = 1;

  test('stills', () async {
    await _write('mock_dark', _screen, (Canvas c) {
      _today(c, t0);
      _scene.veil.paint(c, _screen, t0);
    });
    await _write('mock_training', _screen, (Canvas c) {
      _training(c, t0);
      _scene.veil.paint(c, _screen, t0);
    });
    await _write('mock_detail', _screen, (Canvas c) {
      _detail(c, t0);
      _scene.veil.paint(c, _screen, t0);
    });
    // A sheet over Today.
    await _write('sheet', _screen, (Canvas c) {
      _today(c, t0);
      c.drawRect(Offset.zero & _screen, Paint()..color = _pal.scrim);
      const Rect sheet = Rect.fromLTWH(0, 470, 390, 374);
      AbyssChrome.sheet(c, sheet, t: t0);
      _text(
        c,
        'Coffee',
        const Offset(24, 520),
        size: 24,
        weight: FontWeight.w800,
        family: DialFonts.display,
      );
      _text(c, 'How many?', const Offset(24, 550), size: 14, color: _pal.muted);
      AbyssChrome.circleButton(c, const Offset(110, 640), 52, t: t0);
      _icon(c, Icons.remove, const Offset(110, 640), 26, _pal.text);
      _text(
        c,
        '1',
        const Offset(195, 640),
        size: 52,
        weight: FontWeight.w800,
        family: DialFonts.display,
        centre: true,
      );
      AbyssChrome.circleButton(c, const Offset(280, 640), 52, t: t0, press: 1);
      _icon(c, Icons.add, const Offset(280, 640), 26, _pal.text);
      const Rect save = Rect.fromLTWH(24, 740, 342, 52);
      AbyssChrome.button(c, save, AbyssButtonKind.filled, t: t0);
      _text(
        c,
        'Save',
        save.center,
        size: 17,
        weight: FontWeight.w700,
        centre: true,
        color: AbyssPalette.onBody,
      );
    });
    // Every control, at rest, pressed and disabled.
    const Size grid = Size(390, 560);
    await _write('controls', grid, (Canvas c) {
      _scene.backdrop.paint(c, grid, t0, creatures: false);
      const List<String> cols = <String>['Rest', 'Pressed', 'Disabled'];
      for (int col = 0; col < 3; col++) {
        _text(
          c,
          cols[col],
          Offset(70 + col * 125, 28),
          size: 12,
          weight: FontWeight.w700,
          centre: true,
          color: _pal.muted,
        );
      }
      for (int row = 0; row < 4; row++) {
        final AbyssButtonKind kind = AbyssButtonKind.values[row];
        for (int col = 0; col < 3; col++) {
          final Rect r = kind == AbyssButtonKind.icon
              ? Rect.fromCenter(
                  center: Offset(70 + col * 125, 70 + row * 70),
                  width: 40,
                  height: 40,
                )
              : Rect.fromCenter(
                  center: Offset(70 + col * 125, 70 + row * 70),
                  width: 108,
                  height: 44,
                );
          AbyssChrome.button(
            c,
            r,
            kind,
            t: t0,
            press: col == 1 ? 1 : 0,
            disabled: col == 2,
          );
          final Color ink = col == 2
              ? AbyssPalette.disabledInk
              : (kind == AbyssButtonKind.filled
                    ? AbyssPalette.onBody
                    : AbyssPalette.glow);
          if (kind == AbyssButtonKind.icon) {
            _icon(
              c,
              Icons.tune,
              r.center,
              20,
              col == 2 ? AbyssPalette.disabledInk : _pal.text,
            );
          } else {
            _text(
              c,
              kind.name[0].toUpperCase() + kind.name.substring(1),
              r.center,
              size: 15,
              weight: FontWeight.w700,
              centre: true,
              color: ink,
            );
          }
        }
      }
      for (int col = 0; col < 3; col++) {
        final Offset o = Offset(70 + col * 125, 350);
        AbyssChrome.circleButton(
          c,
          o,
          40,
          t: t0,
          press: col == 1 ? 1 : 0,
          disabled: col == 2,
        );
        _icon(
          c,
          Icons.chevron_left,
          o,
          22,
          col == 2 ? AbyssPalette.disabledInk : _pal.text,
        );
      }
      for (int col = 0; col < 2; col++) {
        final Offset o = Offset(70 + col * 125, 440);
        AbyssChrome.logButton(c, o, 54, t: t0, press: col == 1 ? 1 : 0);
        _icon(c, Icons.add, o, 30, _pal.onAccent);
      }
      _text(
        c,
        'Log button',
        const Offset(320, 440),
        size: 12,
        weight: FontWeight.w700,
        centre: true,
        color: _pal.muted,
      );
      // Habit beads keep their hues.
      for (int i = 0; i < 5; i++) {
        _bead(c, Offset(70 + i * 62, 520), i, 9);
      }
    });
    // The dial rim, close.
    const Size dial = Size(390, 390);
    await _write('dial_rim', dial, (Canvas c) {
      _scene.backdrop.paint(c, dial, t0, creatures: false);
      _scene.rim.paint(c, const Offset(195, 195), 160, t: t0);
    });
    // A jellyfish rising.
    await _write('backdrop_jelly', _screen, (Canvas c) {
      final double t =
          AbyssCreatures.nextSighting(0, AbyssCreatureKind.jelly) + 10;
      _deep(c, t);
    });
    // A lantern fish passing.
    await _write('backdrop_fish', _screen, (Canvas c) {
      final double t =
          AbyssCreatures.nextSighting(0, AbyssCreatureKind.lanternfish) + 5;
      _deep(c, t);
    });
  });

  const Timeout long = Timeout(Duration(minutes: 5));

  test('press on Start', timeout: long, () async {
    const double fps = 60;
    final Offset touch = _start.center + const Offset(-18, 4);
    final List<AbyssParticle> particles = AbyssPress.spawn(
      _start,
      touch,
      t0,
      seed: 3,
    );
    final AbyssSpriteBatch batch = AbyssSpriteBatch(200);
    await _sequence('press', 60, fps, (Canvas c, int i, double s) {
      final double t = t0 + s;
      _today(
        c,
        t,
        press: (rect: _start, touch: touch, seconds: s),
        pulses: <AbyssPulse>[AbyssPress.pulse(touch, t0)],
      );
      AbyssPress.ripple(
        c,
        RRect.fromRectAndRadius(_start, const Radius.circular(22)),
        touch,
        s / (AbyssPress.rippleDuration.inMilliseconds / 1000),
      );
      AbyssPress.paintParticles(c, particles, t, batch);
      _scene.veil.paint(c, _screen, t);
    });
  });

  test('page transition', timeout: long, () async {
    const double fps = 60;
    final ui.Picture before = _record((Canvas c) => _today(c, t0));
    final ui.Picture after = _record((Canvas c) => _detail(c, t0, deep: false));
    final double secs = AbyssTransitions.pageDuration.inMilliseconds / 1000;
    final int n = (secs * fps).round() + 1;
    await _sequence('page', n + 10, fps, (Canvas c, int i, double s) {
      final double p = clamp01(i / (n - 1));
      c.drawPicture(_record((Canvas d) => _deep(d, t0 + s)));
      _posed(c, before, AbyssTransitions.pageOld(p, _screen));
      final AbyssScreenPose pose = AbyssTransitions.pageNew(p, _screen);
      _posed(c, after, pose);
      c.save();
      c.translate(0, pose.dy);
      AbyssTransitions.pageRipple(c, _screen, p);
      c.restore();
      _scene.veil.paint(c, _screen, t0 + s);
    });
  });

  test('place switch', timeout: long, () async {
    const double fps = 60;
    final ui.Picture before = _record((Canvas c) {
      _today(c, t0, deep: false, bar: false);
    });
    final ui.Picture after = _record(
      (Canvas c) => _training(c, t0, deep: false, bar: false),
    );
    final double secs = AbyssTransitions.placeDuration.inMilliseconds / 1000;
    final int n = (secs * fps).round() + 1;
    await _sequence('place', n + 8, fps, (Canvas c, int i, double s) {
      final double p = clamp01(i / (n - 1));
      _deep(c, t0 + s);
      _posed(c, before, AbyssTransitions.placeOld(p, _screen, 1));
      _posed(c, after, AbyssTransitions.placeNew(p, _screen, 1));
      AbyssTransitions.placeSweep(c, _screen, p, 1);
      _placeBar(c, t0 + s, selected: easeInOutCubic(p));
      _scene.veil.paint(c, _screen, t0 + s);
    });
  });

  test('launch', timeout: long, () async {
    const double fps = 60;
    final double secs = AbyssLaunch.duration.inMilliseconds / 1000;
    final int n = (secs * fps).round() + 1;
    await _sequence('launch', n + 12, fps, (Canvas c, int i, double s) {
      final double p = clamp01(i / (n - 1));
      _today(c, t0 + s, light: AbyssLaunch.deepLight(p));
      _scene.veil.paint(c, _screen, t0 + s, light: AbyssLaunch.deepLight(p));
      AbyssLaunch.paint(c, _screen, p, _launchAnchors);
    });
  });

  test('theme switched', timeout: long, () async {
    const double fps = 60;
    final double secs = AbyssFlood.duration.inMilliseconds / 1000;
    final int n = (secs * fps).round() + 1;
    final ui.Picture paper = _record(_paper);
    final Path clip = Path();
    await _sequence('flood', n + 12, fps, (Canvas c, int i, double s) {
      final double p = clamp01(i / (n - 1));
      c.drawPicture(paper);
      AbyssFlood.paintShadow(c, _screen, p);
      // The old screen magnified through the water's curved front.
      c.save();
      c.clipPath(AbyssFlood.lensBand(p, _screen, clip));
      final double level = AbyssFlood.level(p, _screen);
      c.translate(_screen.width / 2, level);
      c.scale(AbyssFlood.lensScale);
      c.translate(-_screen.width / 2, -level);
      c.drawPicture(paper);
      c.restore();
      c.save();
      c.clipPath(AbyssFlood.above(p, _screen, clip));
      _today(c, t0 + s);
      _scene.veil.paint(c, _screen, t0 + s);
      c.restore();
      AbyssFlood.paintEdge(c, _screen, p);
    });
  });

  test('entry saved', timeout: long, () async {
    const double fps = 60;
    final double secs = AbyssBloom.duration.inMilliseconds / 1000;
    final int n = (secs * fps).round();
    final List<AbyssParticle> bloom = AbyssBloom.spawn(_logAt, t0, seed: 2);
    final AbyssSpriteBatch batch = AbyssSpriteBatch(200);
    await _sequence('saved', n, fps, (Canvas c, int i, double s) {
      final double t = t0 + s;
      _today(c, t, pulses: <AbyssPulse>[AbyssBloom.pulse(_logAt, t0)]);
      AbyssBloom.paintFlash(c, _logAt, s);
      AbyssPress.paintParticles(c, bloom, t, batch);
      _scene.veil.paint(c, _screen, t);
    });
  });

  test('backdrop', timeout: long, () async {
    final double start =
        AbyssCreatures.nextSighting(0, AbyssCreatureKind.jelly) + 9;
    await _sequence('backdrop', 90, 30, (Canvas c, int i, double s) {
      _deep(c, start + s);
      _scene.veil.paint(c, _screen, start + s);
    });
  });
}
