import 'dart:math' as math;
import 'dart:ui';

import 'lava_noise.dart';

/// One shared crack between two plates, as a jagged polyline.
class LavaEdge {
  LavaEdge(this.points, this.a, this.b);

  /// x, y pairs.
  final List<double> points;

  /// The two sites the edge parts.
  final int a, b;

  double get midX => (points.first + points[points.length - 2]) / 2;
  double get midY => (points[1] + points.last) / 2;
}

/// Plates of crust as a Voronoi diagram of [sites] (x, y pairs) clipped to
/// [bounds], built by clipping each site's cell by the half-planes of its
/// neighbours. [cells] holds each cell's polygon (x, y pairs); [edges] holds
/// each shared edge once, jagged at about [jag] points either side.
class LavaVoronoi {
  LavaVoronoi(
    List<double> sites,
    Rect bounds, {
    double reach = 160,
    double jag = 1.1,
    double step = 4,
    int seed = 0,
  }) {
    final int n = sites.length ~/ 2;
    for (int i = 0; i < n; i++) {
      final double sx = sites[i * 2], sy = sites[i * 2 + 1];
      List<double> poly = <double>[
        bounds.left, bounds.top, //
        bounds.right, bounds.top,
        bounds.right, bounds.bottom,
        bounds.left, bounds.bottom,
      ];
      List<int> labels = <int>[-1, -1, -1, -1];
      for (int j = 0; j < n; j++) {
        if (j == i) continue;
        final double tx = sites[j * 2], ty = sites[j * 2 + 1];
        final double dx = tx - sx, dy = ty - sy;
        if (dx * dx + dy * dy > reach * reach) continue;
        final double mx = (sx + tx) / 2, my = (sy + ty) / 2;
        final double d = dx * mx + dy * my;
        final (List<double>, List<int>) out = _clip(poly, labels, dx, dy, d, j);
        poly = out.$1;
        labels = out.$2;
        if (poly.isEmpty) break;
      }
      cells.add(poly);
      final int m = poly.length ~/ 2;
      for (int k = 0; k < m; k++) {
        final int j = labels[k];
        if (j <= i) continue;
        final double x0 = poly[k * 2], y0 = poly[k * 2 + 1];
        final double x1 = poly[((k + 1) % m) * 2];
        final double y1 = poly[((k + 1) % m) * 2 + 1];
        edges.add(
          LavaEdge(
            _jagged(x0, y0, x1, y1, jag, step, seed + i * 977 + j),
            i,
            j,
          ),
        );
      }
    }
  }

  final List<List<double>> cells = <List<double>>[];
  final List<LavaEdge> edges = <LavaEdge>[];

  // Keeps the part of the polygon where (x, y) . (nx, ny) <= d; edges along
  // the cut take label [j].
  static (List<double>, List<int>) _clip(
    List<double> poly,
    List<int> labels,
    double nx,
    double ny,
    double d,
    int j,
  ) {
    final List<double> out = <double>[];
    final List<int> outLabels = <int>[];
    final int m = poly.length ~/ 2;
    for (int k = 0; k < m; k++) {
      final double px = poly[k * 2], py = poly[k * 2 + 1];
      final int q = (k + 1) % m;
      final double qx = poly[q * 2], qy = poly[q * 2 + 1];
      final double dp = nx * px + ny * py - d, dq = nx * qx + ny * qy - d;
      final bool inP = dp <= 0, inQ = dq <= 0;
      if (inP) {
        out
          ..add(px)
          ..add(py);
        outLabels.add(labels[k]);
      }
      if (inP != inQ) {
        final double t = dp / (dp - dq);
        out
          ..add(px + (qx - px) * t)
          ..add(py + (qy - py) * t);
        outLabels.add(inP ? j : labels[k]);
      }
    }
    return (out, outLabels);
  }

  static List<double> _jagged(
    double x0,
    double y0,
    double x1,
    double y1,
    double jag,
    double step,
    int seed,
  ) {
    final double dx = x1 - x0, dy = y1 - y0;
    final double len = math.sqrt(dx * dx + dy * dy);
    final int n = math.max(1, (len / step).round());
    final double px = len > 0 ? -dy / len : 0, py = len > 0 ? dx / len : 0;
    final List<double> out = <double>[x0, y0];
    for (int s = 1; s < n; s++) {
      final double t = s / n;
      final double o = (lavaHash1(s, seed) - 0.5) * 2 * jag;
      out
        ..add(x0 + dx * t + px * o)
        ..add(y0 + dy * t + py * o);
    }
    out
      ..add(x1)
      ..add(y1);
    return out;
  }
}
