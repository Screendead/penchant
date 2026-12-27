import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/neon/neon_palette.dart';
import 'package:tracker/design/skin_art/neon/neon_tube.dart' show neonSmooth;
import 'package:tracker/design/skins/figure_marks.dart';

/// An exercise figure as a lit sign: the body a cyan tube, the working limbs pink, the head a ring, and what it holds
/// or stands on in dimmer glass. Its shape is new on every frame, so its bloom is blurred as it is drawn rather than
/// kept by NeonGlowCache.
void paintNeonFigure(Canvas canvas, List<FigureMark> marks) {
  if (marks.isEmpty) return;
  final double stroke = marks
      .firstWhere(
        (FigureMark m) => m.ink == FigureInk.body || m.ink == FigureInk.hot,
        orElse: () => marks.first,
      )
      .width;
  final double w = math.max(1.5, stroke * 0.42);
  Path join(bool Function(FigureMark m) wanted) {
    final Path out = Path();
    for (final FigureMark m in marks) {
      if (!wanted(m)) continue;
      if (m.centre case final Offset c when m.ink == FigureInk.body) {
        // A sign has no lit discs.
        out.addOval(Rect.fromCircle(center: c, radius: m.radius * 0.8));
      } else {
        m.addTo(out);
      }
    }
    return out;
  }

  bool limb(FigureMark m) => m.ink == FigureInk.body || m.ink == FigureInk.hot;
  _tube(
    canvas,
    join((FigureMark m) => m.ink == FigureInk.prop),
    NeonInk.cyan,
    math.max(1, w * 0.6),
    power: 0.45,
    spread: 0.6,
  );
  _tube(
    canvas,
    join((FigureMark m) => m.ink == FigureInk.trace),
    NeonInk.pink,
    math.max(1, w * 0.5),
    power: 0.35,
    spread: 0.5,
  );
  _tube(
    canvas,
    join((FigureMark m) => limb(m) && m.far),
    NeonInk.cyan,
    w,
    power: 0.4,
    spread: 0.6,
  );
  _tube(
    canvas,
    join((FigureMark m) => m.ink == FigureInk.body && !m.far),
    NeonInk.cyan,
    w,
  );
  _tube(
    canvas,
    join((FigureMark m) => m.ink == FigureInk.hot && !m.far),
    NeonInk.pink,
    w,
  );
}

void _tube(
  Canvas canvas,
  Path path,
  Color ink,
  double width, {
  double power = 1,
  double spread = 1,
}) {
  if (path.getBounds().isEmpty && path.computeMetrics().isEmpty) return;
  Paint line(double w, Color color) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = w
    ..color = color;
  void shine(double w, double alpha, double sigma) => canvas.drawPath(
    path,
    line(w, ink.withValues(alpha: power * 0.85 * alpha))
      ..blendMode = BlendMode.plus
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
  );
  shine(width * 3, 0.5, (5 + width * 2) * spread);
  shine(width * 1.8, 0.95, 1 + width * 0.8);
  canvas.drawPath(
    path,
    line(width, Color.lerp(ink, NeonInk.white, 0.18)!.withValues(alpha: power)),
  );
  final double hot = neonSmooth(0.45, 1, power);
  if (hot > 0) {
    canvas.drawPath(
      path,
      line(width * 0.38, NeonInk.white.withValues(alpha: 0.85 * hot)),
    );
  }
}
