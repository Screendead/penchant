import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_crust.dart';
import 'lava_noise.dart';
import 'lava_palette.dart';
import 'lava_voronoi.dart';

// Page and place transitions, painted from snapshots of the two screens
// (as a SnapshotPainter receives them): [scale] is the snapshots' pixels per
// point. Each is a function of progress t, 0..1. Meshes are reused; a frame
// is two to four draws.

ui.ImageShader _shaderOf(ui.Image image) => ui.ImageShader(
  image,
  TileMode.clamp,
  TileMode.clamp,
  Float64List.fromList(<double>[
    1, 0, 0, 0, //
    0, 1, 0, 0, //
    0, 0, 1, 0, //
    0, 0, 0, 1,
  ]),
  filterQuality: FilterQuality.medium,
);

/// A grid mesh over a screen whose vertices a transition moves and tints.
class _Mesh {
  _Mesh(this.nx, this.ny)
    : pos = Float32List(nx * ny * 2),
      tex = Float32List(nx * ny * 2),
      colors = Int32List(nx * ny),
      idx = _indices(nx, ny);

  final int nx, ny;
  final Float32List pos, tex;
  final Int32List colors;
  final Uint16List idx;

  static Uint16List _indices(int nx, int ny) {
    final Uint16List out = Uint16List((nx - 1) * (ny - 1) * 6);
    int k = 0;
    for (int j = 0; j < ny - 1; j++) {
      for (int i = 0; i < nx - 1; i++) {
        final int a = j * nx + i, b = a + 1, c = a + nx, d = c + 1;
        out[k++] = a;
        out[k++] = b;
        out[k++] = c;
        out[k++] = b;
        out[k++] = d;
        out[k++] = c;
      }
    }
    return out;
  }

  ui.Vertices vertices({bool withColors = true}) => ui.Vertices.raw(
    ui.VertexMode.triangles,
    pos,
    textureCoordinates: tex,
    colors: withColors ? colors : null,
    indices: idx,
  );
}

final Paint _plain = Paint()..filterQuality = FilterQuality.medium;
final Paint _glow = Paint()
  ..filterQuality = FilterQuality.medium
  ..colorFilter = const ColorFilter.matrix(LavaHeat.glowMatrix);
final Paint _glowAdd = Paint()
  ..filterQuality = FilterQuality.medium
  ..blendMode = BlendMode.plus
  ..colorFilter = const ColorFilter.matrix(LavaHeat.glowMatrix);

int _white(double alpha) =>
    ((lavaClamp01(alpha) * 255).round() << 24) | 0x00FFFFFF;

/// The page transition's halves and the place switch.
class LavaTransitions {
  LavaTransitions({this.seed = 0});

  final int seed;
  final _Mesh _melt = _Mesh(72, 18);
  final _Mesh _cool = _Mesh(26, 44);
  final _Mesh _band = _Mesh(48, 2);
  final Path _lip = Path();
  final Path _seam = Path();
  final Path _clip = Path();

  final List<double> _drips = <double>[];
  double _dripsWidth = 0;

  // How far a column of the old screen has run at x: a broad sag, and a
  // handful of rounded drips running ahead of it.
  double _drip(double x, double w) {
    if (w != _dripsWidth) {
      _dripsWidth = w;
      _drips.clear();
      final LavaRandom r = LavaRandom(seed + 77);
      final int n = (w / 60).round().clamp(4, 12);
      for (int i = 0; i < n; i++) {
        _drips
          ..add(w * (i + r.range(0.2, 0.8)) / n)
          ..add(r.range(13, 30))
          ..add(r.range(0.3, 0.9));
      }
    }
    double d = 0.45 * lavaNoise1(x / 80, seed);
    for (int i = 0; i < _drips.length; i += 3) {
      final double u = (x - _drips[i]) / _drips[i + 1];
      if (u.abs() < 3) d += _drips[i + 2] * math.exp(-u * u);
    }
    return d;
  }

  ui.Image? _imgA, _imgB;
  ui.ImageShader? _shA, _shB;

  // One shader per snapshot, kept while the transition runs.
  ui.ImageShader _shader(ui.Image image) {
    if (identical(image, _imgA)) return _shA!;
    if (identical(image, _imgB)) return _shB!;
    _imgB = _imgA;
    _shB = _shA;
    _imgA = image;
    return _shA = _shaderOf(image);
  }

  /// The y of the old page's running top edge at x, at melt progress [t],
  /// for a page arriving above it to show only where the old one has gone.
  double meltLip(double x, double w, double h, double t) {
    final double run = math.pow(lavaClamp01(t), 1.55).toDouble();
    return 0.7 * h * (run * 1.25 + run * run * 1.2 * _drip(x, w));
  }

  // ---- The page fall: no meshes, so it draws the same on every renderer.

  final Path _edge = Path();
  final Path _molten = Path();
  final Path _net = Path();
  Size? _netSize;
  final Paint _fallPaint = Paint()..filterQuality = FilterQuality.medium;
  final Paint _fillPaint = Paint()..isAntiAlias = true;

  // How far the old page has fallen at t: slow to start, then away.
  static double _fall(double h, double t) =>
      h * 1.08 * math.pow(lavaClamp01(t), 1.7).toDouble();

  /// The y of the old page's top edge at x as it falls, at fall progress
  /// [t]: a little uneven, as a molten edge is. A page arriving above it
  /// shows only above this line.
  double fallEdge(double x, double w, double h, double t) =>
      _fall(h, t) +
      4 * lavaSmoothstep(0, 0.3, t) * (lavaNoise1(x / 34, seed) - 0.5);

  void _crackNet(Size size) {
    if (size == _netSize) return;
    _netSize = size;
    final LavaRandom r = LavaRandom(seed + 31);
    const double cell = 74;
    final List<double> sites = <double>[];
    for (double y = cell * 0.2; y < size.height; y += cell * 0.9) {
      for (double x = cell * 0.2; x < size.width; x += cell) {
        sites
          ..add(x + r.range(-0.4, 0.4) * cell)
          ..add(y + r.range(-0.4, 0.4) * cell);
      }
    }
    final LavaVoronoi v = LavaVoronoi(
      sites,
      Offset.zero & size,
      reach: cell * 3,
      jag: 1.4,
      step: 5,
      seed: seed,
    );
    _net.reset();
    for (final LavaEdge e in v.edges) {
      final List<double> p = e.points;
      _net.moveTo(p[0], p[1]);
      for (int k = 2; k < p.length; k += 2) {
        _net.lineTo(p[k], p[k + 1]);
      }
    }
  }

  /// The old page leaving: it darkens and reddens, cracks into plates of
  /// glowing seams, and falls away down the window, molten strands
  /// stretching up from its top edge.
  void paintFallOut(
    Canvas canvas,
    Size size,
    ui.Image screen,
    double t, {
    double scale = 1,
  }) {
    if (t >= 1) return;
    final double w = size.width, h = size.height;
    final Rect src =
        Offset.zero & Size(screen.width.toDouble(), screen.height.toDouble());
    if (t <= 0) {
      canvas.drawImageRect(screen, src, Offset.zero & size, _plain);
      return;
    }
    final double d = _fall(h, t);
    final double heat = lavaSmoothstep(0, 0.5, t);
    final double alpha = 1 - lavaSmoothstep(0.82, 1, t);
    final double k = 1 - 0.55 * heat;
    _fallPaint
      ..color = Color.fromRGBO(255, 255, 255, alpha)
      ..colorFilter = ColorFilter.matrix(<double>[
        k, 0, 0, 0, 34 * heat, //
        0, k * 0.86, 0, 0, 4 * heat,
        0, 0, k * 0.7, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    canvas.drawImageRect(screen, src, Rect.fromLTWH(0, d, w, h), _fallPaint);

    // Cracks open across it as it heats.
    _crackNet(size);
    canvas.save();
    canvas.translate(0, d);
    canvas.clipRect(Offset.zero & size);
    lavaStrokeGlow(canvas, _net, heat * 0.95 * alpha, 0.9);
    canvas.restore();

    // The top edge runs molten: a hot band down from it, and drips running
    // down the old page's face from it. All of it on the old page.
    _edge.reset();
    const int steps = 96;
    for (int i = 0; i <= steps; i++) {
      final double x = w * i / steps;
      final double y = fallEdge(x, w, h, t);
      if (i == 0) {
        _edge.moveTo(x, y);
      } else {
        _edge.lineTo(x, y);
      }
    }
    _molten
      ..reset()
      ..addPath(_edge, Offset.zero)
      ..lineTo(w, d + 60)
      ..lineTo(0, d + 60)
      ..close();
    _fillPaint.shader = ui.Gradient.linear(
      Offset(0, d - 3),
      Offset(0, d + 56),
      <Color>[
        LavaHeat.exact(0.95).withValues(alpha: 0.95 * alpha),
        LavaHeat.exact(0.7).withValues(alpha: 0.55 * alpha),
        LavaHeat.exact(0.45).withValues(alpha: 0),
      ],
      const <double>[0, 0.3, 1],
    );
    canvas.drawPath(_molten, _fillPaint);
    _drip(0, w);
    final double grow = lavaSmoothstep(0.05, 0.6, t);
    for (int i = 0; i < _drips.length; i += 3) {
      final double x = _drips[i];
      final double half = _drips[i + 1] * 0.22;
      final double len = 0.2 * h * _drips[i + 2] * grow;
      if (len < 2) continue;
      final double top = fallEdge(x, w, h, t);
      final double tip = top + len;
      _molten
        ..reset()
        ..moveTo(x - half, top)
        ..cubicTo(
          x - half * 0.5,
          top + len * 0.5,
          x - half * 0.7,
          tip - half,
          x,
          tip,
        )
        ..cubicTo(
          x + half * 0.7,
          tip - half,
          x + half * 0.5,
          top + len * 0.5,
          x + half,
          top,
        )
        ..close();
      _fillPaint.shader =
          ui.Gradient.linear(Offset(x, top), Offset(x, tip), <Color>[
            LavaHeat.exact(0.9).withValues(alpha: alpha),
            LavaHeat.exact(0.62).withValues(alpha: 0.85 * alpha),
          ]);
      canvas.drawPath(_molten, _fillPaint);
      _fillPaint.shader = null;
      _fillPaint.color = LavaHeat.color(0.97, alpha);
      canvas.drawCircle(Offset(x, tip - half * 0.6), half * 0.55, _fillPaint);
    }
    _fillPaint.shader = null;
    lavaStrokeGlow(canvas, _edge, (0.9 + 0.3 * heat) * alpha, 1.3);
  }

  /// The new page arriving above the falling one: shown only above its
  /// edge, red-hot at first and cooling to itself.
  void paintCoolAbove(
    Canvas canvas,
    Size size,
    ui.Image screen,
    double t, {
    double scale = 1,
  }) {
    final double w = size.width, h = size.height;
    final Rect src =
        Offset.zero & Size(screen.width.toDouble(), screen.height.toDouble());
    final Rect dst = Offset.zero & size;
    if (t >= 1) {
      canvas.drawImageRect(screen, src, dst, _plain);
      return;
    }
    // Everything once the old page has gone.
    final double extra = h * 1.3 * lavaSmoothstep(0.82, 1, t);
    _clip
      ..reset()
      ..moveTo(0, -1);
    for (int i = 0; i <= 64; i++) {
      final double x = w * i / 64;
      _clip.lineTo(x, fallEdge(x, w, h, t) + extra);
    }
    _clip
      ..lineTo(w, -1)
      ..close();
    canvas.save();
    canvas.clipPath(_clip);
    canvas.drawImageRect(screen, src, dst, _glow);
    _fallPaint
      ..colorFilter = null
      ..color = Color.fromRGBO(255, 255, 255, lavaSmoothstep(0.08, 0.85, t));
    canvas.drawImageRect(screen, src, dst, _fallPaint);
    canvas.restore();
  }

  /// A page push: the old page cracks and falls away down the window; the
  /// new one shows above its edge, red-hot and cooling.
  void paintPage(
    Canvas canvas,
    Size size,
    ui.Image from,
    ui.Image to,
    double t, {
    double scale = 1,
  }) {
    paintFallOut(canvas, size, from, t, scale: scale);
    paintCoolAbove(canvas, size, to, t, scale: scale);
  }

  /// The old screen melting: columns sag and run, stretching as they fall,
  /// heating as they go, with a molten lip along the top edge.
  void paintMeltOut(
    Canvas canvas,
    Size size,
    ui.Image screen,
    double t, {
    double scale = 1,
  }) {
    if (t >= 1) return;
    if (t <= 0) {
      canvas.drawImageRect(
        screen,
        Offset.zero & Size(screen.width.toDouble(), screen.height.toDouble()),
        Offset.zero & size,
        _plain,
      );
      return;
    }
    final double w = size.width, h = size.height;
    final _Mesh m = _melt;
    final double run = math.pow(t, 1.55).toDouble();
    final double alpha = 1 - lavaSmoothstep(0.72, 1, t);
    _lip.reset();
    for (int i = 0; i < m.nx; i++) {
      final double x = w * i / (m.nx - 1);
      // The page sags as one at first; the drips run ahead later.
      final double d = h * (run * 1.25 + run * run * 1.2 * _drip(x, w));
      for (int j = 0; j < m.ny; j++) {
        final double v = j / (m.ny - 1);
        final double y = h * v;
        final int o = (j * m.nx + i) * 2;
        m.pos[o] = x;
        // The lower part runs faster, so the page stretches as it sags.
        m.pos[o + 1] = y + d * (0.7 + 0.45 * v);
        m.tex[o] = x * scale;
        m.tex[o + 1] = y * scale;
        // Heat: a band along the running top edge, hotter as it goes.
        final double heat = lavaClamp01(t * 2.2) * lavaClamp01(1 - v * 3.2);
        m.colors[j * m.nx + i] = _white(heat * 0.9 * alpha);
      }
      final double ly = d * 0.7;
      if (i == 0) {
        _lip.moveTo(x, ly);
      } else {
        _lip.lineTo(x, ly);
      }
    }
    _plain
      ..shader = _shader(screen)
      ..color = Color.fromRGBO(255, 255, 255, alpha);
    canvas.drawVertices(
      m.vertices(withColors: false),
      BlendMode.srcOver,
      _plain,
    );
    _plain
      ..shader = null
      ..color = const Color(0xFFFFFFFF);
    _glowAdd.shader = _shader(screen);
    canvas.drawVertices(m.vertices(), BlendMode.modulate, _glowAdd);
    _glowAdd.shader = null;
    lavaStrokeGlow(canvas, _lip, (0.7 + 0.6 * t) * alpha, 2);
  }

  /// The new screen arriving red-hot and cooling to itself in patches, the
  /// coolest first, as a lava flow crusts over.
  void paintCoolIn(
    Canvas canvas,
    Size size,
    ui.Image screen,
    double t, {
    double scale = 1,
  }) {
    final Rect src =
        Offset.zero & Size(screen.width.toDouble(), screen.height.toDouble());
    if (t >= 1) {
      canvas.drawImageRect(screen, src, Offset.zero & size, _plain);
      return;
    }
    canvas.drawImageRect(screen, src, Offset.zero & size, _glow);
    final double w = size.width, h = size.height;
    final _Mesh m = _cool;
    final double front = t * 1.3 - 0.15;
    for (int j = 0; j < m.ny; j++) {
      for (int i = 0; i < m.nx; i++) {
        final double x = w * i / (m.nx - 1), y = h * j / (m.ny - 1);
        final int o = (j * m.nx + i) * 2;
        m.pos[o] = x;
        m.pos[o + 1] = y;
        m.tex[o] = x * scale;
        m.tex[o + 1] = y * scale;
        final double n = lavaFbm2(x / 70, y / 70, seed + 9, octaves: 2);
        m.colors[j * m.nx + i] = _white(
          lavaSmoothstep(n - 0.14, n + 0.14, front),
        );
      }
    }
    _plain.shader = _shader(screen);
    canvas.drawVertices(m.vertices(), BlendMode.modulate, _plain);
    _plain.shader = null;
  }

  /// Switching places: a molten seam sweeps across the screen; behind it the
  /// new place shows, glowing where the seam has just passed and cooled
  /// further back. [forward] sweeps left to right.
  void paintPlaceSwitch(
    Canvas canvas,
    Size size,
    ui.Image from,
    ui.Image to,
    double t, {
    bool forward = true,
    double scale = 1,
  }) {
    final double w = size.width, h = size.height;
    final Rect fromSrc =
        Offset.zero & Size(from.width.toDouble(), from.height.toDouble());
    final Rect toSrc =
        Offset.zero & Size(to.width.toDouble(), to.height.toDouble());
    if (t >= 1) {
      canvas.drawImageRect(to, toSrc, Offset.zero & size, _plain);
      return;
    }
    canvas.drawImageRect(from, fromSrc, Offset.zero & size, _plain);
    if (t <= 0) return;
    const double margin = 30;
    final double e = lavaEaseInOut(t);
    final double sx = forward
        ? -margin + (w + 2 * margin) * e
        : w + margin - (w + 2 * margin) * e;
    double seamX(double y) =>
        sx +
        9 * (lavaNoise1(y / 26, seed + 3) - 0.5) +
        3 * (lavaNoise1(y / 6, seed + 4) - 0.5);

    _seam.reset();
    _clip.reset();
    const int steps = 48;
    _clip.moveTo(forward ? -margin : w + margin, -2);
    for (int s = 0; s <= steps; s++) {
      final double y = -2 + (h + 4) * s / steps;
      final double x = seamX(y);
      if (s == 0) {
        _seam.moveTo(x, y);
      } else {
        _seam.lineTo(x, y);
      }
      _clip.lineTo(x, y);
    }
    _clip
      ..lineTo(forward ? -margin : w + margin, h + 2)
      ..close();

    canvas.save();
    canvas.clipPath(_clip);
    canvas.drawImageRect(to, toSrc, Offset.zero & size, _glow);
    final _Mesh m = _band;
    final double cool = w * 0.42;
    for (int j = 0; j < m.ny; j++) {
      for (int i = 0; i < m.nx; i++) {
        final double x = w * i / (m.nx - 1), y = h * j / (m.ny - 1);
        final int o = (j * m.nx + i) * 2;
        m.pos[o] = x;
        m.pos[o + 1] = y;
        m.tex[o] = x * scale;
        m.tex[o + 1] = y * scale;
        final double behind = forward ? sx - x : x - sx;
        m.colors[j * m.nx + i] = _white(
          lavaSmoothstep(10, cool, behind) * 0.97 + 0.03 * e,
        );
      }
    }
    _plain.shader = _shader(to);
    canvas.drawVertices(m.vertices(), BlendMode.modulate, _plain);
    _plain.shader = null;
    canvas.restore();

    lavaStrokeGlow(canvas, _seam, 1.25, 2.6);
  }
}
