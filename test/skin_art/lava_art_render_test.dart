// Renders the Lava theme's art: a Today-like mock screen, a press, both
// transitions, the three occasions and the backdrop, as PNG stills and mp4s
// (sequences go straight into ffmpeg). Skipped unless a directory is given:
//   flutter test test/skin_art/lava_art_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/skin_art/lava/lava_backdrop.dart';
import 'package:tracker/design/skin_art/lava/lava_controls.dart';
import 'package:tracker/design/skin_art/lava/lava_crust.dart';
import 'package:tracker/design/skin_art/lava/lava_dial.dart';
import 'package:tracker/design/skin_art/lava/lava_drips.dart';
import 'package:tracker/design/skin_art/lava/lava_occasions.dart';
import 'package:tracker/design/skin_art/lava/lava_palette.dart';
import 'package:tracker/design/skin_art/lava/lava_particles.dart';
import 'package:tracker/design/skin_art/lava/lava_press.dart';
import 'package:tracker/design/skin_art/lava/lava_transitions.dart';
import 'package:tracker/design/tokens.dart';

import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const Size _screen = Size(390, 844);
const double _dpr = 2;
final DialPalette _p = LavaPalette.dark;

// The mock Today's layout.
const Rect _filled = Rect.fromLTWH(16, 690, 150, 48);
const Rect _outlined = Rect.fromLTWH(178, 690, 108, 48);
const Rect _textBtn = Rect.fromLTWH(292, 690, 82, 48);
const Rect _iconBtn = Rect.fromLTWH(282, 58, 44, 44);
const Rect _circleBtn = Rect.fromLTWH(332, 54, 52, 52);
const Rect _card1 = Rect.fromLTWH(16, 452, 358, 118);
const Rect _card2 = Rect.fromLTWH(16, 582, 358, 92);
const Rect _bar = Rect.fromLTWH(16, 756, 284, 62);
const Offset _logCentre = Offset(342, 787);
const double _logRadius = 31;
const Offset _dialCentre = Offset(195, 284);

final LavaBackdrop _backdrop = LavaBackdrop(seed: 3);
final LavaVeil _veil = LavaVeil();

void _text(
  Canvas c,
  String s,
  Offset at, {
  double size = 15,
  Color? color,
  FontWeight weight = FontWeight.w500,
  String? family,
  bool centre = false,
}) {
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: family ?? DialFonts.text,
        fontSize: size,
        fontWeight: weight,
        color: color ?? _p.text,
        fontFeatures: DialFonts.tabular,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, centre ? at - Offset(tp.width / 2, tp.height / 2) : at);
  tp.dispose();
}

void _pip(Canvas c, Offset at, int habit) {
  c.drawCircle(at, 9, Paint()..color = _p.dataGlow[habit]);
  c.drawCircle(at, 5.5, Paint()..color = _p.data[habit]);
}

void _glyph(Canvas c, Offset at, int kind, Color color) {
  final Paint s = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
  switch (kind) {
    case 0:
      c.drawCircle(at, 9, s);
      c.drawLine(at, at + const Offset(0, -6), s);
      c.drawLine(at, at + const Offset(4, 2), s);
    case 1:
      c.drawLine(at + const Offset(-9, 0), at + const Offset(9, 0), s);
      c.drawRect(
        Rect.fromCenter(center: at + const Offset(-7, 0), width: 4, height: 12),
        s,
      );
      c.drawRect(
        Rect.fromCenter(center: at + const Offset(7, 0), width: 4, height: 12),
        s,
      );
    case 2:
      c.drawArc(Rect.fromCircle(center: at, radius: 9), 0, math.pi, false, s);
      c.drawLine(at + const Offset(-9, 0), at + const Offset(9, 0), s);
    case 3:
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: at, width: 18, height: 14),
          const Radius.circular(5),
        ),
        s,
      );
    case 4:
      // Gear-ish.
      c.drawCircle(at, 7, s);
      for (int i = 0; i < 6; i++) {
        final double a = i * math.pi / 3;
        c.drawLine(
          at + Offset(math.cos(a), math.sin(a)) * 8,
          at + Offset(math.cos(a), math.sin(a)) * 11,
          s,
        );
      }
    case 5:
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: at, width: 18, height: 16),
          const Radius.circular(3),
        ),
        s,
      );
      c.drawLine(at + const Offset(-9, -3), at + const Offset(9, -3), s);
  }
}

void _plus(Canvas c, Offset at, double r) {
  final Paint s = Paint()
    ..color = _p.onAccent
    ..strokeWidth = 3.2
    ..strokeCap = StrokeCap.round;
  c.drawLine(at + Offset(-r, 0), at + Offset(r, 0), s);
  c.drawLine(at + Offset(0, -r), at + Offset(0, r), s);
}

void _dialFace(Canvas c, double time) {
  const double r = 112;
  c.drawCircle(_dialCentre, r, Paint()..color = _p.surface);
  final Paint tick = Paint()
    ..color = _p.spoke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round;
  for (int h = 0; h < 24; h++) {
    final double a = -math.pi / 2 + h * math.pi / 12;
    final double inner = h % 3 == 0 ? r - 14 : r - 7;
    c.drawLine(
      _dialCentre + Offset(math.cos(a), math.sin(a)) * inner,
      _dialCentre + Offset(math.cos(a), math.sin(a)) * (r - 2),
      tick,
    );
  }
  const List<String> labels = <String>['00', '06', '12', '18'];
  for (int i = 0; i < 4; i++) {
    final double a = -math.pi / 2 + i * math.pi / 2;
    _text(
      c,
      labels[i],
      _dialCentre + Offset(math.cos(a), math.sin(a)) * (r - 28),
      size: 12,
      color: _p.muted,
      family: DialFonts.mono,
      centre: true,
    );
  }
  const List<(int, double)> beads = <(int, double)>[
    (0, 7.1),
    (4, 7.4),
    (0, 9.7),
    (4, 12.5),
    (1, 12.8),
    (0, 13.2),
    (0, 15.8),
    (2, 18.7),
    (2, 19.6),
    (3, 0.7),
    (1, 20.4),
    (4, 16.8),
  ];
  for (final (int habit, double hour) in beads) {
    final double a = -math.pi / 2 + hour * math.pi / 12;
    final Offset at = _dialCentre + Offset(math.cos(a), math.sin(a)) * (r - 42);
    c.drawCircle(at, 9, Paint()..color = _p.dataGlow[habit]);
    c.drawCircle(at, 6, Paint()..color = _p.data[habit]);
  }
  // The now-hand.
  const double now = 16.4;
  final double a = -math.pi / 2 + now * math.pi / 12;
  c.drawLine(
    _dialCentre,
    _dialCentre + Offset(math.cos(a), math.sin(a)) * (r - 6),
    Paint()
      ..color = _p.accent
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round,
  );
  c.drawCircle(_dialCentre, 38, Paint()..color = _p.surface2);
  _text(
    c,
    '16:24',
    _dialCentre + const Offset(0, -6),
    size: 20,
    family: DialFonts.mono,
    weight: FontWeight.w600,
    centre: true,
  );
  _text(
    c,
    '9 so far',
    _dialCentre + const Offset(0, 15),
    size: 11,
    color: _p.muted,
    centre: true,
  );
}

/// The mock Today. [press] is the filled button's surge.
void _today(Canvas c, double time, {double press = 0, double logSurge = 0}) {
  _backdrop.paint(c, _screen, time);
  _text(
    c,
    'Today',
    const Offset(20, 54),
    size: 34,
    weight: FontWeight.w700,
    family: DialFonts.display,
  );
  _text(
    c,
    'Sunday 14 December',
    const Offset(21, 96),
    size: 14,
    color: _p.muted,
  );
  paintLavaRoundButton(c, _iconBtn, time: time, seed: 11);
  _glyph(c, _iconBtn.center, 5, _p.text);
  paintLavaRoundButton(c, _circleBtn, time: time, seed: 12);
  _glyph(c, _circleBtn.center, 4, _p.text);

  paintLavaDialRim(c, _dialCentre, 124, 16, time: time, seed: 5);
  _dialFace(c, time);

  paintLavaCard(c, _card1, time: time, seed: 21);
  const List<(int, String, String)> rows = <(int, String, String)>[
    (0, 'Coffee', '4 drinks'),
    (1, 'Takeaway', '2 items'),
    (2, 'Alcohol', '2 drinks'),
  ];
  for (int i = 0; i < rows.length; i++) {
    final double y = _card1.top + 26 + i * 33;
    _pip(c, Offset(_card1.left + 26, y), rows[i].$1);
    _text(c, rows[i].$2, Offset(_card1.left + 44, y - 10), size: 16);
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: rows[i].$3,
        style: TextStyle(
          fontFamily: DialFonts.mono,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: _p.dataInk[rows[i].$1],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(_card1.right - 22 - tp.width, y - 10));
    tp.dispose();
  }
  paintLavaCard(c, _card2, time: time, seed: 22);
  _pip(c, Offset(_card2.left + 26, _card2.top + 28), 3);
  _text(c, 'Late nights', Offset(_card2.left + 44, _card2.top + 18), size: 16);
  _pip(c, Offset(_card2.left + 26, _card2.top + 62), 4);
  _text(
    c,
    'Doomscrolling',
    Offset(_card2.left + 44, _card2.top + 52),
    size: 16,
  );
  _text(
    c,
    '1 night',
    Offset(_card2.right - 84, _card2.top + 18),
    size: 16,
    color: _p.dataInk[3],
    family: DialFonts.mono,
    weight: FontWeight.w600,
  );
  _text(
    c,
    '45 min',
    Offset(_card2.right - 76, _card2.top + 52),
    size: 16,
    color: _p.dataInk[4],
    family: DialFonts.mono,
    weight: FontWeight.w600,
  );

  paintLavaFilledButton(c, _filled, time: time, press: press, seed: 31);
  _text(
    c,
    'Save',
    _filled.center,
    size: 16,
    weight: FontWeight.w700,
    color: _p.onAccent,
    centre: true,
  );
  paintLavaOutlinedButton(c, _outlined, time: time, seed: 32);
  _text(
    c,
    'Edit',
    _outlined.center,
    size: 16,
    weight: FontWeight.w600,
    centre: true,
  );
  paintLavaTextButton(c, _textBtn, time: time, seed: 33);
  _text(
    c,
    'Cancel',
    _textBtn.center,
    size: 16,
    weight: FontWeight.w600,
    color: _p.accent,
    centre: true,
  );

  paintLavaPlaceBar(c, _bar, time: time, count: 4, selected: 0, seed: 41);
  const List<String> places = <String>['Today', 'Training', 'Food', 'Coach'];
  for (int i = 0; i < 4; i++) {
    final double x = _bar.left + _bar.width / 4 * (i + 0.5);
    final Color col = i == 0 ? _p.accent : _p.muted;
    _glyph(c, Offset(x, _bar.top + 23), i, col);
    _text(
      c,
      places[i],
      Offset(x, _bar.top + 46),
      size: 10.5,
      weight: FontWeight.w600,
      color: col,
      centre: true,
    );
  }
  paintLavaLogButton(
    c,
    _logCentre,
    _logRadius,
    time: time,
    press: logSurge,
    seed: 51,
  );
  _plus(c, _logCentre, 9);
  _veil.paint(c, _screen, time);
}

/// A second place for the transitions: Training.
void _training(Canvas c, double time) {
  _backdrop.paint(c, _screen, time + 40);
  _text(
    c,
    'Training',
    const Offset(20, 54),
    size: 34,
    weight: FontWeight.w700,
    family: DialFonts.display,
  );
  _text(c, 'Week 3 of 12', const Offset(21, 96), size: 14, color: _p.muted);
  const Rect hero = Rect.fromLTWH(16, 140, 358, 220);
  paintLavaCard(c, hero, time: time, seed: 61, radius: 24);
  _text(
    c,
    'Today',
    hero.topLeft + const Offset(24, 22),
    size: 13,
    color: _p.muted,
    weight: FontWeight.w600,
  );
  _text(
    c,
    'Intervals, 32 min',
    hero.topLeft + const Offset(24, 44),
    size: 24,
    weight: FontWeight.w700,
    family: DialFonts.display,
  );
  _text(
    c,
    '6 x 2 min hard, 2 min easy',
    hero.topLeft + const Offset(24, 80),
    size: 15,
    color: _p.muted,
  );
  const Rect start = Rect.fromLTWH(40, 284, 310, 52);
  paintLavaFilledButton(c, start, time: time, seed: 62);
  _text(
    c,
    'Start',
    start.center,
    size: 17,
    weight: FontWeight.w700,
    color: _p.onAccent,
    centre: true,
  );
  const Rect list = Rect.fromLTWH(16, 380, 358, 230);
  paintLavaCard(c, list, time: time, seed: 63);
  const List<(String, String)> rows = <(String, String)>[
    ('Mon', 'Easy run, 25 min'),
    ('Wed', 'Strength, full body'),
    ('Fri', 'Tempo, 28 min'),
    ('Sun', 'Long run, 50 min'),
  ];
  for (int i = 0; i < rows.length; i++) {
    final double y = list.top + 24 + i * 50;
    _text(
      c,
      rows[i].$1,
      Offset(list.left + 24, y),
      size: 14,
      color: _p.muted,
      family: DialFonts.mono,
      weight: FontWeight.w600,
    );
    _text(c, rows[i].$2, Offset(list.left + 76, y), size: 16);
  }
  paintLavaPlaceBar(c, _bar, time: time, count: 4, selected: 1, seed: 41);
  const List<String> places = <String>['Today', 'Training', 'Food', 'Coach'];
  for (int i = 0; i < 4; i++) {
    final double x = _bar.left + _bar.width / 4 * (i + 0.5);
    final Color col = i == 1 ? _p.accent : _p.muted;
    _glyph(c, Offset(x, _bar.top + 23), i, col);
    _text(
      c,
      places[i],
      Offset(x, _bar.top + 46),
      size: 10.5,
      weight: FontWeight.w600,
      color: col,
      centre: true,
    );
  }
  paintLavaLogButton(c, _logCentre, _logRadius, time: time, seed: 51);
  _plus(c, _logCentre, 9);
  _veil.paint(c, _screen, time);
}

ui.Image _record(
  Size size,
  double dpr,
  void Function(Canvas) paint, {
  Offset origin = Offset.zero,
}) {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas c = Canvas(rec);
  c.scale(dpr);
  c.translate(-origin.dx, -origin.dy);
  paint(c);
  final ui.Picture pic = rec.endRecording();
  final ui.Image img = pic.toImageSync(
    (size.width * dpr).round(),
    (size.height * dpr).round(),
  );
  pic.dispose();
  return img;
}

Future<void> _png(ui.Image img, String path) async {
  final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

/// Streams [frames] frames into an mp4 at [fps], keeping every [still]th
/// frame (and the last) as a PNG beside it.
Future<void> _sequence(
  String name,
  int frames,
  int fps,
  Size size,
  void Function(Canvas c, int frame) paint, {
  Offset origin = Offset.zero,
  int still = 10,
}) async {
  final int w = (size.width * _dpr).round(), h = (size.height * _dpr).round();
  final Directory dir = Directory('$_dir/$name')..createSync(recursive: true);
  final Process ff = await Process.start('ffmpeg', <String>[
    '-y', '-loglevel', 'error', //
    '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '${w}x$h', '-r', '$fps',
    '-i', '-',
    '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '17',
    '-preset', 'veryfast',
    '$_dir/$name.mp4',
  ]);
  final Future<List<int>> err = ff.stderr.fold<List<int>>(
    <int>[],
    (List<int> a, List<int> b) => a..addAll(b),
  );
  for (int f = 0; f < frames; f++) {
    final ui.Image img = _record(
      size,
      _dpr,
      (Canvas c) => paint(c, f),
      origin: origin,
    );
    final ByteData? raw = await img.toByteData();
    ff.stdin.add(raw!.buffer.asUint8List());
    await ff.stdin.flush();
    if (f % still == 0 || f == frames - 1) {
      await _png(img, '${dir.path}/${f.toString().padLeft(3, '0')}.png');
    }
    img.dispose();
  }
  await ff.stdin.close();
  final int code = await ff.exitCode;
  expect(code, 0, reason: String.fromCharCodes(await err));
}

void main() {
  setUpAll(loadRenderFonts);

  testWidgets('Lava art renders', (WidgetTester tester) async {
    await tester.runAsync(() async {
      const double t0 = 12.3;

      // Stills: the composed screen. Lava is dark only, so a request for
      // light gets the same dark screen; one still stands for both.
      final ui.Image today = _record(
        _screen,
        _dpr,
        (Canvas c) => _today(c, t0),
      );
      await _png(today, '$_dir/today_dark.png');
      final ui.Image training = _record(
        _screen,
        _dpr,
        (Canvas c) => _training(c, t0),
      );
      await _png(training, '$_dir/training_dark.png');
      // Disabled and pressed states beside rest.
      await _png(
        _record(const Size(390, 330), _dpr, (Canvas c) {
          c.drawRect(
            Offset.zero & const Size(390, 330),
            Paint()..color = _p.bg,
          );
          final List<String> labels = <String>['rest', 'pressed', 'disabled'];
          for (int i = 0; i < 3; i++) {
            final double y = 20 + i * 104.0;
            final double press = i == 1 ? 1 : 0;
            final bool off = i == 2;
            _text(c, labels[i], Offset(16, y), size: 11, color: _p.muted);
            final Rect f = Rect.fromLTWH(16, y + 20, 120, 46);
            paintLavaFilledButton(
              c,
              f,
              time: t0,
              press: press,
              disabled: off,
              seed: 71,
            );
            _text(
              c,
              'Save',
              f.center,
              size: 15,
              weight: FontWeight.w700,
              color: off ? _p.muted : _p.onAccent,
              centre: true,
            );
            final Rect o = Rect.fromLTWH(146, y + 20, 100, 46);
            paintLavaOutlinedButton(
              c,
              o,
              time: t0,
              press: press,
              disabled: off,
              seed: 72,
            );
            _text(
              c,
              'Edit',
              o.center,
              size: 15,
              weight: FontWeight.w600,
              color: off ? _p.muted : _p.text,
              centre: true,
            );
            final Rect tb = Rect.fromLTWH(252, y + 20, 64, 46);
            paintLavaTextButton(
              c,
              tb,
              time: t0,
              press: press,
              disabled: off,
              seed: 73,
            );
            _text(
              c,
              'Skip',
              tb.center,
              size: 15,
              weight: FontWeight.w600,
              color: off ? _p.muted : _p.accent,
              centre: true,
            );
            final Rect rb = Rect.fromLTWH(326, y + 20, 46, 46);
            paintLavaRoundButton(
              c,
              rb,
              time: t0,
              press: press,
              disabled: off,
              seed: 74,
            );
            _glyph(c, rb.center, 4, off ? _p.muted : _p.text);
          }
        }),
        '$_dir/states.png',
      );
      // A sheet.
      await _png(
        _record(_screen, _dpr, (Canvas c) {
          _today(c, t0);
          c.drawRect(Offset.zero & _screen, Paint()..color = _p.scrim);
          final Rect sheet = Rect.fromLTWH(0, 420, 390, 460);
          paintLavaSheet(c, sheet, time: t0, seed: 81);
          _text(
            c,
            'How much?',
            const Offset(24, 452),
            size: 22,
            weight: FontWeight.w700,
            family: DialFonts.display,
          );
          _text(c, 'Coffee', const Offset(24, 486), size: 15, color: _p.muted);
          const Rect save = Rect.fromLTWH(24, 740, 342, 52);
          paintLavaFilledButton(c, save, time: t0, seed: 82);
          _text(
            c,
            'Log 1 drink',
            save.center,
            size: 16,
            weight: FontWeight.w700,
            color: _p.onAccent,
            centre: true,
          );
        }),
        '$_dir/sheet_dark.png',
      );

      // Press: 60 frames at 1/60 s on the filled button, cropped round it.
      final LavaParticlePool pool = LavaParticlePool();
      final LavaShimmer shimmer = LavaShimmer();
      pool.press(_filled, _filled.center + const Offset(12, 4), 7);
      const Offset cropAt = Offset(0, 454);
      await _sequence('press', 60, 60, const Size(390, 390), (Canvas c, int f) {
        final double t = f / 60;
        final double time = t0 + t;
        c.save();
        final double s = LavaPress.scale(t);
        _today(c, time, press: LavaPress.surge(t));
        c.restore();
        // The press scale applies to the button alone; repaint it scaled
        // over itself, as the control's own transform would.
        c.save();
        c.translate(_filled.center.dx, _filled.center.dy + LavaPress.jolt(t));
        c.scale(s);
        c.translate(-_filled.center.dx, -_filled.center.dy);
        paintLavaFilledButton(
          c,
          _filled,
          time: time,
          press: LavaPress.surge(t),
          seed: 31,
        );
        _text(
          c,
          'Save',
          _filled.center,
          size: 16,
          weight: FontWeight.w700,
          color: _p.onAccent,
          centre: true,
        );
        c.restore();
        shimmer.paint(c, _filled, t, backdrop: today, backdropScale: _dpr);
        pool.paint(c);
        pool.step(1 / 60);
      }, origin: cropAt);
      // The same press without a backdrop snapshot: the cheap shimmer.
      final LavaParticlePool pool2 = LavaParticlePool();
      pool2.press(_filled, _filled.center + const Offset(12, 4), 7);
      await _sequence(
        'press_nosnapshot',
        60,
        60,
        const Size(390, 390),
        (Canvas c, int f) {
          final double t = f / 60;
          _today(c, t0 + t, press: LavaPress.surge(t));
          shimmer.paint(c, _filled, t);
          pool2.paint(c);
          pool2.step(1 / 60);
        },
        origin: cropAt,
        still: 15,
      );

      final LavaTransitions tr = LavaTransitions(seed: 9);
      await _sequence('page', 42, 60, _screen, (Canvas c, int f) {
        tr.paintPage(c, _screen, today, training, f / 41, scale: _dpr);
      }, still: 6);
      await _sequence('place_switch', 30, 60, _screen, (Canvas c, int f) {
        tr.paintPlaceSwitch(c, _screen, today, training, f / 29, scale: _dpr);
      }, still: 5);

      await _sequence('launch', 96, 60, _screen, (Canvas c, int f) {
        paintLavaLaunch(c, _screen, f / 95);
      }, still: 12);

      // Theme switched: from the Paper theme's ground to Lava.
      final ui.Image paper = _record(_screen, _dpr, (Canvas c) {
        c.drawRect(
          Offset.zero & _screen,
          Paint()..color = DialPalette.light.bg,
        );
        _text(
          c,
          'Today',
          const Offset(20, 54),
          size: 34,
          weight: FontWeight.w700,
          family: DialFonts.display,
          color: DialPalette.light.text,
        );
        c.drawCircle(
          _dialCentre,
          124,
          Paint()..color = DialPalette.light.surface,
        );
        for (final Rect r in <Rect>[_card1, _card2]) {
          c.drawRRect(
            RRect.fromRectAndRadius(r, const Radius.circular(20)),
            Paint()..color = DialPalette.light.surface,
          );
        }
        c.drawRRect(
          RRect.fromRectAndRadius(_bar, const Radius.circular(31)),
          Paint()..color = DialPalette.light.surface,
        );
        c.drawCircle(
          _logCentre,
          _logRadius,
          Paint()..color = DialPalette.light.accent,
        );
      });
      final LavaThemeSwitch sw = LavaThemeSwitch(seed: 4);
      await _sequence('theme_switch', 108, 60, _screen, (Canvas c, int f) {
        sw.paint(c, _screen, paper, today, f / 107, scale: _dpr);
      }, still: 9);

      final LavaParticlePool erupt = LavaParticlePool();
      erupt.eruption(_logCentre, _logRadius, 13);
      await _sequence(
        'entry_saved',
        84,
        60,
        const Size(390, 520),
        (Canvas c, int f) {
          final double t = f / 84;
          _today(c, t0 + t, logSurge: LavaEntrySaved.surge(t));
          LavaEntrySaved.paint(c, _logCentre, _logRadius, t);
          erupt.paint(c);
          erupt.step(1 / 60);
        },
        origin: const Offset(0, 324),
        still: 7,
      );

      // 3 s of the backdrop at 30 fps, with the veil.
      await _sequence('backdrop', 90, 30, _screen, (Canvas c, int f) {
        final double time = t0 + f / 30;
        _backdrop.paint(c, _screen, time);
        _veil.paint(c, _screen, time);
      }, still: 15);
      // The grain at the iPhone's 3x.
      await _png(
        _record(
          const Size(390, 284),
          3,
          (Canvas c) => _today(c, t0),
          origin: const Offset(0, 560),
        ),
        '$_dir/today_crop_3x.png',
      );
      // A drip's whole life under the first card: find one starting.
      final List<double> anchors = LavaCracks.of(
        _card1.size,
        20,
        21,
        LavaCrackStyle.plates,
      ).drips;
      double start = t0;
      while (lavaDripsActive(anchors, start, 21)) {
        start += 0.05;
      }
      while (!lavaDripsActive(anchors, start, 21)) {
        start += 0.05;
      }
      await _sequence(
        'drips',
        105,
        30,
        const Size(390, 330),
        (Canvas c, int f) => _today(c, start - 0.2 + f / 30),
        origin: const Offset(0, 440),
        still: 8,
      );
      // And the whole screen alive for 3 s: pulses, drips, the dial.
      await _sequence('today_alive', 90, 30, _screen, (Canvas c, int f) {
        _today(c, t0 + f / 30);
      }, still: 15);
    });
  }, skip: _dir.isEmpty);
}
