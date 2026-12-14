import 'dart:math' as math;
import 'dart:ui' show ClipOp, lerpDouble;

import 'package:flutter/painting.dart';

import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/pen.dart';

// Blueprint's control and surface chrome: every piece is a line drawing.
// Inputs are explicit so any hook can drive them: [press] is how far down a
// control is (0 at rest, 1 held), [draw] how much of it the pen has drawn (1
// is the settled drawing; a page plotting in runs it from 0), [seed] keeps
// each control's overshoots its own. Lines may run up to 7 px outside the
// rect, as drafting lines do; the caller leaves them room or lets them clip.

enum BlueprintButtonKind { filled, outlined, text, icon, circle }

/// The colour a button's label or glyph takes.
Color blueprintButtonForeground(
  BlueprintButtonKind kind,
  BlueprintInk ink, {
  bool disabled = false,
}) {
  if (disabled) {
    return ink.hidden;
  }
  return kind == BlueprintButtonKind.filled ? ink.onFill : ink.line;
}

/// How far a filled button's face sits above its hatched side, at rest.
const double blueprintFilledDepth = 5;

/// Where a filled button's face is drawn (its label belongs there): the rect
/// less the oblique depth, pushed down and right as it is pressed.
Rect blueprintFilledFace(Rect r, double press) {
  final double d = blueprintFilledDepth;
  return Rect.fromLTRB(
    r.left,
    r.top,
    r.right - d,
    r.bottom - d,
  ).translate(d * press, d * press);
}

void paintBlueprintButton(
  Canvas c,
  Rect r,
  BlueprintButtonKind kind,
  BlueprintInk ink, {
  double press = 0,
  bool disabled = false,
  double draw = 1,
  int seed = 0,
}) {
  switch (kind) {
    case BlueprintButtonKind.filled:
      _filled(c, r, ink, press, disabled, draw, seed);
    case BlueprintButtonKind.outlined:
      _outlined(c, r, ink, press, disabled, draw, seed);
    case BlueprintButtonKind.text:
      _text(c, r, ink, press, disabled, draw);
    case BlueprintButtonKind.icon:
      _icon(c, r, ink, press, disabled, draw);
    case BlueprintButtonKind.circle:
      _circle(c, r, ink, press, disabled, draw, seed);
  }
}

final Path _side = Path();

// The face of a block in oblique projection, its side hatched as a section;
// a press pushes the face down into its own depth.
void _filled(
  Canvas c,
  Rect r,
  BlueprintInk ink,
  double press,
  bool disabled,
  double draw,
  int seed,
) {
  if (disabled) {
    draftRect(
      c,
      blueprintFilledFace(r, 0),
      ink.hidden,
      width: Weight.outline,
      dashes: true,
      draw: draw,
    );
    return;
  }
  paintBlueprintBlock(
    c,
    blueprintFilledFace(r, press),
    ink,
    depth: blueprintFilledDepth * (1 - press),
    draw: draw,
    seed: seed,
  );
}

/// A block in oblique projection: its [face] filled with [fill] (the ink's
/// fill by default) and drafted round, and its side, [depth] deep down and to
/// the right, hatched as a section. Drawn in ([draw] under 1), the face is
/// inked once its outline is down, unless [wipe] is false.
void paintBlueprintBlock(
  Canvas c,
  Rect f,
  BlueprintInk ink, {
  required double depth,
  Color? fill,
  double draw = 1,
  int seed = 0,
  bool wipe = true,
}) {
  final double dd = depth;
  final double side = span(draw, 0.55, 1);
  if (dd > 0.3 && side > 0) {
    _side
      ..reset()
      ..moveTo(f.right, f.top)
      ..lineTo(f.right + dd, f.top + dd)
      ..lineTo(f.right + dd, f.bottom + dd)
      ..lineTo(f.left + dd, f.bottom + dd)
      ..lineTo(f.left, f.bottom)
      ..lineTo(f.right, f.bottom)
      ..close();
    c.save();
    c.clipPath(_side);
    hatch(
      c,
      Rect.fromLTRB(f.left, f.top, f.right + dd, f.bottom + dd),
      ink.hatch.withValues(alpha: ink.hatch.a * side),
      spacing: 2.6,
    );
    c.restore();
    final Paint p = strokePaint(ink.line.withValues(alpha: side), Weight.thin);
    c.drawLine(f.topRight, f.topRight.translate(dd, dd), p);
    c.drawLine(f.bottomRight, f.bottomRight.translate(dd, dd), p);
    c.drawLine(f.bottomLeft, f.bottomLeft.translate(dd, dd), p);
    c.drawLine(
      f.topRight.translate(dd, dd),
      f.bottomRight.translate(dd, dd),
      p,
    );
    c.drawLine(
      f.bottomLeft.translate(dd, dd),
      f.bottomRight.translate(dd, dd),
      p,
    );
  }
  // The face is inked in left to right once its outline is down.
  final double face = wipe ? easeInOutCubic(span(draw, 0.5, 0.95)) : 1;
  if (face > 0) {
    c.drawRect(
      Rect.fromLTWH(f.left, f.top, f.width * face, f.height),
      fillPaint(fill ?? ink.fill),
    );
  }
  draftRect(c, f, ink.line, seed: seed, draw: draw);
}

void _outlined(
  Canvas c,
  Rect r,
  BlueprintInk ink,
  double press,
  bool disabled,
  double draw,
  int seed,
) {
  if (disabled) {
    draftRect(c, r, ink.hidden, dashes: true, draw: draw);
    return;
  }
  if (press > 0) {
    c.drawRect(r, fillPaint(ink.surface2.withValues(alpha: press)));
    c.save();
    c.clipRect(r);
    hatch(c, r, ink.hatch.withValues(alpha: 0.35 * press), spacing: 5);
    c.restore();
  }
  draftRect(c, r, ink.line, seed: seed, draw: draw);
  if (press > 0) {
    draftRect(
      c,
      r.deflate(3),
      ink.line.withValues(alpha: press),
      width: Weight.thin,
      overshootScale: 0,
    );
  }
}

// A leader under the word, closed by ticks: the word as a called-out length.
void _text(
  Canvas c,
  Rect r,
  BlueprintInk ink,
  double press,
  bool disabled,
  double draw,
) {
  final double y = r.bottom - 7;
  final Offset a = Offset(r.left + 8, y), b = Offset(r.right - 8, y);
  final Color col = disabled ? ink.hidden : ink.line;
  if (press > 0 && !disabled) {
    final Rect band = Rect.fromLTRB(a.dx, r.top + 6, b.dx, y);
    c.save();
    c.clipRect(band);
    hatch(c, band, ink.hatch.withValues(alpha: 0.32 * press), spacing: 4.5);
    c.restore();
  }
  final Paint p = strokePaint(
    col,
    disabled ? Weight.thin : lerpDouble(Weight.thin, Weight.heavy, press)!,
  );
  if (disabled) {
    dashed(c, a, b, p, reveal: draw);
  } else {
    final Offset mid = Offset.lerp(a, b, 0.5)!;
    line(c, mid, a, p, draw);
    line(c, mid, b, p, draw);
  }
  final double tick = 3.5 * span(draw, 0.7, 1);
  if (tick > 0) {
    final Paint t = strokePaint(col, Weight.thin);
    c.drawLine(a.translate(0, -tick), a.translate(0, tick), t);
    c.drawLine(b.translate(0, -tick), b.translate(0, tick), t);
  }
}

// Crop marks round the glyph's square; held, the square is drawn in.
void _icon(
  Canvas c,
  Rect r,
  BlueprintInk ink,
  double press,
  bool disabled,
  double draw,
) {
  final double s = math.min(r.width, r.height) - 8;
  final Rect q = Rect.fromCenter(center: r.center, width: s, height: s);
  final Color col = disabled ? ink.hidden : ink.line;
  final Paint p = strokePaint(col, Weight.thin);
  final double arm = 5 * clamp01(draw * 1.4);
  for (int i = 0; i < 4; i++) {
    final Offset k = corner(q, i);
    final double sx = (k.dx < q.center.dx) ? 1 : -1;
    final double sy = (k.dy < q.center.dy) ? 1 : -1;
    c.drawLine(k, k.translate(sx * arm, 0), p);
    c.drawLine(k, k.translate(0, sy * arm), p);
  }
  if (press > 0 && !disabled) {
    c.save();
    c.clipRect(q);
    hatch(c, q, ink.hatch.withValues(alpha: 0.4 * press), spacing: 4);
    c.restore();
    draftRect(
      c,
      q,
      ink.line.withValues(alpha: press),
      width: Weight.thin,
      overshootScale: 0,
    );
  }
}

// A drilled hole: its circle and centre lines that overrun it.
void _circle(
  Canvas c,
  Rect r,
  BlueprintInk ink,
  double press,
  bool disabled,
  double draw,
  int seed,
) {
  final Offset o = r.center;
  final double rad = math.min(r.width, r.height) / 2 - 1.5;
  final Color col = disabled ? ink.hidden : ink.line;
  if (press > 0 && !disabled) {
    c.drawCircle(o, rad, fillPaint(ink.surface2.withValues(alpha: press)));
    c.drawCircle(
      o,
      rad - 3.5,
      strokePaint(ink.line.withValues(alpha: press), Weight.thin),
    );
  }
  final Paint p = strokePaint(col, Weight.outline);
  if (disabled) {
    dashedArc(c, o, rad, p, reveal: draw);
  } else {
    final double start = -math.pi / 2 + hash01(seed, 3) * math.pi;
    c.drawArc(
      Rect.fromCircle(center: o, radius: rad),
      start,
      2 * math.pi * clamp01(draw),
      false,
      p,
    );
  }
  final Paint cl = strokePaint(col.withValues(alpha: col.a * 0.8), Weight.hair);
  final double e = rad + 6;
  final double cr = span(draw, 0.4, 1);
  centreLine(c, o.translate(-e, 0), o.translate(e, 0), cl, reveal: cr);
  centreLine(c, o.translate(0, -e), o.translate(0, e), cl, reveal: cr);
}

/// A circle as hidden line: dashes round its circumference.
void dashedArc(
  Canvas c,
  Offset o,
  double rad,
  Paint p, {
  double dash = 4,
  double gap = 3,
  double reveal = 1,
}) {
  final double circ = 2 * math.pi * rad * clamp01(reveal);
  final Rect box = Rect.fromCircle(center: o, radius: rad);
  for (double s = 0; s < circ; s += dash + gap) {
    c.drawArc(
      box,
      -math.pi / 2 + s / rad,
      math.min(dash, circ - s) / rad,
      false,
      p,
    );
  }
}

/// A card: a surface drafted round with overrunning corners, a registration
/// mark in its far corner, [caption] lettered into a break in its top edge
/// (`FIG. 2 — TODAY`), and, on a hero card, its width dimensioned above it.
void paintBlueprintCard(
  Canvas c,
  Rect r,
  BlueprintInk ink, {
  double draw = 1,
  int seed = 0,
  String? caption,
  bool dimensioned = false,
  bool filled = true,
}) {
  if (draw <= 0) {
    return;
  }
  final double fill = span(draw, 0.35, 0.95);
  if (filled && fill > 0) {
    c.drawRect(r, fillPaint(ink.surface.withValues(alpha: fill)));
  }
  double gapFrom = 0;
  c.save();
  if (caption != null) {
    // The top edge breaks for the caption.
    gapFrom = r.left + 12;
    final double w = annotation(caption, ink.lineSoft).width;
    c.clipRect(
      Rect.fromLTRB(gapFrom, r.top - 3, gapFrom + w + 10, r.top + 3),
      clipOp: ClipOp.difference,
    );
  }
  draftRect(
    c,
    r,
    ink.line.withValues(alpha: 0.9),
    width: 1.0,
    seed: seed,
    draw: draw,
  );
  c.restore();
  if (caption != null) {
    final TextPainter tp = annotation(caption, ink.lineSoft);
    letter(
      c,
      tp,
      Offset(gapFrom + 5, r.top - tp.height / 2),
      reveal: span(draw, 0.3, 0.9),
    );
  }
  registration(
    c,
    r.bottomRight.translate(-10, -10),
    2.6,
    ink.lineSoft.withValues(alpha: 0.8),
    draw: span(draw, 0.6, 1),
  );
  if (dimensioned) {
    dimension(
      c,
      r.topLeft,
      r.topRight,
      const Offset(0, -1),
      caption != null ? 14 : 10,
      'W ${r.width.round()}',
      ink.lineSoft,
      draw: span(draw, 0.5, 1),
    );
  }
}

/// A sheet rising over the page: a fresh drawing sheet, its top a ruled
/// border with zone ticks and a hatched slot for a grabber.
void paintBlueprintSheet(
  Canvas c,
  Rect r,
  BlueprintInk ink, {
  double draw = 1,
}) {
  if (draw <= 0) {
    return;
  }
  c.drawRect(r, fillPaint(ink.surface.withValues(alpha: span(draw, 0, 0.6))));
  final Paint heavy = strokePaint(ink.line, Weight.heavy);
  final double w = r.width;
  final Offset mid = Offset(r.center.dx, r.top);
  line(c, mid, Offset(r.left, r.top), heavy, draw);
  line(c, mid, Offset(r.right, r.top), heavy, draw);
  final double rule = span(draw, 0.2, 1);
  final Paint thin = strokePaint(ink.lineSoft, Weight.hair);
  line(c, Offset(mid.dx, r.top + 4), Offset(r.left, r.top + 4), thin, rule);
  line(c, Offset(mid.dx, r.top + 4), Offset(r.right, r.top + 4), thin, rule);
  final int zones = math.max(4, (w / 64).round());
  final double tick = span(draw, 0.4, 1);
  if (tick > 0) {
    for (int i = 1; i < zones; i++) {
      final double x = r.left + w * i / zones;
      c.drawLine(Offset(x, r.top), Offset(x, r.top + 4), thin);
    }
    for (int i = 0; i < zones; i++) {
      if (i == zones ~/ 2 || i == zones ~/ 2 - 1) {
        continue;
      }
      label(
        c,
        String.fromCharCode(65 + i),
        ink.lineSoft,
        Offset(r.left + w * (i + 0.5) / zones, r.top + 10),
        opacity: tick,
        size: 6.5,
      );
    }
  }
  final Rect slot = Rect.fromCenter(
    center: Offset(r.center.dx, r.top + 12),
    width: 36,
    height: 5,
  );
  final double sl = span(draw, 0.5, 1);
  if (sl > 0) {
    c.save();
    c.clipRect(slot);
    hatch(c, slot, ink.line.withValues(alpha: 0.7 * sl), spacing: 2.2);
    c.restore();
    c.drawRect(slot, strokePaint(ink.line.withValues(alpha: sl), Weight.thin));
  }
}

/// The Log button: a filled disc drafted as a counterbored hole, centre lines
/// overrunning it, its section hatched as it is pressed in.
void paintBlueprintLogButton(
  Canvas c,
  Rect r,
  BlueprintInk ink, {
  double press = 0,
  double draw = 1,
  int seed = 0,
}) {
  if (draw <= 0) {
    return;
  }
  final Offset o = r.center;
  final double rad = math.min(r.width, r.height) / 2;
  final double face = rad * (1 - 0.06 * press);
  final double bore = rad + 4;
  final double start = -math.pi / 2 + hash01(seed, 5) * math.pi;
  if (press > 0) {
    _ring
      ..reset()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: o, radius: bore))
      ..addOval(Rect.fromCircle(center: o, radius: face));
    c.save();
    c.clipPath(_ring);
    hatch(
      c,
      Rect.fromCircle(center: o, radius: bore),
      ink.hatch.withValues(alpha: ink.hatch.a * press),
      spacing: 2.4,
    );
    c.restore();
  }
  // The disc is inked out from its centre once its rim is down.
  final double fill = easeOutCubic(span(draw, 0.45, 0.95));
  if (fill > 0) {
    c.drawCircle(o, face * fill, fillPaint(ink.fill));
  }
  c.drawArc(
    Rect.fromCircle(center: o, radius: face),
    start,
    2 * math.pi * clamp01(draw),
    false,
    strokePaint(ink.line, Weight.outline),
  );
  c.drawArc(
    Rect.fromCircle(center: o, radius: bore),
    start + math.pi,
    2 * math.pi * span(draw, 0.2, 1),
    false,
    strokePaint(ink.line.withValues(alpha: 0.75), Weight.hair),
  );
  final Paint cl = strokePaint(ink.lineSoft, Weight.hair);
  final double cr = span(draw, 0.5, 1);
  final double e = bore + 7;
  for (int i = 0; i < 4; i++) {
    final Offset u = switch (i) {
      0 => const Offset(1, 0),
      1 => const Offset(0, 1),
      2 => const Offset(-1, 0),
      _ => const Offset(0, -1),
    };
    line(c, o + u * (bore + 1.5), o + u * e, cl, cr);
  }
}

final Path _ring = Path();
