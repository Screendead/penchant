import 'dart:math' as math;
import 'dart:ui';

import 'frost.dart';
import 'ice_crack.dart';
import 'ice_kit.dart';

// A screen-sized pane of frost: milky ice, ferns grown in from every edge and
// plumes across the middle, and grain. Recorded once per brightness; the
// transitions show parts of it through moving clips. rasterize() turns it
// into an image once, so each frame of a transition is one clipped image
// draw and can be faded without a layer.
class FrostSheet {
  FrostSheet(this.size, {this.seed = 9})
    : _edges = FrostGeometry.edges(
        Offset.zero & size,
        seed: seed,
        reach: size.shortestSide * 0.42,
        spacing: 44,
        width: 1.6,
        maxSegments: 7000,
      ),
      _plumes = FrostGeometry.ferns(
        _plumeOrigins(size, seed),
        seed: seed ^ 0x77,
        width: 1.4,
        maxSegments: 3000,
        curl: 0.8,
      ),
      _grain = FrostGrain(Offset.zero & size, seed: seed, density: 1.1);

  final Size size;
  final int seed;
  final FrostGeometry _edges;
  final FrostGeometry _plumes;
  final FrostGrain _grain;
  final Map<bool, Picture> _pictures = <bool, Picture>{};
  final Map<bool, Image> _images = <bool, Image>{};

  static List<({Offset at, double angle, double length})> _plumeOrigins(
    Size s,
    int seed,
  ) {
    final IceRng r = IceRng(seed ^ 0x3F);
    return <({Offset at, double angle, double length})>[
      for (int i = 0; i < 9; i++)
        (
          at: Offset(r.range(0.1, 0.9) * s.width, r.range(0.1, 0.9) * s.height),
          angle: r.range(0, math.pi * 2),
          length: s.shortestSide * r.range(0.3, 0.55),
        ),
    ];
  }

  Picture picture(IceTones t) => _pictures[t.dark] ??= () {
    final PictureRecorder rec = PictureRecorder();
    _paint(Canvas(rec), t);
    return rec.endRecording();
  }();

  // The sheet as an image at [pixelRatio], made once per brightness.
  Image rasterize(IceTones t, double pixelRatio) => _images[t.dark] ??= () {
    final PictureRecorder rec = PictureRecorder();
    final Canvas c = Canvas(rec);
    c.scale(pixelRatio);
    c.drawPicture(picture(t));
    final Picture pic = rec.endRecording();
    final Image img = pic.toImageSync(
      (size.width * pixelRatio).ceil(),
      (size.height * pixelRatio).ceil(),
    );
    pic.dispose();
    return img;
  }();

  // The same, off the UI thread: transitions use the picture until it lands.
  Future<void> rasterizeLater(IceTones t, double pixelRatio) async {
    if (_images.containsKey(t.dark) || _pending.contains(t.dark)) return;
    _pending.add(t.dark);
    final PictureRecorder rec = PictureRecorder();
    final Canvas c = Canvas(rec);
    c.scale(pixelRatio);
    c.drawPicture(picture(t));
    final Picture pic = rec.endRecording();
    final Image img = await pic.toImage(
      (size.width * pixelRatio).ceil(),
      (size.height * pixelRatio).ceil(),
    );
    pic.dispose();
    _pending.remove(t.dark);
    _images[t.dark] = img;
  }

  final Set<bool> _pending = <bool>{};

  Image? imageFor(IceTones t) => _images[t.dark];

  void dispose() {
    for (final Picture p in _pictures.values) {
      p.dispose();
    }
    for (final Image i in _images.values) {
      i.dispose();
    }
    _pictures.clear();
    _images.clear();
  }

  void _paint(Canvas canvas, IceTones t) {
    final Rect all = Offset.zero & size;
    final Paint p = Paint()
      ..shader = Gradient.radial(
        all.center,
        size.longestSide * 0.7,
        t.dark
            ? const <Color>[Color(0xE00C1E31), Color(0xF2183450)]
            : const <Color>[Color(0xE6EEF5FA), Color(0xF7FAFCFE)],
      );
    canvas.drawRect(all, p);
    _grain.paint(canvas, t.dark ? t.speck : t.dustShade, opacity: 0.9);
    final Color core = t.dark ? iceAlpha(t.frost, 0.75) : t.frost;
    final Color shade = t.dark
        ? iceAlpha(t.frostShade, 1)
        : iceAlpha(const Color(0xFF8FB8D2), 0.75);
    _plumes.paint(canvas, 1, core: core, shade: shade, shadeWidth: 2.4);
    _edges.paint(canvas, 1, core: core, shade: shade, shadeWidth: 2.4);
  }

  // The sheet where [clip] is, at [opacity].
  void paintWhere(Canvas canvas, IceTones t, Path clip, {double opacity = 1}) {
    if (opacity <= 0) return;
    canvas.save();
    canvas.clipPath(clip);
    final Image? img = _images[t.dark];
    if (img != null) {
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Offset.zero & size,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, iceClamp01(opacity))
          ..filterQuality = FilterQuality.low,
      );
    } else if (opacity >= 1) {
      canvas.drawPicture(picture(t));
    } else {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
      );
      canvas.drawPicture(picture(t));
      canvas.restore();
    }
    canvas.restore();
  }
}

// The growth front's bright edge.
void _paintFront(Canvas canvas, IceTones t, Path front, double strength) {
  if (strength <= 0) return;
  final Paint p = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver;
  p
    ..strokeWidth = 5
    ..color = iceAlpha(
      t.dark ? t.glow : const Color(0xFF9CC6E0),
      0.22 * strength,
    );
  canvas.drawPath(front, p);
  p
    ..strokeWidth = 1.3
    ..color = iceAlpha(t.glint, 0.85 * strength);
  canvas.drawPath(front, p);
}

double _maxRadius(Size s, Offset c) {
  double m = 0;
  for (final Offset k in <Offset>[
    Offset.zero,
    Offset(s.width, 0),
    Offset(0, s.height),
    Offset(s.width, s.height),
  ]) {
    m = math.max(m, (k - c).distance);
  }
  return m;
}

// A page change: frost closes in from the edges over the old screen (first
// half), then the new screen thaws clear from the centre out (second half).
// The engine shows the old screen while showsNew is false.
class IcePageTransition {
  IcePageTransition(this.sheet, {int seed = 13}) : _front = IceFront(seed);

  final FrostSheet sheet;
  final IceFront _front;
  final Path _clip = Path();

  static bool showsNew(double p) => p >= 0.5;

  void paint(Canvas canvas, IceTones t, double p) {
    final Size s = sheet.size;
    final Offset c = s.center(Offset.zero);
    final double max = _maxRadius(s, c) * 1.22;
    if (p <= 0 || p >= 1) return;
    final double radius;
    final double opacity;
    if (p < 0.5) {
      // From the corners on the first frame, closing steadily on the middle.
      radius = max / 1.22 * 1.02 * (1 - p / 0.5);
      opacity = 1;
    } else {
      final double q = (p - 0.5) / 0.5;
      radius = max * iceEaseOut(q) * 0.9;
      opacity = 1 - iceEaseIn(iceSpan(q, 0.35, 1));
    }
    final Path front = _front.at(c, radius, spin: p * 0.4);
    _clip
      ..reset()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & s)
      ..addPath(front, Offset.zero);
    sheet.paintWhere(canvas, t, _clip, opacity: opacity);
    if (radius > 4) _paintFront(canvas, t, front, opacity);
  }
}

// A place switch: a pane of frosted ice slides across the screen; the old
// place is seen ahead of it and the new one behind. [forward] moves it right
// to left (to a place further along the bar). split() is where the engine
// divides the two places.
class IcePlaceSwitch {
  IcePlaceSwitch(this.sheet, {this.seed = 17});

  final FrostSheet sheet;
  final int seed;
  final Path _band = Path();

  double get bandWidth => sheet.size.width * 0.46;

  // The x of the pane's middle; the old place is on the side it travels to.
  double split(double p, {bool forward = true}) {
    final double w = sheet.size.width, bw = bandWidth;
    final double e = iceEaseInOut(iceClamp01(p));
    final double x = -bw / 2 + (w + bw) * e;
    return forward ? w - x : x;
  }

  void paint(Canvas canvas, IceTones t, double p, {bool forward = true}) {
    if (p <= 0 || p >= 1) return;
    final Size s = sheet.size;
    final double cx = split(p, forward: forward);
    final double half = bandWidth / 2;
    final double h = s.height;
    // A slab of ice, its two long sides broken into crystal teeth: each
    // edge zigzags between needles that point out of the pane and notches
    // cut into it.
    const double tooth = 13;
    final int n = (h / tooth).ceil();
    double edgeX(int side, int i) {
      final double base = cx + side * half;
      final double k = iceHash(seed + side, i);
      final double out = i.isEven ? 4 + 16 * k * k : -(2 + 6 * k);
      return base + side * out;
    }

    _band.reset();
    for (int i = 0; i <= n; i++) {
      final double y = math.min(h, i * tooth);
      if (i == 0) {
        _band.moveTo(edgeX(-1, i), y);
      } else {
        _band.lineTo(edgeX(-1, i), y);
      }
    }
    for (int i = n; i >= 0; i--) {
      _band.lineTo(edgeX(1, i), math.min(h, i * tooth));
    }
    _band.close();
    final double env = math.sin(math.pi * iceClamp01(p));
    sheet.paintWhere(canvas, t, _band, opacity: math.pow(env, 0.25).toDouble());

    final Paint e = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.miter
      ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver;
    // The cut faces: a glow, then a bright line along the teeth.
    e
      ..strokeWidth = 5
      ..color = iceAlpha(t.dark ? t.glow : const Color(0xFF8CB9D6), 0.25 * env);
    canvas.drawPath(_band, e);
    e
      ..strokeWidth = 1.3
      ..color = iceAlpha(t.glint, 0.9 * env);
    canvas.drawPath(_band, e);
    // The slab's thickness: bevel lines inside each face, fading inward.
    for (final double side in <double>[-1, 1]) {
      for (int k = 0; k < 2; k++) {
        final double x = cx + side * (half - 8 - k * 9);
        e
          ..strokeWidth = k == 0 ? 1.1 : 0.8
          ..color = iceAlpha(
            k == 0 ? t.glint : t.caustic,
            (k == 0 ? 0.55 : 0.35) * env,
          );
        canvas.drawLine(Offset(x, 0), Offset(x, h), e);
      }
    }
    // Light caught inside the slab: two long diagonal streaks.
    canvas.save();
    canvas.clipPath(_band);
    for (int k = 0; k < 2; k++) {
      final double y0 = h * (0.2 + 0.45 * k) + p * 120;
      e
        ..strokeWidth = k == 0 ? 10 : 4
        ..color = iceAlpha(t.glint, (k == 0 ? 0.12 : 0.22) * env);
      canvas.drawLine(
        Offset(cx - half, y0 + half * 0.9),
        Offset(cx + half, y0 - half * 0.9),
        e,
      );
    }
    canvas.restore();
    // Glints running along the leading teeth.
    final Paint g = Paint()
      ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver
      ..color = t.dark
          ? iceAlpha(t.glint, env)
          : iceAlpha(const Color(0xFF5E9BC4), env);
    final double lead = forward ? -1 : 1;
    for (int k = 0; k < 7; k++) {
      final int i = (iceHash(seed + 7, k) * n).floor() & ~1;
      final double tw = math.sin(math.pi * iceClamp01(p * 3 - k * 0.25));
      paintIceStar(
        canvas,
        Offset(edgeX(lead.toInt(), i), math.min(h, i * tooth)),
        3 + 5 * tw,
        g,
      );
    }
  }
}

// Launch: the screen opens frosted over and clears from the centre outward.
class IceLaunch {
  IceLaunch(this.sheet, {this.centre, int seed = 19}) : _front = IceFront(seed);

  final FrostSheet sheet;
  // Where the clearing starts; null is the middle.
  final Offset? centre;
  final IceFront _front;
  final Path _clip = Path();
  static const double duration = 1.2;

  void paint(Canvas canvas, IceTones t, double p) {
    if (p >= 1) return;
    final Size s = sheet.size;
    final Offset c = centre ?? s.center(Offset.zero);
    final double max = _maxRadius(s, c) * 1.25;
    final double q = iceSpan(p, 0.06, 0.95);
    // Opens at once, then takes its time reaching the corners.
    final double radius = max * (0.35 * iceEaseOut(q) + 0.65 * iceEaseInOut(q));
    final Path front = _front.at(c, radius, spin: -p * 0.3);
    _clip
      ..reset()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & s)
      ..addPath(front, Offset.zero);
    sheet.paintWhere(canvas, t, _clip);
    if (radius > 2) _paintFront(canvas, t, front, 1 - iceSpan(p, 0.8, 1));
  }
}

// Theme switched: the whole screen freezes over from the tap, cracks from the
// same point, and falls away in shards to reveal the newly themed app (the
// engine shows the new theme once showsNew is true, under full frost).
class IceThemeSwitch {
  IceThemeSwitch(this.sheet, {required this.tap, int seed = 23})
    : _front = IceFront(seed),
      fracture = IceFracture(
        bounds: RRect.fromRectAndRadius(Offset.zero & sheet.size, Radius.zero),
        touch: tap,
        seed: seed,
        rays: 13,
        rings: 6,
        spread: 1.1,
      );

  final FrostSheet sheet;
  final Offset tap;
  final IceFront _front;
  final IceFracture fracture;
  final Path _clip = Path();

  static const double duration = 1.7;
  static const double frozen = 0.4;
  static const double shatter = 0.52;

  static bool showsNew(double p) => p >= frozen;

  void paint(Canvas canvas, IceTones t, double p) {
    if (p <= 0 || p >= 1) return;
    final Size s = sheet.size;
    if (p < frozen) {
      final double max = _maxRadius(s, tap) * 1.25;
      final double radius = max * iceEaseInOut(p / frozen);
      final Path front = _front.at(tap, radius, spin: p);
      _clip
        ..reset()
        ..addPath(front, Offset.zero);
      sheet.paintWhere(canvas, t, _clip);
      _paintFront(canvas, t, front, 1);
      return;
    }
    if (p < shatter) {
      sheet.paintWhere(canvas, t, Path()..addRect(Offset.zero & s));
      final double q = iceSpan(p, frozen, shatter - 0.02);
      fracture.paintCracks(canvas, t, q, widthScale: 1.5);
      fracture.paintImpact(canvas, t, q, size: 2.2);
      return;
    }
    final double age = (p - shatter) * duration;
    final Image? img = sheet.imageFor(t);
    for (final IceShard shard in fracture.shards) {
      shard.paint(
        canvas,
        t,
        age,
        fill: t.dark ? const Color(0xF2183450) : const Color(0xF7F2F8FC),
        life: (1 - shatter) * duration,
        scale: 2.2,
        image: img,
        imageDst: Offset.zero & s,
      );
    }
  }
}
