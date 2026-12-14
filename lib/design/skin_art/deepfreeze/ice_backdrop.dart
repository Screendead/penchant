import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart' show EdgeInsets;

import 'frost.dart';
import 'ice_kit.dart';

// Behind everything: the cold ground, diamond dust drifting in three layers
// of depth that glints now and then, and by night a faint aurora. Every
// moving part is written into preallocated lists and drawn with one call per
// layer; the shaders are built once per size.
class IceBackdrop {
  IceBackdrop(this.size, {this.seed = 11, double density = 1})
    : _dust = _makeDust(size, seed, density) {
    final int n = _dust.length ~/ _stride;
    _far = Float32List(n * 2);
    _mid = Float32List(n * 2);
    _near = Float32List(n * 12);
    _stars = IceStarField(math.max(8, n ~/ 3));
    _cols = (size.width / 6).ceil() + 2;
    _mesh = Float32List(_cols * 8);
    _meshColors = Int32List(_cols * 4);
    _meshIndices = Uint16List((_cols - 1) * 18);
    int k = 0;
    for (int i = 0; i < _cols - 1; i++) {
      for (int r = 0; r < 3; r++) {
        final int a = i * 4 + r, b = a + 1, c = a + 4, d = a + 5;
        _meshIndices[k++] = a;
        _meshIndices[k++] = c;
        _meshIndices[k++] = b;
        _meshIndices[k++] = b;
        _meshIndices[k++] = c;
        _meshIndices[k++] = d;
      }
    }
  }

  final Size size;
  final int seed;

  // x, y (0..1), drift x, drift y (pt/s), sway phase, glint phase, glint
  // rate, layer (0 far, 1 mid, 2 near).
  static const int _stride = 8;
  final Float32List _dust;
  late final Float32List _far, _mid, _near, _mesh;
  late final IceStarField _stars;
  late final Int32List _meshColors;
  late final Uint16List _meshIndices;
  late final int _cols;
  final Map<bool, Shader> _ground = <bool, Shader>{};

  static Float32List _makeDust(Size s, int seed, double density) {
    final IceRng r = IceRng(seed);
    final double area = s.width * s.height;
    final int n = (area / 1500 * density).round().clamp(40, 900);
    final Float32List d = Float32List(n * _stride);
    for (int i = 0; i < n; i++) {
      final double u = r.next();
      final int layer = u < 0.6 ? 0 : (u < 0.88 ? 1 : 2);
      final double depth = 0.35 + layer * 0.45;
      final int o = i * _stride;
      d[o] = r.next();
      d[o + 1] = r.next();
      d[o + 2] = (4 + r.next() * 6) * depth * (r.chance(0.7) ? 1 : -1);
      d[o + 3] = (2 + r.next() * 5) * depth;
      d[o + 4] = r.range(0, 6.28);
      d[o + 5] = r.range(0, 6.28);
      d[o + 6] = r.range(0.25, 0.9);
      d[o + 7] = layer.toDouble();
    }
    return d;
  }

  // [parallax] moves the near layer furthest (a scroll offset or a tilt).
  void paint(
    Canvas canvas,
    IceTones t,
    double seconds, {
    Offset parallax = Offset.zero,
  }) {
    paintGround(canvas, t);
    paintMoving(canvas, t, seconds, parallax: parallax);
  }

  // The cold ground alone: it never moves.
  void paintGround(Canvas canvas, IceTones t) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = _ground[t.dark] ??= Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          <Color>[t.groundTop, t.groundBottom],
        ),
    );
  }

  // The aurora and the dust, over the ground.
  void paintMoving(
    Canvas canvas,
    IceTones t,
    double seconds, {
    Offset parallax = Offset.zero,
  }) {
    if (t.aurora.isNotEmpty) _paintAurora(canvas, t, seconds);
    _paintDust(canvas, t, seconds, parallax);
  }

  void _paintDust(Canvas canvas, IceTones t, double s, Offset parallax) {
    final double w = size.width, h = size.height;
    final int n = _dust.length ~/ _stride;
    const double off = -1e4;
    int fi = 0, mi = 0, ni = 0;
    _stars.begin();
    for (int i = 0; i < n; i++) {
      final int o = i * _stride;
      final int layer = _dust[o + 7].toInt();
      final double depth = 0.35 + layer * 0.45;
      double x =
          _dust[o] * w +
          _dust[o + 2] * s +
          math.sin(s * 0.4 + _dust[o + 4]) * 6 * depth +
          parallax.dx * depth;
      double y = _dust[o + 1] * h + _dust[o + 3] * s + parallax.dy * depth;
      x = x % (w + 20) - 10;
      y = y % (h + 20) - 10;
      // A glint is a sharp flash a few times a minute.
      final double g = math
          .pow(math.max(0, math.sin(s * _dust[o + 6] + _dust[o + 5])), 60)
          .toDouble();
      if (layer == 0) {
        _far[fi++] = x;
        _far[fi++] = y;
      } else if (layer == 1) {
        _mid[mi++] = x;
        _mid[mi++] = y;
      } else {
        // A tiny six-armed plate, turning slowly.
        final double a = s * 0.3 + _dust[o + 4];
        const double r = 2.2;
        for (int k = 0; k < 3; k++) {
          final double b = a + k * math.pi / 3;
          final double dx = math.cos(b) * r, dy = math.sin(b) * r;
          _near[ni++] = x - dx;
          _near[ni++] = y - dy;
          _near[ni++] = x + dx;
          _near[ni++] = y + dy;
        }
      }
      if (layer > 0 && g > 0.15) {
        _stars.add(x, y, (layer == 2 ? 7 : 4.5) * g);
      }
    }
    // Unused slots are parked off screen, so the lists never reallocate.
    for (int i = fi; i < _far.length; i++) {
      _far[i] = off;
    }
    for (int i = mi; i < _mid.length; i++) {
      _mid[i] = off;
    }
    for (int i = ni; i < _near.length; i++) {
      _near[i] = off;
    }
    final Paint p = Paint()
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final Color dot = t.dark ? t.dust : t.dustShade;
    p
      ..strokeWidth = 1.1
      ..color = iceAlpha(dot, t.dark ? 0.28 : 0.4);
    canvas.drawRawPoints(PointMode.points, _far, p);
    p
      ..strokeWidth = 1.8
      ..color = iceAlpha(dot, t.dark ? 0.5 : 0.55);
    canvas.drawRawPoints(PointMode.points, _mid, p);
    p
      ..strokeWidth = 0.9
      ..color = iceAlpha(dot, t.dark ? 0.75 : 0.7);
    canvas.drawRawPoints(PointMode.lines, _near, p);
    p
      ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver
      ..color = t.dark ? iceAlpha(t.glint, 0.95) : iceAlpha(t.dustShade, 1.4);
    _stars.draw(canvas, p);
  }

  // Two curtains along wandering baselines in the upper third. Each is a
  // mesh of columns, four rows deep: transparent just under the baseline,
  // brightest on it, then fading up the rays. Folds come from the brightness
  // and height of each column; one drawVertices per curtain.
  void _paintAurora(Canvas canvas, IceTones t, double s) {
    final double w = size.width;
    final double base = size.height * 0.19;
    final List<Color> c = t.aurora;
    final int cols = _cols;
    final Paint p = Paint()..blendMode = BlendMode.plus;
    for (int band = 0; band < 2; band++) {
      final double y0 = band == 0 ? base : base + 64;
      final double sp = band == 0 ? 1 : -0.8;
      final Color lo = band == 0 ? c[0] : c[1];
      final Color hi = band == 0 ? c[1] : c[2];
      final double strength = band == 0 ? 0.34 : 0.22;
      final Color mid = Color.lerp(lo, hi, 0.35)!;
      for (int i = 0; i < cols; i++) {
        final double x = -8 + i * (w + 16) / (cols - 1);
        final double yb =
            y0 +
            20 * math.sin(x * 0.010 + s * 0.11 * sp + band * 2) +
            8 * math.sin(x * 0.027 - s * 0.17 + band);
        final double hgt =
            (band == 0 ? 130 : 90) *
            (0.6 +
                0.25 * math.sin(x * 0.021 + s * 0.23 * sp) +
                0.15 * math.sin(x * 0.067 - s * 0.41));
        // Folds: bright rays drifting along the curtain.
        final double fold = iceClamp01(
          0.45 +
              0.3 * math.sin(x * 0.083 + s * 0.6 * sp) +
              0.25 * math.sin(x * 0.19 - s * 0.9 + band) +
              0.15 * math.sin(x * 0.41 + s * 0.3),
        );
        // Fade the curtain's ends in from the screen's sides.
        final double side = math.min(1, math.min(x + 8, w + 8 - x) / 70);
        final double a = strength * fold * (0.3 + 0.7 * side);
        final int o = i * 8;
        _mesh[o] = x;
        _mesh[o + 1] = yb + 10;
        _mesh[o + 2] = x;
        _mesh[o + 3] = yb;
        _mesh[o + 4] = x;
        _mesh[o + 5] = yb - hgt * 0.28;
        _mesh[o + 6] = x;
        _mesh[o + 7] = yb - hgt;
        final int q = i * 4;
        _meshColors[q] = _argb(lo, 0);
        _meshColors[q + 1] = _argb(lo, a);
        _meshColors[q + 2] = _argb(mid, a * 0.62);
        _meshColors[q + 3] = _argb(hi, 0);
      }
      final Vertices v = Vertices.raw(
        VertexMode.triangles,
        _mesh,
        colors: _meshColors,
        indices: _meshIndices,
      );
      canvas.drawVertices(v, BlendMode.dst, p);
      v.dispose();
    }
  }

  static int _argb(Color c, double a) =>
      ((iceClamp01(a) * 255).round() << 24) |
      ((c.r * 255).round() << 16) |
      ((c.g * 255).round() << 8) |
      (c.b * 255).round();
}

// The breath of frost at the screen's edges, kept to where nothing sits: the
// status bar's strip, the home indicator's, and a few points down each side.
// A pale gradient in from every side, frost grown along those strips from
// the corners, and grain. Static; one Picture per size, inset and brightness.
class IceVeil {
  IceVeil(this.size, {this.padding = EdgeInsets.zero, this.seed = 5})
    : _clear = Rect.fromLTRB(
        _side,
        math.max(padding.top, _side + 2),
        size.width - _side,
        size.height - math.max(padding.bottom, _side + 2),
      ) {
    final Rect all = Offset.zero & size;
    final Rect clear = _clear;
    // The status bar's clock and icons sit in the top strip: frost stays
    // out of it entirely.
    final double bar = padding.top;
    bool inside(double x, double y) =>
        y >= bar && all.contains(Offset(x, y)) && !clear.contains(Offset(x, y));
    final IceRng r = IceRng(seed ^ 0x7E);
    final List<({Offset at, double angle, double length})> o =
        <({Offset at, double angle, double length})>[];
    // Along the top and bottom strips from each corner, and down the sides.
    final double along = math.min(size.width * 0.42, 170);
    for (final (Offset c, double dx, double dy) in <(Offset, double, double)>[
      (const Offset(1, 1), 1, 1),
      (Offset(size.width - 1, 1), -1, 1),
      (Offset(size.width - 1, size.height - 1), -1, -1),
      (Offset(1, size.height - 1), 1, -1),
    ]) {
      final double strip = dy > 0 ? clear.top : size.height - clear.bottom;
      final bool underBar = dy > 0 && bar > 0;
      for (int k = 0; k < (underBar ? 0 : 3); k++) {
        final double tilt = math.atan2(strip * r.range(0.25, 0.6), along);
        o.add((
          at: c + Offset(0, dy * r.range(0, strip * 0.5)),
          angle: math.atan2(dy * math.sin(tilt), dx * math.cos(tilt)),
          length: along * r.range(0.45, 1),
        ));
      }
      o.add((
        at: underBar ? Offset(c.dx, bar + 1) : c,
        angle: math.atan2(dy * 0.97, dx * 0.24),
        length: math.min(size.height * 0.25, 160) * r.range(0.6, 1),
      ));
    }
    final int sides = (size.height / 90).round();
    for (int k = 0; k < sides; k++) {
      final bool left = k.isEven;
      o.add((
        at: Offset(left ? 0.5 : size.width - 0.5, size.height * r.next()),
        angle: (left ? 0 : math.pi) + r.signed() * 1.2,
        length: r.range(10, 26),
      ));
    }
    _frost = FrostGeometry.ferns(
      o,
      seed: seed,
      width: 1.1,
      curl: 0.4,
      inside: inside,
      maxSegments: 5000,
    );
    _grain = FrostGrain(all, seed: seed, density: 0.5);
  }

  static const double _side = 7;

  final Size size;
  final EdgeInsets padding;
  final int seed;
  // The part of the window where content sits: no frost here.
  final Rect _clear;
  late final FrostGeometry _frost;
  late final FrostGrain _grain;
  final Map<bool, Picture> _cache = <bool, Picture>{};

  void paint(Canvas canvas, IceTones t) {
    canvas.drawPicture(
      _cache[t.dark] ??= () {
        final PictureRecorder rec = PictureRecorder();
        _paint(Canvas(rec), t);
        return rec.endRecording();
      }(),
    );
  }

  void dispose() {
    for (final Picture p in _cache.values) {
      p.dispose();
    }
    _cache.clear();
  }

  void _paint(Canvas canvas, IceTones t) {
    final double w = size.width, h = size.height;
    final Rect c = _clear;
    final Color v = t.veil;
    final double a = t.dark ? 0.16 : 0.55;
    final Paint p = Paint();
    void strip(Rect r, Offset from, Offset to) {
      if (r.isEmpty) return;
      p.shader = Gradient.linear(from, to, <Color>[
        iceAlpha(v, a),
        iceAlpha(v, 0),
      ]);
      canvas.drawRect(r, p);
    }

    // Under the status bar only a breath, so its glyphs stay crisp.
    final double top = padding.top > 0 ? (t.dark ? 0.5 : 0.35) : 1;
    p.shader = Gradient.linear(Offset.zero, Offset(0, c.top), <Color>[
      iceAlpha(v, a * top),
      iceAlpha(v, 0),
    ]);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, c.top), p);
    strip(Rect.fromLTRB(0, c.bottom, w, h), Offset(0, h), Offset(0, c.bottom));
    strip(
      Rect.fromLTWH(0, 0, c.left + 6, h),
      Offset.zero,
      Offset(c.left + 6, 0),
    );
    strip(
      Rect.fromLTRB(c.right - 6, 0, w, h),
      Offset(w, 0),
      Offset(c.right - 6, 0),
    );
    p.shader = null;

    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Rect.fromLTRB(0, padding.top, w, h))
        ..addRect(c),
    );
    _grain.paint(canvas, t.dark ? t.speck : t.dustShade, opacity: 0.8);
    canvas.restore();

    _frost.paint(
      canvas,
      1,
      core: t.dark ? iceAlpha(t.frost, 0.5) : iceAlpha(t.frost, 0.95),
      shade: iceAlpha(t.frostShade, t.dark ? 0.7 : 0.6),
      shadeWidth: 2.4,
    );
  }
}
