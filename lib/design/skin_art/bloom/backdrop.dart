import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';

// Behind every Bloom screen: cream paper in dappled light. A canopy no one
// sees casts soft leaf shadows that drift and sway, with warm sun between
// them; now and then a butterfly crosses. The paper's mottling and fibres
// and the canopy's shadow are images made once per size (the shadow blurred
// once); a frame draws three images, moves two of them, and draws seven
// gradient circles for the sun.
class BloomBackdrop {
  BloomBackdrop({this.seed = 7, this.ink = BloomInks.garden});

  final int seed;
  final BloomInks ink;

  Size? _size;
  Image? _canopy;
  Image? _mottle;
  Image? _fibres;
  Paint? _fibrePaint;
  final List<_Sun> _suns = <_Sun>[];

  // Soft layers are made at a quarter of the screen's resolution; the fibres
  // as one small tile, repeated.
  static const double _softScale = 0.25;
  static const double _tile = 192;

  // Makes the backdrop's images for [size] off the frame path, at the
  // screen's [pixelRatio]. Optional: [paint] makes them itself, synchronously,
  // when it has to.
  Future<void> prepare(Size size, Color ground, {double pixelRatio = 1}) async {
    if (_size == size && _canopy != null) return;
    Future<Image> bake(Picture p, int w, int h) async {
      final Image img = await p.toImage(w, h);
      p.dispose();
      return img;
    }

    final (int sw, int sh) = _softPixels(size);
    final int tile = (_tile * pixelRatio).ceil();
    _adopt(
      size,
      pixelRatio,
      await bake(_canopyPicture(size), sw, sh),
      await bake(_mottlePicture(size), sw, sh),
      await bake(_fibrePicture(pixelRatio), tile, tile),
    );
  }

  (int, int) _softPixels(Size size) =>
      ((size.width * _softScale).ceil(), (size.height * _softScale).ceil());

  void _ensure(Size size) {
    if (_size == size) return;
    Image bake(Picture p, int w, int h) {
      final Image img = p.toImageSync(w, h);
      p.dispose();
      return img;
    }

    final (int sw, int sh) = _softPixels(size);
    final int tile = _tile.ceil();
    _adopt(
      size,
      1,
      bake(_canopyPicture(size), sw, sh),
      bake(_mottlePicture(size), sw, sh),
      bake(_fibrePicture(1), tile, tile),
    );
  }

  void _adopt(
    Size size,
    double pixelRatio,
    Image canopy,
    Image mottle,
    Image fibres,
  ) {
    dispose();
    _size = size;
    _canopy = canopy;
    _mottle = mottle;
    _fibres = fibres;
    final Float64List m = Float64List(16)
      ..[0] = 1 / pixelRatio
      ..[5] = 1 / pixelRatio
      ..[10] = 1
      ..[15] = 1;
    _fibrePaint = Paint()
      ..shader = ImageShader(fibres, TileMode.repeated, TileMode.repeated, m);
    _suns.clear();
    for (int i = 0; i < 7; i++) {
      final double r = bloomRange(seed, 40 + i, 0.22, 0.38) * size.shortestSide;
      _suns.add(
        _Sun(
          Offset(
            bloomRange(seed, 50 + i, 0.05, 0.95) * size.width,
            bloomRange(seed, 60 + i, 0.04, 0.96) * size.height,
          ),
          r,
          bloomRange(seed, 70 + i, 0, 6.28),
          bloomRange(seed, 80 + i, 0.25, 0.55),
          Paint()
            ..shader = Gradient.radial(
              Offset.zero,
              1,
              <Color>[
                ink.sun,
                ink.sun.withValues(alpha: 0.5),
                ink.sun.withValues(alpha: 0),
              ],
              <double>[0, 0.45, 1],
            ),
        ),
      );
    }
  }

  // The backdrop at [seconds]. Pass a fixed time under reduce motion: it
  // then draws the same still every frame.
  void paint(Canvas canvas, Size size, double seconds, Color ground) {
    _ensure(size);
    final Rect all = Offset.zero & size;
    canvas.drawRect(all, _ground..color = ground);
    final Image mottle = _mottle!;
    canvas
      ..drawImageRect(
        mottle,
        Rect.fromLTWH(0, 0, mottle.width.toDouble(), mottle.height.toDouble()),
        all,
        _soft..color = const Color(0xFF000000),
      )
      ..drawRect(all, _fibrePaint!);
    final double t = seconds;
    // Sun first, so the shadows fall across it.
    for (final _Sun s in _suns) {
      final double breathe = 1 + 0.12 * math.sin(t * s.rate + s.phase);
      final Offset at =
          s.at +
          Offset(
            18 * math.sin(t * 0.13 + s.phase),
            12 * math.sin(t * 0.11 + s.phase * 1.7),
          );
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(s.radius * breathe * 1.25, s.radius * breathe);
      canvas.drawCircle(Offset.zero, 1, s.paint);
      canvas.restore();
    }
    final Image canopy = _canopy!;
    final Rect src = Rect.fromLTWH(
      0,
      0,
      canopy.width.toDouble(),
      canopy.height.toDouble(),
    );
    final Paint p = _soft;
    // Two layers of the same canopy, moving at different speeds, read as
    // leaves at different heights stirring in a breeze.
    for (int layer = 0; layer < 2; layer++) {
      final double sp = layer == 0 ? 1 : 1.6;
      final double dx =
          16 * math.sin(t * 0.23 * sp + layer * 2) +
          6 * math.sin(t * 0.61 * sp + 1);
      final double dy = 9 * math.sin(t * 0.19 * sp + layer);
      final double turn = 0.025 * math.sin(t * 0.29 * sp + layer * 3);
      canvas
        ..save()
        ..translate(size.width / 2 + dx, size.height / 2 + dy)
        ..rotate(turn + (layer == 0 ? 0 : math.pi))
        ..scale(layer == 0 ? 1.12 : 1.22);
      // Held light enough that every text pair on the ground still passes
      // where both layers and the mottling overlap (darkest #E6E2D2).
      p.color = Color.fromRGBO(0, 0, 0, layer == 0 ? 0.036 : 0.021);
      canvas.drawImageRect(
        canopy,
        src,
        Rect.fromCenter(
          center: Offset.zero,
          width: size.width,
          height: size.height,
        ),
        p,
      );
      canvas.restore();
    }
  }

  // The paper's uneven take of the light: large soft blotches.
  Picture _mottlePicture(Size size) {
    final PictureRecorder r = PictureRecorder();
    final Canvas c = Canvas(r)..scale(_softScale);
    for (int i = 0; i < 9; i++) {
      final Offset at = Offset(
        bloomRand(seed, 900 + i) * size.width,
        bloomRand(seed, 910 + i) * size.height,
      );
      final double rad =
          bloomRange(seed, 920 + i, 0.25, 0.5) * size.longestSide;
      final Color tone = i.isEven ? ink.paperFibre : ink.sun;
      c.drawCircle(
        at,
        rad,
        Paint()
          ..shader = Gradient.radial(at, rad, <Color>[
            tone.withValues(alpha: 0.03),
            tone.withValues(alpha: 0),
          ]),
      );
    }
    return r.endRecording();
  }

  // One tile of paper fibres, kept clear of its edges so the repeat has no
  // seam.
  Picture _fibrePicture(double pixelRatio) {
    final PictureRecorder r = PictureRecorder();
    final Canvas c = Canvas(r)..scale(pixelRatio);
    final Paint f = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.6;
    final int count = (_tile * _tile / 260).round();
    final Path fibres = Path();
    final Path light = Path();
    for (int i = 0; i < count; i++) {
      final double x = bloomRange(seed, 2000 + i, 6, _tile - 6);
      final double y = bloomRange(seed, 3000 + i, 6, _tile - 6);
      final double a = bloomRange(seed, 4000 + i, 0, math.pi);
      final double l = bloomRange(seed, 5000 + i, 1.5, 5);
      (i % 3 == 0 ? light : fibres)
        ..moveTo(x, y)
        ..quadraticBezierTo(
          x + math.cos(a) * l * 0.5 + math.sin(a) * 0.8,
          y + math.sin(a) * l * 0.5 - math.cos(a) * 0.8,
          x + math.cos(a) * l,
          y + math.sin(a) * l,
        );
    }
    c.drawPath(fibres, f..color = ink.paperFibre.withValues(alpha: 0.09));
    c.drawPath(light, f..color = const Color(0x66FFFFFF));
    return r.endRecording();
  }

  Picture _canopyPicture(Size size) {
    const double s = _softScale;
    final PictureRecorder r = PictureRecorder();
    final Canvas c = Canvas(r)..scale(s);
    // The blur is in the leaf's own units, which are scaled to its length.
    final Paint leaf = Paint()..color = ink.shadow;
    // Leaves in clusters, as a branch holds them, leaving gaps for the sun.
    for (int cl = 0; cl < 9; cl++) {
      final Offset hub = Offset(
        bloomRand(seed, 100 + cl) * size.width,
        bloomRand(seed, 110 + cl) * size.height,
      );
      final double reach = bloomRange(seed, 120 + cl, 60, 120);
      for (int i = 0; i < 9; i++) {
        final double a = bloomRange(seed, 200 + cl * 20 + i, 0, 6.28);
        final double d = bloomRange(seed, 400 + cl * 20 + i, 0.2, 1) * reach;
        final double len = bloomRange(seed, 600 + cl * 20 + i, 34, 70);
        c
          ..save()
          ..translate(hub.dx + math.cos(a) * d, hub.dy + math.sin(a) * d)
          ..rotate(a + bloomRange(seed, 800 + cl * 20 + i, -0.6, 0.6))
          ..scale(len, len);
        leaf.maskFilter = MaskFilter.blur(BlurStyle.normal, 7 / len);
        c.drawPath(BloomShapes.leafCentred, leaf);
        c.restore();
      }
    }
    return r.endRecording();
  }

  void dispose() {
    _canopy?.dispose();
    _mottle?.dispose();
    _fibres?.dispose();
    _canopy = _mottle = _fibres = null;
    _fibrePaint = null;
    _size = null;
  }

  final Paint _ground = Paint();
  final Paint _soft = Paint()..filterQuality = FilterQuality.low;
}

class _Sun {
  _Sun(this.at, this.radius, this.phase, this.rate, this.paint);
  final Offset at;
  final double radius;
  final double phase;
  final double rate;
  final Paint paint;
}

// A butterfly's place and wingbeat at one moment of a crossing.
class ButterflyPose {
  const ButterflyPose({
    required this.at,
    required this.heading,
    required this.open,
    required this.size,
    required this.fade,
  });

  final Offset at;
  // Radians: the way it flies.
  final double heading;
  // 1 wings flat open, 0 closed up over its back.
  final double open;
  final double size;
  final double fade;
}

abstract final class BloomButterfly {
  // One crossing in each [slot] at most, at a time within it the seed picks:
  // soon after the garden first shows, then in most later slots.
  static const double slot = 40;
  static const double crossing = 7;

  // When the crossing in [seconds]' slot starts, or null if it has none.
  static double? startIn(double seconds, int seed) {
    final int n = (seconds / slot).floor();
    if (n > 0 && bloomRand(seed, 9000 + n) > 0.7) return null;
    return n * slot +
        (n == 0 ? 3 : bloomRange(seed, 9100 + n, 3, slot - crossing - 3));
  }

  // The butterfly at [seconds], or null when none is crossing. [start]
  // forces a crossing beginning then (a render, a preview).
  static ButterflyPose? at(
    double seconds,
    Size size,
    int seed, {
    double? start,
  }) {
    final double? s = start ?? startIn(seconds, seed);
    if (s == null) return null;
    final double u = (seconds - s) / crossing;
    if (u < 0 || u > 1) return null;
    final int n = (s / slot).floor();
    final bool ltr = bloomRand(seed, 9200 + n) < 0.5;
    final double y0 = bloomRange(seed, 9300 + n, 0.12, 0.5) * size.height;
    final double y1 = y0 + bloomRange(seed, 9400 + n, -0.15, 0.2) * size.height;
    final double margin = 40;
    Offset pos(double v) {
      final double x = -margin + (size.width + 2 * margin) * v;
      final double y =
          y0 +
          (y1 - y0) * v +
          size.height * 0.07 * math.sin(v * math.pi * 2.2) +
          9 * math.sin(v * crossing * 2 * math.pi * 1.3);
      return Offset(ltr ? x : size.width - x, y);
    }

    final Offset p = pos(u);
    final Offset q = pos(math.min(1, u + 0.01));
    final double heading = math.atan2(q.dy - p.dy, q.dx - p.dx);
    final double secs = u * crossing;
    // Bursts of beats, then a glide with wings held open.
    final double beat = (0.5 + 0.5 * math.sin(secs * 0.9 * 2 * math.pi)) > 0.3
        ? 1.0
        : 0.0;
    final double flap = 0.5 + 0.5 * math.cos(secs * 2 * math.pi * 6.5);
    return ButterflyPose(
      at: p,
      heading: heading,
      open: beat > 0 ? 0.15 + 0.85 * flap : 0.92,
      size: 19,
      fade: smooth(u / 0.06) * smooth((1 - u) / 0.06),
    );
  }

  static void paint(Canvas canvas, ButterflyPose b, BloomInks ink) {
    if (b.fade <= 0) return;
    // Its shadow on the paper, then the butterfly.
    _wings(canvas, b, ink, shadow: true);
    _wings(canvas, b, ink, shadow: false);
  }

  static final Path _fore = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.10, -0.55, 0.55, -1.05, 0.95, -0.92)
    ..cubicTo(1.12, -0.70, 0.92, -0.22, 0.10, 0.02)
    ..close();
  static final Path _hind = Path()
    ..moveTo(0, 0.02)
    ..cubicTo(0.55, 0.05, 0.80, 0.45, 0.62, 0.72)
    ..cubicTo(0.45, 0.92, 0.12, 0.62, 0, 0.12)
    ..close();

  static void _wings(
    Canvas canvas,
    ButterflyPose b,
    BloomInks ink, {
    required bool shadow,
  }) {
    final Offset at = shadow ? b.at + Offset(b.size * 1.1, b.size * 2.2) : b.at;
    final double a = shadow ? 0.10 * b.fade : b.fade;
    final Paint f = BloomPaints.fill..style = PaintingStyle.fill;
    final double w = math.max(0.08, b.open);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      // Body along +x: the heading; wings fold toward the body's axis.
      ..rotate(b.heading + math.pi / 2)
      ..scale(b.size, b.size);
    for (final int side in <int>[-1, 1]) {
      canvas
        ..save()
        ..scale(side * w, 1);
      if (shadow) {
        f.color = ink.shadow.withValues(alpha: a);
        canvas
          ..drawPath(_fore, f)
          ..drawPath(_hind, f);
      } else {
        f.color = ink.blush.withValues(alpha: a);
        canvas.drawPath(_fore, f);
        f.color = ink.apricot.withValues(alpha: a);
        canvas.drawPath(_hind, f);
        f.color = ink.rose.withValues(alpha: 0.75 * a);
        canvas
          ..drawCircle(const Offset(0.62, -0.62), 0.13, f)
          ..drawCircle(const Offset(0.38, 0.42), 0.09, f);
        final Paint s = BloomPaints.stroke
          ..strokeWidth = 0.07
          ..color = ink.roseDeep.withValues(alpha: 0.8 * a);
        canvas
          ..drawPath(_fore, s)
          ..drawPath(_hind, s);
      }
      canvas.restore();
    }
    if (!shadow) {
      f.color = ink.shadow.withValues(alpha: a);
      canvas.drawOval(Rect.fromLTRB(-0.07, -0.55, 0.07, 0.6), f);
      final Paint s = BloomPaints.stroke
        ..strokeWidth = 0.05
        ..color = ink.shadow.withValues(alpha: a);
      canvas
        ..drawLine(const Offset(0, -0.5), const Offset(-0.22, -0.95), s)
        ..drawLine(const Offset(0, -0.5), const Offset(0.22, -0.95), s);
    }
    canvas.restore();
  }
}
