import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';

/// What a medal shows at its centre.
enum MedalEmblem {
  first,
  week,
  streak,
  sessions,
  hours,
  distance,
  block,
  best,
  madeGood,
  commendation,
}

/// A medal's emblem and tier. Tiers are told apart by the rim, not by metal
/// colours: 0 a plain disc, 1 a second ring, 2 a scalloped rim, 3 a starburst
/// rim with a laurel of ticks.
typedef MedalLook = ({MedalEmblem emblem, int tier});

MedalLook medalLook(String id) {
  int tierOf(List<String> steps) =>
      math.max(0, steps.indexWhere((String s) => id.endsWith('-$s')));
  if (id == 'first-session') return (emblem: MedalEmblem.first, tier: 0);
  if (id == 'first-full-week') return (emblem: MedalEmblem.week, tier: 1);
  if (id.startsWith('streak-')) {
    return (
      emblem: MedalEmblem.streak,
      tier: tierOf(<String>['4', '12', '26', '52']),
    );
  }
  if (id.startsWith('sessions-')) {
    return (
      emblem: MedalEmblem.sessions,
      tier: tierOf(<String>['10', '50', '100']) + 1,
    );
  }
  if (id.startsWith('hours-')) {
    return (
      emblem: MedalEmblem.hours,
      tier: tierOf(<String>['10', '25', '50', '100']),
    );
  }
  if (id.startsWith('km-')) {
    return (
      emblem: MedalEmblem.distance,
      tier: tierOf(<String>['50', '100', '250', '500']),
    );
  }
  if (id.startsWith('block-')) return (emblem: MedalEmblem.block, tier: 1);
  if (id.startsWith('pb-')) return (emblem: MedalEmblem.best, tier: 2);
  if (id == 'made-good') return (emblem: MedalEmblem.madeGood, tier: 2);
  return (emblem: MedalEmblem.commendation, tier: 3);
}

/// A medal drawn from the theme: earned, a filled disc in the accent with its
/// emblem cut in the paper colour and a ribbon; locked, a faint outline.
class MedalGlyph extends StatelessWidget {
  const MedalGlyph({
    super.key,
    required this.look,
    this.earned = true,
    this.size = 64,
    this.glow = 0,
  });

  MedalGlyph.of(String id, {Key? key, bool earned = true, double size = 64})
    : this(key: key, look: medalLook(id), earned: earned, size: size);

  final MedalLook look;
  final bool earned;
  final double size;

  /// 0 to 1: a sheen across the face, for the award moment.
  final double glow;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: MedalPainter(
            look: look,
            earned: earned,
            glow: glow,
            accent: scheme.primary,
            onAccent: scheme.onPrimary,
            ink: scheme.onSurface,
            faint: colors.spoke,
            line: colors.line,
            paper: scheme.surfaceContainerLow,
          ),
        ),
      ),
    );
  }
}

class MedalPainter extends CustomPainter {
  const MedalPainter({
    required this.look,
    required this.earned,
    required this.accent,
    required this.onAccent,
    required this.ink,
    required this.faint,
    required this.line,
    required this.paper,
    this.glow = 0,
  });

  final MedalLook look;
  final bool earned;
  final Color accent;
  final Color onAccent;
  final Color ink;
  final Color faint;
  final Color line;
  final Color paper;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    final Offset c = Offset(s / 2, s * 0.44);
    final double r = s * 0.36;
    final double stroke = math.max(1.2, s * 0.03);

    if (earned) _ribbon(canvas, s, c, r);

    final Path rim = _rim(c, r, look.tier);
    if (earned) {
      final Rect box = Rect.fromCircle(center: c, radius: r);
      canvas.drawPath(
        rim,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.45),
            radius: 1.1,
            colors: <Color>[
              Color.lerp(accent, onAccent, 0.22)!,
              accent,
              Color.lerp(accent, ink, 0.28)!,
            ],
            stops: const <double>[0, 0.55, 1],
          ).createShader(box),
      );
      canvas.drawPath(
        rim,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 0.6
          ..color = Color.lerp(accent, ink, 0.4)!,
      );
    } else {
      canvas.drawPath(rim, Paint()..color = paper);
      canvas.drawPath(
        rim,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 0.8
          ..color = faint,
      );
    }

    final Color mark = earned ? onAccent : faint;
    if (look.tier >= 1) {
      canvas.drawCircle(
        c,
        r * 0.78,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 0.55
          ..color = mark.withValues(alpha: earned ? 0.55 : 1),
      );
    }
    if (look.tier >= 3) _laurel(canvas, c, r * 0.78, stroke, mark);

    final Paint pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * (earned ? 1.15 : 1)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = mark;
    final Paint fill = Paint()..color = mark;
    _emblem(canvas, c, r * (look.tier >= 1 ? 0.5 : 0.6), pen, fill);

    if (earned && glow > 0) {
      canvas.save();
      canvas.clipPath(rim);
      final double x = c.dx - r * 1.6 + glow * r * 3.2;
      canvas.drawRect(
        Rect.fromLTWH(x - r * 0.35, c.dy - r, r * 0.7, r * 2),
        Paint()
          ..shader = LinearGradient(
            colors: <Color>[
              onAccent.withValues(alpha: 0),
              onAccent.withValues(alpha: 0.45),
              onAccent.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(x - r * 0.35, c.dy - r, r * 0.7, r * 2)),
      );
      canvas.restore();
    }
  }

  void _ribbon(Canvas canvas, double s, Offset c, double r) {
    final Paint band = Paint()..color = Color.lerp(accent, ink, 0.45)!;
    for (final int side in <int>[-1, 1]) {
      final double x0 = c.dx + side * r * 0.18;
      final double x1 = c.dx + side * r * 0.62;
      final double top = c.dy + r * 0.55;
      final double bottom = s * 0.97;
      final double w = r * 0.32;
      final Path tail = Path()
        ..moveTo(x0 - w / 2, top)
        ..lineTo(x0 + w / 2, top)
        ..lineTo(x1 + w / 2, bottom)
        ..lineTo(x1, bottom - w * 0.45)
        ..lineTo(x1 - w / 2, bottom)
        ..close();
      canvas.drawPath(tail, band);
    }
  }

  Path _rim(Offset c, double r, int tier) {
    if (tier < 2) return Path()..addOval(Rect.fromCircle(center: c, radius: r));
    final int points = tier == 2 ? 14 : 20;
    final double depth = tier == 2 ? 0.06 : 0.1;
    final Path p = Path();
    const int steps = 240;
    for (int i = 0; i <= steps; i++) {
      final double a = i / steps * 2 * math.pi - math.pi / 2;
      final double wave = math.cos(a * points);
      final double rr = tier == 2
          ? r * (1 - depth * (1 - wave) / 2)
          : r * (1 - depth * math.pow((1 - wave) / 2, 0.6));
      final Offset o = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  void _laurel(Canvas canvas, Offset c, double r, double stroke, Color mark) {
    final Paint leaf = Paint()
      ..color = mark.withValues(alpha: earned ? 0.7 : 1);
    for (final int side in <int>[-1, 1]) {
      for (int i = 0; i < 5; i++) {
        final double a = math.pi / 2 + side * (0.55 + i * 0.32);
        final Offset at = c + Offset(math.cos(a), math.sin(a)) * (r * 0.86);
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.rotate(a + side * 0.9);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: stroke * 3.2,
            height: stroke * 1.4,
          ),
          leaf,
        );
        canvas.restore();
      }
    }
  }

  void _emblem(Canvas canvas, Offset c, double r, Paint pen, Paint fill) {
    Offset at(double x, double y) => c + Offset(x * r, y * r);
    switch (look.emblem) {
      case MedalEmblem.first:
        canvas.drawLine(at(-0.45, 0.85), at(-0.45, -0.85), pen);
        canvas.drawPath(
          Path()
            ..moveTo(at(-0.45, -0.85).dx, at(-0.45, -0.85).dy)
            ..quadraticBezierTo(
              at(0.1, -0.6).dx,
              at(0.1, -0.6).dy,
              at(0.7, -0.75).dx,
              at(0.7, -0.75).dy,
            )
            ..lineTo(at(0.7, -0.05).dx, at(0.7, -0.05).dy)
            ..quadraticBezierTo(
              at(0.1, 0.1).dx,
              at(0.1, 0.1).dy,
              at(-0.45, -0.15).dx,
              at(-0.45, -0.15).dy,
            )
            ..close(),
          fill,
        );
      case MedalEmblem.week:
        for (int i = 0; i < 7; i++) {
          final double a = -math.pi / 2 + i * 2 * math.pi / 7;
          canvas.drawCircle(
            at(math.cos(a) * 0.72, math.sin(a) * 0.72),
            r * 0.15,
            fill,
          );
        }
        canvas.drawCircle(c, r * 0.24, fill);
      case MedalEmblem.streak:
        final Path flame = Path()
          ..moveTo(at(0, 0.95).dx, at(0, 0.95).dy)
          ..cubicTo(
            at(-0.8, 0.9).dx,
            at(-0.8, 0.9).dy,
            at(-0.75, 0.05).dx,
            at(-0.75, 0.05).dy,
            at(-0.3, -0.35).dx,
            at(-0.3, -0.35).dy,
          )
          ..cubicTo(
            at(-0.25, 0).dx,
            at(-0.25, 0).dy,
            at(-0.05, 0.05).dx,
            at(-0.05, 0.05).dy,
            at(0.05, -0.95).dx,
            at(0.05, -0.95).dy,
          )
          ..cubicTo(
            at(0.55, -0.55).dx,
            at(0.55, -0.55).dy,
            at(0.85, 0.2).dx,
            at(0.85, 0.2).dy,
            at(0.6, 0.6).dx,
            at(0.6, 0.6).dy,
          )
          ..cubicTo(
            at(0.45, 0.85).dx,
            at(0.45, 0.85).dy,
            at(0.2, 0.95).dx,
            at(0.2, 0.95).dy,
            at(0, 0.95).dx,
            at(0, 0.95).dy,
          )
          ..close();
        canvas.drawPath(flame, fill);
      case MedalEmblem.sessions:
        for (int i = 0; i < 4; i++) {
          final double x = -0.6 + i * 0.4;
          canvas.drawLine(at(x, -0.7), at(x, 0.7), pen);
        }
        canvas.drawLine(at(-0.85, 0.55), at(0.85, -0.55), pen);
      case MedalEmblem.hours:
        canvas.drawCircle(c, r * 0.85, pen);
        canvas.drawLine(c, at(0, -0.6), pen);
        canvas.drawLine(c, at(0.42, 0.2), pen);
        canvas.drawCircle(c, r * 0.1, fill);
      case MedalEmblem.distance:
        final Path road = Path()
          ..moveTo(at(-0.75, 0.85).dx, at(-0.75, 0.85).dy)
          ..cubicTo(
            at(0.9, 0.55).dx,
            at(0.9, 0.55).dy,
            at(-0.9, -0.35).dx,
            at(-0.9, -0.35).dy,
            at(0.7, -0.85).dx,
            at(0.7, -0.85).dy,
          );
        canvas.drawPath(road, pen);
        canvas.drawCircle(at(0.7, -0.85), r * 0.14, fill);
        canvas.drawCircle(at(-0.75, 0.85), r * 0.14, fill);
      case MedalEmblem.block:
        final double g = 0.12;
        for (int i = 0; i < 4; i++) {
          final double x = i.isEven ? -0.75 : g / 2;
          final double y = i < 2 ? -0.75 : g / 2;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                at(x, y).dx,
                at(x, y).dy,
                r * (0.75 - g / 2),
                r * (0.75 - g / 2),
              ),
              Radius.circular(r * 0.12),
            ),
            fill,
          );
        }
      case MedalEmblem.best:
        canvas.drawLine(at(-0.75, 0.75), at(0.75, 0.75), pen);
        canvas.drawPath(
          Path()
            ..moveTo(at(0, -0.9).dx, at(0, -0.9).dy)
            ..lineTo(at(0.6, -0.2).dx, at(0.6, -0.2).dy)
            ..lineTo(at(0.22, -0.2).dx, at(0.22, -0.2).dy)
            ..lineTo(at(0.22, 0.45).dx, at(0.22, 0.45).dy)
            ..lineTo(at(-0.22, 0.45).dx, at(-0.22, 0.45).dy)
            ..lineTo(at(-0.22, -0.2).dx, at(-0.22, -0.2).dy)
            ..lineTo(at(-0.6, -0.2).dx, at(-0.6, -0.2).dy)
            ..close(),
          fill,
        );
      case MedalEmblem.madeGood:
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r * 0.8),
          -math.pi * 0.35,
          math.pi * 1.6,
          false,
          pen,
        );
        final Offset tip = at(
          math.cos(-math.pi * 0.35) * 0.8,
          math.sin(-math.pi * 0.35) * 0.8,
        );
        canvas.drawPath(
          Path()
            ..moveTo(tip.dx + r * 0.05, tip.dy - r * 0.42)
            ..lineTo(tip.dx + r * 0.3, tip.dy + r * 0.12)
            ..lineTo(tip.dx - r * 0.28, tip.dy + r * 0.05)
            ..close(),
          fill,
        );
        canvas.drawPath(
          Path()
            ..moveTo(at(-0.35, 0.02).dx, at(-0.35, 0.02).dy)
            ..lineTo(at(-0.08, 0.3).dx, at(-0.08, 0.3).dy)
            ..lineTo(at(0.4, -0.25).dx, at(0.4, -0.25).dy),
          pen,
        );
      case MedalEmblem.commendation:
        final Path star = Path();
        for (int i = 0; i < 10; i++) {
          final double a = -math.pi / 2 + i * math.pi / 5;
          final double rr = i.isEven ? 0.9 : 0.4;
          final Offset o = at(math.cos(a) * rr, math.sin(a) * rr);
          i == 0 ? star.moveTo(o.dx, o.dy) : star.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(star..close(), fill);
    }
  }

  @override
  bool shouldRepaint(MedalPainter old) =>
      old.look != look ||
      old.earned != earned ||
      old.glow != glow ||
      old.accent != accent ||
      old.ink != ink ||
      old.paper != paper;
}
