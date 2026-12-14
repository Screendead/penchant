import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/neon/neon_backdrop.dart';
import 'package:tracker/design/skin_art/neon/neon_palette.dart';
import 'package:tracker/design/skin_art/neon/neon_press.dart';
import 'package:tracker/design/skin_art/neon/neon_tube.dart';

// The three occasions, each a function of progress 0..1 over its length.
// Under reduce motion each is shown at progress 1, which is the rest state.
//
// Launch: out of black the stars come up, the sun rises from behind the
// horizon into place and flares along it as it clears, the grid rolls out
// toward the viewer, then the signs light.
//
// Theme switched: the screen goes dark; the tubes ignite one by one, each
// with a stutter; then the sky comes up and the grid scrolls in from the
// horizon.
//
// Entry saved: the Log button flashes, a laser runs from it to the Day
// Dial's rim, and the rim flares with a ring of light and a spray of sparks.

const double neonLaunchSeconds = 2.2;
const double neonSwitchSeconds = 2.6;
const double neonSavedSeconds = 0.95;

double _easeOutCubic(double t) => 1 - math.pow(1 - t, 3).toDouble();
double _easeOutBack(double t) {
  const double c = 1.4;
  final double x = t - 1;
  return 1 + (c + 1) * x * x * x + c * x * x;
}

/// The sky through the launch.
NeonSkyState neonLaunchSky(double p) {
  final double rise = neonSmooth(0.08, 0.72, p);
  return NeonSkyState(
    light: neonSmooth(0, 0.3, p),
    stars: neonSmooth(0.02, 0.35, p),
    sunRise: _easeOutBack(rise),
    grid: _easeOutCubic(neonSmooth(0.42, 0.85, p)),
    glint: math.max(0, math.sin(math.pi * neonSmooth(0.48, 0.82, p))),
  );
}

/// The controls' power through the launch: they light in order once the
/// sun is up, quicker than at a theme switch.
double neonLaunchPower(double p, int order, int count, {int seed = 0}) =>
    _ignite(p, order, count, from: 0.66, over: 0.22, flicker: 0.05, seed: seed);

/// How visible plain text is through the launch.
double neonLaunchText(double p) => neonSmooth(0.7, 0.95, p);

/// The sky through a theme switch: black, then up once the tubes are lit,
/// the sun rising and the grid scrolling in from the horizon.
NeonSkyState neonSwitchSky(double p) {
  final double up = neonSmooth(0.58, 0.8, p);
  return NeonSkyState(
    light: up,
    stars: neonSmooth(0.6, 0.85, p),
    sunRise: _easeOutCubic(neonSmooth(0.6, 0.92, p)),
    grid: _easeOutCubic(neonSmooth(0.66, 1, p)),
  );
}

/// A control's power through a theme switch: dark, then, in its turn among
/// count controls, a stutter (on, off, on, off) and a flash that settles.
double neonSwitchPower(double p, int order, int count, {int seed = 0}) =>
    _ignite(
      p,
      order,
      count,
      from: 0.08,
      over: 0.48,
      flicker: 0.085,
      seed: seed,
    );

/// How visible plain text is through a theme switch.
double neonSwitchText(double p) =>
    p < 0.06 ? 1 - neonSmooth(0, 0.06, p) : neonSmooth(0.5, 0.75, p);

/// How dark the screen is over everything through a theme switch: the old
/// theme goes out first.
double neonSwitchBlackout(double p) =>
    p < 0.08 ? neonSmooth(0, 0.08, p) : 1 - neonSmooth(0.55, 0.8, p);

double _ignite(
  double p,
  int order,
  int count, {
  required double from,
  required double over,
  required double flicker,
  int seed = 0,
}) {
  final double start =
      from +
      over * (count <= 1 ? 0 : order / (count - 1)) +
      (neonHash(seed * 41 + order) - 0.5) * over / math.max(1, count) * 0.8;
  final double k = (p - start) / flicker;
  if (k < 0) {
    return 0;
  }
  const List<double> stutter = <double>[0.7, 0.05, 0.95, 0.1];
  if (k < 1) {
    return stutter[(k * stutter.length).floor()];
  }
  return 1 + 0.75 * math.exp(-(k - 1) * 2.2);
}

/// The Log button's power while an entry is saved: a flash, settling.
double neonSavedLogPower(double p) => p < 0.02 ? 1 : 1 + 0.9 * math.exp(-p * 9);

/// The dial rim's power while an entry is saved: it flares as the laser hits.
double neonSavedDialPower(double p) {
  const double hit = 0.36;
  if (p < hit) {
    return 1;
  }
  return 1 + 0.8 * math.exp(-(p - hit) * 7);
}

final Paint _beam = Paint()
  ..strokeCap = StrokeCap.round
  ..blendMode = BlendMode.plus;
final Paint _ring = Paint()
  ..style = PaintingStyle.stroke
  ..blendMode = BlendMode.plus;
final Paint _wash = Paint()..blendMode = BlendMode.plus;

/// The laser and the flare, over everything. from is the Log button's
/// centre; dial and dialRadius the Day Dial's centre and rim. The beam
/// lands on the rim at the point nearest the button.
void paintNeonEntrySaved(
  Canvas canvas,
  Size size,
  double p, {
  required Offset from,
  required Offset dial,
  required double dialRadius,
  List<NeonSpark>? sparks,
}) {
  const double fire = 0.06, hit = 0.36;
  final Offset toDial = from - dial;
  final Offset to =
      dial +
      (toDial.distance == 0
          ? Offset(0, dialRadius)
          : toDial / toDial.distance * dialRadius);
  // A single soft pulse over the screen as the beam lands.
  final double flash = p < hit ? 0 : math.exp(-(p - hit) * 10) * 0.12;
  if (flash > 0.004) {
    canvas.drawRect(
      Offset.zero & size,
      _wash..color = NeonInk.pink.withValues(alpha: flash),
    );
  }
  if (p > fire) {
    final double head = _easeIn(((p - fire) / (hit - fire)).clamp(0.0, 1.0));
    final double tail = p < hit
        ? 0
        : _easeOutCubic(((p - hit) / 0.3).clamp(0.0, 1.0));
    final double fade = p < 0.62 ? 1 : 1 - neonSmooth(0.62, 0.8, p);
    final Offset a = Offset.lerp(from, to, tail)!;
    final Offset b = Offset.lerp(from, to, head)!;
    if (fade > 0 && (b - a).distance > 0.5) {
      for (final (double w, Color c, double alpha) in <(double, Color, double)>[
        (12, NeonInk.pink, 0.16),
        (5, NeonInk.pink, 0.55),
        (2.2, const Color(0xFFFFB8F0), 0.9),
        (0.9, NeonInk.white, 1),
      ]) {
        _beam
          ..strokeWidth = w
          ..color = c.withValues(alpha: alpha * fade);
        canvas.drawLine(a, b, _beam);
      }
      if (p < hit) {
        paintNeonSprite(canvas, b, 16, NeonInk.pink, 1);
      }
    }
  }
  if (p >= hit) {
    final double k = ((p - hit) / (1 - hit)).clamp(0.0, 1.0);
    final double e = _easeOutCubic(k);
    final double alpha = (1 - k) * (1 - k);
    for (final (double dr, double w, Color c) in <(double, double, Color)>[
      (0, 7, NeonInk.pink),
      (0, 2, NeonInk.white),
      (-10, 1.5, NeonInk.cyan),
    ]) {
      _ring
        ..strokeWidth = w * (1 - 0.5 * k)
        ..color = c.withValues(alpha: alpha * (w > 5 ? 0.35 : 0.85));
      canvas.drawCircle(dial, dialRadius + dr + e * 46, _ring);
    }
    paintNeonSprite(canvas, to, 26 * (1 - k), NeonInk.pink, alpha);
  }
  if (sparks != null) {
    paintNeonSparks(canvas, sparks, p * neonSavedSeconds);
  }
}

/// The sparks the laser throws where it lands, timed for paintNeonEntrySaved.
List<NeonSpark> neonSavedSparks(
  Offset from,
  Offset dial,
  double dialRadius, {
  int seed = 0,
}) {
  final Offset toDial = from - dial;
  final Offset dir = toDial.distance == 0
      ? const Offset(0, 1)
      : toDial / toDial.distance;
  final Offset to = dial + dir * dialRadius;
  final double base = math.atan2(dir.dy, dir.dx);
  return <NeonSpark>[
    for (int i = 0; i < 18; i++)
      NeonSpark(
        origin: to,
        velocity: Offset.fromDirection(
          base + (neonHash(seed * 29 + i) - 0.5) * math.pi * 1.3,
          180 + neonHash(seed * 43 + i) * 340,
        ),
        delay: 0.36 * neonSavedSeconds + neonHash(seed * 5 + i) * 0.03,
        life: 0.3 + neonHash(seed * 61 + i) * 0.35,
        color: const <Color>[NeonInk.pink, NeonInk.cyan, NeonInk.white][i % 3],
      ),
  ];
}

double _easeIn(double t) => t * t;
