import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_noise.dart';
import 'lava_palette.dart';
import 'lava_textures.dart';
import 'lava_voronoi.dart';

/// Where a control's crust is cracked.
enum LavaCrackStyle {
  /// A broken seam inside the edge, small plates between it and the rim, and
  /// a few cracks reaching inward: cards and crust buttons.
  edge,

  /// One unbroken crack just inside the rim, like a glowing outline.
  rim,

  /// A seam along the top edge only, as on a flow front: sheets and the bar.
  topSeam,

  /// A broken ring with cracks running in toward the centre: round buttons.
  radial,

  /// A ring of crust plates round the edge, like the dial's rim: one
  /// unbroken glowing seam a few points in, cut to the rim every so often.
  /// It carries its own crust, so it dresses a component that draws its own
  /// body without touching what is inside the seam.
  plates,
}

/// A control's crack network, built once per size, radius, seed and style
/// and cached (least recently used), in the control's local coordinates.
/// The border is broken into plates of crust (a Voronoi diagram of sites
/// strewn along the edge), so the cracks are irregular polygons, densest at
/// the rim. Cracks come in three groups round the control so the slow heat
/// pulse travels round it instead of blinking all at once.
class LavaCracks {
  LavaCracks._(
    this.outline,
    this.bold,
    this.fine,
    this.drips,
    this.band,
    this.decor,
  );

  /// The control's shape.
  final RRect outline;

  /// Cracks round the edge plates, three pulse groups.
  final List<Path> bold;

  /// Hairline cracks further in, three pulse groups.
  final List<Path> fine;

  /// x of the points on the bottom edge where molten drips can form.
  final List<double> drips;

  /// The width of the cracked border band, in points.
  final double band;

  /// What never changes: plate tones and the cracks' shadowed and lit lips.
  final ui.Picture decor;

  static const int _capacity = 96;
  static final LinkedHashMap<
    (double, double, double, int, LavaCrackStyle),
    LavaCracks
  >
  _cache =
      LinkedHashMap<
        (double, double, double, int, LavaCrackStyle),
        LavaCracks
      >();

  static LavaCracks of(
    Size size,
    double radius,
    int seed, [
    LavaCrackStyle style = LavaCrackStyle.edge,
  ]) {
    final (double, double, double, int, LavaCrackStyle) key = (
      (size.width * 2).roundToDouble() / 2,
      (size.height * 2).roundToDouble() / 2,
      radius,
      seed,
      style,
    );
    final LavaCracks? hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
      return hit;
    }
    final LavaCracks built = switch (style) {
      LavaCrackStyle.rim => _buildRim(key.$1, key.$2, radius, seed),
      LavaCrackStyle.plates => _buildRing(key.$1, key.$2, radius, seed),
      _ => _buildPlates(key.$1, key.$2, radius, seed, style),
    };
    _cache[key] = built;
    if (_cache.length > _capacity) {
      _cache.remove(_cache.keys.first)?.decor.dispose();
    }
    return built;
  }

  static LavaCracks _buildPlates(
    double w,
    double h,
    double radius,
    int seed,
    LavaCrackStyle style,
  ) {
    final double minSide = math.min(w, h);
    final double r = math.min(radius, minSide / 2);
    final RRect outline = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(r),
    );
    final bool round = style == LavaCrackStyle.radial;
    final bool top = style == LavaCrackStyle.topSeam;
    final double band = round
        ? (minSide * 0.17).clamp(4.0, 9.0)
        : (minSide * 0.12).clamp(4.5, 8.5);
    final double scale = (band / 8).clamp(0.75, 1.35);
    final LavaRandom rnd = LavaRandom(seed * 7919 + style.index);
    final _Perimeter perim = _Perimeter(
      w,
      h,
      math.min(math.max(r, band * 1.3), minSide / 2),
    );
    final List<double> pt = List<double>.filled(4, 0);
    final List<double> sites = <double>[];
    void ring(double insetLo, double insetHi, double stepLo, double stepHi) {
      double s = rnd.range(0, stepLo);
      while (s < perim.total) {
        if (!top || perim.isTop(s)) {
          perim.at(s, pt);
          final double inset = band * rnd.range(insetLo, insetHi);
          sites
            ..add(pt[0] - pt[2] * inset)
            ..add(pt[1] - pt[3] * inset);
        }
        s += rnd.range(stepLo, stepHi) * scale;
      }
    }

    // Small plates at the rim, a looser row inside them.
    // Edge plates are few and broad, so their seams read as crust breaking,
    // not scratches; a pebble's are smaller.
    if (round || top) {
      ring(0.25, 0.75, 13, 30);
    } else {
      ring(0.3, 0.7, 30, 56);
    }
    final int rimSites = sites.length ~/ 2;
    if (round || top) {
      ring(1.35, 2.0, 26, 52);
    } else {
      ring(1.45, 1.9, 44, 80);
    }
    // Big quiet cells fill the middle so the cracks stay near the edge.
    final double spacing = math.max(64, minSide * 0.45);
    final Rect inner = Rect.fromLTRB(
      band * 3,
      top ? band * 4 : band * 3,
      w - band * 3,
      h - band * 3,
    );
    if (inner.width > 0 && inner.height > 0) {
      for (double y = inner.top; y <= inner.bottom; y += spacing) {
        for (double x = inner.left; x <= inner.right; x += spacing) {
          sites
            ..add(x + rnd.range(-0.25, 0.25) * spacing)
            ..add(y + rnd.range(-0.25, 0.25) * spacing);
        }
      }
    } else {
      sites
        ..add(w / 2 + rnd.range(-2, 2))
        ..add(h / 2 + rnd.range(-2, 2));
    }

    final LavaVoronoi v = LavaVoronoi(
      sites,
      Rect.fromLTWH(-1, -1, w + 2, h + 2),
      reach: math.max(spacing * 2.4, 90),
      jag: round || top ? 0.9 : 0.7,
      step: round || top ? 3.6 : 4.6,
      seed: seed,
    );

    // Distance from a point to the control's edge (inward positive).
    double toEdge(double x, double y) {
      if (round) {
        return r -
            math.sqrt((x - w / 2) * (x - w / 2) + (y - h / 2) * (y - h / 2));
      }
      if (top) return y;
      final double qx = math.max((x - w / 2).abs() - (w / 2 - r), 0);
      final double qy = math.max((y - h / 2).abs() - (h / 2 - r), 0);
      final double corner = r - math.sqrt(qx * qx + qy * qy);
      return math.min(corner, math.min(math.min(x, w - x), math.min(y, h - y)));
    }

    int group(double x, double y) =>
        (((math.atan2(y - h / 2, x - w / 2) + math.pi) / (2 * math.pi)) * 3)
            .floor() %
        3;

    final List<Path> bold = <Path>[Path(), Path(), Path()];
    final List<Path> fine = <Path>[Path(), Path(), Path()];
    final Path lips = Path();
    final List<double> drips = <double>[];
    for (final LavaEdge e in v.edges) {
      final double d = toEdge(e.midX, e.midY);
      if (d < -0.5) continue;
      final double keep = lavaHash1(e.a * 131 + e.b, seed + 17);
      // Seams stay whole: no random gaps in the bold network.
      final bool isBold = d < band * 1.45;
      // Content sits inside the band, so hairlines stay rare and short.
      final bool isFine =
          !isBold &&
          d < band * (round ? 4 : 2.2) &&
          keep < (round ? 0.6 : 0.12);
      if (!isBold && !isFine) continue;
      final Path path = (isBold ? bold : fine)[group(e.midX, e.midY)];
      // Content sits inside the band: a crack stops where it would reach it.
      final double limit = round ? r : band * (isBold ? 1.3 : 1.9);
      final List<double> p = e.points;
      bool penDown = false;
      for (int k = 0; k < p.length; k += 2) {
        double x = p[k], y = p[k + 1];
        if (round) {
          // Keep the cracks inside the pebble.
          final double dx = x - w / 2, dy = y - h / 2;
          final double dist = math.sqrt(dx * dx + dy * dy);
          if (dist > r + 0.6) {
            x = w / 2 + dx / dist * (r + 0.6);
            y = h / 2 + dy / dist * (r + 0.6);
          }
        } else if (toEdge(x, y) > limit) {
          penDown = false;
          continue;
        }
        if (!penDown) {
          path.moveTo(x, y);
          if (isBold) lips.moveTo(x, y);
          penDown = true;
        } else {
          path.lineTo(x, y);
          if (isBold) lips.lineTo(x, y);
        }
      }
      if (isBold && !round && !top) {
        for (final int k in <int>[0, p.length - 2]) {
          if (p[k + 1] > h - 0.8 && p[k] > r + 6 && p[k] < w - r - 6) {
            drips.add(p[k]);
          }
        }
      }
    }

    // Plate tones and lips, recorded once.
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Paint tone = Paint()..isAntiAlias = true;
    for (int i = 0; i < rimSites && i < v.cells.length; i++) {
      final List<double> cell = v.cells[i];
      if (cell.length < 6) continue;
      bool inside = true;
      for (int k = 0; k < cell.length; k += 2) {
        if (toEdge(cell[k], cell[k + 1]) < -0.1) {
          inside = false;
          break;
        }
      }
      if (!inside) continue;
      final double t = lavaHash1(i, seed + 41);
      tone.color = t < 0.55
          ? Color.fromRGBO(0, 0, 0, 0.06 + 0.22 * t)
          : Color.fromRGBO(255, 214, 180, 0.015 + 0.05 * (t - 0.55));
      final Path poly = Path()..moveTo(cell[0], cell[1]);
      for (int k = 2; k < cell.length; k += 2) {
        poly.lineTo(cell[k], cell[k + 1]);
      }
      c.drawPath(poly..close(), tone);
    }
    final Paint lip = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    c.save();
    c.translate(0, -0.7);
    lip
      ..strokeWidth = 1.2
      ..color = const Color(0x40806A5E);
    c.drawPath(lips, lip);
    c.translate(0, 1.5);
    lip
      ..strokeWidth = 2.3
      ..color = const Color(0xE6050302);
    c.drawPath(lips, lip);
    c.restore();
    final ui.Picture decor = rec.endRecording();

    return LavaCracks._(
      outline,
      bold,
      fine,
      _spreadDrips(drips, seed, w, r),
      band,
      decor,
    );
  }

  static List<double> _spreadDrips(
    List<double> drips,
    int seed,
    double w,
    double r,
  ) {
    if (drips.isEmpty && w > 2 * r + 12) {
      drips.add(r + (w - 2 * r) * (0.2 + 0.25 * lavaHash1(1, seed + 97)));
      drips.add(r + (w - 2 * r) * (0.6 + 0.25 * lavaHash1(2, seed + 97)));
    }
    drips.sort();
    final List<double> spread = <double>[];
    for (final double x in drips) {
      if (spread.isEmpty || x - spread.last > 30) spread.add(x);
    }
    final List<double> chosen = <double>[];
    for (int k = 0; k < spread.length && chosen.length < 3; k++) {
      if (spread.length <= 3 || lavaHash1(k, seed + 99) < 0.5) {
        chosen.add(spread[k]);
      }
    }
    return chosen;
  }

  // One unbroken crack just inside the rim, throwing a short spur inward
  // now and then.
  static LavaCracks _buildRing(double w, double h, double radius, int seed) {
    final double minSide = math.min(w, h);
    final double r = math.min(radius, minSide / 2);
    final RRect outline = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(r),
    );
    final double band = (minSide * 0.1).clamp(5.0, 10.0);
    final _Perimeter perim = _Perimeter(
      w,
      h,
      math.min(math.max(r, band * 1.3), minSide / 2),
    );
    final LavaRandom rnd = LavaRandom(seed * 7919 + 5);
    final List<Path> bold = <Path>[Path(), Path(), Path()];
    final List<Path> fine = <Path>[Path(), Path(), Path()];
    final double total = perim.total;
    int group(double s) => ((s / total) * 3).floor() % 3;
    double insetAt(double s) => band * (0.8 + 0.4 * lavaNoise1(s / 18, seed));
    final List<double> pt = List<double>.filled(4, 0);
    Offset seamAt(double s, double inset) {
      perim.at(s, pt);
      return Offset(pt[0] - pt[2] * inset, pt[1] - pt[3] * inset);
    }

    // The seam, closed, and the same line as one loop for the plates' inner
    // edge.
    final Path loop = Path();
    int i = 0;
    int? lastGroup;
    for (double s = 0; s < total; s += 3.4, i++) {
      final double jag = (lavaHash1(i, seed + 3) - 0.5) * 0.9;
      final Offset p = seamAt(s, insetAt(s) + jag);
      final int g = group(s);
      if (i == 0) {
        loop.moveTo(p.dx, p.dy);
      } else {
        loop.lineTo(p.dx, p.dy);
      }
      if (g != lastGroup) {
        if (lastGroup != null) bold[lastGroup].lineTo(p.dx, p.dy);
        bold[g].moveTo(p.dx, p.dy);
      } else {
        bold[g].lineTo(p.dx, p.dy);
      }
      lastGroup = g;
    }
    loop.close();
    final Offset first = seamAt(0, insetAt(0));
    bold[lastGroup!].lineTo(first.dx, first.dy);

    // Cuts from the seam out to the rim, making the ring into plates.
    final List<double> drips = <double>[];
    final double scale = (minSide / 60).clamp(0.7, 1.4);
    final List<double> cuts = <double>[];
    for (
      double s = rnd.range(4, 24);
      s < total;
      s += rnd.range(30, 64) * scale
    ) {
      cuts.add(s);
      final double inset = insetAt(s);
      final Offset a = seamAt(s, inset);
      final double lean = rnd.range(-2.5, 2.5);
      final Offset m = seamAt(s + lean * 0.5 + rnd.range(-1, 1), inset * 0.5);
      final Offset e = seamAt(s + lean, -0.4);
      bold[group(s)]
        ..moveTo(a.dx, a.dy)
        ..lineTo(m.dx, m.dy)
        ..lineTo(e.dx, e.dy);
      if (perim.isBottom(s) && e.dx > r + 6 && e.dx < w - r - 6) {
        drips.add(e.dx);
      }
      // Now and then a hairline runs a little way inward.
      if (rnd.next() < 0.3) {
        final Offset b = seamAt(
          s + rnd.range(-3, 3),
          inset + band * rnd.range(0.6, 1.1),
        );
        fine[group(s)]
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
      }
    }

    // The plates: between each cut, from the seam out to the rim, each its
    // own slab of basalt, a shade lighter or darker than its neighbours.
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Paint crust = Paint()..shader = LavaTextures.crust;
    final Paint tone = Paint();
    final Paint shade = Paint()..shader = _shadeFor(h);
    c.save();
    c.clipRRect(outline);
    for (int k = 0; k < cuts.length; k++) {
      final double s0 = cuts[k];
      final double s1 = k + 1 < cuts.length ? cuts[k + 1] : cuts[0] + total;
      final Path plate = Path();
      final int n = math.max(2, ((s1 - s0) / 3).round());
      for (int q = 0; q <= n; q++) {
        final double ss = s0 + (s1 - s0) * q / n;
        final Offset p = seamAt(ss, insetAt(ss));
        if (q == 0) {
          plate.moveTo(p.dx, p.dy);
        } else {
          plate.lineTo(p.dx, p.dy);
        }
      }
      for (int q = n; q >= 0; q--) {
        final Offset p = seamAt(s0 + (s1 - s0) * q / n, -0.5);
        plate.lineTo(p.dx, p.dy);
      }
      plate.close();
      final double ox = (seed * 37 + k * 53) % 112.0;
      c.save();
      c.translate(-ox, 0);
      c.drawPath(plate.shift(Offset(ox, 0)), crust);
      c.restore();
      final double v = lavaHash1(k, seed + 41);
      tone.color = v < 0.55
          ? Color.fromRGBO(255, 222, 196, 0.06 + 0.12 * v)
          : Color.fromRGBO(0, 0, 0, 0.06 + 0.2 * (v - 0.55));
      c.drawPath(plate, tone);
      c.drawPath(plate, shade);
    }
    c.restore();
    final Paint lip = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    c.save();
    c.translate(0, -0.6);
    lip
      ..strokeWidth = 1
      ..color = const Color(0x40806A5E);
    for (final Path p in bold) {
      c.drawPath(p, lip);
    }
    c.translate(0, 1.4);
    lip
      ..strokeWidth = 2.2
      ..color = const Color(0xE6050302);
    for (final Path p in bold) {
      c.drawPath(p, lip);
    }
    c.restore();
    c.drawRRect(
      outline.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = _rimFor(h),
    );
    return LavaCracks._(
      outline,
      bold,
      fine,
      _spreadDrips(drips, seed, w, r),
      band,
      rec.endRecording(),
    );
  }

  static LavaCracks _buildRim(double w, double h, double radius, int seed) {
    final double minSide = math.min(w, h);
    final double r = math.min(radius, minSide / 2);
    final RRect outline = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(r),
    );
    const double band = 2.2;
    final _Perimeter perim = _Perimeter(
      w,
      h,
      math.min(math.max(r, band * 1.3), minSide / 2),
    );
    final LavaRandom rnd = LavaRandom(seed * 7919 + 1);
    final List<Path> bold = <Path>[Path(), Path(), Path()];
    final List<Path> fine = <Path>[Path(), Path(), Path()];
    final double total = perim.total;
    int group(double s) => ((s / total) * 3).floor() % 3;
    double insetAt(double s) =>
        band * (0.8 + 0.35 * lavaNoise1(s / 14, seed)) + 0.35;
    final List<double> pt = List<double>.filled(4, 0);
    Offset seamAt(double s, double inset) {
      perim.at(s, pt);
      return Offset(pt[0] - pt[2] * inset, pt[1] - pt[3] * inset);
    }

    int i = 0;
    int? lastGroup;
    for (double s = 0; s <= total + 0.01; s += 3.2, i++) {
      final double ss = s > total ? total : s;
      final double jag = (lavaHash1(i, seed + 3) - 0.5) * 1.1;
      final Offset p = seamAt(ss, insetAt(ss) + jag);
      final int g = group(ss >= total ? 0 : ss);
      if (g != lastGroup) {
        if (lastGroup != null) bold[lastGroup].lineTo(p.dx, p.dy);
        bold[g].moveTo(p.dx, p.dy);
      } else {
        bold[g].lineTo(p.dx, p.dy);
      }
      lastGroup = g;
    }
    double s = rnd.range(0, 20);
    while (s < total) {
      final Offset a = seamAt(s, insetAt(s));
      final Offset m = seamAt(s + rnd.range(-2, 2), band + rnd.range(2, 3.5));
      final Offset b = seamAt(s + rnd.range(-4, 4), band + rnd.range(4, 7));
      fine[group(s)]
        ..moveTo(a.dx, a.dy)
        ..lineTo(m.dx, m.dy)
        ..lineTo(b.dx, b.dy);
      s += rnd.range(30, 64);
    }
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Paint lip = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xE6050302);
    c.translate(0, 0.8);
    for (final Path p in bold) {
      c.drawPath(p, lip);
    }
    return LavaCracks._(
      outline,
      bold,
      fine,
      const <double>[],
      band,
      rec.endRecording(),
    );
  }
}

// A rounded rectangle's border walked by arc length, clockwise from the top
// left, with the outward normal at each point.
class _Perimeter {
  _Perimeter(this.w, this.h, this.r)
    : sx = w - 2 * r,
      sy = h - 2 * r,
      arc = math.pi * r / 2 {
    total = 2 * sx + 2 * sy + 4 * arc;
  }

  final double w, h, r, sx, sy, arc;
  late final double total;

  bool isTop(double s) {
    final double m = ((s % total) + total) % total;
    return m < sx + arc * 0.6 || m > total - arc * 0.6;
  }

  bool isBottom(double s) {
    final double m = ((s % total) + total) % total;
    final double start = sx + arc + sy + arc;
    return m >= start && m <= start + sx;
  }

  void at(double s, List<double> out) {
    double m = ((s % total) + total) % total;
    void line(double px, double py, double nx, double ny) {
      out[0] = px;
      out[1] = py;
      out[2] = nx;
      out[3] = ny;
    }

    void corner(double cx, double cy, double a) {
      final double c = math.cos(a), sn = math.sin(a);
      line(cx + r * c, cy + r * sn, c, sn);
    }

    if (m < sx) return line(r + m, 0, 0, -1);
    m -= sx;
    if (m < arc) return corner(w - r, r, -math.pi / 2 + m / r);
    m -= arc;
    if (m < sy) return line(w, r + m, 1, 0);
    m -= sy;
    if (m < arc) return corner(w - r, h - r, m / r);
    m -= arc;
    if (m < sx) return line(w - r - m, h, 0, 1);
    m -= sx;
    if (m < arc) return corner(r, h - r, math.pi / 2 + m / r);
    m -= arc;
    if (m < sy) return line(0, h - r - m, -1, 0);
    m -= sy;
    if (r <= 0) return line(0, 0, -0.7071, -0.7071);
    return corner(r, r, math.pi + m / r);
  }
}

final Paint _fill = Paint()..isAntiAlias = true;
final Paint _shade = Paint();
final Paint _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final Float64List _levels = Float64List(3);
final Map<int, ui.Shader> _shadeShaders = <int, ui.Shader>{};
final Map<int, ui.Shader> _rimShaders = <int, ui.Shader>{};

ui.Shader _shadeFor(double h) => _shadeShaders.putIfAbsent(
  h.round(),
  () => ui.Gradient.linear(
    Offset.zero,
    Offset(0, h),
    const <Color>[Color(0x14FFE6CC), Color(0x00000000), Color(0x52000000)],
    const <double>[0, 0.42, 1],
  ),
);

ui.Shader _rimFor(double h) => _rimShaders.putIfAbsent(
  h.round(),
  () => ui.Gradient.linear(
    Offset.zero,
    Offset(0, math.min(h, 40)),
    const <Color>[Color(0x66705C52), Color(0x00705C52)],
  ),
);

/// The heat in a crack group at [time] seconds: a slow breath, offset per
/// group so it travels, plus the press surge.
double lavaCrackLevel(
  double heat,
  double surge,
  double time,
  int group,
  int seed,
) {
  final double phase = lavaHash1(seed, 5) * 6.283;
  final double pulse =
      0.5 + 0.5 * math.sin(6.2832 * time / 3.6 - group * 2.094 + phase);
  return (heat * (0.5 + 0.5 * pulse) + surge * 1.1).clamp(0.0, 1.3);
}

/// Strokes a crack path as glowing magma: a deep-red halo, an orange body and
/// a gold-white core, the hotter the brighter. [width] scales all three.
void lavaStrokeGlow(Canvas canvas, Path path, double level, double width) {
  if (level <= 0.01) return;
  final double lv = level > 1 ? 1 : level;
  final double over = level > 1 ? level - 1 : 0;
  _stroke
    ..strokeWidth = 5.2 * width * (1 + 0.35 * over)
    ..color = LavaHeat.color(0.42 + 0.2 * lv, 0.2 * lv + over * 0.2);
  canvas.drawPath(path, _stroke);
  _stroke
    ..strokeWidth = 2.3 * width
    ..color = LavaHeat.color(0.6 + 0.26 * lv, 0.6 * lv + 0.1);
  canvas.drawPath(path, _stroke);
  _stroke
    ..strokeWidth = 0.95 * width
    ..color = LavaHeat.color(0.8 + 0.2 * lv + over * 0.2, 0.25 + 0.75 * lv);
  canvas.drawPath(path, _stroke);
}

/// Cooled basalt crust with magma glowing through the cracks along its edge.
/// [heat] is the resting glow (0..1); [surge] is a press (0..1, may be
/// animated past 1 for a flare); [time] drives the slow pulse.
void paintLavaCrust(
  Canvas canvas,
  Rect rect, {
  required double radius,
  required double time,
  int seed = 0,
  double heat = 0.6,
  double surge = 0,
  bool disabled = false,
  LavaCrackStyle style = LavaCrackStyle.edge,
  bool body = true,
  bool hairlines = true,
}) {
  final LavaCracks k = LavaCracks.of(rect.size, radius, seed, style);
  final double h = rect.height;
  // A ring of plates carries its own crust in its decor.
  if (style == LavaCrackStyle.plates) body = false;
  canvas.save();
  canvas.translate(rect.left, rect.top);

  // The slab, its basalt offset per seed so no two controls look stamped.
  // Without a body, only the cracks are drawn, over a component's own fill.
  if (body) {
    final double ox = (seed * 37 % 128).toDouble();
    final double oy = (seed * 53 % 128).toDouble();
    canvas.translate(-ox, -oy);
    _fill
      ..shader = LavaTextures.crust
      ..color = const Color(0xFFFFFFFF);
    canvas.drawRRect(k.outline.shift(Offset(ox, oy)), _fill);
    canvas.translate(ox, oy);
    _shade.shader = _shadeFor(h);
    canvas.drawRRect(k.outline, _shade);
  }
  canvas.drawPicture(k.decor);

  if (disabled) {
    _stroke
      ..strokeWidth = 1.1
      ..color = const Color(0xFF2B2320);
    for (final Path p in k.bold) {
      canvas.drawPath(p, _stroke);
    }
    if (body) {
      _fill
        ..shader = null
        ..color = const Color(0x5A0A0706);
      canvas.drawRRect(k.outline, _fill);
    }
    canvas.restore();
    return;
  }

  final Float64List levels = _levels;
  for (int g = 0; g < 3; g++) {
    levels[g] = lavaCrackLevel(heat, surge, time, g, seed);
  }

  // Heat bleeding into the crust round the seam.
  for (int g = 0; g < 3; g++) {
    final double lv = levels[g];
    _stroke
      ..strokeWidth = k.band * 1.7
      ..color = LavaHeat.color(0.38, 0.05 * lv);
    canvas.drawPath(k.bold[g], _stroke);
    _stroke
      ..strokeWidth = k.band * 0.85
      ..color = LavaHeat.color(0.42, 0.08 * lv);
    canvas.drawPath(k.bold[g], _stroke);
  }

  for (int g = 0; g < 3; g++) {
    lavaStrokeGlow(canvas, k.bold[g], levels[g], 1.15);
    if (hairlines) {
      lavaStrokeGlow(canvas, k.fine[g], levels[g] * 0.85, 0.55);
    }
  }

  if (body) {
    _stroke
      ..strokeWidth = 1
      ..shader = _rimFor(h);
    canvas.drawRRect(k.outline.deflate(0.5), _stroke);
    _stroke.shader = null;
  }
  canvas.restore();
}
