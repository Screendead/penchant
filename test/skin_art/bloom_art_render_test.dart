// Bloom's art, painted straight from its painters: a Today-like mock screen,
// the parts sheet, and every motion as a frame sequence (with an mp4 and a
// contact sheet where ffmpeg is on the path). Skipped unless a directory is
// given; ONLY picks sections (parts, screen, grow, press, wipe, place,
// launch, theme, saved, backdrop):
//   flutter test test/skin_art/bloom_art_render_test.dart \
//     --dart-define=RENDER_DIR=<dir> [--dart-define=ONLY=press,screen]
@Tags(<String>['render'])
@Timeout(Duration(minutes: 10))
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/dial_layout.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/skin_art/bloom/backdrop.dart';
import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';
import 'package:tracker/design/skin_art/bloom/chrome.dart';
import 'package:tracker/design/skin_art/bloom/flower.dart';
import 'package:tracker/design/skin_art/bloom/occasions.dart';
import 'package:tracker/design/skin_art/bloom/petals.dart';
import 'package:tracker/design/skin_art/bloom/transitions.dart';
import 'package:tracker/design/skin_art/bloom/vine.dart';
import 'package:tracker/design/tokens.dart';

import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _only = String.fromEnvironment('ONLY');

bool _want(String section) =>
    _only.isEmpty || _only.split(',').contains(section);

const BloomInks _ink = BloomInks.garden;
const DialPalette _bloom = BloomPalette.light;
const DialPalette _paper = DialPalette.light;
const Size _screen = Size(390, 844);

Future<void> _png(
  String name,
  Size size,
  double scale,
  void Function(Canvas canvas) draw,
) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas canvas = Canvas(rec)..scale(scale);
  draw(canvas);
  final ui.Picture picture = rec.endRecording();
  final ui.Image image = await picture.toImage(
    (size.width * scale).round(),
    (size.height * scale).round(),
  );
  final ByteData? bytes = await image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  picture.dispose();
  image.dispose();
  File('$_dir/$name.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

// Writes [frames] frames at [fps] into <name>/, then an mp4 and a contact
// sheet of a dozen frames beside them.
Future<void> _sequence(
  String name,
  Size size,
  double scale,
  int frames,
  double fps,
  void Function(Canvas canvas, double seconds, int frame) draw,
) async {
  final Directory d = Directory('$_dir/$name');
  if (d.existsSync()) d.deleteSync(recursive: true);
  for (int f = 0; f < frames; f++) {
    await _png(
      '$name/f${f.toString().padLeft(3, '0')}',
      size,
      scale,
      (Canvas c) => draw(c, f / fps, f),
    );
  }
  final int every = math.max(1, (frames / 12).ceil());
  final int shown = (frames / every).ceil();
  final int cols = math.min(6, shown);
  try {
    await Process.run('ffmpeg', <String>[
      '-y', '-loglevel', 'error', '-framerate', '$fps', //
      '-i', '${d.path}/f%03d.png', '-c:v', 'libx264', '-pix_fmt', 'yuv420p',
      '-crf', '16', '$_dir/$name.mp4',
    ]);
    await Process.run('ffmpeg', <String>[
      '-y', '-loglevel', 'error', '-i', '${d.path}/f%03d.png', //
      '-vf',
      "select='not(mod(n\\,$every))',scale=iw/2:-2,"
          'tile=${cols}x${(shown / cols).ceil()}:padding=4:color=white',
      '-frames:v', '1', '-update', '1', '$_dir/$name-sheet.png',
    ]);
  } on ProcessException {
    // No ffmpeg: the frames are still there.
  }
}

void _text(
  Canvas c,
  String s,
  Offset at, {
  double size = 15,
  FontWeight weight = FontWeight.w500,
  required Color color,
  String family = 'Red Hat Text',
  double anchor = 0,
}) {
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: family,
        fontSize: size,
        fontWeight: weight,
        color: color,
        fontFeatures: DialFonts.tabular,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, at - Offset(tp.width * anchor, tp.height / 2));
  tp.dispose();
}

final Map<String, Path> _glyphs = <String, Path>{};

void _glyph(Canvas c, String d, Offset centre, double size, Color color) {
  final Path p = _glyphs[d] ??= () {
    final Path out = Path();
    for (final String part in d.split('|')) {
      out.addPath(parseSvgPath(part), Offset.zero);
    }
    return out;
  }();
  c
    ..save()
    ..translate(centre.dx - size / 2, centre.dy - size / 2)
    ..scale(size / 24)
    ..drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    )
    ..restore();
}

String _svg(DialGlyph g) => g.paths.join('|');

const String _clock = 'M12 3a9 9 0 110 18 9 9 0 010-18z|M12 7.5v4.5l3 2';
const String _weights = 'M6.5 8v8M9.5 6v12M14.5 6v12M17.5 8v8M9.5 12h5';
const String _bowl = 'M4 12h16a8 8 0 01-16 0z|M10 5v3.5M14 5v3.5';
const String _bubble =
    'M6 5h12a3 3 0 013 3v6a3 3 0 01-3 3h-7l-4.5 3.5v-3.5H6a3 3 0 01-3-3V8a3 3 0 013-3z';

// Habit, minute, size of an ordinary day's entries.
const List<(int, int, double)> _entries = <(int, int, double)>[
  (3, 35, 7.5),
  (0, 430, 7.5),
  (4, 445, 6),
  (0, 560, 7.5),
  (1, 760, 8),
  (4, 765, 6),
  (0, 795, 7.5),
  (4, 870, 5.5),
  (0, 960, 7.5),
  (2, 1050, 7),
  (1, 1080, 8),
  (2, 1110, 9.5),
  (4, 1140, 10.5),
  (2, 1180, 7),
];

const Offset _dialCentre = Offset(195, 268);
const Rect _bar = Rect.fromLTRB(0, 752, 390, 844);
const Offset _logCentre = Offset(195, 786);
const double _logRadius = DialSize.logButton / 2;
final RRect _card1 = RRect.fromLTRBR(
  20,
  440,
  187,
  506,
  const Radius.circular(DialRadius.tile),
);
final RRect _card2 = RRect.fromLTRBR(
  203,
  440,
  370,
  506,
  const Radius.circular(DialRadius.tile),
);
const Rect _filled = Rect.fromLTRB(20, 528, 196, 576);
const Rect _outlined = Rect.fromLTRB(208, 528, 370, 576);
const Rect _textButton = Rect.fromLTRB(132, 590, 258, 626);
const Rect _sheet = Rect.fromLTRB(20, 652, 370, 780);
const Rect _gear = Rect.fromLTRB(330, 64, 370, 104);
const Rect _back = Rect.fromLTRB(70, 64, 110, 104);
const Rect _forward = Rect.fromLTRB(280, 64, 320, 104);

// A Today-like screen in Bloom (or, with [bloom] off, in Paper's plain
// chrome, the theme switched from).
class _Mock {
  _Mock({required this.bloom});

  final bool bloom;
  final BloomBackdrop backdrop = BloomBackdrop();
  final BloomVine card1 = BloomVine.card(_card1, seed: 3);
  final BloomVine card2 = BloomVine.card(_card2, seed: 8, corner: 2);
  final BloomVine bar = BloomVine.bar(
    _bar,
    seed: 4,
    logCentre: _logCentre,
    logHalo: _logRadius + BloomMetrics.logRosette,
  );
  final BloomVine wreath = BloomVine.wreath(
    _dialCentre,
    BloomMetrics.wreathRadius,
    seed: 6,
    leafSize: 10,
  );
  final BloomVine sheet = BloomVine.sheet(_sheet, DialRadius.sheet, seed: 9);

  DialPalette get p => bloom ? _bloom : _paper;

  void paint(
    Canvas c, {
    double seconds = 1.4,
    double growth = 1,
    double pressBloom = 0,
    double press = 0,
    Offset? touch,
    double? saved,
    ButterflyPose? butterfly,
  }) {
    if (bloom) {
      backdrop.paint(c, _screen, seconds, p.bg);
    } else {
      c.drawRect(Offset.zero & _screen, Paint()..color = p.bg);
    }
    _header(c);
    _dial(c, growth);
    _cards(c, growth);
    _buttons(c, pressBloom: pressBloom, press: press, touch: touch);
    _sheetPeek(c, growth);
    _placeBar(c, growth, saved: saved);
    if (butterfly != null) BloomButterfly.paint(c, butterfly, _ink);
  }

  void _plainCircle(Canvas c, Rect r) {
    c.drawCircle(
      r.center + const Offset(0, 1.5),
      r.width / 2,
      Paint()
        ..color = const Color(0x141D1C1A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    c.drawCircle(r.center, r.width / 2, Paint()..color = p.surface);
  }

  void _header(Canvas c) {
    // The brand: a small open flower in Bloom.
    if (bloom) {
      paintBlossom(c, const Offset(34, 84), 11, 1, -math.pi / 2, _ink);
    } else {
      c.drawCircle(const Offset(34, 84), 10, Paint()..color = p.data[1]);
    }
    for (final Rect r in <Rect>[_back, _forward, _gear]) {
      if (bloom) {
        paintBloomButton(
          c,
          r,
          BloomButtonKind.circle,
          p,
          _ink,
          disabled: r == _forward,
        );
      } else {
        _plainCircle(c, r);
      }
    }
    _glyph(c, _svg(DialGlyph.left), _back.center, 20, p.text);
    _glyph(c, _svg(DialGlyph.right), _forward.center, 20, p.muted);
    _glyph(c, _svg(DialGlyph.gear), _gear.center, 22, p.text);
    final RRect pill = RRect.fromLTRBR(
      120,
      62,
      270,
      106,
      const Radius.circular(22),
    );
    if (bloom) {
      paintBloomCard(c, pill, p, _ink);
    } else {
      c.drawRRect(pill, Paint()..color = p.surface);
    }
    _text(
      c,
      'Today',
      const Offset(138, 84),
      size: 16,
      weight: FontWeight.w700,
      color: p.text,
      family: DialFonts.display,
    );
    _text(c, 'Mon, Dec 14', const Offset(190, 84), size: 13, color: p.muted);
  }

  void _dial(Canvas c, double growth) {
    final Offset o = _dialCentre;
    c.drawCircle(
      o + const Offset(0, 2),
      DialFace.disc,
      Paint()
        ..color = (bloom ? _ink.shadow : const Color(0xFF1D1C1A)).withValues(
          alpha: 0.08,
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    c.drawCircle(o, DialFace.disc, Paint()..color = p.surface);
    for (int h = 0; h < 24; h++) {
      final double a = dialAngle(h * 60.0);
      final bool major = h % 6 == 0;
      c.drawLine(
        o +
            dialPoint(
              a,
              major ? DialFace.majorSpokeInner : DialFace.minorSpokeInner,
            ),
        o +
            dialPoint(
              a,
              major ? DialFace.majorSpokeOuter : DialFace.minorSpokeOuter,
            ),
        Paint()
          ..strokeWidth = major ? 1.3 : 0.8
          ..color = p.spoke.withValues(alpha: major ? 0.9 : 0.35),
      );
    }
    if (bloom) wreath.paint(c, growth, _ink);
    for (final (int i, String n) in <(int, String)>[
      (0, '00'),
      (6, '06'),
      (12, '12'),
      (18, '18'),
    ]) {
      _text(
        c,
        n,
        o + dialPoint(dialAngle(i * 60.0), DialFace.numerals + 4),
        size: 13,
        weight: FontWeight.w600,
        color: p.muted,
        family: DialFonts.mono,
        anchor: 0.5,
      );
    }
    // A meal and a session on the rim, in ink with the ground cut round.
    final Paint ground = Paint()..color = p.surface;
    final Paint ink = Paint()..color = p.text;
    final Offset meal = o + dialPoint(dialAngle(480), DialFace.disc);
    c
      ..drawCircle(meal, RimDot.halo, ground)
      ..drawCircle(meal, RimDot.radius, ink);
    final Rect rim = Rect.fromCircle(center: o, radius: DialFace.disc);
    c
      ..drawArc(
        rim,
        dialAngle(1020),
        dialAngle(1065) - dialAngle(1020),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..color = p.surface,
      )
      ..drawArc(
        rim,
        dialAngle(1020),
        dialAngle(1065) - dialAngle(1020),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = p.text,
      );
    // Entries.
    final Map<int, int> perHour = <int, int>{};
    for (final (int h, int minute, double r) in _entries) {
      final int slot = minute ~/ 60 * 10 + h;
      final int k = perHour.update(slot, (int v) => v + 1, ifAbsent: () => 0);
      final double a = dialAngle(minute.toDouble());
      final Offset at =
          o + dialPoint(a, DialFace.tracks[k % DialFace.tracks.length]);
      if (bloom) {
        paintPetalBead(
          c,
          at,
          a,
          r,
          p.data[h],
          p.dataRim[h],
          p.surface,
          style: h == 3 ? 1 : 0,
        );
      } else {
        c
          ..drawCircle(at, r, Paint()..color = p.data[h])
          ..drawCircle(
            at,
            r - 0.5,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = p.dataRim[h],
          );
      }
    }
    // A busy hour as one arc, with its count.
    if (bloom) {
      paintPetalArc(
        c,
        o,
        DialFace.tracks[0],
        dialAngle(1322),
        dialAngle(1378) - dialAngle(1322),
        6.5,
        <(int, Color, Color)>[
          (2, p.data[2], p.dataRim[2]),
          (1, p.data[1], p.dataRim[1]),
        ],
      );
      _text(
        c,
        '3',
        o + dialPoint(dialAngle(1350), DialFace.tracks[0] - 15),
        size: 11,
        weight: FontWeight.w700,
        color: p.text,
        family: DialFonts.mono,
        anchor: 0.5,
      );
    }
    // Hub and hand.
    final double hand = dialAngle(554);
    c.drawLine(
      o + dialPoint(hand, DialFace.hub + 6),
      o + dialPoint(hand, DialFace.hand),
      Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = p.text,
    );
    c
      ..drawCircle(o + dialPoint(hand, 122), 5, Paint()..color = p.surface)
      ..drawCircle(
        o + dialPoint(hand, 122),
        4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = p.text,
      );
    c.drawCircle(o, DialFace.hub, Paint()..color = p.bg);
    _text(
      c,
      '09:14',
      o + const Offset(0, -7),
      size: 26,
      weight: FontWeight.w600,
      color: p.text,
      family: DialFonts.mono,
      anchor: 0.5,
    );
    _text(
      c,
      '14 entries',
      o + const Offset(0, 17),
      size: 12,
      color: p.muted,
      anchor: 0.5,
    );
  }

  void _cards(Canvas c, double growth) {
    for (final (RRect r, BloomVine v, int h, String name, String n, String unit)
        in <(RRect, BloomVine, int, String, String, String)>[
          (_card1, card1, 0, 'Coffee', '4', 'drinks'),
          (_card2, card2, 1, 'Takeaway', '2', 'items'),
        ]) {
      if (bloom) {
        paintBloomCard(c, r, p, _ink);
      } else {
        c.drawRRect(r, Paint()..color = p.surface);
        c.drawRRect(
          r.deflate(0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = p.line,
        );
      }
      final Offset o = r.outerRect.topLeft;
      c.drawCircle(o + const Offset(22, 22), 5, Paint()..color = p.data[h]);
      _text(
        c,
        name,
        o + const Offset(34, 22),
        size: 15,
        weight: FontWeight.w600,
        color: p.text,
        family: DialFonts.display,
      );
      _text(
        c,
        n,
        o + const Offset(16, 46),
        size: 24,
        weight: FontWeight.w500,
        color: p.dataInk[h],
        family: DialFonts.mono,
      );
      _text(c, unit, o + const Offset(36, 48), size: 13, color: p.muted);
      if (bloom) v.paint(c, growth, _ink);
    }
  }

  void _buttons(
    Canvas c, {
    double pressBloom = 0,
    double press = 0,
    Offset? touch,
  }) {
    if (bloom) {
      paintBloomButton(
        c,
        _filled,
        BloomButtonKind.filled,
        p,
        _ink,
        bloom: pressBloom,
        press: press,
        touch: touch,
      );
      paintBloomButton(c, _outlined, BloomButtonKind.outlined, p, _ink);
      paintBloomButton(c, _textButton, BloomButtonKind.text, p, _ink);
    } else {
      c.drawRRect(
        RRect.fromRectAndRadius(_filled, const Radius.circular(24)),
        Paint()..color = p.accent,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          _outlined.deflate(0.7),
          const Radius.circular(24),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = p.outline,
      );
    }
    final double trail = bloom ? BloomMetrics.budTrailing / 2 : 0;
    _text(
      c,
      'Add a note',
      _filled.center - Offset(trail, 0),
      size: 15,
      weight: FontWeight.w600,
      color: p.onAccent,
      anchor: 0.5,
    );
    _text(
      c,
      'History',
      _outlined.center - Offset(trail, 0),
      size: 15,
      weight: FontWeight.w600,
      color: p.text,
      anchor: 0.5,
    );
    _text(
      c,
      'See all habits',
      _textButton.center - Offset(trail, 0),
      size: 14,
      weight: FontWeight.w600,
      color: p.accent,
      anchor: 0.5,
    );
  }

  void _sheetPeek(Canvas c, double growth) {
    if (bloom) {
      paintBloomSheet(c, _sheet, p, _ink);
      sheet.paint(c, growth, _ink);
    } else {
      c.drawRRect(
        RRect.fromRectAndCorners(
          _sheet,
          topLeft: const Radius.circular(32),
          topRight: const Radius.circular(32),
        ),
        Paint()..color = p.surface,
      );
      c.drawRRect(
        RRect.fromLTRBR(
          _sheet.center.dx - 18,
          _sheet.top + 8,
          _sheet.center.dx + 18,
          _sheet.top + 12,
          const Radius.circular(2),
        ),
        Paint()..color = p.muted.withValues(alpha: 0.5),
      );
    }
    _text(
      c,
      'Trends',
      Offset(_sheet.left + 24, _sheet.top + 38),
      size: 18,
      weight: FontWeight.w700,
      color: p.text,
      family: DialFonts.display,
    );
    _text(
      c,
      'Coffee · last 30 days',
      Offset(_sheet.left + 24, _sheet.top + 60),
      size: 13,
      color: p.muted,
    );
    _text(
      c,
      '2.5',
      Offset(_sheet.right - 24, _sheet.top + 40),
      size: 22,
      color: p.dataInk[0],
      family: DialFonts.mono,
      anchor: 1,
    );
  }

  void _placeBar(Canvas c, double growth, {double? saved}) {
    if (bloom) {
      paintBloomBar(c, _bar, p, _ink);
    } else {
      c.drawRect(_bar, Paint()..color = p.surface);
    }
    final List<(double, String, String)> items = <(double, String, String)>[
      (44, _clock, 'Today'),
      (119, _weights, 'Training'),
      (271, _bowl, 'Food'),
      (346, _bubble, 'Coach'),
    ];
    for (final (double x, String g, String label) in items) {
      final bool on = label == 'Today';
      if (on) {
        if (bloom) {
          paintBloomBarSelection(
            c,
            Rect.fromCenter(center: Offset(x, 777), width: 64, height: 34),
            p,
            _ink,
            1,
          );
        } else {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, 777), width: 64, height: 32),
              const Radius.circular(16),
            ),
            Paint()..color = p.surface2,
          );
        }
      }
      _glyph(c, g, Offset(x, 777), 22, on ? p.text : p.muted);
      _text(
        c,
        label,
        Offset(x, 806),
        size: 12,
        weight: on ? FontWeight.w700 : FontWeight.w600,
        color: on ? p.text : p.muted,
        anchor: 0.5,
      );
    }
    if (bloom) {
      bar.paint(c, growth, _ink);
      if (saved != null) {
        BloomSaved.paint(c, _logCentre, _logRadius, saved, p, _ink);
      } else {
        paintBloomLogButton(c, _logCentre, _logRadius, p, _ink);
      }
    } else {
      c.drawCircle(_logCentre, _logRadius, Paint()..color = p.accent);
    }
    _glyph(c, _svg(DialGlyph.plus), _logCentre, 24, p.onAccent);
  }
}

// A second page for the page and place transitions: a title and a list.
void _listPage(
  Canvas c,
  String title,
  BloomBackdrop backdrop,
  List<BloomVine> vines,
) {
  backdrop.paint(c, _screen, 1.4, _bloom.bg);
  _text(
    c,
    title,
    const Offset(24, 96),
    size: 34,
    weight: FontWeight.w700,
    color: _bloom.text,
    family: DialFonts.display,
  );
  _text(
    c,
    '5 active · 1 archived',
    const Offset(24, 132),
    size: 14,
    color: _bloom.muted,
  );
  const List<String> names = <String>[
    'Coffee',
    'Takeaway',
    'Alcohol',
    'Late nights',
    'Doomscrolling',
  ];
  for (int i = 0; i < 5; i++) {
    final RRect r = RRect.fromLTRBR(
      20,
      164.0 + i * 92,
      370,
      240.0 + i * 92,
      const Radius.circular(DialRadius.card),
    );
    paintBloomCard(c, r, _bloom, _ink);
    c.drawCircle(Offset(46, r.top + 38), 7, Paint()..color = _bloom.data[i]);
    _text(
      c,
      names[i],
      Offset(66, r.top + 30),
      size: 17,
      weight: FontWeight.w600,
      color: _bloom.text,
      family: DialFonts.display,
    );
    _text(
      c,
      '${(i + 2) * 131} entries',
      Offset(66, r.top + 52),
      size: 13,
      color: _bloom.muted,
    );
    if (i < vines.length) vines[i].paint(c, 1, _ink);
  }
}

void main() {
  if (_dir.isEmpty) {
    test('bloom art renders', () {}, skip: 'no RENDER_DIR given');
    return;
  }
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadRenderFonts();
  });

  final _Mock mock = _Mock(bloom: true);
  setUpAll(() => mock.backdrop.prepare(_screen, _bloom.bg));

  test('parts', () async {
    if (!_want('parts')) return;
    const Size size = Size(390, 470);
    await _png('parts', size, 3, (Canvas c) {
      c.drawColor(_bloom.bg, BlendMode.src);
      for (int i = 0; i < 8; i++) {
        paintBlossom(
          c,
          Offset(28.0 + i * 47, 34),
          15,
          i / 7,
          -math.pi / 2,
          _ink,
        );
      }
      for (int i = 0; i < 5; i++) {
        final Rect r = Rect.fromLTWH(20, 80.0 + i * 64, 160, 46);
        paintBloomButton(
          c,
          r,
          i < 3 ? BloomButtonKind.filled : BloomButtonKind.outlined,
          _bloom,
          _ink,
          disabled: i == 2,
          bloom: i == 1 ? 0.16 : 0,
          press: i == 1 ? 1 : 0,
          touch: r.center,
        );
        paintBloomButton(
          c,
          Rect.fromLTWH(230, 82.0 + i * 64, 40, 40),
          BloomButtonKind.circle,
          _bloom,
          _ink,
          bloom: i * 0.08,
        );
      }
      for (int i = 0; i < 5; i++) {
        final double a = -math.pi / 2 + i * 0.5;
        paintPetalBead(
          c,
          Offset(310, 110.0 + i * 50),
          a,
          6.0 + i,
          _bloom.data[i],
          _bloom.dataRim[i],
          _bloom.surface,
          style: i % 3,
        );
      }
      paintBloomGrabber(c, const Offset(330, 400), _ink);
    });
  });

  test('screen', () async {
    if (!_want('screen')) return;
    await _png('screen-light', _screen, 2, (Canvas c) => mock.paint(c));
    await _png(
      'screen-paper',
      _screen,
      2,
      (Canvas c) => _Mock(bloom: false).paint(c),
    );
  });

  test('vines grow in', () async {
    if (!_want('grow')) return;
    await _sequence(
      'grow',
      _screen,
      2,
      66,
      60,
      (Canvas c, double s, int f) => mock.paint(c, growth: s / 1.0),
    );
  });

  test('press', () async {
    if (!_want('press')) return;
    // The filled button, close up: the press, the bloom and the petals'
    // whole fall.
    const Rect crop = Rect.fromLTRB(60, 430, 320, 730);
    const Offset touch = Offset(80, 556);
    final ({Offset from, Offset bud, double radius}) b = bloomButtonBud(
      _filled,
      BloomButtonKind.filled,
    );
    final double axis = math.atan2(b.bud.dy - b.from.dy, b.bud.dx - b.from.dx);
    final List<BloomPetal> burst = BloomPetals.burst(
      bud: b.bud,
      budRadius: b.radius * BloomPress.swell(BloomPress.detach),
      axis: axis,
      touch: touch,
      seed: 21,
    );
    const double hold = 0.12;
    const double dur = 1.0;
    Future<void> run(String name, int frames) =>
        _sequence(name, crop.size, 3, frames, 60, (Canvas c, double s, int f) {
          c.translate(-crop.left, -crop.top);
          final double press = s < hold
              ? easeOutCubic(s / 0.06)
              : 1 - easeOutCubic((s - hold) / 0.18);
          final double t = (s / dur).clamp(0, 1);
          mock.paint(
            c,
            seconds: 1.4 + s,
            press: press,
            pressBloom: t >= 1 ? 0 : t,
            touch: touch,
          );
          final double age = s - BloomPress.detach * dur;
          if (age >= 0) {
            for (final BloomPetal p in burst) {
              p.paint(c, age, _ink);
            }
          }
        });
    await run('press', 60);
    await run('press-long', 180);
  });

  test('page transition', () async {
    if (!_want('wipe')) return;
    final BloomLeafWipe wipe = BloomLeafWipe(_screen);
    final BloomBackdrop back = BloomBackdrop(seed: 13);
    await back.prepare(_screen, _bloom.bg);
    final List<BloomVine> vines = <BloomVine>[
      for (int i = 0; i < 5; i++)
        BloomVine.card(
          RRect.fromLTRBR(
            20,
            164.0 + i * 92,
            370,
            240.0 + i * 92,
            const Radius.circular(DialRadius.card),
          ),
          seed: 40 + i,
          corner: i.isEven ? 0 : 1,
        ),
    ];
    const int frames = 44;
    await _sequence('wipe', _screen, 2, frames, 60, (
      Canvas c,
      double s,
      int f,
    ) {
      final double t = f / (frames - 1);
      mock.paint(c);
      c
        ..save()
        ..clipPath(wipe.revealed(t));
      _listPage(c, 'Habits', back, vines);
      c.restore();
      wipe.paint(c, t, _ink);
    });
  });

  test('place switch', () async {
    if (!_want('place')) return;
    final BloomPlaceBloom bloom = BloomPlaceBloom(
      _screen,
      const Offset(271, 777),
    );
    final BloomBackdrop back = BloomBackdrop(seed: 12);
    await back.prepare(_screen, _bloom.bg);
    const int frames = 38;
    await _sequence('place', _screen, 2, frames, 60, (
      Canvas c,
      double s,
      int f,
    ) {
      final double t = f / (frames - 1);
      mock.paint(c);
      c
        ..save()
        ..clipPath(bloom.revealed(t));
      _listPage(c, 'Food', back, const <BloomVine>[]);
      c.restore();
      bloom.paint(c, t, _ink);
    });
  });

  test('launch', () async {
    if (!_want('launch')) return;
    final BloomBackdrop back = BloomBackdrop();
    await back.prepare(_screen, _bloom.bg);
    const int frames = 126;
    await _sequence('launch', _screen, 2, frames, 60, (
      Canvas c,
      double s,
      int f,
    ) {
      final double t = math.min(1, s / 2.0);
      back.paint(c, _screen, s, _bloom.bg);
      final double reveal = BloomLaunch.reveal(t);
      if (reveal > 0) {
        c.saveLayer(
          Offset.zero & _screen,
          Paint()..color = Color.fromRGBO(0, 0, 0, reveal),
        );
        mock.paint(c, growth: 0);
        c.restore();
      }
      BloomLaunch.paint(c, _screen, t, _bloom, _ink);
    });
  });

  test('theme switched', () async {
    if (!_want('theme')) return;
    const Offset tap = Offset(250, 430);
    final BloomThemeSwitch sw = BloomThemeSwitch(_screen, tap);
    final _Mock paper = _Mock(bloom: false);
    const int frames = 120;
    await _sequence('theme', _screen, 2, frames, 60, (
      Canvas c,
      double s,
      int f,
    ) {
      final double t = math.min(1, s / 1.9);
      if (t < BloomThemeSwitch.parting) {
        paper.paint(c);
      } else {
        // The app in Bloom, its vines growing in as the hedge parts.
        mock.paint(c, growth: interval(t, 0.62, 1.0) * 1.15);
      }
      sw.paint(c, t, _ink);
    });
  });

  test('entry saved', () async {
    if (!_want('saved')) return;
    const Rect crop = Rect.fromLTRB(70, 560, 330, 844);
    final BloomPetal petal = BloomSaved.petal(_logCentre, _logRadius);
    const int frames = 180;
    await _sequence('saved', crop.size, 3, frames, 60, (
      Canvas c,
      double s,
      int f,
    ) {
      c.translate(-crop.left, -crop.top);
      final double t = s / 1.7;
      mock.paint(c, seconds: 1.4 + s, saved: math.min(t, 1));
      if (t >= BloomSaved.letGo) {
        petal.paint(c, s - BloomSaved.letGo * 1.7, _ink);
      }
    });
  });

  test('backdrop', () async {
    if (!_want('backdrop')) return;
    final BloomBackdrop back = BloomBackdrop();
    await back.prepare(_screen, _bloom.bg);
    await _sequence('backdrop', _screen, 1, 90, 30, (
      Canvas c,
      double s,
      int f,
    ) {
      back.paint(c, _screen, 20 + s, _bloom.bg);
      final ButterflyPose? b = BloomButterfly.at(s, _screen, 3, start: -2.2);
      if (b != null) BloomButterfly.paint(c, b, _ink);
    });
    await _png(
      'backdrop-still',
      _screen,
      2,
      (Canvas c) => back.paint(c, _screen, 20, _bloom.bg),
    );
    // Unprepared: the backdrop makes its images synchronously.
    final BloomBackdrop cold = BloomBackdrop();
    await _png(
      'backdrop-unprepared',
      _screen,
      1,
      (Canvas c) => cold.paint(c, _screen, 20, _bloom.bg),
    );
  });
}
