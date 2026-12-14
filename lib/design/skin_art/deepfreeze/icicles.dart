import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'ice_kit.dart';
import 'ice_still.dart';

// Icicles hanging from a straight bottom edge, of varied length, with a ridge
// of refrozen meltwater along the edge they hang from. Now and then one drips
// a single droplet; dripAt says whether one is in flight, so the ticker can
// sleep between drips.
class IcicleRow {
  factory IcicleRow({
    required double left,
    required double right,
    required double y,
    required int seed,
    double maxLength = 14,
    double spacing = 7,
  }) {
    final IceRng r = IceRng(seed ^ 0x1C1);
    final double span = right - left;
    final int n = math.max(1, (span / spacing).floor());
    final Float32List d = Float32List(n * 5);
    final double p1 = r.range(0, 6.28), p2 = r.range(0, 6.28);
    int k = 0;
    for (int i = 0; i < n; i++) {
      final double x = left + (i + 0.5 + r.signed() * 0.3) * span / n;
      final double u = (x - left) / span;
      // Longer in clusters, as meltwater runs to low points.
      final double cluster =
          0.5 + 0.3 * math.sin(u * 9.0 + p1) + 0.2 * math.sin(u * 23.0 + p2);
      double len = maxLength * cluster * r.range(0.35, 1.15);
      if (r.chance(0.28)) len *= 0.25;
      // Fade the ends so the row tapers off before the corners.
      final double end = math.min(1, math.min(u, 1 - u) * 6);
      len *= 0.35 + 0.65 * end;
      if (len < 1.2) continue;
      d[k * 5] = x;
      d[k * 5 + 1] = len;
      d[k * 5 + 2] = (1.6 + len * 0.2 + r.range(0, 1.3)).clamp(1.8, 6.5);
      d[k * 5 + 3] = r.signed() * len * 0.06;
      d[k * 5 + 4] = r.range(0, 6.28);
      k++;
    }
    return IcicleRow._(
      Float32List.sublistView(d, 0, k * 5),
      k,
      left,
      right,
      y,
      seed,
      maxLength,
    );
  }

  IcicleRow._(
    this._d,
    this.count,
    this.left,
    this.right,
    this.y,
    this.seed,
    this.maxLength,
  );

  // x, length, base width, tip bend, ripple phase.
  final Float32List _d;
  final int count;
  final double left;
  final double right;
  final double y;
  final int seed;
  final double maxLength;
  final Map<bool, IceStill> _cache = <bool, IceStill>{};

  // How far below [y] the row can draw, droplets included.
  double get reach => maxLength + 2;

  void paint(Canvas canvas, IceTones tones, {double growth = 1}) {
    if (growth >= 1) {
      // An icicle is at most 1.15 of maxLength long and 6.5 pt wide.
      final IceStill still = _cache[tones.dark] ??= IceStill(
        Rect.fromLTRB(left - 6, y - 2, right + 6, y + maxLength * 1.15 + 3),
      );
      still.paint(canvas, (Canvas c) => _paint(c, tones, 1));
      return;
    }
    _paint(canvas, tones, growth);
  }

  void dispose() {
    for (final IceStill s in _cache.values) {
      s.dispose();
    }
    _cache.clear();
  }

  void _paint(Canvas canvas, IceTones t, double growth) {
    if (growth <= 0) return;
    final Paint fill = Paint()..isAntiAlias = true;
    final Paint edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = iceAlpha(t.edgeShade, t.dark ? 0.6 : 0.9);
    final Path path = Path();

    // The ridge along the edge.
    path.moveTo(left, y - 0.5);
    for (double x = left; x <= right; x += 3) {
      final double u = (x - left) / (right - left);
      final double end = math.min(1, math.min(u, 1 - u) * 8);
      final double h =
          (1.2 + 0.9 * math.sin(x * 0.37 + seed) + 0.5 * math.sin(x * 0.11)) *
          end *
          growth;
      path.lineTo(x, y + math.max(0.3, h));
    }
    path
      ..lineTo(right, y - 0.5)
      ..close();
    fill.color = t.dark ? iceAlpha(t.frost, 0.55) : iceAlpha(t.frost, 0.95);
    canvas.drawPath(path, fill);

    final double g = iceEaseOut(growth);
    for (int i = 0; i < count; i++) {
      final int o = i * 5;
      final double x = _d[o];
      final double len = _d[o + 1] * g;
      if (len < 0.8) continue;
      final double w = _d[o + 2];
      final double bend = _d[o + 3];
      final double ph = _d[o + 4];
      _icicle(path, x, y, len, w, bend, ph);
      fill.shader = Gradient.linear(
        Offset(x - w / 2, 0),
        Offset(x + w / 2, 0),
        t.dark
            ? <Color>[
                iceAlpha(t.glow, 0.35),
                iceAlpha(t.frost, 0.95),
                iceAlpha(t.glow, 0.5),
                iceAlpha(t.glow, 0.15),
              ]
            : <Color>[
                const Color(0xE08FBFDC),
                const Color(0xFFFFFFFF),
                const Color(0xF0D2E8F4),
                const Color(0xE07AAFD0),
              ],
        const <double>[0, 0.35, 0.6, 1],
      );
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edge);
      // A bright thread down the near side.
      fill
        ..shader = null
        ..color = iceAlpha(t.glint, t.dark ? 0.85 : 1);
      canvas.drawLine(
        Offset(x - w * 0.12, y + 0.5),
        Offset(x - w * 0.05 + bend * 0.6, y + len * 0.72),
        Paint()
          ..color = iceAlpha(t.glint, t.dark ? 0.8 : 0.95)
          ..strokeWidth = math.max(0.6, w * 0.16)
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  static void _icicle(
    Path path,
    double x,
    double y,
    double len,
    double w,
    double bend,
    double ph,
  ) {
    path.reset();
    const int n = 9;
    final double tipX = x + bend;
    path.moveTo(x - w / 2, y);
    for (int i = 1; i <= n; i++) {
      final double s = i / n;
      final double hw =
          w /
          2 *
          math.pow(1 - s, 0.85) *
          (1 + 0.14 * math.sin(s * len * 0.55 + ph));
      final double cx = x + bend * s * s;
      path.lineTo(cx - hw, y + len * s);
    }
    path.lineTo(tipX, y + len + 0.6);
    for (int i = n; i >= 1; i--) {
      final double s = i / n;
      final double hw =
          w /
          2 *
          math.pow(1 - s, 0.85) *
          (1 + 0.14 * math.sin(s * len * 0.55 + ph + 1.3));
      final double cx = x + bend * s * s;
      path.lineTo(cx + hw, y + len * s);
    }
    path
      ..lineTo(x + w / 2, y)
      ..close();
  }

  // Drips: a slot every [period] seconds; in some slots (by the seed) one of
  // the longer icicles swells a droplet at its tip, lets it go and it falls
  // [fall] px, fading. Returns null while nothing drips.
  ({int index, double age})? dripAt(
    double seconds, {
    double period = 11,
    double chance = 0.3,
  }) {
    if (count == 0) return null;
    // Each row keeps its own clock, so neighbours never drip together.
    final double local = seconds + (seed % 97) * 1.37;
    final int slot = (local / period).floor();
    if (iceHash(seed, slot * 3 + 1) > chance) return null;
    final double start =
        slot * period + iceHash(seed, slot * 3 + 2) * (period - dripLife);
    final double age = local - start;
    if (age < 0 || age > dripLife) return null;
    // Pick among the longest icicles, without allocating.
    final double pick = iceHash(seed, slot * 3 + 3);
    double maxLen = 0;
    for (int i = 0; i < count; i++) {
      maxLen = math.max(maxLen, _d[i * 5 + 1]);
    }
    int long = 0;
    for (int i = 0; i < count; i++) {
      if (_d[i * 5 + 1] > maxLen * 0.6) long++;
    }
    int target = (pick * long).floor().clamp(0, long - 1);
    int best = 0;
    for (int i = 0; i < count; i++) {
      if (_d[i * 5 + 1] > maxLen * 0.6 && target-- == 0) {
        best = i;
        break;
      }
    }
    return (index: best, age: age);
  }

  static const double dripLife = 1.75;

  void paintDrip(
    Canvas canvas,
    IceTones t,
    ({int index, double age}) drip, {
    double fall = 46,
  }) {
    final int o = drip.index * 5;
    final Offset tip = Offset(_d[o] + _d[o + 3], y + _d[o + 1] + 0.4);
    final double a = drip.age;
    final Paint p = Paint()..isAntiAlias = true;
    final Color water = t.dark
        ? iceAlpha(t.glow, 0.85)
        : const Color(0xE07FB8DA);
    if (a < 1.1) {
      // Swelling, then stretching as it lets go.
      final double s = iceEaseOut(iceSpan(a, 0, 0.9));
      final double stretch = iceSpan(a, 0.9, 1.1);
      final double r = 0.4 + 1.6 * s;
      final Rect drop = Rect.fromCenter(
        center: tip + Offset(0, r * (0.8 + stretch * 1.4)),
        width: r * 2 * (1 - stretch * 0.15),
        height: r * 2 * (1 + stretch * 0.6),
      );
      p.color = water;
      canvas.drawOval(drop, p);
      p.color = iceAlpha(t.glint, 0.95);
      canvas.drawCircle(drop.center + Offset(-r * 0.3, -r * 0.3), r * 0.35, p);
      return;
    }
    final double ft = a - 1.1;
    final double dy = 0.5 * 420 * ft * ft;
    if (dy > fall + 20) return;
    final double fade = 1 - iceSpan(dy, fall * 0.6, fall + 20);
    final double r = 1.9;
    final Rect drop = Rect.fromCenter(
      center: tip + Offset(0, r * 2.2 + dy),
      width: r * 1.7,
      height: r * 2.6,
    );
    p.color = iceAlpha(water, fade);
    canvas.drawOval(drop, p);
    p.color = iceAlpha(t.glint, fade);
    canvas.drawCircle(drop.center + Offset(-r * 0.25, -r * 0.4), r * 0.4, p);
  }
}
