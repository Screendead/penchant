import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:tracker/design/skin_art/abyss/abyss_backdrop.dart';
import 'package:tracker/design/skin_art/abyss/abyss_motion.dart';
import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_sprites.dart';

enum AbyssParticleKind { bubble, spark, bloom }

// One particle, its whole life a function of the clock: nothing is stepped,
// so any frame can be drawn at any time and a list needs no ticking.
@immutable
class AbyssParticle {
  const AbyssParticle({
    required this.kind,
    required this.origin,
    required this.velocity,
    required this.born,
    required this.life,
    required this.size,
    required this.seed,
    this.delay = 0,
    this.color = AbyssPalette.glow,
  });

  final AbyssParticleKind kind;
  final Offset origin;
  // Points a second at birth.
  final Offset velocity;
  final double born;
  final double life;
  final double size;
  final int seed;
  // Seconds after [born] before it shows (a spark waits for the wave).
  final double delay;
  final Color color;

  double ageAt(double now) => now - born - delay;
  bool aliveAt(double now) => ageAt(now) < life;

  Offset positionAt(double now) {
    final double age = math.max(0, ageAt(now));
    switch (kind) {
      case AbyssParticleKind.bubble:
        // Rising faster as it goes, rocking side to side.
        final double rock =
            math.sin(age * (7 + 3 * abyssHash(seed, 91)) + seed) *
            (1.5 + 2.5 * math.sqrt(age));
        return origin +
            Offset(
              velocity.dx * age + rock,
              velocity.dy * age - 34 * age * age,
            );
      case AbyssParticleKind.spark:
        return origin + velocity * age;
      case AbyssParticleKind.bloom:
        // Thrown out, slowed by the water, then drifting up.
        const double drag = 1.7;
        final double k = (1 - math.exp(-drag * age)) / drag;
        return origin + velocity * k + Offset(0, -26 * age * age);
    }
  }
}

// What a press does in Abyss: the control squishes like a jelly and its light
// gathers; rings ripple out from the touch across the control and beyond;
// bubbles stream up from it; and the plankton nearby answer in a wave of
// light that runs outward over the screen (hand [pulse] to the backdrop; the
// spark particles are the same answer close to the control, for a layer
// that has no backdrop).
abstract final class AbyssPress {
  static const Duration rippleDuration = Duration(milliseconds: 1000);
  static const Duration squishDuration = Duration(milliseconds: 700);

  // Soft and muffled, as a sound under water.
  static Future<void> haptic() => HapticFeedback.lightImpact();

  static AbyssPulse pulse(Offset touch, double now) =>
      AbyssPulse(touch, now, strength: 1);

  static List<AbyssParticle> spawn(
    Rect control,
    Offset touch,
    double now, {
    int seed = 0,
  }) {
    final math.Random r = math.Random(seed * 7919 + touch.dx.round());
    final List<AbyssParticle> out = <AbyssParticle>[];
    final int bubbles = (5 + control.width / 40).clamp(5, 11).round();
    for (int i = 0; i < bubbles; i++) {
      // Most rise from near the touch, a few from along the top edge.
      final double spread = i < bubbles * 0.65
          ? (r.nextDouble() - 0.5) * math.min(control.width, 70)
          : (r.nextDouble() - 0.5) * control.width * 0.9;
      final double x = (touch.dx + spread).clamp(
        control.left + 6,
        control.right - 6,
      );
      out.add(
        AbyssParticle(
          kind: AbyssParticleKind.bubble,
          origin: Offset(
            x,
            control.top + control.height * 0.35 * r.nextDouble(),
          ),
          velocity: Offset(
            (r.nextDouble() - 0.5) * 18,
            -(38 + 60 * r.nextDouble()),
          ),
          born: now,
          delay: r.nextDouble() * 0.28,
          life: 1.1 + 1.0 * r.nextDouble(),
          size: 2.4 + 4.4 * math.pow(r.nextDouble(), 1.6),
          seed: seed * 31 + i,
          color: Color.lerp(
            AbyssPalette.glowPale,
            AbyssPalette.glow,
            r.nextDouble() * 0.6,
          )!,
        ),
      );
    }
    // Plankton just outside the control, lighting as the wave reaches them.
    for (int i = 0; i < 18; i++) {
      final double a = r.nextDouble() * math.pi * 2;
      final double reach = 14 + 70 * math.pow(r.nextDouble(), 0.8).toDouble();
      final Offset edge = Offset(
        control.center.dx + math.cos(a) * (control.width / 2 + reach),
        control.center.dy + math.sin(a) * (control.height / 2 + reach),
      );
      out.add(
        AbyssParticle(
          kind: AbyssParticleKind.spark,
          origin: edge,
          velocity: Offset((r.nextDouble() - 0.5) * 6, -4 - 6 * r.nextDouble()),
          born: now,
          delay: (edge - touch).distance / 520,
          life: 1.5 + 0.8 * r.nextDouble(),
          size: 1.8 + 2.2 * r.nextDouble(),
          seed: seed * 37 + i,
          color: r.nextDouble() < 0.12
              ? AbyssPalette.magenta
              : (r.nextDouble() < 0.5 ? AbyssPalette.glow : AbyssPalette.teal),
        ),
      );
    }
    return out;
  }

  // Draws every live particle in [particles] at [now] into [batch] and
  // flushes it. Bubbles and lights go in one call.
  static void paintParticles(
    Canvas canvas,
    List<AbyssParticle> particles,
    double now,
    AbyssSpriteBatch batch, {
    double light = 1,
  }) {
    for (final AbyssParticle p in particles) {
      final double age = p.ageAt(now);
      if (age < 0 || age >= p.life) continue;
      final double u = age / p.life;
      final Offset at = p.positionAt(now);
      switch (p.kind) {
        case AbyssParticleKind.bubble:
          final double inA = smoothstep(0, 0.08, age);
          final double pop = smoothstep(0.86, 1, u);
          final double s = p.size * (1 + 0.25 * u + 0.6 * pop);
          final double a = inA * (1 - pop) * light;
          batch
            ..add(
              AbyssSprites.glowSrc,
              at.dx,
              at.dy,
              s * 3.4,
              abyssArgb(AbyssPalette.glow, 0.22 * a),
            )
            ..add(
              AbyssSprites.bubbleSrc,
              at.dx,
              at.dy,
              s * 2.2,
              abyssArgb(p.color, 0.9 * a),
            );
        case AbyssParticleKind.spark:
          final double f = flash(age, decay: p.life * 0.35) * (1 - u);
          if (f <= 0.01) continue;
          batch
            ..add(
              AbyssSprites.glowSrc,
              at.dx,
              at.dy,
              p.size * 9,
              abyssArgb(p.color, 0.5 * f * light),
            )
            ..add(
              AbyssSprites.coreSrc,
              at.dx,
              at.dy,
              p.size * 1.6,
              abyssArgb(
                Color.lerp(p.color, AbyssPalette.glowPale, 0.6)!,
                f * light,
              ),
            );
          if (f > 0.5) {
            batch.add(
              AbyssSprites.flareSrc,
              at.dx,
              at.dy,
              p.size * 8 * f,
              abyssArgb(AbyssPalette.glowPale, (f - 0.5) * light),
              rotation: p.seed * 0.9,
            );
          }
        case AbyssParticleKind.bloom:
          final double tw = 0.75 + 0.25 * math.sin(age * 11 + p.seed);
          final double f =
              smoothstep(0, 0.05, age) *
              (1 - smoothstep(0.45, 1, u)) *
              tw *
              light;
          batch
            ..add(
              AbyssSprites.glowSrc,
              at.dx,
              at.dy,
              p.size * 8,
              abyssArgb(p.color, 0.7 * f),
            )
            ..add(
              AbyssSprites.coreSrc,
              at.dx,
              at.dy,
              p.size * 1.5,
              abyssArgb(Color.lerp(p.color, AbyssPalette.glowPale, 0.55)!, f),
            );
      }
    }
    batch.flush(canvas);
  }

  static final Paint _ring = Paint()..style = PaintingStyle.stroke;

  // Rings spreading from [touch] at [progress] (0..1 over rippleDuration):
  // bright and refracting inside the control [shape], fainter as they run on
  // past its edge over the screen. Each ring is a lit crest with a dark
  // trough just inside, so it reads as a bend in the water.
  static void ripple(
    Canvas canvas,
    RRect shape,
    Offset touch,
    double progress, {
    double light = 1,
    double reach = 1,
  }) {
    if (progress <= 0 || progress >= 1) return;
    final Rect rect = shape.outerRect;
    double far = 0;
    for (final Offset c in <Offset>[
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ]) {
      far = math.max(far, (c - touch).distance);
    }
    final double maxR = far + 90;
    for (int i = 0; i < 3; i++) {
      final double u = (progress - i * 0.13) / (1 - i * 0.13);
      if (u <= 0 || u >= 1) continue;
      final double r = easeOutCubic(u) * maxR;
      final double a = math.pow(1 - u, 1.6) * (1 - i * 0.25) * light;
      // Beyond the control: faint.
      _crest(canvas, touch, r, a * 0.4 * reach);
      // Within it: the full refraction.
      canvas.save();
      canvas.clipRRect(shape);
      _crest(canvas, touch, r, a);
      canvas.restore();
    }
  }

  static void _crest(Canvas canvas, Offset c, double r, double a) {
    if (a <= 0.01 || r < 1) return;
    _ring
      ..strokeWidth = 9
      ..color = AbyssPalette.glow.withValues(alpha: 0.10 * a);
    canvas.drawCircle(c, r, _ring);
    _ring
      ..strokeWidth = 3.5
      ..color = const Color(0xFF01060C).withValues(alpha: 0.38 * a);
    canvas.drawCircle(c, math.max(0, r - 4), _ring);
    _ring
      ..strokeWidth = 3.5
      ..color = AbyssPalette.glow.withValues(alpha: 0.22 * a);
    canvas.drawCircle(c, r, _ring);
    _ring
      ..strokeWidth = 1.3
      ..color = AbyssPalette.glowPale.withValues(alpha: 0.8 * a);
    canvas.drawCircle(c, r + 0.5, _ring);
  }

  // The control's own squish at [seconds] after the press: it gives under the
  // finger (wider, shorter), then springs back with a damped wobble, as a
  // jelly does. Apply about the control's centre.
  static ({double sx, double sy}) squish(double seconds) {
    if (seconds <= 0) return (sx: 1, sy: 1);
    final double give = math.exp(-seconds * 14) * smoothstep(0, 0.05, seconds);
    final double w = dampedWobble(seconds, freq: 3.2, damping: 6.5);
    return (sx: 1 + 0.035 * give - 0.022 * w, sy: 1 - 0.06 * give + 0.03 * w);
  }

  // How much brighter the control's inner light is at [seconds] after the
  // press, 0..1: a flare, then a slow fade (feed into AbyssChrome's press).
  static double glow(double seconds) => flash(seconds, decay: 0.45);
}
