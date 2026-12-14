import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/abyss/abyss_motion.dart';
import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_sprites.dart';

// The Day Dial's rim as a siphonophore: a colony of glowing zooids strung on
// a faint stem around the ring, in repeating groups (a large swimming bell,
// then smaller cells), with fine tentacles trailing outward and slow waves of
// light chasing each other round the chain.
class AbyssDialRim {
  static const int _group = 7;
  static const int _zooids = _group * 12;
  static const List<double> _sizes = <double>[7, 3.2, 2.8, 4.6, 2.2, 1.9, 1.7];
  final AbyssSpriteBatch _batch = AbyssSpriteBatch(_zooids * 3 + 64);
  final Paint _stem = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  final Paint _tentacle = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 0.8;
  final Path _path = Path();

  // [radius] is the rim's centre line. [light] (0..1) lights the colony
  // cell by cell from the top, clockwise (launch).
  void paint(
    Canvas canvas,
    Offset center,
    double radius, {
    double t = 0,
    double light = 1,
  }) {
    final double scale = radius / 160;
    _stem
      ..strokeWidth = 7 * scale
      ..color = AbyssPalette.glow.withValues(alpha: 0.05 * light);
    canvas.drawCircle(center, radius, _stem);
    _stem
      ..strokeWidth = 1
      ..color = AbyssPalette.glow.withValues(alpha: 0.24 * light);
    canvas.drawCircle(center, radius, _stem);

    // Tentacles from each feeding cell, drooping a little under their own
    // weight, with lures of light along them.
    _tentacle
      ..strokeWidth = 0.9 * scale
      ..color = AbyssPalette.glowPale.withValues(alpha: 0.22 * light);
    for (int i = 3; i < _zooids; i += _group) {
      final double lit = _lit(i, light);
      if (lit <= 0) continue;
      final double a = _angle(i, t);
      final Offset out = Offset(math.cos(a), math.sin(a));
      final Offset dir = Offset(out.dx, out.dy + 0.45);
      final Offset unit = dir / dir.distance;
      final Offset side = Offset(-unit.dy, unit.dx);
      final double len = (20 + 14 * abyssHash(i, 81)) * scale;
      final Offset base = center + out * (radius + 3 * scale);
      _path.reset();
      _path.moveTo(base.dx, base.dy);
      for (int j = 1; j <= 8; j++) {
        final double v = j / 8;
        final Offset p =
            base +
            unit * (len * v) +
            side * (math.sin(v * 3.4 - t * 1.5 + i) * 3.5 * scale * v);
        _path.lineTo(p.dx, p.dy);
        if (j == 4 || j == 6 || j == 8) {
          final double tw = 0.6 + 0.4 * math.sin(t * 2.3 + i + j);
          _batch
            ..add(
              AbyssSprites.glowSrc,
              p.dx,
              p.dy,
              9 * scale,
              abyssArgb(AbyssPalette.glow, 0.5 * tw * lit),
            )
            ..add(
              AbyssSprites.coreSrc,
              p.dx,
              p.dy,
              2.2 * scale,
              abyssArgb(AbyssPalette.glowPale, 0.8 * tw * lit),
            );
        }
      }
      canvas.drawPath(_path, _tentacle);
    }

    for (int i = 0; i < _zooids; i++) {
      final double lit = _lit(i, light);
      if (lit <= 0) continue;
      final double a = _angle(i, t);
      final Offset out = Offset(math.cos(a), math.sin(a));
      final Offset at = center + out * radius;
      // Groups: a swimming bell, two small cells, a feeding cell with its
      // tentacle, then three tiny buds.
      final int g = i % _group;
      final double size = _sizes[g] * scale * (0.85 + 0.3 * abyssHash(i, 82));
      // Two crests of light running round, and each cell's own flicker.
      final double crest = math
          .pow(0.5 + 0.5 * math.cos(a * 2 - t * 0.9), 6)
          .toDouble();
      final double flick = 0.85 + 0.15 * math.sin(t * 3.1 + i * 2.3);
      final double glow = (0.4 + 0.6 * crest) * flick * lit;
      final bool odd = abyssHash(i, 83) < 0.06;
      final Color hue = odd
          ? AbyssPalette.magenta
          : Color.lerp(
              AbyssPalette.teal,
              AbyssPalette.glow,
              0.4 + 0.6 * crest,
            )!;
      _batch.add(
        AbyssSprites.glowSrc,
        at.dx,
        at.dy,
        size * (4.6 + 2.5 * crest),
        abyssArgb(hue, 0.5 * glow),
      );
      if (g == 0) {
        // The bell: a translucent cup with a lit rim, set along the chain.
        _batch.add(
          AbyssSprites.bellSrc,
          at.dx,
          at.dy,
          size * 2.6,
          abyssArgb(
            Color.lerp(hue, AbyssPalette.glowPale, 0.4)!,
            0.5 + 0.5 * glow,
          ),
          // Opening backward along the chain, as it swims round.
          rotation: a,
        );
      } else {
        _batch.add(
          AbyssSprites.coreSrc,
          at.dx,
          at.dy,
          size * (1.2 + 0.35 * crest),
          abyssArgb(
            Color.lerp(hue, AbyssPalette.glowPale, 0.35 + 0.65 * crest)!,
            0.6 + 0.4 * glow,
          ),
        );
      }
      if (g == 0 && crest > 0.5) {
        _batch.add(
          AbyssSprites.flareSrc,
          at.dx,
          at.dy,
          size * 6 * crest,
          abyssArgb(AbyssPalette.glowPale, (crest - 0.5) * 1.3 * lit),
          rotation: a,
        );
      }
    }
    _batch.flush(canvas);
  }

  // The colony drifts round very slowly, and each cell sways on its stem.
  static double _angle(int i, double t) =>
      i / _zooids * math.pi * 2 -
      math.pi / 2 +
      t * 0.012 +
      0.006 * math.sin(t * 0.8 + i * 0.5);

  static double _lit(int i, double light) {
    if (light >= 1) return 1;
    final double at = 0.1 + 0.75 * i / _zooids;
    final double age = (light - at) * 10;
    if (age <= 0) return 0;
    return clamp01(1 + 0.9 * math.exp(-age * 2.5) - math.exp(-age * 5));
  }
}
