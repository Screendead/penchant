import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/abyss/abyss_backdrop.dart';
import 'package:tracker/design/skin_art/abyss/abyss_chrome.dart';
import 'package:tracker/design/skin_art/abyss/abyss_motion.dart';
import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_press.dart';
import 'package:tracker/design/skin_art/abyss/abyss_sprites.dart';

// ---- Launch: the lights come on in the dark, one by one. ------------------
//
// Over the app as it first paints: total dark, a few stray cells kindling,
// then each anchor (a card, a button, the Log button, the dial: whatever the
// caller lists, in the order it wants them lit) catches with a flash and its
// light opens a soft hole in the dark around it; last the dark lifts from the
// whole deep. One layer for the length of the occasion, once a launch.
abstract final class AbyssLaunch {
  static const Duration duration = Duration(milliseconds: 2600);
  static final Paint _layer = Paint();
  static final Paint _dark = Paint();
  static final Paint _hole = Paint()
    ..blendMode = BlendMode.dstOut
    ..filterQuality = FilterQuality.low;
  static final AbyssSpriteBatch _batch = AbyssSpriteBatch(160);

  // When anchor [k] of [n] catches, as a fraction of the occasion.
  static double catchAt(int k, int n) =>
      n <= 1 ? 0.3 : 0.26 + 0.44 * k / (n - 1);

  // Anchor [k]'s light at [p], 0..1, with the flicker of a cell catching.
  static double anchorLight(double p, int k, int n) {
    final double age = (p - catchAt(k, n)) * duration.inMilliseconds / 1000;
    if (age <= 0) return 0;
    final double flicker = age < 0.22
        ? 0.55 + 0.45 * math.sin(age * 70 + k)
        : 1;
    return clamp01(smoothstep(0, 0.35, age) * flicker);
  }

  // How much of the deep's own light is on at [p], for the backdrop's light.
  static double deepLight(double p) => smoothstep(0.1, 0.95, p);

  static void paint(Canvas canvas, Size size, double p, List<Rect> anchors) {
    if (p >= 1) return;
    final Rect all = Offset.zero & size;
    final double secs = p * duration.inMilliseconds / 1000;
    final double dark = 1 - smoothstep(0.62, 1, p);
    if (dark > 0) {
      canvas.saveLayer(all, _layer);
      _dark.color = Color.fromRGBO(1, 4, 9, dark);
      canvas.drawRect(all, _dark);
      for (int k = 0; k < anchors.length; k++) {
        final double l = anchorLight(p, k, anchors.length);
        if (l <= 0) continue;
        final Rect r = anchors[k];
        final double grow =
            1.3 + 1.6 * smoothstep(0, 1, (p - catchAt(k, anchors.length)) * 3);
        _hole.color = Color.fromRGBO(0, 0, 0, l);
        canvas.drawImageRect(
          AbyssSprites.atlas,
          AbyssSprites.glowSrc,
          Rect.fromCenter(
            center: r.center,
            width: r.width * grow + 80,
            height: r.height * grow + 80,
          ),
          _hole,
        );
      }
      canvas.restore();
    }
    // Stray cells kindling in the dark before anything else.
    for (int i = 0; i < 34; i++) {
      final double at = 0.02 + 0.5 * abyssHash(i, 111);
      final double f = flash(secs - at * 2.6, decay: 0.9) * dark;
      if (f <= 0.01) continue;
      final double x = abyssHash(i, 112) * size.width;
      final double y = abyssHash(i, 113) * size.height;
      final Color hue = abyssHash(i, 114) < 0.1
          ? AbyssPalette.magenta
          : AbyssPalette.glow;
      _batch
        ..add(AbyssSprites.glowSrc, x, y, 30, abyssArgb(hue, 0.5 * f))
        ..add(
          AbyssSprites.coreSrc,
          x,
          y,
          4,
          abyssArgb(AbyssPalette.glowPale, f),
        );
    }
    // Each anchor's catch: a flash at its heart.
    for (int k = 0; k < anchors.length; k++) {
      final double age =
          secs - catchAt(k, anchors.length) * duration.inMilliseconds / 1000;
      final double f = flash(age, decay: 0.35);
      if (f <= 0.01) continue;
      final Rect r = anchors[k];
      _batch
        ..add(
          AbyssSprites.glowSrc,
          r.center.dx,
          r.center.dy,
          math.min(r.longestSide, 160) * 1.6,
          abyssArgb(AbyssPalette.glow, 0.45 * f),
        )
        ..add(
          AbyssSprites.flareSrc,
          r.center.dx,
          r.center.dy,
          60 * f,
          abyssArgb(AbyssPalette.glowPale, 0.8 * f),
          rotation: k * 0.4,
        );
    }
    _batch.flush(canvas);
  }
}

// ---- Theme switched: the screen floods from the top. -----------------------
//
// A waterline sweeps down with a refracting edge; above it everything is the
// deep (the new theme: clip to [above]), below it the old screen waits, a
// shadow cast just under the line. Bubbles shed from the line rise into the
// deep behind it.
abstract final class AbyssFlood {
  static const Duration duration = Duration(milliseconds: 1700);
  static final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;
  static final Path _edge = Path();
  static final AbyssSpriteBatch _batch = AbyssSpriteBatch(160);

  static double level(double p, Size size) =>
      -40 + (size.height + 80) * easeInOutCubic(p);

  static double _waveY(double x, double p, Size size) {
    final double y = level(p, size);
    // The swell is largest mid-fall and settles flat at either end.
    final double amp = 1 + 1.6 * math.sin(math.pi * clamp01(p));
    return y +
        amp *
            (6 * math.sin(x * 0.019 + p * 11) +
                3.5 * math.sin(x * 0.047 - p * 17) +
                1.5 * math.sin(x * 0.11 + p * 23));
  }

  // The flooded region above the line, written into [into] (reset first).
  static Path above(double p, Size size, Path into) {
    into.reset();
    into.moveTo(0, -1);
    into.lineTo(size.width, -1);
    for (double x = size.width; x >= -8; x -= 8) {
      into.lineTo(x, _waveY(x, p, size));
    }
    return into..close();
  }

  // Just under the line the old screen is seen through the curved front of
  // the water, as through a lens: draw the old screen again, clipped to
  // [lensBand] and scaled by [lensScale] about (width / 2, level).
  static const double lensScale = 1.08;
  static const double _lensDepth = 24;

  static Path lensBand(double p, Size size, Path into) {
    into.reset();
    for (double x = -8; x <= size.width + 8; x += 8) {
      final double y = _waveY(x, p, size);
      if (x == -8) {
        into.moveTo(x, y);
      } else {
        into.lineTo(x, y);
      }
    }
    for (double x = size.width + 8; x >= -8; x -= 8) {
      into.lineTo(x, _waveY(x, p, size) + _lensDepth);
    }
    return into..close();
  }

  static void _buildEdge(double p, Size size) {
    _edge.reset();
    for (double x = -8; x <= size.width + 8; x += 6) {
      final double y = _waveY(x, p, size);
      if (x == -8) {
        _edge.moveTo(x, y);
      } else {
        _edge.lineTo(x, y);
      }
    }
  }

  // Light bent down through the front, tinting the old screen just under the
  // line; paint on the old screen, before the deep is clipped in.
  static void paintShadow(Canvas canvas, Size size, double p) {
    if (p <= 0 || p >= 1) return;
    _buildEdge(p, size);
    // Overlapping faint bands, so the tint fades smoothly with depth.
    _line.strokeWidth = 12;
    for (double dy = 4; dy <= 64; dy += 5) {
      canvas.save();
      canvas.translate(0, dy);
      _line.color = AbyssPalette.teal.withValues(alpha: 0.04 * (1 - dy / 70));
      canvas.drawPath(_edge, _line);
      canvas.restore();
    }
  }

  // The line itself, its light, and the bubbles; paint last.
  static void paintEdge(Canvas canvas, Size size, double p) {
    if (p <= 0 || p >= 1) return;
    final double secs = p * duration.inMilliseconds / 1000;
    _buildEdge(p, size);
    // Light gathered just behind the front, as through a lens.
    canvas.save();
    canvas.translate(0, -14);
    _line
      ..strokeWidth = 30
      ..color = AbyssPalette.glow.withValues(alpha: 0.10);
    canvas.drawPath(_edge, _line);
    canvas.restore();
    // The meniscus: a dark band of bent light under a bright crest.
    canvas.save();
    canvas.translate(0, 4.5);
    _line
      ..strokeWidth = 4
      ..color = const Color(0x3301101C);
    canvas.drawPath(_edge, _line);
    canvas.restore();
    _line
      ..strokeWidth = 10
      ..color = AbyssPalette.glow.withValues(alpha: 0.25);
    canvas.drawPath(_edge, _line);
    _line
      ..strokeWidth = 2.2
      ..color = AbyssPalette.glowPale.withValues(alpha: 0.95);
    canvas.drawPath(_edge, _line);
    canvas.save();
    canvas.translate(0, -6);
    _line
      ..strokeWidth = 1
      ..color = AbyssPalette.glowPale.withValues(alpha: 0.35);
    canvas.drawPath(_edge, _line);
    canvas.restore();

    // Bubbles shed where the line passed, rising behind it.
    for (int i = 0; i < 70; i++) {
      final double born = 0.04 + 0.86 * abyssHash(i, 121);
      final double age = secs - born * duration.inMilliseconds / 1000;
      const double life = 0.9;
      if (age <= 0 || age >= life) continue;
      final double x = abyssHash(i, 122) * size.width;
      final double y0 = _waveY(x, born, size) - 4;
      final double y = y0 - (40 * age + 90 * age * age);
      final double s = 3 + 7 * abyssHash(i, 123);
      final double a = smoothstep(0, 0.08, age) * (1 - age / life);
      _batch
        ..add(
          AbyssSprites.bubbleSrc,
          x + 4 * math.sin(age * 9 + i),
          y,
          s * 2,
          abyssArgb(AbyssPalette.glowPale, 0.85 * a),
        )
        ..add(
          AbyssSprites.glowSrc,
          x,
          y,
          s * 3,
          abyssArgb(AbyssPalette.glow, 0.2 * a),
        );
    }
    // Sparks of light running along the crest.
    for (int i = 0; i < 24; i++) {
      final double x =
          ((abyssHash(i, 124) + secs * (0.08 + 0.1 * abyssHash(i, 125))) % 1) *
          size.width;
      final double y = _waveY(x, p, size);
      final double tw = 0.5 + 0.5 * math.sin(secs * 13 + i * 2.1);
      _batch
        ..add(
          AbyssSprites.glowSrc,
          x,
          y,
          22,
          abyssArgb(AbyssPalette.glow, 0.45 * tw),
        )
        ..add(
          AbyssSprites.coreSrc,
          x,
          y,
          3.2,
          abyssArgb(AbyssPalette.glowPale, tw),
        );
    }
    _batch.flush(canvas);
  }
}

// ---- Entry saved: a bloom of glowing plankton from the Log button. --------
abstract final class AbyssBloom {
  static const Duration duration = Duration(milliseconds: 2900);
  static final Paint _ring = Paint()..style = PaintingStyle.stroke;

  // The plankton thrown out of [origin] at [now] (seconds); draw them with
  // AbyssPress.paintParticles. Hand [pulse] to the backdrop as well, so the
  // whole deep answers.
  static List<AbyssParticle> spawn(Offset origin, double now, {int seed = 0}) {
    final math.Random r = math.Random(4421 + seed);
    return <AbyssParticle>[
      for (int i = 0; i < 90; i++)
        () {
          final double a =
              -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.5;
          final double speed =
              170 + 430 * math.pow(r.nextDouble(), 0.7).toDouble();
          final double c = r.nextDouble();
          return AbyssParticle(
            kind: AbyssParticleKind.bloom,
            origin: origin,
            velocity: Offset(math.cos(a), math.sin(a)) * speed,
            born: now,
            delay: r.nextDouble() * 0.12,
            life: 1.5 + 1.3 * r.nextDouble(),
            size: 2.2 + 3.6 * math.pow(r.nextDouble(), 1.5),
            seed: seed * 101 + i,
            color: c < 0.1
                ? AbyssPalette.magenta
                : (c < 0.18
                      ? AbyssPalette.violet
                      : (c < 0.4 ? AbyssPalette.teal : AbyssPalette.glow)),
          );
        }(),
    ];
  }

  static AbyssPulse pulse(Offset origin, double now) =>
      AbyssPulse(origin, now, strength: 1.4);

  // The flash at the Log button: a glow, and two rings of light leaving it.
  static void paintFlash(Canvas canvas, Offset origin, double seconds) {
    if (seconds < 0) return;
    final double f = flash(seconds, decay: 0.3);
    if (f > 0.01) {
      AbyssChrome.glowOval(
        canvas,
        Rect.fromCircle(center: origin, radius: 45 + 30 * f),
        AbyssPalette.glow,
        0.6 * f,
      );
    }
    for (int i = 0; i < 2; i++) {
      final double u = (seconds - i * 0.12) / 0.7;
      if (u <= 0 || u >= 1) continue;
      final double r = 20 + 120 * easeOutCubic(u);
      final double a = math.pow(1 - u, 1.5).toDouble();
      _ring
        ..strokeWidth = 8
        ..color = AbyssPalette.glow.withValues(alpha: 0.14 * a);
      canvas.drawCircle(origin, r, _ring);
      _ring
        ..strokeWidth = 1.4
        ..color = AbyssPalette.glowPale.withValues(alpha: 0.8 * a);
      canvas.drawCircle(origin, r, _ring);
    }
  }
}
