import 'dart:math' as math;
import 'dart:ui' show Image, Picture, PictureRecorder;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/blueprint/backdrop.dart';
import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/pen.dart';

// Moving between pages and places.
//
// A page is erased and plotted: an eraser scrubs the old page back to clean
// gridded paper in a few broad strokes, then the new page's lines draw in
// (its chrome's draw runs 0 to 1) and its words follow.
//
// A place switch is a T-square slid across the sheet: its leading edge
// carries the new place in behind it, ticks and numbers along its edge.

/// Where a page transition stands at [t] (0 to 1, about 520 ms): how much of
/// the old page is erased, whether the new page is up, how far its lines are
/// drawn and how far its words have faded in.
@immutable
class BlueprintPageFrame {
  const BlueprintPageFrame({
    required this.erase,
    required this.incoming,
    required this.draw,
    required this.content,
  });

  final double erase;
  final bool incoming;
  final double draw;
  final double content;
}

BlueprintPageFrame blueprintPageFrame(double t) => BlueprintPageFrame(
  erase: easeInOutCubic(span(t, 0, 0.42)),
  incoming: t >= 0.42,
  draw: easeOutCubic(span(t, 0.42, 0.92)),
  content: span(t, 0.66, 1),
);

final Map<int, ImageShader> _paperShaders = <int, ImageShader>{};
final Map<int, Image> _paperImages = <int, Image>{};

/// The settled backdrop as a shader, rastered once at [pixelRatio], so an
/// eraser stroke painted with it leaves clean gridded paper behind.
Shader blueprintPaperShader(Size size, BlueprintInk ink, double pixelRatio) {
  final int key = Object.hash(
    size.width.round(),
    size.height.round(),
    ink.brightness,
    pixelRatio,
  );
  final ImageShader? hit = _paperShaders[key];
  if (hit != null) {
    return hit;
  }
  final PictureRecorder rec = PictureRecorder();
  Canvas(rec)
    ..scale(pixelRatio)
    ..drawPicture(blueprintBackdropPicture(size, ink));
  final Picture pic = rec.endRecording();
  final Image img = pic.toImageSync(
    (size.width * pixelRatio).ceil(),
    (size.height * pixelRatio).ceil(),
  );
  pic.dispose();
  _paperImages[key] = img;
  final Float64List m = Float64List(16)
    ..[0] = 1 / pixelRatio
    ..[5] = 1 / pixelRatio
    ..[10] = 1
    ..[15] = 1;
  return _paperShaders[key] = ImageShader(
    img,
    TileMode.clamp,
    TileMode.clamp,
    m,
  );
}

final Paint _eraser = Paint()
  ..isAntiAlias = true
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// The eraser over the old page in [area] at [erase] (0 to 1): a few broad
/// strokes back and forth down it, painted with [paper] (see
/// [blueprintPaperShader]), or the plain paper colour without one, each
/// feathered at its edge. Graphite crumbs gather at its tip.
void paintBlueprintEraser(
  Canvas c,
  Rect area,
  double erase,
  BlueprintInk ink, {
  Shader? paper,
}) {
  if (erase <= 0) {
    return;
  }
  final int rows = math.max(3, (area.height / 150).ceil());
  final double pitch = area.height / rows;
  final double width = pitch * 1.45;
  final double over = width * 0.5;
  final double run = math.sqrt(
    math.pow(area.width + 2 * over, 2) + math.pow(pitch * 0.6, 2),
  );
  final double turn = pitch * 0.4;
  final double total = rows * run + (rows - 1) * turn;
  c.save();
  c.clipRect(area);
  Offset tip = area.topLeft;
  // The feather first, wider and fainter, then the stroke itself.
  for (final (double w, double a) in <(double, double)>[(1.14, 0.45), (1, 1)]) {
    _eraser
      ..strokeWidth = width * w
      ..shader = paper
      ..color = (paper == null ? ink.paper : const Color(0xFF000000))
          .withValues(alpha: a);
    double left = total * erase;
    for (int i = 0; i < rows && left > 0; i++) {
      final bool ltr = i.isEven;
      final double y0 = area.top + pitch * (i + 0.2);
      final double y1 = area.top + pitch * (i + 0.8);
      final Offset from = Offset(
        ltr ? area.left - over : area.right + over,
        y0,
      );
      final Offset to = Offset(ltr ? area.right + over : area.left - over, y1);
      tip = Offset.lerp(from, to, math.min(1, left / run))!;
      c.drawLine(from, tip, _eraser);
      left -= run;
      if (left > 0 && i < rows - 1) {
        final Offset next = Offset(to.dx, area.top + pitch * (i + 1.2));
        tip = Offset.lerp(to, next, math.min(1, left / turn))!;
        c.drawLine(to, tip, _eraser);
        left -= turn;
      }
    }
  }
  _eraser.shader = null;
  if (erase < 1) {
    // Crumbs: small rolled flecks trailing the tip.
    final Paint crumb = fillPaint(ink.line.withValues(alpha: 0.32));
    final int phase = (erase * 40).floor();
    for (int k = 0; k < 12; k++) {
      final double ang = hash01(phase, k) * 2 * math.pi;
      final double d = width * 0.3 + hash01(phase, k + 20) * width * 0.35;
      c.drawCircle(
        tip + Offset(math.cos(ang), math.sin(ang)) * d,
        0.6 + hash01(phase, k + 40) * 1.1,
        crumb,
      );
    }
  }
  c.restore();
}

/// The x of the T-square's leading edge at [t] (0 to 1, about 380 ms). The
/// new place shows behind it: left of it going [forward], right otherwise.
double blueprintPlaceSwitchEdge(Size size, double t, {bool forward = true}) {
  final double e = easeInOutCubic(clamp01(t));
  final double x =
      -blueprintTSquareWidth + e * (size.width + 2 * blueprintTSquareWidth);
  return forward
      ? x + blueprintTSquareWidth
      : size.width - x - blueprintTSquareWidth;
}

/// The rect the new place shows in at [t].
Rect blueprintPlaceSwitchReveal(Size size, double t, {bool forward = true}) {
  final double x = blueprintPlaceSwitchEdge(size, t, forward: forward);
  return forward
      ? Rect.fromLTRB(0, 0, x.clamp(0, size.width), size.height)
      : Rect.fromLTRB(x.clamp(0, size.width), 0, size.width, size.height);
}

const double blueprintTSquareWidth = 26;

final Map<int, Picture> _rulers = <int, Picture>{};

/// The T-square at [t], over both places.
void paintBlueprintTSquare(
  Canvas c,
  Size size,
  double t,
  BlueprintInk ink, {
  bool forward = true,
}) {
  if (t <= 0 || t >= 1) {
    return;
  }
  final double edge = blueprintPlaceSwitchEdge(size, t, forward: forward);
  final int key = Object.hash(size.height.round(), ink.brightness);
  final Picture ruler = _rulers[key] ??= _recordRuler(size.height, ink);
  c.save();
  if (forward) {
    c.translate(edge - blueprintTSquareWidth, 0);
  } else {
    // Mirrored, so the scale stays on the leading edge.
    c.translate(edge + blueprintTSquareWidth, 0);
    c.scale(-1, 1);
  }
  c.drawPicture(ruler);
  c.restore();
}

Picture _recordRuler(double height, BlueprintInk ink) {
  final PictureRecorder rec = PictureRecorder();
  final Canvas c = Canvas(rec);
  const double w = blueprintTSquareWidth;
  final Rect body = Rect.fromLTWH(0, 0, w, height);
  c.drawRect(body, fillPaint(ink.surface.withValues(alpha: 0.88)));
  // A shadow line on the trailing side, the edge it was drawn along leading.
  c.drawRect(
    Rect.fromLTWH(-3, 0, 3, height),
    fillPaint(ink.line.withValues(alpha: 0.08)),
  );
  c.drawLine(
    const Offset(0.5, 0),
    Offset(0.5, height),
    strokePaint(ink.lineSoft, Weight.thin),
  );
  c.drawLine(
    const Offset(w - 3.5, 0),
    Offset(w - 3.5, height),
    strokePaint(ink.lineSoft.withValues(alpha: 0.35), Weight.hair),
  );
  c.drawLine(
    const Offset(w, 0),
    Offset(w, height),
    strokePaint(ink.line, Weight.outline),
  );
  final Paint tick = strokePaint(ink.line, Weight.hair);
  for (int i = 0; i * 5 < height; i++) {
    final double y = i * 5.0;
    final double len = i % 10 == 0 ? 10 : (i % 5 == 0 ? 7 : 4);
    c.drawLine(Offset(w, y), Offset(w - len, y), tick);
    if (i % 10 == 0 && i > 0) {
      c.save();
      c.translate(w - 15, y);
      c.rotate(-math.pi / 2);
      paintText(
        c,
        annotation('${i ~/ 10}', ink.lineSoft, size: 6),
        Offset.zero,
      );
      c.restore();
    }
  }
  return rec.endRecording();
}
