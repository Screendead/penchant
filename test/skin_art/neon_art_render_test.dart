// Neon's art, drawn straight from its painters: a Today-like mock screen
// (phone and Mac), every control in every state and at awkward sizes, a
// sheet, and frame sequences of the press, both transitions, the three
// occasions and 3 s of the backdrop. Skipped unless a directory is given:
//   flutter test test/skin_art/neon_art_render_test.dart --dart-define=RENDER_DIR=<dir>
// Sequences go to <dir>/<scene>/f000.png and on.
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/skin_art/neon/neon.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const Size _phone = Size(390, 844);
const Size _mac = Size(1280, 800);
const double _scale = 2;

final NeonChrome _chrome = NeonChrome(pixelRatio: _scale);
final NeonBackdrop _backdrop = NeonBackdrop();
final NeonVeil _veil = NeonVeil();
const DialPalette _p = NeonPalette.dark;

Future<void> _png(
  WidgetTester tester,
  String name,
  Size size,
  void Function(Canvas) draw,
) => tester.runAsync(() async {
  final ui.PictureRecorder r = ui.PictureRecorder();
  final Canvas c = Canvas(r)..scale(_scale);
  c.drawRect(Offset.zero & size, Paint()..color = _p.bg);
  draw(c);
  final ui.Picture pic = r.endRecording();
  final ui.Image img = await pic.toImage(
    (size.width * _scale).round(),
    (size.height * _scale).round(),
  );
  final ByteData? png = await img.toByteData(format: ui.ImageByteFormat.png);
  final File f = File('$_dir/$name.png');
  await f.parent.create(recursive: true);
  await f.writeAsBytes(png!.buffer.asUint8List());
  pic.dispose();
  img.dispose();
});

Future<void> _sequence(
  WidgetTester tester,
  String scene,
  Size size,
  int frames,
  void Function(Canvas, int) draw,
) async {
  for (int i = 0; i < frames; i++) {
    await _png(
      tester,
      '$scene/f${i.toString().padLeft(3, '0')}',
      size,
      (Canvas c) => draw(c, i),
    );
  }
}

// Text, in the app's faces.
Size _text(
  Canvas c,
  String s,
  Offset at, {
  double size = 15,
  FontWeight weight = FontWeight.w500,
  Color color = const Color(0xFFF7EEFF),
  String? family,
  double spacing = 0,
  List<Shadow>? shadows,
  Shader? shader,
  TextAlign align = TextAlign.left,
  double? width,
}) {
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: family ?? DialFonts.text,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: spacing,
        shadows: shadows,
        color: shader == null ? color : null,
        foreground: shader == null ? null : (Paint()..shader = shader),
      ),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout(minWidth: width ?? 0, maxWidth: width ?? 1000);
  tp.paint(c, at);
  return tp.size;
}

// A label lit like its tube.
void _label(
  Canvas c,
  String s,
  Rect r,
  NeonButtonKind kind,
  double power, {
  double size = 16,
}) {
  final Color color = neonLabelColor(kind, power);
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: DialFonts.text,
        fontSize: size,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.4,
        color: color,
        shadows: neonGlowShadows(neonInkFor(kind).a, power),
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: r.width - 16);
  tp.paint(c, r.center - Offset(tp.width / 2, tp.height / 2));
}

// The places' icons, as tubes on a 24-unit grid.
final List<NeonShape> _glyphs = <NeonShape>[
  NeonShape.path(
    'g-today',
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9))
      ..moveTo(12, 12)
      ..lineTo(12, 6.5)
      ..moveTo(12, 12)
      ..lineTo(15.5, 14),
  ),
  NeonShape.path(
    'g-train',
    Path()
      ..moveTo(6, 12)
      ..lineTo(18, 12)
      ..moveTo(4, 8)
      ..lineTo(4, 16)
      ..moveTo(7, 6.5)
      ..lineTo(7, 17.5)
      ..moveTo(20, 8)
      ..lineTo(20, 16)
      ..moveTo(17, 6.5)
      ..lineTo(17, 17.5),
  ),
  NeonShape.path(
    'g-food',
    Path()
      ..moveTo(3, 12)
      ..lineTo(21, 12)
      ..arcToPoint(const Offset(3, 12), radius: const Radius.circular(9))
      ..moveTo(9.5, 4)
      ..lineTo(9.5, 8)
      ..moveTo(14.5, 4)
      ..lineTo(14.5, 8),
  ),
  NeonShape.path(
    'g-coach',
    Path()
      ..addRRect(RRect.fromLTRBR(3, 4, 21, 16, const Radius.circular(4)))
      ..moveTo(8, 16)
      ..lineTo(7, 20.5)
      ..lineTo(12.5, 16),
  ),
];

const List<String> _places = <String>['TODAY', 'TRAINING', 'FOOD', 'COACH'];

// The order controls ignite in, top to bottom.
abstract final class _O {
  static const int title = 0;
  static const int gear = 1;
  static const int dial = 2;
  static const int card1 = 3;
  static const int start = 4;
  static const int plan = 5;
  static const int circle = 6;
  static const int card2 = 7;
  static const int seeAll = 8;
  static const int bar = 9;
  static const int log = 10;
  static const int count = 11;
}

double _one(int _) => 1;

class _Look {
  const _Look({
    this.t = 0,
    this.sky = const NeonSkyState(),
    this.power = _one,
    this.text = 1,
    this.blackout = 0,
    this.selected = 0,
    this.pressT = -1,
    this.dialPower = 1,
    this.logPower = 1,
    this.chrome = true,
    this.still = false,
  });

  final double t;
  final NeonSkyState sky;
  final double Function(int) power;
  final double text;
  final double blackout;
  final int selected;
  // Seconds since the Start button was pressed, or negative.
  final double pressT;
  final double dialPower;
  final double logPower;
  final bool chrome;
  // Reduce motion.
  final bool still;
}

const Rect _startRect = Rect.fromLTWH(32, 490, 120, 48);
const Rect _barRect = Rect.fromLTWH(0, 760, 390, 84);
const Offset _logCentre = Offset(195, 774);
const double _logRadius = 30;
const Offset _dialCentre = Offset(195, 248);
const double _dialRadius = 112;

List<Rect> _slots(Rect bar) {
  final double w = (bar.width - 78) / 4;
  return <Rect>[
    Rect.fromLTWH(bar.left, bar.top + 8, w, 62),
    Rect.fromLTWH(bar.left + w, bar.top + 8, w, 62),
    Rect.fromLTWH(bar.left + 2 * w + 78, bar.top + 8, w, 62),
    Rect.fromLTWH(bar.left + 3 * w + 78, bar.top + 8, w, 62),
  ];
}

Color _t(Color c, double text) => c.withValues(alpha: c.a * text);

void _placeBar(Canvas c, _Look look, {Rect bar = _barRect}) {
  final List<Rect> slots = _slots(bar);
  paintNeonPlaceBar(
    c,
    bar,
    slots,
    look.selected,
    chrome: _chrome,
    power: look.power(_O.bar),
    t: look.t,
  );
  for (int i = 0; i < 4; i++) {
    final double sign =
        neonSignPower(i, i == look.selected, look.t, seed: 3) *
        look.power(_O.bar).clamp(0.0, 1.0);
    final Rect s = slots[i];
    paintNeonTube(
      c,
      _glyphs[i],
      Offset(s.center.dx - 12, s.top + 10),
      NeonTubeInk.pink,
      sign,
      cache: _chrome.glows,
      width: 1.6,
      glass: false,
    );
    _text(
      c,
      _places[i],
      Offset(s.left, s.top + 40),
      size: s.width < 70 ? 9 : 10,
      weight: FontWeight.w700,
      spacing: s.width < 70 ? 0.4 : 1.4,
      color: neonSignLabel(sign),
      shadows: neonGlowShadows(NeonInk.pink, sign * 0.8),
      align: TextAlign.center,
      width: s.width,
    );
  }
  paintNeonLogButton(
    c,
    bar.topCenter + const Offset(0, 14),
    _logRadius,
    chrome: _chrome,
    power: look.power(_O.log) * look.logPower,
    t: look.t,
  );
}

void _today(Canvas c, Size size, _Look look) {
  _backdrop.paint(c, size, look.t, state: look.sky, still: look.still);
  final double text = look.text;
  // Header.
  final double tp = look.power(_O.title).clamp(0.0, 1.0);
  _text(
    c,
    'Today',
    const Offset(20, 58),
    size: 40,
    weight: FontWeight.w800,
    family: DialFonts.display,
    spacing: -0.5,
    shadows: neonGlowShadows(NeonInk.pink, tp * 0.7),
    shader: neonChromeShader(const Rect.fromLTWH(0, 68, 10, 36)),
    color: NeonInk.white,
  );
  if (tp < 1) {
    // The heading lights with its order: its chrome over glass.
    _text(
      c,
      'Today',
      const Offset(20, 58),
      size: 40,
      weight: FontWeight.w800,
      family: DialFonts.display,
      spacing: -0.5,
      color: NeonInk.skyTop.withValues(alpha: 1 - tp),
    );
  }
  _text(
    c,
    'WEDNESDAY 9 DECEMBER',
    const Offset(22, 110),
    size: 11,
    weight: FontWeight.w700,
    spacing: 1.6,
    color: _t(_p.muted, text),
  );
  paintNeonButton(
    c,
    const Rect.fromLTWH(330, 60, 44, 44),
    NeonButtonKind.icon,
    chrome: _chrome,
    power: look.power(_O.gear),
  );
  _gear(c, const Offset(352, 82), look.power(_O.gear));

  // The dial: rim, beads, the count.
  final double dp = look.power(_O.dial) * look.dialPower;
  paintNeonDialRim(
    c,
    _dialCentre,
    _dialRadius,
    chrome: _chrome,
    power: dp,
    t: look.t,
    reduceMotion: look.still,
  );
  const List<(int, int)> beads = <(int, int)>[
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
  for (final (int h, int minute) in beads) {
    final double a = minute / 1440 * 2 * math.pi - math.pi / 2;
    final Offset at =
        _dialCentre + Offset(math.cos(a), math.sin(a)) * (_dialRadius - 30);
    c
      ..drawCircle(
        at,
        9,
        Paint()
          ..color = _t(_p.dataGlow[h], text)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      )
      ..drawCircle(at, 6.5, Paint()..color = _t(_p.data[h], text));
  }
  _text(
    c,
    '9',
    _dialCentre - const Offset(60, 44),
    size: 64,
    weight: FontWeight.w800,
    family: DialFonts.display,
    color: _t(_p.text, text),
    align: TextAlign.center,
    width: 120,
  );
  _text(
    c,
    'entries today',
    _dialCentre + const Offset(-60, 30),
    size: 13,
    color: _t(_p.muted, text),
    align: TextAlign.center,
    width: 120,
  );

  // Card one: today's session, with three kinds of button.
  const Rect card1 = Rect.fromLTWH(16, 392, 358, 160);
  paintNeonCard(c, card1, chrome: _chrome, power: look.power(_O.card1));
  _text(
    c,
    "TODAY'S SESSION",
    const Offset(34, 410),
    size: 11,
    weight: FontWeight.w700,
    spacing: 1.6,
    color: _t(NeonInk.cyan, text),
  );
  _text(
    c,
    'Intervals, 32 min',
    const Offset(34, 430),
    size: 22,
    weight: FontWeight.w700,
    family: DialFonts.display,
    color: _t(_p.text, text),
  );
  _text(
    c,
    'Week 6 · 4 × 4 min hard, 3 min easy',
    const Offset(34, 460),
    size: 14,
    color: _t(_p.muted, text),
  );
  final double pressPower = look.pressT >= 0
      ? neonPressPower(look.pressT, reduceMotion: look.still)
      : 1;
  final double pressScale = look.pressT >= 0 ? neonPressScale(look.pressT) : 1;
  final double startPower = look.power(_O.start) * pressPower;
  c
    ..save()
    ..translate(_startRect.center.dx, _startRect.center.dy)
    ..scale(pressScale)
    ..translate(-_startRect.center.dx, -_startRect.center.dy);
  paintNeonButton(
    c,
    _startRect,
    NeonButtonKind.filled,
    chrome: _chrome,
    power: startPower,
    bloom: look.pressT >= 0 ? neonPressBloom(look.pressT) : 1,
    pressed: look.pressT >= 0 && look.pressT < 0.35,
  );
  _label(c, 'Start', _startRect, NeonButtonKind.filled, startPower);
  c.restore();
  if (look.pressT >= 0 && !look.still) {
    final NeonShape shape = _chrome.rrect(
      _startRect.size,
      neonButtonRadius(_startRect.size),
    );
    final Offset touch = _startRect.topLeft + const Offset(84, 30);
    paintNeonStreak(
      c,
      shape,
      _startRect.topLeft,
      look.pressT,
      shape.nearest(touch - _startRect.topLeft),
    );
    paintNeonSparks(c, neonPressSparks(_startRect, touch, 5), look.pressT);
  }
  const Rect plan = Rect.fromLTWH(164, 490, 104, 48);
  paintNeonButton(
    c,
    plan,
    NeonButtonKind.outlined,
    chrome: _chrome,
    power: look.power(_O.plan),
  );
  _label(c, 'Plan', plan, NeonButtonKind.outlined, look.power(_O.plan));
  const Rect circle = Rect.fromLTWH(310, 490, 48, 48);
  paintNeonButton(
    c,
    circle,
    NeonButtonKind.circle,
    chrome: _chrome,
    power: look.power(_O.circle),
  );
  _chevron(c, circle.center, look.power(_O.circle));

  // Card two: trends, with a text button.
  const Rect card2 = Rect.fromLTWH(16, 564, 358, 92);
  paintNeonCard(c, card2, chrome: _chrome, power: look.power(_O.card2));
  _text(
    c,
    'THIS WEEK',
    const Offset(34, 580),
    size: 11,
    weight: FontWeight.w700,
    spacing: 1.6,
    color: _t(NeonInk.cyan, text),
  );
  const Rect seeAll = Rect.fromLTWH(282, 568, 84, 40);
  paintNeonButton(
    c,
    seeAll,
    NeonButtonKind.text,
    chrome: _chrome,
    power: look.power(_O.seeAll),
  );
  _label(
    c,
    'See all',
    seeAll,
    NeonButtonKind.text,
    look.power(_O.seeAll),
    size: 14,
  );
  for (int d = 0; d < 7; d++) {
    double y = 644;
    for (int h = 0; h < 3; h++) {
      final double v = 4 + neonHash(d * 7 + h * 3) * 14;
      final RRect bar = RRect.fromRectXY(
        Rect.fromLTWH(40 + d * 46, y - v, 18, v - 1.5),
        3,
        3,
      );
      c.drawRRect(bar, Paint()..color = _t(_p.data[(h * 2 + d) % 5], text));
      y -= v;
    }
  }
  if (look.chrome) {
    _placeBar(c, look);
  }
  _veil.paint(c, size, look.t, still: look.still);
  if (look.blackout > 0) {
    c.drawRect(
      Offset.zero & size,
      Paint()..color = NeonInk.skyTop.withValues(alpha: look.blackout * 0.9),
    );
  }
}

void _gear(Canvas c, Offset centre, double power) {
  final NeonShape g = _chrome.shape(
    'gear',
    () => NeonShape.path('gear', () {
      final Path p = Path()
        ..addOval(Rect.fromCircle(center: const Offset(11, 11), radius: 3.5));
      for (int i = 0; i < 8; i++) {
        final double a = i / 8 * 2 * math.pi;
        p
          ..moveTo(11 + math.cos(a) * 6.5, 11 + math.sin(a) * 6.5)
          ..lineTo(11 + math.cos(a) * 9.5, 11 + math.sin(a) * 9.5);
      }
      return p
        ..addOval(Rect.fromCircle(center: const Offset(11, 11), radius: 6.5));
    }()),
  );
  paintNeonTube(
    c,
    g,
    centre - const Offset(11, 11),
    NeonTubeInk.cyan,
    power * 0.9,
    cache: _chrome.glows,
    width: 1.4,
    glass: power < 1,
  );
}

void _chevron(Canvas c, Offset centre, double power) {
  final NeonShape g = _chrome.shape(
    'play',
    () => NeonShape.path(
      'play',
      Path()
        ..moveTo(0, 0)
        ..lineTo(12, 8)
        ..lineTo(0, 16)
        ..close(),
    ),
  );
  paintNeonTube(
    c,
    g,
    centre - const Offset(4, 8),
    NeonTubeInk.cyan,
    power,
    cache: _chrome.glows,
    width: 1.6,
    glass: power < 1,
  );
}

// A second page: a session's detail, for the VHS swipe.
void _detail(Canvas c, Size size, double t) {
  _backdrop.paint(c, size, t);
  paintNeonButton(
    c,
    const Rect.fromLTWH(12, 54, 44, 44),
    NeonButtonKind.icon,
    chrome: _chrome,
  );
  final NeonShape back = _chrome.shape(
    'back',
    () => NeonShape.path(
      'back',
      Path()
        ..moveTo(9, 0)
        ..lineTo(0, 9)
        ..lineTo(9, 18),
    ),
  );
  paintNeonTube(
    c,
    back,
    const Offset(28, 67),
    NeonTubeInk.cyan,
    1,
    cache: _chrome.glows,
    width: 1.8,
    glass: false,
  );
  _text(
    c,
    'Intervals',
    const Offset(20, 110),
    size: 40,
    weight: FontWeight.w800,
    family: DialFonts.display,
    spacing: -0.5,
    shadows: neonGlowShadows(NeonInk.pink, 0.7),
    shader: neonChromeShader(const Rect.fromLTWH(0, 120, 10, 36)),
  );
  _text(
    c,
    'Week 6 · 32 minutes · zone 4',
    const Offset(22, 162),
    size: 14,
    color: _p.muted,
  );
  const Rect card = Rect.fromLTWH(16, 200, 358, 300);
  paintNeonCard(c, card, chrome: _chrome, ink: NeonTubeInk.cyan);
  const List<(String, String)> steps = <(String, String)>[
    ('Warm up', '6:00'),
    ('Hard', '4:00'),
    ('Easy', '3:00'),
    ('Hard', '4:00'),
    ('Easy', '3:00'),
    ('Cool down', '5:00'),
  ];
  for (int i = 0; i < steps.length; i++) {
    final double y = 222 + i * 44.0;
    _text(c, steps[i].$1, Offset(36, y), size: 16, color: _p.text);
    _text(
      c,
      steps[i].$2,
      Offset(36, y),
      size: 16,
      family: DialFonts.mono,
      color: i.isOdd ? NeonInk.pink : NeonInk.cyan,
      align: TextAlign.right,
      width: 318,
    );
    if (i > 0) {
      c.drawLine(
        Offset(36, y - 10),
        Offset(354, y - 10),
        Paint()..color = _p.line,
      );
    }
  }
  const Rect go = Rect.fromLTWH(16, 700, 358, 60);
  paintNeonButton(c, go, NeonButtonKind.filled, chrome: _chrome);
  _label(c, 'Start session', go, NeonButtonKind.filled, 1, size: 18);
  _veil.paint(c, size, t);
}

// A second place, for the place switch: Food.
void _food(Canvas c, Size size, double t) {
  _backdrop.paint(c, size, t);
  _text(
    c,
    'Food',
    const Offset(20, 58),
    size: 40,
    weight: FontWeight.w800,
    family: DialFonts.display,
    spacing: -0.5,
    shadows: neonGlowShadows(NeonInk.pink, 0.7),
    shader: neonChromeShader(const Rect.fromLTWH(0, 68, 10, 36)),
  );
  const List<(String, String)> meals = <(String, String)>[
    ('Porridge with berries', '420 kcal'),
    ('Chicken and rice bowl', '640 kcal'),
    ('Apple and almonds', '260 kcal'),
  ];
  for (int i = 0; i < meals.length; i++) {
    final Rect r = Rect.fromLTWH(16, 130 + i * 96.0, 358, 80);
    paintNeonCard(c, r, chrome: _chrome);
    _text(
      c,
      meals[i].$1,
      r.topLeft + const Offset(18, 16),
      size: 17,
      weight: FontWeight.w600,
      color: _p.text,
    );
    _text(
      c,
      meals[i].$2,
      r.topLeft + const Offset(18, 44),
      size: 14,
      family: DialFonts.mono,
      color: NeonInk.cyan,
    );
  }
  _veil.paint(c, size, t);
}

void main() {
  final bool skip = _dir.isEmpty;

  setUpAll(() async {
    if (!skip) {
      await loadRenderFonts();
    }
  });

  testWidgets('stills', (WidgetTester tester) async {
    await _png(tester, 'today', _phone, (Canvas c) {
      _today(c, _phone, const _Look(t: 1.1));
    });
    await _png(tester, 'today-press', _phone, (Canvas c) {
      _today(c, _phone, const _Look(t: 1.1, pressT: 0.2));
    });
    await _png(tester, 'backdrop-mac', _mac, (Canvas c) {
      final NeonBackdrop b = NeonBackdrop();
      b.paint(c, _mac, 2.3);
      _veil.paint(c, _mac, 2.3);
      b.dispose();
    });
    await _png(tester, 'sheet', _phone, (Canvas c) {
      _today(c, _phone, const _Look(t: 1.1));
      c.drawRect(Offset.zero & _phone, Paint()..color = _p.scrim);
      const Rect sheet = Rect.fromLTWH(0, 470, 390, 374);
      paintNeonSheet(c, sheet, chrome: _chrome);
      _text(
        c,
        'Coffee',
        const Offset(24, 506),
        size: 24,
        weight: FontWeight.w700,
        family: DialFonts.display,
      );
      _text(
        c,
        '2',
        const Offset(0, 556),
        size: 72,
        weight: FontWeight.w800,
        family: DialFonts.display,
        align: TextAlign.center,
        width: 390,
      );
      _text(
        c,
        'drinks',
        const Offset(0, 646),
        size: 15,
        color: _p.muted,
        align: TextAlign.center,
        width: 390,
      );
      paintNeonButton(
        c,
        const Rect.fromLTWH(40, 584, 56, 56),
        NeonButtonKind.circle,
        chrome: _chrome,
      );
      _label(
        c,
        '−',
        const Rect.fromLTWH(40, 584, 56, 56),
        NeonButtonKind.circle,
        1,
        size: 26,
      );
      paintNeonButton(
        c,
        const Rect.fromLTWH(294, 584, 56, 56),
        NeonButtonKind.circle,
        chrome: _chrome,
      );
      _label(
        c,
        '+',
        const Rect.fromLTWH(294, 584, 56, 56),
        NeonButtonKind.circle,
        1,
        size: 26,
      );
      const Rect save = Rect.fromLTWH(24, 740, 342, 60);
      paintNeonButton(c, save, NeonButtonKind.filled, chrome: _chrome);
      _label(c, 'Save', save, NeonButtonKind.filled, 1, size: 18);
    });
    // Every kind in every state, and awkward sizes.
    const Size board = Size(390, 700);
    await _png(tester, 'controls', board, (Canvas c) {
      _backdrop.paint(c, const Size(390, 844), 0.4);
      c.drawRect(
        Offset.zero & board,
        Paint()..color = _p.bg.withValues(alpha: 0.7),
      );
      const List<String> states = <String>['Rest', 'Pressed', 'Off'];
      for (int s = 0; s < 3; s++) {
        _text(
          c,
          states[s].toUpperCase(),
          Offset(16 + s * 124.0, 14),
          size: 10,
          weight: FontWeight.w700,
          spacing: 1.4,
          color: _p.muted,
        );
        final double power = s == 2 ? 0 : 1;
        final bool pressed = s == 1;
        final double x = 16 + s * 124.0;
        for (final (int row, NeonButtonKind kind, String label)
            in <(int, NeonButtonKind, String)>[
              (0, NeonButtonKind.filled, 'Start'),
              (1, NeonButtonKind.outlined, 'Plan'),
              (2, NeonButtonKind.text, 'See all'),
            ]) {
          final Rect r = Rect.fromLTWH(x, 40 + row * 64.0, 108, 48);
          paintNeonButton(
            c,
            r,
            kind,
            chrome: _chrome,
            power: power,
            pressed: pressed,
          );
          _label(c, label, r, kind, pressed ? 1.3 : power);
        }
        final Rect icon = Rect.fromLTWH(x + 4, 236, 44, 44);
        paintNeonButton(
          c,
          icon,
          NeonButtonKind.icon,
          chrome: _chrome,
          power: power,
          pressed: pressed,
        );
        _gear(c, icon.center, power);
        final Rect circle = Rect.fromLTWH(x + 60, 236, 44, 44);
        paintNeonButton(
          c,
          circle,
          NeonButtonKind.circle,
          chrome: _chrome,
          power: power,
          pressed: pressed,
        );
        _chevron(c, circle.center, power);
      }
      // A 320-wide filled button, a tall wrapped one, a small icon button.
      const Rect wide = Rect.fromLTWH(16, 310, 320, 56);
      paintNeonButton(c, wide, NeonButtonKind.filled, chrome: _chrome);
      _label(c, 'Start the session now', wide, NeonButtonKind.filled, 1);
      const Rect tall = Rect.fromLTWH(16, 382, 180, 84);
      paintNeonButton(c, tall, NeonButtonKind.outlined, chrome: _chrome);
      _label(
        c,
        'Move this session to tomorrow morning',
        tall,
        NeonButtonKind.outlined,
        1,
      );
      // A control clipped to its own rect: the glow stays deliberate.
      const Rect clipped = Rect.fromLTWH(220, 400, 150, 48);
      c
        ..save()
        ..clipRect(clipped);
      paintNeonButton(c, clipped, NeonButtonKind.filled, chrome: _chrome);
      _label(c, 'Clipped', clipped, NeonButtonKind.filled, 1);
      c.restore();
      // The Log button, the dial rim at a small size, a card.
      paintNeonLogButton(c, const Offset(60, 540), 30, chrome: _chrome, t: 0.7);
      paintNeonDialRim(c, const Offset(170, 540), 56, chrome: _chrome, t: 2);
      paintNeonCard(
        c,
        const Rect.fromLTWH(246, 490, 128, 100),
        chrome: _chrome,
      );
      // The place bar at 320 pt.
      _placeBar(
        c,
        const _Look(selected: 2, t: 0.2),
        bar: const Rect.fromLTWH(0, 616, 320, 84),
      );
    });
  }, skip: skip);

  testWidgets('press', (WidgetTester tester) async {
    const Rect crop = Rect.fromLTWH(0, 380, 390, 200);
    await _sequence(tester, 'press', crop.size, 60, (Canvas c, int i) {
      c.translate(-crop.left, -crop.top);
      _today(c, _phone, _Look(t: 1.1 + i / 60, pressT: i / 60));
    });
  }, skip: skip);

  testWidgets('backdrop', (WidgetTester tester) async {
    await _sequence(tester, 'backdrop', _phone, 90, (Canvas c, int i) {
      _backdrop.paint(c, _phone, 3 + i / 30);
      _placeBar(c, _Look(t: 3 + i / 30));
      _veil.paint(c, _phone, 3 + i / 30);
    });
  }, skip: skip);

  testWidgets('page transition', (WidgetTester tester) async {
    const int n = 26;
    await _sequence(tester, 'page', _phone, n, (Canvas c, int i) {
      final double p = i / (n - 1);
      paintNeonVhsSwipe(
        c,
        _phone,
        p,
        seed: 4,
        paintFrom: (Canvas c) => _today(c, _phone, const _Look(t: 1)),
        paintTo: (Canvas c) => _detail(c, _phone, 1),
      );
    });
  }, skip: skip);

  testWidgets('place switch', (WidgetTester tester) async {
    const int n = 20;
    await _sequence(tester, 'place', _phone, n, (Canvas c, int i) {
      final double p = i / (n - 1);
      paintNeonScanSwitch(
        c,
        _phone,
        p,
        paintFrom: (Canvas c) =>
            _today(c, _phone, const _Look(t: 1, chrome: false)),
        paintTo: (Canvas c) => _food(c, _phone, 1),
      );
      _placeBar(c, _Look(t: 1, selected: p < 0.15 ? 0 : 2));
    });
  }, skip: skip);

  testWidgets('launch', (WidgetTester tester) async {
    const int n = 66;
    await _sequence(tester, 'launch', _phone, n, (Canvas c, int i) {
      final double p = i / (n - 1);
      _today(
        c,
        _phone,
        _Look(
          t: i / 30,
          sky: neonLaunchSky(p),
          power: (int o) => neonLaunchPower(p, o, _O.count),
          text: neonLaunchText(p),
        ),
      );
    });
  }, skip: skip);

  testWidgets('theme switched', (WidgetTester tester) async {
    const int n = 78;
    await _sequence(tester, 'switch', _phone, n, (Canvas c, int i) {
      final double p = i / (n - 1);
      _today(
        c,
        _phone,
        _Look(
          t: i / 30,
          sky: neonSwitchSky(p),
          power: (int o) => neonSwitchPower(p, o, _O.count),
          text: neonSwitchText(p),
          blackout: p < 0.08 ? neonSwitchBlackout(p) : 0,
        ),
      );
    });
  }, skip: skip);

  testWidgets('entry saved', (WidgetTester tester) async {
    const int n = 57;
    final List<NeonSpark> sparks = neonSavedSparks(
      _logCentre,
      _dialCentre,
      _dialRadius,
      seed: 2,
    );
    await _sequence(tester, 'saved', _phone, n, (Canvas c, int i) {
      final double p = i / (n - 1);
      _today(
        c,
        _phone,
        _Look(
          t: 1 + i / 60,
          logPower: neonSavedLogPower(p),
          dialPower: neonSavedDialPower(p),
        ),
      );
      paintNeonEntrySaved(
        c,
        _phone,
        p,
        from: _logCentre,
        dial: _dialCentre,
        dialRadius: _dialRadius,
        sparks: sparks,
      );
    });
  }, skip: skip);

  testWidgets('skin card and row press', (WidgetTester tester) async {
    const NeonSkin skin = NeonSkin();
    const List<double> times = <double>[0.02, 0.05, 0.08, 0.15, 0.3, 0.6];
    const Size strip = Size(390, 6 * 150.0);
    await _png(tester, 'skin-card-press', strip, (Canvas c) {
      _backdrop.paint(c, _phone, 1);
      for (int i = 0; i < times.length; i++) {
        final double y = 20 + i * 150.0;
        for (final (SkinPart part, Rect rect) in <(SkinPart, Rect)>[
          (SkinPart.card, Rect.fromLTWH(16, y, 220, 110)),
          (SkinPart.row, Rect.fromLTWH(252, y + 30, 122, 50)),
        ]) {
          c.drawRRect(
            RRect.fromRectXY(rect, 16, 16),
            Paint()..color = _p.surface,
          );
          skin.paintOver(
            c,
            SkinSurface(
              part: part,
              rect: rect,
              radius: 16,
              palette: _p,
              states: times[i] < 0.3
                  ? const <WidgetState>{WidgetState.pressed}
                  : const <WidgetState>{},
              sincePress: times[i],
              touch: rect.center + const Offset(30, 20),
            ),
          );
        }
        _text(
          c,
          '${(times[i] * 1000).round()} ms',
          Offset(20, y + 116),
          size: 11,
          color: _p.muted,
        );
      }
    });
  }, skip: skip);

  testWidgets('skin fan and undo bar', (WidgetTester tester) async {
    const NeonSkin skin = NeonSkin();
    await _png(tester, 'skin-fan-bar', _phone, (Canvas c) {
      _backdrop.paint(c, _phone, 1);
      // A fan of five wedges at full size, the second pressed.
      const Offset centre = Offset(195, 420);
      const double box = 160;
      final Rect rect = Rect.fromCircle(center: centre, radius: box);
      const int n = 5;
      for (int k = 0; k < n; k++) {
        // As the app lays them out: round the whole ring from the top,
        // straight outer edges from four wedges up.
        final double a0 = -math.pi / 2 + 2 * math.pi * k / n;
        final double a1 = -math.pi / 2 + 2 * math.pi * (k + 1) / n;
        Offset at(double a, double r) =>
            centre + Offset(math.cos(a), math.sin(a)) * r;
        final Path wedge = Path()
          ..moveTo(at(a0, 44).dx, at(a0, 44).dy)
          ..lineTo(at(a0, 152).dx, at(a0, 152).dy)
          ..lineTo(at(a1, 152).dx, at(a1, 152).dy)
          ..lineTo(at(a1, 44).dx, at(a1, 44).dy)
          ..arcTo(
            Rect.fromCircle(center: centre, radius: 44),
            a1,
            a0 - a1,
            false,
          )
          ..close();
        c
          ..drawPath(wedge, Paint()..color = _p.data[k])
          ..drawPath(
            wedge,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = _p.bg,
          );
        final double mid = (a0 + a1) / 2;
        skin.paintOver(
          c,
          SkinSurface(
            part: SkinPart.fanTile,
            rect: rect,
            radius: 0,
            palette: _p,
            index: k,
            states: k == 1
                ? const <WidgetState>{WidgetState.pressed}
                : const <WidgetState>{},
            sincePress: k == 1 ? 0.2 : double.infinity,
            touch: k == 1
                ? centre + Offset(math.cos(mid), math.sin(mid)) * 100
                : null,
          ),
        );
      }
      // The undo bar.
      final SkinBar bar = skin.undoBar(_p);
      const Rect r = Rect.fromLTWH(12, 640, 366, 64);
      c.drawRRect(RRect.fromRectXY(r, 16, 16), Paint()..color = bar.fill);
      bar.shape?.paint(c, r);
      _text(
        c,
        'Logged 1 drink of Water at 11:35',
        const Offset(28, 652),
        size: 14,
        weight: FontWeight.w600,
        color: bar.ink,
      );
      _text(
        c,
        'What was going on?',
        const Offset(28, 674),
        size: 13,
        color: bar.ink.withValues(alpha: 0.78),
      );
    });
  }, skip: skip);

  testWidgets('widgets and reduce motion', (WidgetTester tester) async {
    await _png(tester, 'today-reduced', _phone, (Canvas c) {
      _today(c, _phone, const _Look(t: 1.1, still: true, pressT: 0.1));
    });
    await tester.binding.setSurfaceSize(_phone);
    tester.view.devicePixelRatio = _scale;
    addTearDown(tester.view.resetDevicePixelRatio);
    final GlobalKey boundary = GlobalKey();
    Future<void> capture(String name, Widget child) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(key: boundary, child: child),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        final ui.Image img =
            await (boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: _scale);
        final ByteData? png = await img.toByteData(
          format: ui.ImageByteFormat.png,
        );
        await File('$_dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
        img.dispose();
      });
    }

    Widget page(void Function(Canvas, Size) draw) =>
        CustomPaint(size: _phone, painter: _Page(draw));
    const Animation<double> half = AlwaysStoppedAnimation<double>(0.45);
    await capture(
      'widget-vhs',
      Stack(
        children: <Widget>[
          NeonVhsTransition(
            progress: half,
            incoming: false,
            seed: 4,
            child: page((Canvas c, Size s) => _today(c, s, const _Look(t: 1))),
          ),
          NeonVhsTransition(
            progress: half,
            incoming: true,
            seed: 4,
            child: page((Canvas c, Size s) => _detail(c, s, 1)),
          ),
        ],
      ),
    );
    await capture(
      'widget-scan',
      Stack(
        children: <Widget>[
          page(
            (Canvas c, Size s) =>
                _today(c, s, const _Look(t: 1, chrome: false)),
          ),
          NeonScanTransition(
            progress: half,
            child: page((Canvas c, Size s) => _food(c, s, 1)),
          ),
        ],
      ),
    );
    await capture(
      'widget-chrome-text',
      Stack(
        children: <Widget>[
          page((Canvas c, Size s) => _backdrop.paint(c, s, 1)),
          Positioned(
            left: 20,
            top: 60,
            child: NeonChromeText(
              'Training',
              style: TextStyle(
                fontFamily: DialFonts.display,
                fontSize: 44,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            top: 130,
            child: NeonChromeText(
              'A heading that wraps over two lines',
              style: TextStyle(
                fontFamily: DialFonts.display,
                fontSize: 34,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
    await tester.binding.setSurfaceSize(null);
  }, skip: skip);
}

class _Page extends CustomPainter {
  _Page(this.draw);
  final void Function(Canvas, Size) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(_Page oldDelegate) => false;
}
