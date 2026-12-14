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
/// the old page is erased, whether the new page is up, how far it is
/// plotted in and how far its words have faded in.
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

// The phases overlap: the new page's first band is plotted while the eraser
// is still working down the old one, so the sheet is never bare.
BlueprintPageFrame blueprintPageFrame(double t) => BlueprintPageFrame(
  erase: easeInOutCubic(span(t, 0, 0.55)),
  incoming: t >= 0.04,
  draw: span(t, 0.04, 0.86),
  content: span(t, 0.5, 1),
);

final PerBrightness<(Image, ImageShader)> _papers =
    PerBrightness<(Image, ImageShader)>(
      ((Image, ImageShader) p) {
        p.$2.dispose();
        p.$1.dispose();
      },
      // A whole window of pixels each (12 MB on a phone), and only ever
      // asked for at the window's size: the second is for a window that
      // turns or is resized and back.
      room: 2,
    );

/// The settled backdrop as a shader, rastered once at [pixelRatio], so an
/// eraser stroke painted with it leaves clean gridded paper behind.
Shader blueprintPaperShader(Size size, BlueprintInk ink, double pixelRatio) {
  final int key = Object.hash(
    size.width.round(),
    size.height.round(),
    pixelRatio,
  );
  return _papers.get(ink.brightness, key, () {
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
    final Float64List m = Float64List(16)
      ..[0] = 1 / pixelRatio
      ..[5] = 1 / pixelRatio
      ..[10] = 1
      ..[15] = 1;
    return (img, ImageShader(img, TileMode.clamp, TileMode.clamp, m));
  }).$2;
}

/// Adds to [path] the part of [row] a pen has traced at [reach] (0 to 1 along
/// it, from the left, or from the right unless [ltr]): the row as [lines] scan
/// lines, each a little behind the one above, so the edge is a hatched front
/// of lines being drawn rather than a straight wipe. The rects never overlap,
/// so an even-odd path can take their complement.
void addScanRow(
  Path path,
  Rect row,
  double reach, {
  bool ltr = true,
  int lines = 7,
}) {
  if (reach <= 0) {
    return;
  }
  if (reach >= 1) {
    path.addRect(row);
    return;
  }
  const double lag = 0.35;
  final double pitch = row.height / lines;
  for (int j = 0; j < lines; j++) {
    final double r = clamp01(reach * (1 + lag) - lag * j / (lines - 1));
    if (r <= 0) {
      continue;
    }
    final double w = row.width * r;
    final double top = row.top + j * pitch;
    path.addRect(
      ltr
          ? Rect.fromLTWH(row.left, top, w, pitch)
          : Rect.fromLTWH(row.right - w, top, w, pitch),
    );
  }
}

final Paint _eraser = Paint()
  ..isAntiAlias = true
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// The eraser over the old page in [area] at [erase] (0 to 1): a few broad
/// strokes back and forth down it, painted with [paper] (see
/// [blueprintPaperShader]), or the plain paper colour without one, each
/// feathered at its edge. Graphite crumbs gather at its tip. With [blend]
/// clear, inside a layer, the strokes take what is under them away.
void paintBlueprintEraser(
  Canvas c,
  Rect area,
  double erase,
  BlueprintInk ink, {
  Shader? paper,
  BlendMode blend = BlendMode.srcOver,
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
      ..blendMode = blend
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
  _eraser
    ..shader = null
    ..blendMode = BlendMode.srcOver;
  if (erase < 1 && blend == BlendMode.srcOver) {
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

/// The x of the T-square's leading edge at [t] (0 to 1, about 380 ms) as it
/// crosses [area] (the page, not the bar). The new place shows behind it:
/// left of it going [forward], right otherwise.
double blueprintPlaceSwitchEdge(Rect area, double t, {bool forward = true}) {
  const double w = blueprintTSquareWidth;
  final double x = -w + easeInOutCubic(clamp01(t)) * (area.width + 2 * w);
  return forward ? area.left + x + w : area.right - x - w;
}

/// The rect of [area] the new place shows in at [t].
Rect blueprintPlaceSwitchReveal(Rect area, double t, {bool forward = true}) {
  final double x = blueprintPlaceSwitchEdge(
    area,
    t,
    forward: forward,
  ).clamp(area.left, area.right);
  return forward
      ? Rect.fromLTRB(area.left, area.top, x, area.bottom)
      : Rect.fromLTRB(x, area.top, area.right, area.bottom);
}

const double blueprintTSquareWidth = 26;

final PerBrightness<Picture> _rulers = PerBrightness<Picture>(
  (Picture p) => p.dispose(),
);

/// The T-square at [t], over both places in [area].
void paintBlueprintTSquare(
  Canvas c,
  Rect area,
  double t,
  BlueprintInk ink, {
  bool forward = true,
}) {
  if (t <= 0 || t >= 1) {
    return;
  }
  final double edge = blueprintPlaceSwitchEdge(area, t, forward: forward);
  final Picture ruler = _rulers.get(
    ink.brightness,
    area.height.round(),
    () => _recordRuler(area.height, ink),
  );
  c.save();
  c.clipRect(area);
  if (forward) {
    c.translate(edge - blueprintTSquareWidth, area.top);
  } else {
    // Mirrored, so the scale stays on the leading edge.
    c.translate(edge + blueprintTSquareWidth, area.top);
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
