import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/abyss/abyss_motion.dart';
import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_sprites.dart';

// Where a screen is during a transition: moved by (dx, dy), scaled about its
// centre, faded to [opacity], and sunk under [dim] of the deep's darkness
// (paint AbyssTransitions.depth over it at that amount).
typedef AbyssScreenPose = ({
  double dx,
  double dy,
  double scale,
  double opacity,
  double dim,
});

abstract final class AbyssTransitions {
  static final Paint _dim = Paint();
  static final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Path _wave = Path();
  static final AbyssSpriteBatch _batch = AbyssSpriteBatch(80);

  // The deep's darkness over a sinking screen.
  static void depth(Canvas canvas, Rect rect, double dim) {
    if (dim <= 0.004) return;
    _dim.color = const Color(0xFF010812).withValues(alpha: clamp01(dim));
    canvas.drawRect(rect, _dim);
  }

  // ---- Page transition: the old screen sinks and dims into the deep; the
  // new one rises into its place with a ripple of light across it. --------

  static const Duration pageDuration = Duration(milliseconds: 680);

  static AbyssScreenPose pageOld(double p, Size size) {
    final double e = easeInOutCubic(phaseIn(p, 0, 0.7));
    return (
      dx: 0,
      dy: size.height * 0.1 * e,
      scale: 1 - 0.1 * e,
      opacity: 1 - smoothstep(0.2, 0.55, p),
      dim: 0.9 * smoothstep(0, 0.45, p),
    );
  }

  static AbyssScreenPose pageNew(double p, Size size) {
    final double q = phaseIn(p, 0.2, 1);
    final double e = easeOutCubic(q);
    return (
      dx: 0,
      dy: size.height * 0.1 * (1 - e),
      scale: 0.98 + 0.02 * e,
      opacity: smoothstep(0, 0.25, q),
      dim: 0.45 * (1 - smoothstep(0, 0.45, q)),
    );
  }

  // The ripple of light crossing the rising screen, bottom to top. Paint over
  // the new screen, in its own frame (after its pose).
  static void pageRipple(Canvas canvas, Size size, double p) {
    final double q = phaseIn(p, 0.2, 1);
    if (q <= 0 || q >= 1) return;
    final double y = size.height * (1.04 - 1.14 * easeInOutSine(q));
    final double a = math.sin(math.pi * q);
    _crestLine(canvas, size.width, y, q * 9, a, 1);
  }

  // A wavy lit line across the width at [y]: a soft swell of light, a dark
  // trough just below, and a bright crest.
  static void _crestLine(
    Canvas canvas,
    double width,
    double y,
    double phase,
    double a,
    double amp,
  ) {
    if (a <= 0.01) return;
    void wave(double dy) {
      _wave.reset();
      for (double x = -10; x <= width + 10; x += 12) {
        final double yy =
            y +
            dy +
            amp *
                (6 * math.sin(x * 0.021 + phase) +
                    3 * math.sin(x * 0.057 - phase * 1.4));
        if (x == -10) {
          _wave.moveTo(x, yy);
        } else {
          _wave.lineTo(x, yy);
        }
      }
    }

    wave(0);
    _line
      ..strokeWidth = 34
      ..color = AbyssPalette.glow.withValues(alpha: 0.05 * a);
    canvas.drawPath(_wave, _line);
    _line
      ..strokeWidth = 12
      ..color = AbyssPalette.glow.withValues(alpha: 0.12 * a);
    canvas.drawPath(_wave, _line);
    wave(6);
    _line
      ..strokeWidth = 5
      ..color = const Color(0xFF01060C).withValues(alpha: 0.3 * a);
    canvas.drawPath(_wave, _line);
    wave(0);
    _line
      ..strokeWidth = 1.6
      ..color = AbyssPalette.glowPale.withValues(alpha: 0.8 * a);
    canvas.drawPath(_wave, _line);
  }

  // ---- Place switch: the outgoing place drifts down into the murk; the
  // incoming one glides in from the side it lies on, as a curtain of
  // plankton lights up across the screen in the same direction. -----------

  static const Duration placeDuration = Duration(milliseconds: 640);

  // [dir] is +1 when the new place lies to the right, -1 to the left.
  static AbyssScreenPose placeOld(double p, Size size, int dir) {
    final double e = easeInCubic(phaseIn(p, 0, 0.6));
    return (
      dx: -dir * 24 * e,
      dy: 18 * e,
      scale: 1 - 0.04 * e,
      opacity: 1 - smoothstep(0, 0.42, p),
      dim: 0.6 * smoothstep(0, 0.42, p),
    );
  }

  // The place arriving rises from below as it clears the murk; a crest of
  // light (placeRipple) crosses it on the way.
  static AbyssScreenPose placeNew(double p, Size size, int dir) {
    final double q = phaseIn(p, 0.2, 1);
    final double e = easeOutCubic(q);
    return (
      dx: 0,
      dy: math.min(64, size.height * 0.07) * (1 - e),
      scale: 1,
      opacity: smoothstep(0, 0.4, q),
      dim: 0.5 * (1 - smoothstep(0, 0.6, q)),
    );
  }

  // The crest crossing a rising place, bottom to top.
  static void placeRipple(Canvas canvas, Size size, double p) {
    final double q = phaseIn(p, 0.2, 1);
    if (q <= 0 || q >= 1) return;
    final double y = size.height * (1.04 - 1.14 * easeInOutSine(q));
    _crestLine(canvas, size.width, y, q * 9, math.sin(math.pi * q), 1);
  }

  static void placeSweep(Canvas canvas, Size size, double p, int dir) {
    if (p <= 0 || p >= 1) return;
    final double u = easeInOutSine(p);
    final double x = dir > 0
        ? -0.15 * size.width + 1.3 * size.width * u
        : 1.15 * size.width - 1.3 * size.width * u;
    final double a = math.sin(math.pi * p);
    // The curtain's soft body.
    final Rect band = Rect.fromCenter(
      center: Offset(x, size.height / 2),
      width: 190,
      height: size.height * 1.3,
    );
    _dim
      ..blendMode = BlendMode.plus
      ..colorFilter = ColorFilter.mode(
        AbyssPalette.glow.withValues(alpha: 0.3 * a),
        BlendMode.modulate,
      );
    canvas.drawImageRect(AbyssSprites.atlas, AbyssSprites.glowSrc, band, _dim);
    _dim
      ..blendMode = BlendMode.srcOver
      ..colorFilter = null;
    // Cells catching the light as it passes, and keeping it a moment.
    for (int i = 0; i < 70; i++) {
      final double cx = abyssHash(i, 101) * size.width;
      final double cy = abyssHash(i, 102) * size.height;
      final double passed = dir > 0 ? (x - cx) : (cx - x);
      final double f = flash(passed / 260, decay: 0.5) * a;
      if (f <= 0.02) continue;
      final Color hue = abyssHash(i, 103) < 0.12
          ? AbyssPalette.magenta
          : AbyssPalette.glow;
      _batch
        ..add(AbyssSprites.glowSrc, cx, cy, 34, abyssArgb(hue, 0.6 * f))
        ..add(
          AbyssSprites.coreSrc,
          cx,
          cy,
          4,
          abyssArgb(AbyssPalette.glowPale, f),
        );
    }
    _batch.flush(canvas);
  }
}
