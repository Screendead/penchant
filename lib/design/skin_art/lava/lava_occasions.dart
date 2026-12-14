import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_crust.dart';
import 'lava_noise.dart';
import 'lava_palette.dart';
import 'lava_particles.dart';
import 'lava_textures.dart';
import 'lava_voronoi.dart';

// The three occasions, each a function of progress t (0..1):
//  launch: the Penchant mark heats from cold basalt to molten;
//  theme switched: the old screen cracks, magma floods up from the bottom,
//    crust forms over it, and the crust becomes the new themed app;
//  entry saved: a small eruption from the Log button.

final Paint _fill = Paint()..isAntiAlias = true;
final Paint _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final Paint _image = Paint()..filterQuality = FilterQuality.medium;

// The mark from assets/icon.svg, in its 100-unit box: five wedges round a
// centre, and the five spokes between them.
const List<Offset> _markTips = <Offset>[
  Offset(50, 14),
  Offset(80.8, 40),
  Offset(65.5, 71.4),
  Offset(31.7, 75.2),
  Offset(29.5, 43.3),
];
const List<Offset> _spokeEnds = <Offset>[
  Offset(50, 10),
  Offset(88, 37.6),
  Offset(73.5, 82.4),
  Offset(26.5, 82.4),
  Offset(12, 37.6),
];
const Offset _markCentre = Offset(50, 50);

class _Mark {
  _Mark() {
    final LavaRandom r = LavaRandom(2027);
    for (int i = 0; i < 5; i++) {
      final Offset a = _markTips[i], b = _markTips[(i + 1) % 5];
      wedges.add(
        Path()
          ..moveTo(_markCentre.dx, _markCentre.dy)
          ..lineTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..close(),
      );
      // Two cracks across each wedge, from its outer edge toward the centre.
      final Path c = Path();
      for (int k = 0; k < 2; k++) {
        final double u = r.range(0.25, 0.75);
        Offset p = Offset.lerp(a, b, u)!;
        c.moveTo(p.dx, p.dy);
        for (int s = 0; s < 4; s++) {
          final Offset toward = _markCentre - p;
          final Offset q =
              p +
              toward * r.range(0.12, 0.2) +
              Offset(r.gauss() * 1.6, r.gauss() * 1.6);
          c.lineTo(q.dx, q.dy);
          p = q;
        }
      }
      cracks.add(c);
    }
  }

  final List<Path> wedges = <Path>[];
  final List<Path> cracks = <Path>[];
}

_Mark? _mark;
final List<Paint?> _huePaints = List<Paint?>.filled(5, null);

// The molten texture recoloured to a habit hue by its brightness.
Paint _huePaint(int i, Color hue) => _huePaints[i] ??= Paint()
  ..shader = LavaTextures.molten
  ..colorFilter = ColorFilter.matrix(<double>[
    hue.r * 0.24, hue.r * 0.48, hue.r * 0.08, 0, hue.r * 110, //
    hue.g * 0.24, hue.g * 0.48, hue.g * 0.08, 0, hue.g * 110, //
    hue.b * 0.24, hue.b * 0.48, hue.b * 0.08, 0, hue.b * 110, //
    0, 0, 0, 1, 0,
  ]);
final Path _spoke = Path();
final List<double> _mx = List<double>.filled(24, 0),
    _my = List<double>.filled(24, 0),
    _ms = List<double>.filled(24, 0),
    _mh = List<double>.filled(24, 0),
    _ma = List<double>.filled(24, 0);

/// Launch: the mark, [markSize] points across and centred in [size], starts
/// as cold basalt; its seams light from the centre out, cracks glow across
/// the wedges, the wedges melt into the five habit hues, and a halo and a
/// few embers rise off it. Holds its last frame at t = 1.
void paintLavaLaunch(
  Canvas canvas,
  Size size,
  double t, {
  double markSize = 230,
  List<Color> hues = const <Color>[
    Color(0xFFFFB347),
    Color(0xFFFF7A59),
    Color(0xFFE95963),
    Color(0xFFA973E9),
    Color(0xFF4D96FF),
  ],
}) {
  final _Mark m = _mark ??= _Mark();
  _fill
    ..shader = null
    ..color = LavaPalette.dark.bg;
  canvas.drawRect(Offset.zero & size, _fill);

  final double seams = lavaSmoothstep(0.12, 0.5, t);
  final double crackHeat = lavaSmoothstep(0.3, 0.7, t);
  final double melt = lavaSmoothstep(0.45, 0.88, t);
  final double settle = lavaSmoothstep(0.85, 1, t);
  final double k = markSize / 80;
  final Offset centre = size.center(Offset.zero);

  // Halo.
  final double halo = melt * (0.9 + 0.1 * settle);
  if (halo > 0) {
    _fill.shader = ui.Gradient.radial(
      centre,
      markSize * 0.95,
      <Color>[
        LavaHeat.exact(0.5).withValues(alpha: 0.34 * halo),
        LavaHeat.exact(0.4).withValues(alpha: 0.12 * halo),
        LavaHeat.exact(0.3).withValues(alpha: 0),
      ],
      const <double>[0, 0.45, 1],
    );
    canvas.drawCircle(centre, markSize * 0.95, _fill);
    _fill.shader = null;
  }

  canvas.save();
  canvas.translate(
    centre.dx - _markCentre.dx * k,
    centre.dy - _markCentre.dy * k,
  );
  canvas.scale(k);
  for (int i = 0; i < 5; i++) {
    _fill
      ..shader = LavaTextures.crust
      ..color = const Color(0xFFFFFFFF);
    canvas.drawPath(m.wedges[i], _fill);
    _fill.shader = null;
    if (melt > 0) {
      // Each wedge melts into its habit's hue, the flow still moving in it.
      final Paint molten = _huePaint(i, hues[i])
        ..color = Color.fromRGBO(255, 255, 255, lavaClamp01(melt * 1.3));
      canvas.save();
      canvas.translate(-t * 18, 0);
      canvas.drawPath(m.wedges[i].shift(Offset(t * 18, 0)), molten);
      canvas.restore();
      _stroke
        ..strokeWidth = 1.2
        ..color = Color.lerp(
          hues[i],
          LavaInk.goldWhite,
          0.55,
        )!.withValues(alpha: melt);
      canvas.drawPath(m.wedges[i], _stroke);
    }
  }
  // The core of the mark runs hottest.
  if (melt > 0) {
    _fill.shader = ui.Gradient.radial(_markCentre, 16, <Color>[
      LavaInk.goldWhite.withValues(alpha: 0.75 * melt),
      LavaInk.goldWhite.withValues(alpha: 0),
    ]);
    canvas.drawCircle(_markCentre, 16, _fill);
    _fill.shader = null;
  }
  for (int i = 0; i < 5; i++) {
    lavaStrokeGlow(
      canvas,
      m.cracks[i],
      crackHeat * (1 - 0.6 * melt) * (0.8 + 0.2 * math.sin(t * 20 + i)),
      0.4,
    );
  }
  // Seams, lit from the centre outward.
  for (int i = 0; i < 5; i++) {
    final double reach = lavaClamp01(seams * 1.25 - i * 0.05);
    if (reach <= 0) continue;
    final Offset end = Offset.lerp(_markCentre, _spokeEnds[i], reach)!;
    _spoke
      ..reset()
      ..moveTo(_markCentre.dx, _markCentre.dy)
      ..lineTo(end.dx, end.dy);
    _stroke
      ..strokeWidth = 1.6
      ..color = LavaInk.soot;
    canvas.drawPath(_spoke, _stroke);
    lavaStrokeGlow(canvas, _spoke, 0.5 + 0.6 * seams, 0.45);
  }
  canvas.restore();

  // Embers lifting off once it is molten.
  if (settle > 0 || melt > 0.6) {
    int n = 0;
    for (int e = 0; e < 18; e++) {
      final double start = 0.62 + 0.3 * lavaHash1(e, 501);
      final double u = (t - start) / 0.38;
      if (u <= 0 || u >= 1) continue;
      _mx[n] =
          centre.dx +
          (lavaHash1(e, 502) - 0.5) * markSize * 0.9 +
          8 * math.sin(u * 5 + e);
      _my[n] = centre.dy - markSize * 0.1 - u * markSize * 1.1;
      _ms[n] = 0.6 + 0.6 * lavaHash1(e, 503);
      _mh[n] = 0.95 - 0.4 * u;
      _ma[n] = (1 - u) * lavaSmoothstep(0, 0.1, u);
      n++;
    }
    paintLavaMotes(canvas, n, _mx, _my, _ms, _mh, _ma);
  }
}

Float64List _scaleBy(double k) => Float64List.fromList(<double>[
  k, 0, 0, 0, //
  0, k, 0, 0, //
  0, 0, 1, 0, //
  0, 0, 0, 1,
]);

/// Theme switched to Lava: from a snapshot of the old screen to one of the
/// new, at [scale] pixels a point.
class LavaThemeSwitch {
  LavaThemeSwitch({this.seed = 0});

  final int seed;
  Size? _size;
  // Cracks: x1, y1, x2, y2, birth (0..1) per segment.
  final List<double> _segs = <double>[];
  // Plates: each one's outline, centre (x, y) and when it forms (0..1).
  final List<Path> _plates = <Path>[];
  final List<double> _centres = <double>[];
  final List<double> _plateBirth = <double>[];
  // How far each plate is from where the cracks began, 0..1: the order the
  // crust breaks away in.
  final List<double> _plateOrder = <double>[];
  // Every crack between plates, once.
  final Path _net = Path();
  final Path _cracks = Path();
  final Path _surface = Path();

  Offset? _from;

  void _build(Size size, [Offset? from]) {
    _size = size;
    _from = from;
    _segs.clear();
    _plates.clear();
    _centres.clear();
    _plateBirth.clear();
    _plateOrder.clear();
    final LavaRandom r = LavaRandom(seed + 3);
    // Cracks branch up from the bottom edge, fastest along their trunks.
    void grow(double x, double y, double dir, double birth, int depth) {
      double px = x, py = y, b = birth;
      final int steps = 14 - depth * 3;
      for (int s = 0; s < steps; s++) {
        dir += r.gauss() * 0.28;
        final double len = r.range(14, 26) * (1 - depth * 0.15);
        final double qx = px + math.cos(dir) * len;
        final double qy = py + math.sin(dir) * len;
        final double nb = b + len / size.height * (0.9 + depth * 0.5);
        _segs.addAll(<double>[px, py, qx, qy, b]);
        if (depth < 3 && r.next() < 0.22) {
          grow(
            qx,
            qy,
            dir + (r.next() < 0.5 ? -1 : 1) * r.range(0.5, 1.0),
            nb,
            depth + 1,
          );
        }
        px = qx;
        py = qy;
        b = nb;
        if (py < -10 ||
            px < -10 ||
            px > size.width + 10 ||
            py > size.height + 10) {
          break;
        }
      }
    }

    if (from != null) {
      // From the point picked, trunks run out every way, longest down
      // toward the magma rising to meet them.
      for (int i = 0; i < 8; i++) {
        final double dir = 2 * math.pi * (i + r.range(-0.3, 0.3)) / 8;
        grow(from.dx, from.dy, dir, r.range(0, 0.06), 0);
        grow(from.dx, from.dy, dir + 0.2, r.range(0.04, 0.12), 1);
      }
    }
    for (int i = 0; i < (from == null ? 5 : 3); i++) {
      grow(
        size.width * (0.1 + 0.8 * i / 4) + r.gauss() * 12,
        size.height + 4,
        -math.pi / 2 + r.gauss() * 0.35,
        r.range(0, 0.15),
        0,
      );
    }
    // Plates of new crust: a Voronoi diagram of jittered sites. Crust forms
    // first at the bottom, where the magma has stood longest.
    const double cell = 50;
    final List<double> sites = <double>[];
    for (double y = -cell * 0.3; y < size.height + cell; y += cell * 0.86) {
      for (double x = -cell * 0.3; x < size.width + cell; x += cell) {
        sites
          ..add(x + r.range(-0.42, 0.42) * cell)
          ..add(y + r.range(-0.42, 0.42) * cell);
      }
    }
    final LavaVoronoi v = LavaVoronoi(
      sites,
      Rect.fromLTWH(-4, -4, size.width + 8, size.height + 8),
      reach: cell * 3,
      jag: 1.6,
      step: 5,
      seed: seed,
    );
    for (int i = 0; i < v.cells.length; i++) {
      final List<double> c = v.cells[i];
      if (c.length < 6) continue;
      final Path path = Path()..moveTo(c[0], c[1]);
      double cx = 0, cy = 0;
      for (int k = 0; k < c.length; k += 2) {
        if (k > 0) path.lineTo(c[k], c[k + 1]);
        cx += c[k];
        cy += c[k + 1];
      }
      _plates.add(path..close());
      _centres
        ..add(cx / (c.length / 2))
        ..add(cy / (c.length / 2));
      _plateBirth.add(
        lavaClamp01(
          0.6 * (1 - cy / (c.length / 2) / size.height) + 0.4 * r.next(),
        ),
      );
    }
    final Offset start = from ?? Offset(size.width / 2, size.height);
    final double far = size.longestSide * 1.1;
    for (int p = 0; p < _plateBirth.length; p++) {
      _plateOrder.add(
        lavaClamp01(
          (Offset(_centres[p * 2], _centres[p * 2 + 1]) - start).distance / far,
        ),
      );
    }
    _net.reset();
    for (final LavaEdge e in v.edges) {
      final List<double> p = e.points;
      _net.moveTo(p[0], p[1]);
      for (int k = 2; k < p.length; k += 2) {
        _net.lineTo(p[k], p[k + 1]);
      }
    }
  }

  /// The same, as a cover over the live window with no snapshots: the
  /// window itself cracks, the magma hides it (the new theme takes over
  /// underneath once t passes [swapAt]), crust forms, and the whole cover
  /// fades away to the new app.
  /// [from] is where the cracks start (the tile tapped), in the window;
  /// without it they rise from the bottom edge.
  void paintCover(Canvas canvas, Size size, double t, {Offset? from}) {
    if (size != _size || from != _from) _build(size, from);
    paint(canvas, size, null, null, t);
  }

  /// When a cover has hidden the window completely.
  static const double swapAt = 0.63;

  void paint(
    Canvas canvas,
    Size size,
    ui.Image? from,
    ui.Image? to,
    double t, {
    double scale = 1,
  }) {
    if (size != _size) _build(size);
    final double w = size.width, h = size.height;
    final Rect dst = Offset.zero & size;

    // 1. The old screen cracks.
    if (t < 0.66) {
      if (from != null) {
        canvas.drawImageRect(
          from,
          Offset.zero & Size(from.width.toDouble(), from.height.toDouble()),
          dst,
          _image,
        );
      }
      final double grow = lavaClamp01(t / 0.32);
      _fill.color = LavaInk.soot.withValues(alpha: 0.5 * grow);
      canvas.drawRect(dst, _fill);
      _cracks.reset();
      for (int i = 0; i < _segs.length; i += 5) {
        final double birth = _segs[i + 4];
        if (birth > grow) continue;
        _cracks
          ..moveTo(_segs[i], _segs[i + 1])
          ..lineTo(_segs[i + 2], _segs[i + 3]);
      }
      // A wide red heat round each crack, its charred lips, then the melt
      // itself, so the cracks read as hot on a light page too.
      _stroke
        ..strokeWidth = 10
        ..color = LavaHeat.color(0.45, 0.4);
      canvas.drawPath(_cracks, _stroke);
      _stroke
        ..strokeWidth = 3.6
        ..color = LavaInk.soot;
      canvas.drawPath(_cracks, _stroke);
      lavaStrokeGlow(canvas, _cracks, 0.85 + 0.15 * grow, 1.3);
    }

    // 2. Magma floods up from the bottom.
    final double flood = lavaEaseInOut(lavaClamp01((t - 0.2) / 0.42));
    final bool cover = to == null;
    // As a cover the crust forms sooner, and then breaks away plate by plate
    // from where the theme was picked, showing the new app.
    final double crust = cover
        ? lavaClamp01((t - 0.5) / 0.26)
        : lavaClamp01((t - 0.55) / 0.33);
    // As a cover, the melt stays under the plates while they part, glowing
    // in the gaps, and fades out from under them.
    final double under = cover && crust >= 1
        ? 1 - lavaSmoothstep(0.8, 0.94, t)
        : 1;
    final bool fading = under < 1;
    if (fading && under > 0) {
      canvas.saveLayer(dst, Paint()..color = Color.fromRGBO(0, 0, 0, under));
    }
    if (flood > 0 && (crust < 1 || (cover && under > 0))) {
      final double level = h + 24 - (h + 90) * flood;
      _surface.reset();
      const int steps = 40;
      for (int s = 0; s <= steps; s++) {
        final double x = w * s / steps;
        final double y =
            level +
            7 * math.sin(x / 38 + t * 9) +
            4 * math.sin(x / 17 - t * 13);
        if (s == 0) {
          _surface.moveTo(x, y);
        } else {
          _surface.lineTo(x, y);
        }
      }
      final Path body = Path.from(_surface)
        ..lineTo(w, h + 10)
        ..lineTo(0, h + 10)
        ..close();
      final double ox = (t * 40) % LavaTextures.moltenTile.width;
      canvas.save();
      canvas.scale(1.6);
      canvas.translate(-ox, 0);
      _fill
        ..shader = LavaTextures.molten
        ..color = const Color(0xFFFFFFFF);
      canvas.drawPath(
        body.transform(_scaleBy(1 / 1.6)).shift(Offset(ox, 0)),
        _fill,
      );
      canvas.restore();
      // Deeper, only the glow of the melt shows.
      _fill.shader = ui.Gradient.linear(
        Offset(0, level + 40),
        Offset(0, level + 300),
        <Color>[
          LavaHeat.exact(0.62).withValues(alpha: 0),
          LavaHeat.exact(0.62).withValues(alpha: 0.85),
          LavaHeat.exact(0.5),
        ],
        const <double>[0, 0.55, 1],
      );
      canvas.drawPath(body, _fill);
      _fill.shader = ui.Gradient.linear(
        Offset(0, level - 10),
        Offset(0, level + 110),
        <Color>[
          LavaInk.goldWhite.withValues(alpha: 0.55),
          LavaInk.goldWhite.withValues(alpha: 0),
        ],
      );
      canvas.drawPath(body, _fill);
      _fill.shader = null;
      lavaStrokeGlow(canvas, _surface, 1.2, 2.4);
    }
    if (fading && under > 0) canvas.restore();

    // 3. Crust forms over it: plates nucleate glowing dark red, spread and
    // cool to basalt, the magma showing between them less and less.
    if (crust > 0) {
      final double fade = lavaSmoothstep(0.84, 1, t);
      for (int p = 0; p < _plates.length; p++) {
        final double a = lavaSmoothstep(
          _plateBirth[p] * 0.6,
          _plateBirth[p] * 0.6 + 0.4,
          crust,
        );
        if (a <= 0) continue;
        final double start = 0.77 + 0.13 * _plateOrder[p];
        final double broken = cover ? lavaSmoothstep(start, start + 0.1, t) : 0;
        if (broken >= 1) continue;
        final double cx = _centres[p * 2], cy = _centres[p * 2 + 1];
        final double s = (0.3 + 0.68 * lavaEaseOutCubic(a)) * (1 - broken);
        canvas.save();
        canvas.translate(cx, cy + 34 * broken * broken);
        canvas.scale(s);
        canvas.rotate(0.5 * broken * (_plateOrder[p] - 0.5));
        canvas.translate(-cx, -cy);
        _fill
          ..shader = LavaTextures.crust
          ..color = Color.fromRGBO(255, 255, 255, 1 - broken * broken);
        canvas.drawPath(_plates[p], _fill);
        // Glowing as it forms, and flaring again as it breaks.
        final double glow = 0.85 * (1 - a) + 1.6 * broken * (1 - broken);
        _fill
          ..shader = null
          ..color = LavaHeat.color(0.4 + 0.2 * glow, math.min(0.9, glow));
        canvas.drawPath(_plates[p], _fill);
        canvas.restore();
      }
      final double netFade = cover
          ? 1 - lavaSmoothstep(0.86, 0.98, t)
          : (1 - fade) * (1 - fade);
      lavaStrokeGlow(
        canvas,
        _net,
        0.6 * lavaSmoothstep(0.55, 0.95, crust) * netFade,
        0.7,
      );

      // 4. The crust becomes the new app.
      if (fade > 0 && to != null) {
        _image.color = Color.fromRGBO(255, 255, 255, fade);
        canvas.drawImageRect(
          to,
          Offset.zero & Size(to.width.toDouble(), to.height.toDouble()),
          dst,
          _image,
        );
        _image.color = const Color(0xFFFFFFFF);
      }
    }
  }
}

/// Entry saved: the Log button erupts. Paint this over the button for the
/// flare, the jet and the shock ring; throw LavaSpawn.eruption's particles at
/// t = 0; feed [surge] to the Log button's press. About 1.4 s.
abstract final class LavaEntrySaved {
  static const Duration duration = Duration(milliseconds: 1400);

  static double surge(double t) =>
      1.5 * lavaSmoothstep(0, 0.05, t) * math.exp(-math.max(0, t - 0.05) * 3);

  static void paint(Canvas canvas, Offset vent, double radius, double t) {
    if (t <= 0 || t >= 1) return;
    // Shock ring of heat.
    final double ring = radius * (1.1 + 3.4 * lavaEaseOutCubic(t / 0.6));
    final double ringFade = math.pow(1 - lavaClamp01(t / 0.6), 2).toDouble();
    if (ringFade > 0) {
      _stroke
        ..strokeWidth = 10 * ringFade + 1
        ..color = LavaHeat.color(0.55, 0.28 * ringFade);
      canvas.drawCircle(vent, ring, _stroke);
      _stroke
        ..strokeWidth = 2
        ..color = LavaHeat.color(0.85, 0.6 * ringFade);
      canvas.drawCircle(vent, ring, _stroke);
    }
    // The jet: a column of magma gobs that shoots up and falls back, each
    // gob a little smaller and cooler than the one below it.
    final double jet = math.sin(math.pi * lavaClamp01(t / 0.55));
    if (jet > 0.01) {
      final double height = radius * 2.4 * jet;
      final Offset base = vent.translate(0, -radius * 0.45);
      const int gobs = 20;
      for (int k = 0; k < gobs; k++) {
        final double u = k / (gobs - 1);
        final double wob = math.sin(t * 30 + u * 7) * radius * 0.06 * u;
        final Offset c = base.translate(wob, -height * u);
        final double rad = radius * (0.3 - 0.18 * u) * (0.6 + 0.4 * jet);
        _fill.color = LavaHeat.color(0.6 - 0.15 * u, 0.09 * jet);
        canvas.drawCircle(c, rad * 2.2, _fill);
      }
      for (int k = 0; k < gobs; k++) {
        final double u = k / (gobs - 1);
        final double wob = math.sin(t * 30 + u * 7) * radius * 0.06 * u;
        final Offset c = base.translate(wob, -height * u);
        final double rad = radius * (0.3 - 0.18 * u) * (0.6 + 0.4 * jet);
        _fill.color = LavaHeat.color(0.97 - 0.25 * u, 1);
        canvas.drawCircle(c, rad, _fill);
      }
    }
  }
}
