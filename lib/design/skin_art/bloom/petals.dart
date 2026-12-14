import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';

// What a loose petal or leaf is made of.
enum BloomFlake { petal, leaf }

// One loose petal or leaf: plain data, its motion closed-form in its age, so
// any frame can be painted without stepping the ones before it. Linear drag
// takes it to a slow terminal fall; it sways side to side, rocks as it
// sways, spins down to a slow turn and tumbles about its own midrib.
@immutable
class BloomPetal {
  const BloomPetal({
    required this.origin,
    required this.velocity,
    required this.angle,
    required this.spin,
    required this.tumble,
    required this.tumblePhase,
    required this.sway,
    required this.swayRate,
    required this.swayPhase,
    required this.size,
    required this.life,
    required this.tone,
    this.kind = BloomFlake.petal,
    this.delay = 0,
    this.drag = 3.2,
    this.gravity = 74,
  });

  final Offset origin;
  final Offset velocity;
  final double angle;
  // Radians a second at launch; drag slows it to a fifth.
  final double spin;
  // Radians a second of the turn about its midrib.
  final double tumble;
  final double tumblePhase;
  final double sway;
  final double swayRate;
  final double swayPhase;
  final double size;
  final double life;
  // 0..1, which of the kind's colours.
  final double tone;
  final BloomFlake kind;
  final double delay;
  final double drag;
  final double gravity;

  double get _fall => gravity / drag;

  // Drag's share of the launch speed spent by [age], 0..1.
  double _spent(double age) => 1 - math.exp(-drag * age);

  Offset positionAt(double age) {
    final double a = math.max(0, age - delay);
    final double k = _spent(a) / drag;
    final double settle = _spent(a * 0.8);
    return Offset(
      origin.dx +
          velocity.dx * k +
          sway * settle * math.sin(swayRate * a + swayPhase),
      origin.dy + _fall * a + (velocity.dy - _fall) * k,
    );
  }

  double angleAt(double age) {
    final double a = math.max(0, age - delay);
    final double rest = spin * 0.2;
    return angle +
        rest * a +
        (spin - rest) * _spent(a) / drag +
        0.45 * _spent(a * 0.8) * math.cos(swayRate * a + swayPhase);
  }

  double opacityAt(double age) {
    final double a = age - delay;
    if (a < 0 || a >= life) return 0;
    return clamp01(a / 0.05) * (1 - smooth(interval(a, life * 0.68, life)));
  }

  bool aliveAt(double age) => age - delay < life;

  void paint(Canvas canvas, double age, BloomInks ink) {
    final double alpha = opacityAt(age);
    if (alpha <= 0) return;
    final double a = math.max(0, age - delay);
    paintFlake(
      canvas,
      kind,
      positionAt(age),
      angleAt(age),
      size * (0.55 + 0.45 * easeOutCubic(a / 0.18)),
      math.cos(tumblePhase + tumble * a),
      tone,
      alpha,
      ink,
    );
  }
}

// One loose petal or leaf at [at], turned [angle]; [flip] is cos of its turn
// about its midrib (the underside shows below 0), [tone] 0..1 picks its
// colours.
void paintFlake(
  Canvas canvas,
  BloomFlake kind,
  Offset at,
  double angle,
  double size,
  double flip,
  double tone,
  double alpha,
  BloomInks ink,
) {
  if (alpha <= 0 || size <= 0.2) return;
  if (kind == BloomFlake.leaf) {
    final (Color lit, Color shaded) = tone < 0.34
        ? (ink.leafLight, ink.leaf)
        : tone < 0.67
        ? (ink.sage, ink.sageDeep)
        : (ink.leaf, ink.leafDeep);
    paintLooseLeaf(
      canvas,
      at,
      angle,
      size,
      flip,
      lit: lit.withValues(alpha: alpha),
      shaded: shaded.withValues(alpha: alpha),
    );
    return;
  }
  final double fx = flip.abs() < 0.12 ? 0.12 * (flip < 0 ? -1 : 1) : flip;
  final Paint fill = BloomPaints.fill..style = PaintingStyle.fill;
  final Color face = tone < 0.55
      ? ink.blush
      : (tone < 0.85 ? ink.apricot : ink.blushShade);
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(angle)
    ..scale(size, size * fx);
  // The underside, seen mid-tumble, is a shade deeper.
  fill.color = (fx < 0 ? Color.lerp(face, ink.blushShade, 0.6)! : face)
      .withValues(alpha: alpha);
  canvas.drawPath(BloomShapes.petalCentred, fill);
  fill.color = ink.rose.withValues(alpha: alpha * (fx < 0 ? 0.35 : 0.6));
  canvas.drawPath(BloomShapes.petalBaseCentred, fill);
  canvas.restore();
}

abstract final class BloomPetals {
  // The burst when a button's bud blooms. The flower's own five petals leave
  // from where they sat, then more spill from the bud's heart; all are
  // thrown away from the finger and upward, then drift down slowly.
  // [bud] is the bud's centre, [budRadius] its petal length, [axis] the way it
  // faces; [touch] the finger.
  static List<BloomPetal> burst({
    required Offset bud,
    required double budRadius,
    required double axis,
    required Offset touch,
    required int seed,
    int extra = 10,
  }) {
    final Offset away = bud - touch;
    final double awayAngle = away.distance < 1
        ? -math.pi / 2
        : math.atan2(away.dy, away.dx);
    final List<BloomPetal> out = <BloomPetal>[];
    final int count = 5 + extra;
    for (int i = 0; i < count; i++) {
      final bool own = i < 5;
      final double petalAngle = own
          ? axis + i * (2 * math.pi / 5)
          : bloomRange(seed, i * 13 + 1, 0, 2 * math.pi);
      // Mostly outward from the flower, leaning away from the finger, up.
      double dir = petalAngle;
      final double lean = _angleDiff(awayAngle, dir);
      dir += lean * 0.35;
      dir += _angleDiff(-math.pi / 2, dir) * 0.3;
      final double speed = own
          ? bloomRange(seed, i * 13 + 2, 90, 150)
          : bloomRange(seed, i * 13 + 2, 50, 170);
      final double size =
          budRadius * (own ? 1.0 : bloomRange(seed, i * 13 + 3, 0.55, 0.9));
      out.add(
        BloomPetal(
          origin: bud + polar(petalAngle, own ? budRadius * 0.55 : 1.5),
          velocity: polar(dir, speed) + const Offset(0, -35),
          angle: own ? petalAngle : bloomRange(seed, i * 13 + 4, 0, 6.28),
          spin:
              bloomRange(seed, i * 13 + 5, 3.5, 9) *
              (bloomRand(seed, i * 13 + 6) < 0.5 ? -1 : 1),
          tumble: bloomRange(seed, i * 13 + 7, 3.5, 7.5),
          tumblePhase: own ? 0 : bloomRange(seed, i * 13 + 8, 0, 6.28),
          sway: bloomRange(seed, i * 13 + 9, 7, 16),
          swayRate: bloomRange(seed, i * 13 + 10, 2.6, 4.2),
          swayPhase: bloomRange(seed, i * 13 + 11, 0, 6.28),
          size: size,
          life: bloomRange(seed, i * 13 + 12, 1.9, 2.7),
          tone: own ? 0.2 : bloomRand(seed, i * 13 + 14),
          delay: own ? 0 : bloomRange(seed, i * 13 + 15, 0, 0.06),
        ),
      );
    }
    return out;
  }

  // One petal let go from [from], drifting down slowly: the entry saved.
  static BloomPetal drift({
    required Offset from,
    required double size,
    required int seed,
    double delay = 0,
  }) => BloomPetal(
    origin: from,
    velocity: Offset(bloomRange(seed, 1, -40, 40), -60),
    angle: bloomRange(seed, 2, 0, 6.28),
    spin: 2.2,
    tumble: 3.2,
    tumblePhase: 0.4,
    sway: 18,
    swayRate: 2.4,
    swayPhase: bloomRange(seed, 3, 0, 6.28),
    size: size,
    life: 2.6,
    tone: 0.1,
    delay: delay,
    drag: 2.6,
    gravity: 52,
  );

  // Leaves shaken loose, for a transition's tail.
  static List<BloomPetal> shower({
    required Rect over,
    required int count,
    required int seed,
    double size = 14,
  }) => <BloomPetal>[
    for (int i = 0; i < count; i++)
      BloomPetal(
        origin: Offset(
          bloomRange(seed, i * 7, over.left, over.right),
          bloomRange(seed, i * 7 + 1, over.top, over.bottom),
        ),
        velocity: Offset(bloomRange(seed, i * 7 + 2, -30, 90), -20),
        angle: bloomRange(seed, i * 7 + 3, 0, 6.28),
        spin: bloomRange(seed, i * 7 + 4, -5, 5),
        tumble: bloomRange(seed, i * 7 + 5, 2.5, 5),
        tumblePhase: bloomRange(seed, i * 7 + 6, 0, 6.28),
        sway: 12,
        swayRate: 2.8,
        swayPhase: bloomRange(seed, i * 7 + 8, 0, 6.28),
        size: size * bloomRange(seed, i * 7 + 9, 0.7, 1.2),
        life: bloomRange(seed, i * 7 + 10, 1.0, 1.6),
        tone: bloomRand(seed, i * 7 + 11),
        kind: BloomFlake.leaf,
      ),
  ];
}

double _angleDiff(double to, double from) {
  double d = (to - from) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  return d;
}
