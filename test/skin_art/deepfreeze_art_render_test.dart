// Deep Freeze's art on a mock Today, in light and dark, and its motion as
// frame sequences: a press, the page and place transitions, the three
// occasions and three seconds of the backdrop. Skipped unless a directory is
// given; PIECE picks one group (stills, press, page, place, launch, theme,
// saved, backdrop) for a quicker look:
//   flutter test test/skin_art/deepfreeze_art_render_test.dart \
//     --dart-define=RENDER_DIR=<dir> [--dart-define=PIECE=stills]
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/skin_art/deepfreeze/deepfreeze.dart';
import 'package:tracker/design/tokens.dart';

import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _piece = String.fromEnvironment('PIECE');

const Size _screen = Size(390, 844);
const double _ratio = 2;

bool _wants(String piece) => _piece.isEmpty || _piece == piece;

void main() {
  testWidgets('Deep Freeze art', (WidgetTester tester) async {
    await loadRenderFonts();
    final _Mock light = _Mock(IceTones.of(DeepFreezePalette.light));
    final _Mock dark = _Mock(IceTones.of(DeepFreezePalette.dark));

    if (_wants('stills')) {
      for (final _Mock m in <_Mock>[light, dark]) {
        await _still(tester, 'today_${m.name}', _screen, (Canvas c) {
          m.today(c, seconds: 2.2);
        });
      }
    }
  }, skip: _dir.isEmpty);
}

Future<void> _still(
  WidgetTester tester,
  String name,
  Size size,
  void Function(Canvas) draw,
) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas c = Canvas(rec);
  c.scale(_ratio);
  draw(c);
  final ui.Picture pic = rec.endRecording();
  await tester.runAsync(() async {
    final ui.Image img = await pic.toImage(
      (size.width * _ratio).round(),
      (size.height * _ratio).round(),
    );
    final ByteData? png = await img.toByteData(format: ui.ImageByteFormat.png);
    final File f = File('$_dir/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(png!.buffer.asUint8List());
    img.dispose();
  });
  pic.dispose();
}

// A Today-like screen: header, the dial, two cards, three kinds of button, a
// round button, the place bar and the Log gem.
class _Mock {
  _Mock(this.t)
    : backdrop = IceBackdrop(_screen),
      veil = IceVeil(_screen),
      rim = IceDialRim(center: const Offset(195, 262), radius: 112, width: 16),
      card1 = IceControl(
        RRect.fromLTRBR(16, 410, 374, 500, const Radius.circular(20)),
        style: IceSlabStyle.card,
        seed: 21,
      ),
      card2 = IceControl(
        RRect.fromLTRBR(16, 512, 374, 590, const Radius.circular(20)),
        style: IceSlabStyle.card,
        seed: 22,
      ),
      filled = IceControl(
        RRect.fromLTRBR(16, 608, 206, 656, const Radius.circular(24)),
        style: IceSlabStyle.filled,
        seed: 31,
      ),
      outlined = IceControl(
        RRect.fromLTRBR(216, 608, 374, 656, const Radius.circular(24)),
        style: IceSlabStyle.outlined,
        seed: 32,
      ),
      quiet = IceControl(
        RRect.fromLTRBR(16, 680, 160, 716, const Radius.circular(18)),
        style: IceSlabStyle.quiet,
        seed: 33,
      ),
      coin = IceControl(
        RRect.fromLTRBR(306, 674, 350, 718, const Radius.circular(22)),
        style: IceSlabStyle.coin,
        seed: 34,
      ),
      bead = IceControl(
        RRect.fromLTRBR(254, 678, 290, 714, const Radius.circular(18)),
        style: IceSlabStyle.bead,
        seed: 35,
      ),
      bar = IceControl(
        RRect.fromLTRBR(16, 752, 374, 812, const Radius.circular(30)),
        style: IceSlabStyle.bar,
        seed: 41,
      ),
      gem = IceLogGem(center: const Offset(195, 772), radius: 30);

  final IceTones t;
  final IceBackdrop backdrop;
  final IceVeil veil;
  final IceDialRim rim;
  final IceControl card1, card2, filled, outlined, quiet, coin, bead, bar;
  final IceLogGem gem;

  String get name => t.dark ? 'dark' : 'light';
  DialPalette get p => t.palette;

  void today(
    Canvas c, {
    double seconds = 0,
    double frost = 1,
    bool withBackdrop = true,
    IceControl? pressed,
  }) {
    if (withBackdrop) backdrop.paint(c, t, seconds);
    _text(
      c,
      'WEDNESDAY 9 DECEMBER',
      const Offset(24, 58),
      DialFonts.text,
      12,
      FontWeight.w700,
      p.muted,
      spacing: 1.6,
    );
    _text(
      c,
      'Today',
      const Offset(24, 76),
      DialFonts.display,
      34,
      FontWeight.w800,
      p.text,
    );

    rim.paint(
      c,
      t,
      frost: frost,
      shimmer: iceShimmerPhase(seconds, 7, period: 9, sweep: 1.6),
    );
    _text(
      c,
      '6',
      const Offset(195, 222),
      DialFonts.display,
      64,
      FontWeight.w800,
      p.text,
      center: true,
    );
    _text(
      c,
      'logged today',
      const Offset(195, 300),
      DialFonts.text,
      14,
      FontWeight.w500,
      p.muted,
      center: true,
    );

    for (final IceControl k in <IceControl>[card1, card2]) {
      k.paint(c, t, frost: frost, seconds: seconds, pressed: k == pressed);
    }
    _bead(c, const Offset(40, 440), 0);
    _text(
      c,
      'Coffee',
      const Offset(56, 431),
      DialFonts.text,
      16,
      FontWeight.w600,
      p.text,
    );
    _text(
      c,
      '3 drinks',
      const Offset(350, 431),
      DialFonts.mono,
      15,
      FontWeight.w500,
      p.dataInk[0],
      right: true,
    );
    _bead(c, const Offset(40, 472), 4);
    _text(
      c,
      'Doomscrolling',
      const Offset(56, 463),
      DialFonts.text,
      16,
      FontWeight.w600,
      p.text,
    );
    _text(
      c,
      '45 min',
      const Offset(350, 463),
      DialFonts.mono,
      15,
      FontWeight.w500,
      p.dataInk[4],
      right: true,
    );
    _text(
      c,
      'UPPER BODY',
      const Offset(36, 528),
      DialFonts.text,
      11,
      FontWeight.w700,
      p.muted,
      spacing: 1.4,
    );
    _text(
      c,
      'Push and pull, 40 min',
      const Offset(36, 546),
      DialFonts.display,
      19,
      FontWeight.w700,
      p.text,
    );

    filled.paint(
      c,
      t,
      frost: frost,
      seconds: seconds,
      pressed: filled == pressed,
    );
    _text(
      c,
      'Start session',
      const Offset(111, 621),
      DialFonts.text,
      16,
      FontWeight.w700,
      p.onAccent,
      center: true,
    );
    outlined.paint(
      c,
      t,
      frost: frost,
      seconds: seconds,
      pressed: outlined == pressed,
    );
    _text(
      c,
      'Move',
      const Offset(295, 621),
      DialFonts.text,
      16,
      FontWeight.w700,
      p.text,
      center: true,
    );
    quiet.paint(c, t, frost: frost, pressed: quiet == pressed);
    _text(
      c,
      'See all trends',
      const Offset(88, 688),
      DialFonts.text,
      15,
      FontWeight.w600,
      p.accent,
      center: true,
    );
    bead.paint(c, t, frost: frost, pressed: bead == pressed);
    _gear(c, const Offset(272, 696));
    coin.paint(c, t, frost: frost, seconds: seconds, pressed: coin == pressed);
    _plus(c, const Offset(328, 696), 7, p.text, 2);

    bar.paint(c, t, frost: frost, seconds: seconds);
    for (final (double x, String label, bool on) in <(double, String, bool)>[
      (56, 'Today', true),
      (124, 'Training', false),
      (266, 'Food', false),
      (334, 'Coach', false),
    ]) {
      _dot(c, Offset(x, 772), on);
      _text(
        c,
        label,
        Offset(x, 784),
        DialFonts.text,
        11,
        on ? FontWeight.w700 : FontWeight.w500,
        on ? p.text : p.muted,
        center: true,
      );
    }
    gem.paint(c, t, frost: frost, seconds: seconds);
    _plus(c, const Offset(195, 772), 10, p.onAccent, 3);

    veil.paint(c, t);
  }

  void _bead(Canvas c, Offset at, int habit) {
    c.drawCircle(at, 6, Paint()..color = p.data[habit]);
    c.drawCircle(
      at,
      6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = p.dataRim[habit],
    );
  }

  void _dot(Canvas c, Offset at, bool on) {
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = on ? p.text : p.muted;
    c.drawCircle(at - const Offset(0, 6), 7, s);
    if (on) c.drawCircle(at - const Offset(0, 6), 3, Paint()..color = p.text);
  }

  void _gear(Canvas c, Offset at) {
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = p.text;
    c.drawCircle(at, 5, s);
    for (int i = 0; i < 6; i++) {
      final double a = i * math.pi / 3;
      c.drawLine(
        at + Offset(math.cos(a), math.sin(a)) * 6.5,
        at + Offset(math.cos(a), math.sin(a)) * 9,
        s,
      );
    }
  }

  void _plus(Canvas c, Offset at, double r, Color color, double w) {
    final Paint s = Paint()
      ..color = color
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    c.drawLine(at - Offset(r, 0), at + Offset(r, 0), s);
    c.drawLine(at - Offset(0, r), at + Offset(0, r), s);
  }
}

void _text(
  Canvas c,
  String s,
  Offset at,
  String family,
  double size,
  FontWeight weight,
  Color color, {
  bool center = false,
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
  final double dx = center ? -tp.width / 2 : (right ? -tp.width : 0);
  tp.paint(c, at + Offset(dx, 0));
  tp.dispose();
}
