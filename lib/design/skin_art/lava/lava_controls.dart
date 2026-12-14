import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_crust.dart';
import 'lava_drips.dart';
import 'lava_noise.dart';
import 'lava_palette.dart';
import 'lava_textures.dart';

// Chrome for every control, as pure painters: give them the control's rect,
// the theme clock in seconds, the press amount (0 at rest, 1 held; the press
// animation in lava_press.dart may drive it past 1 for a flare) and a seed
// (any stable int per control, e.g. its key's hash) so each control's cracks
// are its own and stay put.

final Paint _fill = Paint()..isAntiAlias = true;
final Paint _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Places a sprite into raw atlas buffers at index [i], centred on (x, y).
void lavaAtlasPut(
  Float32List transforms,
  Float32List rects,
  int i,
  Rect sprite,
  double x,
  double y,
  double scale,
  double rotation,
) {
  final double sc = math.cos(rotation) * scale, ss = math.sin(rotation) * scale;
  final double ax = sprite.width / 2, ay = sprite.height / 2;
  final int o = i * 4;
  transforms[o] = sc;
  transforms[o + 1] = ss;
  transforms[o + 2] = x - sc * ax + ss * ay;
  transforms[o + 3] = y - ss * ax - sc * ay;
  rects[o] = sprite.left;
  rects[o + 1] = sprite.top;
  rects[o + 2] = sprite.right;
  rects[o + 3] = sprite.bottom;
}

// Fills [path] (in local coordinates) with the molten texture, flowing along
// x at [speed] points a second.
void _moltenFill(Canvas canvas, Path path, double time, double speed) {
  final double ox = (time * speed) % LavaTextures.moltenTile.width;
  final double oy = (time * speed * 0.17) % LavaTextures.moltenTile.height;
  canvas.translate(-ox, -oy);
  _fill
    ..shader = LavaTextures.molten
    ..color = const Color(0xFFFFFFFF);
  canvas.drawPath(path.shift(Offset(ox, oy)), _fill);
  canvas.translate(ox, oy);
  _fill.shader = null;
}

final LinkedHashMap<(double, double, double, int), _Fissure> _fissures =
    LinkedHashMap<(double, double, double, int), _Fissure>();

// The molten opening of a filled button: its jagged edge and the cracks
// that run from it out through the crust to the rim.
class _Fissure {
  _Fissure(this.opening, this.cracks, this.core, this.drips);
  final Path opening;
  final Path cracks;
  final ui.Shader core;
  final List<double> drips;

  static _Fissure of(double w, double h, double r, int seed) {
    final (double, double, double, int) key = (w, h, r, seed);
    final _Fissure? hit = _fissures.remove(key);
    if (hit != null) return _fissures[key] = hit;
    final _Fissure built = _build(w, h, r, seed);
    _fissures[key] = built;
    if (_fissures.length > 48) _fissures.remove(_fissures.keys.first);
    return built;
  }

  static _Fissure _build(double w, double h, double r, int seed) {
    const double inset = 3.4;
    final double ir = math.max(0, r - inset);
    final double iw = w - 2 * inset, ih = h - 2 * inset;
    final double sx = iw - 2 * ir, sy = ih - 2 * ir, arc = math.pi * ir / 2;
    final double total = 2 * sx + 2 * sy + 4 * arc;
    final Path opening = Path();
    final Path cracks = Path();
    final List<double> pt = List<double>.filled(4, 0);
    void at(double s) {
      double m = s % total;
      void put(double x, double y, double nx, double ny) {
        pt[0] = x + inset;
        pt[1] = y + inset;
        pt[2] = nx;
        pt[3] = ny;
      }

      void corner(double cx, double cy, double a) => put(
        cx + ir * math.cos(a),
        cy + ir * math.sin(a),
        math.cos(a),
        math.sin(a),
      );
      if (m < sx) return put(ir + m, 0, 0, -1);
      m -= sx;
      if (m < arc) return corner(iw - ir, ir, -math.pi / 2 + m / ir);
      m -= arc;
      if (m < sy) return put(iw, ir + m, 1, 0);
      m -= sy;
      if (m < arc) return corner(iw - ir, ih - ir, m / ir);
      m -= arc;
      if (m < sx) return put(iw - ir - m, ih, 0, 1);
      m -= sx;
      if (m < arc) return corner(ir, ih - ir, math.pi / 2 + m / ir);
      m -= arc;
      if (m < sy) return put(0, ih - ir - m, -1, 0);
      m -= sy;
      return corner(ir, ir, math.pi + m / ir);
    }

    int i = 0;
    for (double s = 0; s < total; s += 2.6, i++) {
      at(s);
      final double jag =
          1.7 * lavaNoise1(s / 7, seed + 1) + 0.6 * lavaHash1(i, seed + 2);
      final double x = pt[0] - pt[2] * jag, y = pt[1] - pt[3] * jag;
      if (i == 0) {
        opening.moveTo(x, y);
      } else {
        opening.lineTo(x, y);
      }
    }
    opening.close();
    final LavaRandom rnd = LavaRandom(seed + 5);
    for (double s = rnd.range(0, 20); s < total; s += rnd.range(22, 46)) {
      at(s);
      // Angled, kinked, and not every one reaches the rim.
      final double tx = -pt[3], ty = pt[2];
      final double lean = rnd.gauss() * 1.6;
      final double reach = rnd.next() < 0.45 ? rnd.range(0.4, 0.7) : 1.05;
      final double mx = pt[0] + pt[2] * inset * 0.45 * reach + tx * lean * 0.5;
      final double my = pt[1] + pt[3] * inset * 0.45 * reach + ty * lean * 0.5;
      final double ex = pt[0] + pt[2] * inset * reach + tx * lean;
      final double ey = pt[1] + pt[3] * inset * reach + ty * lean;
      cracks
        ..moveTo(pt[0], pt[1])
        ..lineTo(mx + rnd.range(-0.6, 0.6), my + rnd.range(-0.6, 0.6))
        ..lineTo(ex, ey);
    }
    final ui.Shader core = ui.Gradient.linear(
      Offset(0, inset),
      Offset(0, h - inset),
      const <Color>[
        Color(0x00FFF3D6),
        Color(0xA6FFF3D6),
        Color(0x8CFFE7B0),
        Color(0x00FFE7B0),
      ],
      const <double>[0, 0.42, 0.62, 1],
    );
    // A drip or two forms under the pool, away from the rounded ends.
    final List<double> drips = <double>[
      if (w - 2 * r > 16)
        r + (w - 2 * r) * (0.15 + 0.3 * lavaHash1(1, seed + 9)),
      if (w - 2 * r > 60)
        r + (w - 2 * r) * (0.6 + 0.3 * lavaHash1(2, seed + 9)),
    ];
    return _Fissure(opening, cracks, core, drips);
  }
}

/// The primary, filled button: the crust split open along its length on a
/// pool of flowing magma veined with cooler skin, gold-white at its core so
/// the dark label reads. Pressed, the pool flares white and the cracks
/// through the crust surge.
void paintLavaFilledButton(
  Canvas canvas,
  Rect rect, {
  required double time,
  double press = 0,
  bool disabled = false,
  int seed = 0,
  double? radius,
  bool drips = true,
}) {
  final double r = radius ?? rect.height / 2;
  if (disabled) {
    paintLavaCrust(
      canvas,
      rect,
      radius: r,
      time: time,
      seed: seed,
      disabled: true,
    );
    return;
  }
  final double w = rect.width, h = rect.height;
  final _Fissure f = _Fissure.of(w, h, r, seed);
  final RRect body = RRect.fromRectAndRadius(
    Rect.fromLTWH(0, 0, w, h),
    Radius.circular(r),
  );
  canvas.save();
  canvas.translate(rect.left, rect.top);

  final double ox = (seed * 41 % 128).toDouble();
  canvas.translate(-ox, 0);
  _fill
    ..shader = LavaTextures.crust
    ..color = const Color(0xFFFFFFFF);
  canvas.drawRRect(body.shift(Offset(ox, 0)), _fill);
  canvas.translate(ox, 0);

  final double breath =
      0.5 + 0.5 * math.sin(6.2832 * time / 3.6 + lavaHash1(seed, 5) * 6.283);
  final double hot = (0.7 + 0.3 * breath + press).clamp(0.0, 1.6);

  // Heat glowing out onto the crust round the opening.
  _stroke
    ..strokeWidth = 6.5
    ..color = LavaHeat.color(0.5, 0.22 + 0.2 * hot);
  canvas.drawPath(f.opening, _stroke);

  _moltenFill(canvas, f.opening, time, 7 + 10 * press);
  _fill.shader = f.core;
  canvas.drawPath(f.opening, _fill);
  _fill.shader = null;
  if (press > 0) {
    _fill.color = LavaInk.goldWhite.withValues(
      alpha: (0.42 * press).clamp(0.0, 0.7),
    );
    canvas.drawPath(f.opening, _fill);
  }

  // The meniscus where magma meets crust, and the cracks out to the rim.
  _stroke
    ..strokeWidth = 1.1
    ..color = LavaHeat.color(0.82 + 0.12 * math.min(hot, 1));
  canvas.drawPath(f.opening, _stroke);
  lavaStrokeGlow(canvas, f.cracks, 0.45 + 0.35 * breath + press, 0.6);
  canvas.restore();
  if (drips) {
    paintLavaDrips(canvas, rect, f.drips, time, seed: seed, rate: 0.8);
  }
}

/// The secondary, outlined button: a basalt slab whose outline is one
/// unbroken crack of glowing magma, now and then dripping.
void paintLavaOutlinedButton(
  Canvas canvas,
  Rect rect, {
  required double time,
  double press = 0,
  bool disabled = false,
  int seed = 0,
  double? radius,
  bool drips = true,
}) {
  final double r = radius ?? rect.height / 2;
  paintLavaCrust(
    canvas,
    rect,
    radius: r,
    time: time,
    seed: seed,
    heat: 0.8,
    surge: press,
    disabled: disabled,
    style: LavaCrackStyle.rim,
  );
  if (drips && !disabled) {
    paintLavaDrips(
      canvas,
      rect,
      LavaCracks.of(rect.size, r, seed, LavaCrackStyle.rim).drips,
      time,
      seed: seed,
      rate: 0.6,
      fall: 44,
      heat: 0.85,
    );
  }
}

/// Heat welling up inside a control's own shape on a press: soft rings of
/// glow, strongest at [press] 1.
void paintLavaHeatPool(Canvas canvas, Rect rect, double press) {
  final double p = math.min(press, 1.4);
  for (int i = 0; i < 4; i++) {
    final double k = 1 - i * 0.2;
    _fill.color = LavaHeat.color(0.45 + 0.1 * i, 0.08 * p);
    canvas.drawOval(
      Rect.fromCenter(
        center: rect.center,
        width: rect.width * (0.5 + 0.5 * k),
        height: rect.height * (0.5 + 0.5 * k),
      ),
      _fill,
    );
  }
}

final Path _underline = Path();

/// The quiet text button: at rest a faint ember line smoulders under the
/// label; pressed, a pool of heat wells up behind it and the line flares.
void paintLavaTextButton(
  Canvas canvas,
  Rect rect, {
  required double time,
  double press = 0,
  bool disabled = false,
  int seed = 0,
}) {
  if (disabled) return;
  final Offset c = rect.center;
  if (press > 0.01) {
    final double p = math.min(press, 1.4);
    for (int i = 0; i < 4; i++) {
      final double k = 1 - i * 0.2;
      _fill.color = LavaHeat.color(0.45 + 0.1 * i, 0.07 * p);
      canvas.drawOval(
        Rect.fromCenter(
          center: c,
          width: rect.width * (0.6 + 0.5 * k),
          height: rect.height * (0.55 + 0.5 * k),
        ),
        _fill,
      );
    }
  }
  final double breath =
      0.5 + 0.5 * math.sin(6.2832 * time / 3.6 + lavaHash1(seed, 5) * 6.283);
  final double half = rect.width * (0.18 + 0.2 * math.min(press, 1));
  final double y = rect.bottom - rect.height * 0.2;
  _underline.reset();
  const int steps = 12;
  for (int i = 0; i <= steps; i++) {
    final double x = c.dx - half + 2 * half * i / steps;
    final double dy = (lavaHash1(i, seed + 7) - 0.5) * 1.2;
    if (i == 0) {
      _underline.moveTo(x, y + dy);
    } else {
      _underline.lineTo(x, y + dy);
    }
  }
  lavaStrokeGlow(canvas, _underline, 0.18 + 0.12 * breath + press, 0.7);
}

final Map<int, ui.Shader> _domes = <int, ui.Shader>{};

/// A round button (an icon button or the circle button): a basalt pebble
/// with a broken ring of glowing cracks and hairlines running in toward its
/// middle, lit from above.
void paintLavaRoundButton(
  Canvas canvas,
  Rect rect, {
  required double time,
  double press = 0,
  bool disabled = false,
  int seed = 0,
}) {
  final double d = math.min(rect.width, rect.height);
  final Rect sq = Rect.fromCenter(center: rect.center, width: d, height: d);
  paintLavaCrust(
    canvas,
    sq,
    radius: d / 2,
    time: time,
    seed: seed,
    heat: 0.62,
    surge: press,
    disabled: disabled,
    style: LavaCrackStyle.radial,
  );
  _fill.shader = _domes.putIfAbsent(
    d.round(),
    () => ui.Gradient.radial(Offset(d * 0.36, d * 0.3), d * 0.6, const <Color>[
      Color(0x1FFFE6CC),
      Color(0x00FFE6CC),
    ]),
  );
  canvas.save();
  canvas.translate(sq.left, sq.top);
  canvas.drawCircle(Offset(d / 2, d / 2), d / 2, _fill);
  canvas.restore();
  _fill.shader = null;
}

/// A card: a slab of crust, cracked round its edge, magma breathing through,
/// with the odd drip forming under it.
void paintLavaCard(
  Canvas canvas,
  Rect rect, {
  required double time,
  double radius = 20,
  int seed = 0,
  double press = 0,
  bool drips = true,
}) {
  paintLavaCrust(
    canvas,
    rect,
    radius: radius,
    time: time,
    seed: seed,
    heat: 0.6,
    surge: press,
    style: LavaCrackStyle.plates,
  );
  if (drips) {
    paintLavaDrips(
      canvas,
      rect,
      LavaCracks.of(rect.size, radius, seed, LavaCrackStyle.plates).drips,
      time,
      seed: seed,
    );
  }
}

final Map<(double, double, int), Path> _fronts =
    <(double, double, int), Path>{};

// The top edge of a slab as a live flow front: a wavering line of magma
// just inside the rim, from one top corner to the other.
void _flowFront(
  Canvas canvas,
  Rect rect,
  double radius,
  int seed,
  double level,
) {
  final Path front = _fronts.putIfAbsent((rect.width, radius, seed), () {
    final Path p = Path();
    final double w = rect.width;
    final double r = math.min(radius, rect.height / 2);
    const double inset = 1.6;
    int i = 0;
    // Down the left corner's upper half, across, and up into the right one.
    for (double a = math.pi * 1.25; a <= math.pi * 1.5 + 1e-6; a += 0.08, i++) {
      final Offset q = Offset(
        r + math.cos(a) * (r - inset),
        r + math.sin(a) * (r - inset),
      );
      if (i == 0) {
        p.moveTo(q.dx, q.dy);
      } else {
        p.lineTo(q.dx, q.dy);
      }
    }
    for (double x = r; x <= w - r; x += 4, i++) {
      p.lineTo(x, inset + 0.9 * (lavaNoise1(x / 9, seed + 5) - 0.5));
    }
    for (double a = math.pi * 1.5; a <= math.pi * 1.75 + 1e-6; a += 0.08) {
      p.lineTo(
        w - r + math.cos(a) * (r - inset),
        r + math.sin(a) * (r - inset),
      );
    }
    if (_fronts.length > 24) _fronts.remove(_fronts.keys.first);
    return p;
  });
  canvas.save();
  canvas.translate(rect.left, rect.top);
  lavaStrokeGlow(canvas, front, level, 1);
  canvas.restore();
}

final Path _vent = Path();

/// The place bar: a floating slab with a live seam along its top like a
/// flow front, a glowing vent round the place shown, and drips forming on
/// its underside. [selected] may be fractional while the vent slides.
void paintLavaPlaceBar(
  Canvas canvas,
  Rect rect, {
  required double time,
  required int count,
  required double selected,
  double? radius,
  int seed = 0,
}) {
  final double r = radius ?? rect.height / 2;
  paintLavaCrust(
    canvas,
    rect,
    radius: r,
    time: time,
    seed: seed,
    heat: 0.75,
    style: LavaCrackStyle.topSeam,
  );
  paintLavaPlaceBarEdge(
    canvas,
    rect,
    time: time,
    radius: r,
    seed: seed,
    body: false,
  );
  final double slot = rect.width / count;
  paintLavaVent(
    canvas,
    Rect.fromLTWH(rect.left + slot * selected, rect.top, slot, rect.height),
    time: time,
    seed: seed,
  );
}

/// The place bar's dressing over its own body: cracks along its top, the
/// flow front, and (while it animates) drips from its underside.
void paintLavaPlaceBarEdge(
  Canvas canvas,
  Rect rect, {
  required double time,
  double? radius,
  int seed = 0,
  bool drips = true,
  bool body = true,
  double surge = 0,
}) {
  final double r = radius ?? rect.height / 2;
  if (!body) {
    paintLavaCrust(
      canvas,
      rect,
      radius: r,
      time: time,
      seed: seed,
      heat: 0.75,
      surge: surge,
      style: LavaCrackStyle.topSeam,
      body: false,
      hairlines: false,
    );
  }
  _flowFront(canvas, rect, r, seed, lavaCrackLevel(0.75, surge, time, 1, seed));
  if (drips) {
    paintLavaDrips(
      canvas,
      rect,
      LavaCracks.of(rect.size, r, seed, LavaCrackStyle.topSeam).drips,
      time,
      seed: seed,
      rate: 2.4,
      fall: 52,
    );
  }
}

/// The glowing vent ringing the place shown, [slot] the place's button.
void paintLavaVent(
  Canvas canvas,
  Rect slot, {
  required double time,
  int seed = 0,
}) {
  final Offset c = slot.center;
  final double rx = math.min(slot.width * 0.5, 44), ry = slot.height * 0.5;
  final double breath = 0.5 + 0.5 * math.sin(6.2832 * time / 2.8);
  for (int i = 0; i < 3; i++) {
    _fill.color = LavaHeat.color(0.36 + 0.06 * i, 0.12 + 0.03 * breath);
    canvas.drawOval(
      Rect.fromCenter(
        center: c,
        width: 2 * rx * (1 - i * 0.22),
        height: 2 * ry * (1 - i * 0.22),
      ),
      _fill,
    );
  }
  _vent.reset();
  const int steps = 36;
  for (int i = 0; i <= steps; i++) {
    final double a = 6.2832 * i / steps;
    final double j = 1 + 0.07 * (lavaHash1(i % steps, seed + 61) - 0.5);
    final Offset p = c + Offset(math.cos(a) * rx * j, math.sin(a) * ry * j);
    if (i == 0) {
      _vent.moveTo(p.dx, p.dy);
    } else {
      _vent.lineTo(p.dx, p.dy);
    }
  }
  lavaStrokeGlow(canvas, _vent, 0.75 + 0.25 * breath, 0.8);
}

final Map<int, Path> _logRims = <int, Path>{};

/// Over the Log button's own disc: the jagged meniscus where its magma meets
/// the crust, flaring on a press.
void paintLavaLogRim(
  Canvas canvas,
  Offset center,
  double radius, {
  required double time,
  double press = 0,
  int seed = 0,
}) {
  final Path rim = _logRims.putIfAbsent(
    (radius * 4).round() ^ (seed << 12),
    () {
      final Path p = Path();
      const int steps = 44;
      for (int i = 0; i <= steps; i++) {
        final double a = 6.2832 * i / steps;
        final double j =
            radius - 0.8 + 1.1 * (lavaNoise1(i / 3, seed + 71) - 0.5);
        final Offset q = Offset(math.cos(a) * j, math.sin(a) * j);
        if (i == 0) {
          p.moveTo(q.dx, q.dy);
        } else {
          p.lineTo(q.dx, q.dy);
        }
      }
      return p;
    },
  );
  final double breath = 0.5 + 0.5 * math.sin(6.2832 * time / 2.4);
  canvas.save();
  canvas.translate(center.dx, center.dy);
  lavaStrokeGlow(canvas, rim, 0.7 + 0.2 * breath + press, 0.75);
  canvas.restore();
}

final Map<int, ui.Shader> _logCores = <int, ui.Shader>{};
final Map<int, Path> _logOpenings = <int, Path>{};

/// The Log button: a small cone of crust round an open vent of magma, the
/// core gold-white under the dark plus, cracks radiating through the cone,
/// a halo breathing round it. It runs hotter than anything else on screen.
void paintLavaLogButton(
  Canvas canvas,
  Offset center,
  double radius, {
  required double time,
  double press = 0,
  int seed = 0,
}) {
  final double breath = 0.5 + 0.5 * math.sin(6.2832 * time / 2.4);
  final double p = math.min(press, 1.5);
  for (int i = 0; i < 4; i++) {
    _fill.color = LavaHeat.color(
      0.42 + 0.05 * i,
      0.05 + 0.025 * breath + 0.05 * p,
    );
    canvas.drawCircle(center, radius * (1.85 - i * 0.17 + 0.12 * p), _fill);
  }
  final Rect bounds = Rect.fromCircle(center: center, radius: radius);
  paintLavaCrust(
    canvas,
    bounds,
    radius: radius,
    time: time,
    seed: seed,
    heat: 0.9,
    surge: press,
    style: LavaCrackStyle.radial,
  );
  final double core = radius * 0.64;
  final int key = (radius * 4).round() ^ (seed << 12);
  final Path opening = _logOpenings.putIfAbsent(key, () {
    final Path path = Path();
    const int steps = 40;
    for (int i = 0; i < steps; i++) {
      final double a = 6.2832 * i / steps;
      final double j =
          core * (1 + 0.06 * (lavaNoise1(i / 3, seed + 71) - 0.5) * 2);
      final Offset q = Offset(
        radius + math.cos(a) * j,
        radius + math.sin(a) * j,
      );
      if (i == 0) {
        path.moveTo(q.dx, q.dy);
      } else {
        path.lineTo(q.dx, q.dy);
      }
    }
    return path..close();
  });
  canvas.save();
  canvas.translate(bounds.left, bounds.top);
  _stroke
    ..strokeWidth = 5
    ..color = LavaHeat.color(0.5, 0.35 + 0.2 * breath);
  canvas.drawPath(opening, _stroke);
  // The magma turns slowly in the vent.
  canvas.save();
  canvas.translate(radius, radius);
  canvas.rotate(time * 0.12);
  canvas.translate(-radius, -radius);
  _moltenFill(canvas, opening, time, 4);
  canvas.restore();
  _fill.shader = _logCores.putIfAbsent(
    (radius * 4).round(),
    () => ui.Gradient.radial(
      Offset(radius, radius),
      core,
      const <Color>[Color(0xF2FFF3D6), Color(0xB3FFE08A), Color(0x00FFB23D)],
      const <double>[0, 0.55, 1],
    ),
  );
  canvas.drawPath(opening, _fill);
  _fill.shader = null;
  if (p > 0) {
    _fill.color = LavaInk.goldWhite.withValues(alpha: 0.5 * math.min(p, 1));
    canvas.drawPath(opening, _fill);
  }
  _stroke
    ..strokeWidth = 1.4
    ..color = LavaHeat.color(0.95);
  canvas.drawPath(opening, _stroke);
  canvas.restore();
}

final Map<int, Path> _grabbers = <int, Path>{};

/// A sheet: a slab of crust whose top edge is a live flow front, with a
/// glowing slit for its grab handle.
void paintLavaSheet(
  Canvas canvas,
  Rect rect, {
  required double time,
  double radius = 24,
  int seed = 0,
  bool handle = true,
  bool body = true,
  double surge = 0,
}) {
  paintLavaCrust(
    canvas,
    rect,
    radius: radius,
    time: time,
    seed: seed,
    heat: 0.85,
    surge: surge,
    style: LavaCrackStyle.topSeam,
    body: body,
    hairlines: body,
  );
  _flowFront(
    canvas,
    rect,
    radius,
    seed,
    lavaCrackLevel(0.9, surge, time, 1, seed),
  );
  if (!handle) return;
  final Path slit = _grabbers.putIfAbsent(seed, () {
    final Path p = Path();
    const int steps = 10;
    for (int i = 0; i <= steps; i++) {
      final double x = -20 + 40 * i / steps;
      final double y = (lavaHash1(i, seed + 81) - 0.5) * 1.2;
      if (i == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    return p;
  });
  canvas.save();
  canvas.translate(rect.center.dx, rect.top + 9);
  final double breath = 0.5 + 0.5 * math.sin(6.2832 * time / 3.2);
  _stroke
    ..strokeWidth = 7
    ..color = const Color(0xF0050302);
  canvas.drawPath(slit, _stroke);
  lavaStrokeGlow(canvas, slit, 0.85 + 0.25 * breath, 1.5);
  canvas.restore();
}
