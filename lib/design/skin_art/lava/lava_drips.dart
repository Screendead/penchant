import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'lava_noise.dart';
import 'lava_palette.dart';

final Paint _p = Paint()..isAntiAlias = true;
final Path _path = Path();

/// Seconds of one drip's life: swell, stretch, fall.
const double _swell = 1.9, _stretch = 0.75, _fall = 0.62;

/// Whether any drip under a control is moving at [time]; when false the
/// caller may skip painting and stop asking for frames for drips.
bool lavaDripsActive(
  List<double> anchors,
  double time,
  int seed, {
  double rate = 1,
}) {
  for (int i = 0; i < anchors.length; i++) {
    if (_phase(i, time, seed, rate) >= 0) return true;
  }
  return false;
}

// Seconds into the current drip at anchor [i], or -1 while it rests. Each
// anchor drips every 11 to 26 s (divided by [rate]) at its own offset, so
// drips stay rare and never fall in step.
double _phase(int i, double time, int seed, double rate) {
  final double period = (11 + 15 * lavaHash1(i, seed + 21)) / rate;
  final double offset = lavaHash1(i, seed + 22) * period;
  final double u = (time + offset) % period;
  return u < _swell + _stretch + _fall ? u : -1;
}

/// Molten drips forming under [rect]'s bottom edge at [anchors] (x in the
/// control's local coordinates, from LavaCracks.drips): a bead swells, its
/// neck stretches, it lets go and falls up to [fall] points, cooling from
/// orange to dark as it goes. Paints below the rect, so its parent must not
/// clip there.
void paintLavaDrips(
  Canvas canvas,
  Rect rect,
  List<double> anchors,
  double time, {
  int seed = 0,
  double rate = 1,
  double fall = 64,
  double heat = 1,
}) {
  for (int i = 0; i < anchors.length; i++) {
    final double u = _phase(i, time, seed, rate);
    if (u < 0) continue;
    final double x = rect.left + anchors[i];
    final double y0 = rect.bottom - 0.5;
    final double rMax = 2.5 + 1.3 * lavaHash1(i, seed + 23);
    if (u < _swell + _stretch) {
      final double grow = lavaEaseOutCubic(u / _swell);
      final double s = u < _swell ? 0 : (u - _swell) / _stretch;
      final double rb = rMax * grow * (1 - 0.12 * s);
      final double neck = rMax * 10 * s * s;
      _bead(canvas, x, y0, rb, rb * 1.05 + neck, 0.82 * heat, 1);
    } else {
      final double t = (u - _swell - _stretch) / _fall;
      // The stub left behind pulls back up.
      final double stub = rMax * 0.7 * (1 - t);
      if (stub > 0.3) _bead(canvas, x, y0, stub, stub * 1.2, 0.7 * heat, 1);
      final double dy = rMax * 11 + fall * t * t;
      final double cool = lavaClamp01(t * 1.15);
      final double alpha = 1 - lavaSmoothstep(0.7, 1, t);
      final double vy = 2 * fall * t;
      final double stretchY = 1 + math.min(vy / 160, 0.9);
      final Offset c = Offset(x, y0 + dy);
      final double hot = (0.85 - 0.72 * cool) * heat;
      _p.color = LavaHeat.color(hot * 0.75, 0.16 * alpha);
      canvas.drawCircle(c, rMax * 2.6, _p);
      _p.color = LavaHeat.color(hot, alpha);
      canvas.drawOval(
        Rect.fromCenter(
          center: c,
          width: rMax * 1.7,
          height: rMax * 1.7 * stretchY,
        ),
        _p,
      );
      _p.color = LavaHeat.color(math.min(1, hot + 0.15), alpha * (1 - cool));
      canvas.drawCircle(c + Offset(0, rMax * 0.25), rMax * 0.45, _p);
    }
  }
}

// A hanging bead of radius [rb] whose centre is [cy] below the edge at
// [y0], joined to the edge by a neck that thins as it stretches.
void _bead(
  Canvas canvas,
  double x,
  double y0,
  double rb,
  double cy,
  double hot,
  double alpha,
) {
  if (rb < 0.2) return;
  final double neckW = rb * 1.5;
  final double by = y0 + cy;
  final double waist = cy > rb * 2 ? rb * 0.35 : rb * 0.8;
  _path
    ..reset()
    ..moveTo(x - neckW, y0)
    ..cubicTo(
      x - neckW * 0.4,
      y0,
      x - waist,
      y0 + (by - y0) * 0.45,
      x - rb * 0.92,
      by - rb * 0.3,
    )
    ..arcToPoint(
      Offset(x + rb * 0.92, by - rb * 0.3),
      radius: Radius.circular(rb),
      largeArc: true,
      clockwise: false,
    )
    ..cubicTo(
      x + waist,
      y0 + (by - y0) * 0.45,
      x + neckW * 0.4,
      y0,
      x + neckW,
      y0,
    )
    ..close();
  _p.color = LavaHeat.color(hot * 0.7, 0.18 * alpha);
  canvas.drawCircle(Offset(x, by), rb * 2.4, _p);
  _p.color = LavaHeat.color(hot, alpha);
  canvas.drawPath(_path, _p);
  _p.color = LavaHeat.color(math.min(1, hot + 0.16), alpha);
  canvas.drawCircle(Offset(x, by + rb * 0.2), rb * 0.45, _p);
}

/// A bead of magma hanging still from an edge at [at] (on the edge), of
/// radius [radius], its centre [hang] below the edge: the resting drip of a
/// control that does not animate.
void paintLavaBead(
  Canvas canvas,
  Offset at,
  double radius, {
  double hang = 0,
  double heat = 0.8,
}) => _bead(canvas, at.dx, at.dy, radius, radius * 1.05 + hang, heat, 1);
