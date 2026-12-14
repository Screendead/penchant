import 'dart:math' as math;
import 'dart:ui' show Picture, PictureRecorder;

import 'package:flutter/painting.dart';

import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/pen.dart';

// The Day Dial's rim as a protractor: a band outside the dial with a degree
// scale (a tick a degree where they stand 2 px apart, longer at 5° and 10°,
// numbered every 30°), centre lines overrunning it at the four quarters, and
// a pointer at the hour now with its reading. A day is 360°, so 15:30 reads
// 232.5°. The settled ring is recorded once per radius and brightness.

/// The band's width outside the dial's radius.
const double blueprintProtractorBand = 20;

final OnePerBrightness<Picture> _rings = OnePerBrightness<Picture>(
  (Picture p) => p.dispose(),
);

/// [angle] is the pointer's, in radians clockwise from the top (midnight),
/// with [reading] lettered beside it; null draws no pointer. The reading is
/// kept inside [bounds] (the screen) where given, dropping under the pointer
/// when it has to move in. [draw] sweeps the ring in from the top. Without
/// [quarters] no centre lines cross it (the dial letters its hours there);
/// with [hours] its scale is a day's, not degrees.
void paintBlueprintProtractor(
  Canvas c,
  Offset centre,
  double radius,
  BlueprintInk ink, {
  double draw = 1,
  double? angle,
  String? reading,
  Rect? bounds,
  bool quarters = true,
  bool hours = false,
}) {
  if (draw <= 0) {
    return;
  }
  if (draw >= 1) {
    final Picture ring = _rings.get(
      ink.brightness,
      Object.hash(radius.round(), quarters, hours),
      () => _record(radius, ink, quarters, hours),
    );
    c.save();
    c.translate(centre.dx, centre.dy);
    c.drawPicture(ring);
    c.restore();
  } else {
    c.save();
    c.translate(centre.dx, centre.dy);
    _ring(c, radius, ink, draw, quarters, hours);
    c.restore();
  }
  if (angle != null) {
    _pointer(
      c,
      centre,
      radius,
      ink,
      angle,
      reading,
      span(draw, 0.7, 1),
      bounds,
    );
  }
}

Picture _record(double radius, BlueprintInk ink, bool quarters, bool hours) {
  final PictureRecorder rec = PictureRecorder();
  _ring(Canvas(rec), radius, ink, 1, quarters, hours);
  return rec.endRecording();
}

Offset _polar(double r, double a) => Offset(r * math.sin(a), -r * math.cos(a));

void _ring(
  Canvas c,
  double radius,
  BlueprintInk ink,
  double draw,
  bool quarters,
  bool hours,
) {
  final double outer = radius + blueprintProtractorBand;
  final double sweep = 2 * math.pi * easeOutCubic(draw);
  final Paint edge = strokePaint(ink.line, 1.0);
  c.drawArc(
    Rect.fromCircle(center: Offset.zero, radius: outer),
    -math.pi / 2,
    sweep,
    false,
    edge,
  );
  c.drawArc(
    Rect.fromCircle(center: Offset.zero, radius: radius),
    -math.pi / 2,
    sweep,
    false,
    strokePaint(ink.lineSoft.withValues(alpha: 0.7), Weight.hair),
  );
  final bool everyDegree = 2 * math.pi * outer / 360 >= 2.2;
  final int step = everyDegree ? 1 : 2;
  final Paint minor = strokePaint(
    ink.lineSoft.withValues(alpha: 0.55),
    Weight.hair,
  );
  final Paint mid = strokePaint(
    ink.lineSoft.withValues(alpha: 0.85),
    Weight.hair,
  );
  final Paint major = strokePaint(ink.line, Weight.thin);
  final int shown = (360 * easeOutCubic(draw)).floor();
  if (hours) {
    // A day's scale: a tick each ten minutes, longer at the half hour and
    // the hour, numbered at 03, 09, 15 and 21 between the dial's own hours.
    for (int k = 0; k * 2.5 < shown; k++) {
      final double a = k * 2.5 * math.pi / 180;
      final bool hour = k % 6 == 0, half = k % 3 == 0;
      c.drawLine(
        _polar(outer, a),
        _polar(outer - (hour ? 8 : (half ? 5 : 3)), a),
        hour ? major : (half ? mid : minor),
      );
    }
    for (int h = 3; h < 24 && h * 15 < shown; h += 6) {
      _letterOnArc(c, h.toString().padLeft(2, '0'), h * 15, radius, ink);
    }
    return;
  }
  for (int d = 0; d < shown; d += step) {
    final double a = d * math.pi / 180;
    final bool ten = d % 10 == 0, five = d % 5 == 0;
    final double len = ten ? 8 : (five ? 5 : 3);
    c.drawLine(
      _polar(outer, a),
      _polar(outer - len, a),
      ten ? major : (five ? mid : minor),
    );
  }
  for (int d = 0; d < shown; d += 30) {
    _letterOnArc(c, '$d', d, radius, ink);
  }
  // Centre lines through the quarters, overrunning the band.
  final double cl = quarters ? span(draw, 0.6, 1) : 0;
  if (cl > 0) {
    final Paint p = strokePaint(
      ink.lineSoft.withValues(alpha: 0.8),
      Weight.hair,
    );
    for (int q = 0; q < 4; q++) {
      final double a = q * math.pi / 2;
      centreLine(
        c,
        _polar(radius - 6, a),
        _polar(outer + 12, a),
        p,
        reveal: cl,
      );
    }
  }
}

// [text] at [degrees] inside the band, lettered along the arc and turned to
// read upright round the lower half.
void _letterOnArc(
  Canvas c,
  String text,
  int degrees,
  double radius,
  BlueprintInk ink,
) {
  final double a = degrees * math.pi / 180;
  final Offset at = _polar(radius + 6.5, a);
  final bool lower = degrees >= 90 && degrees < 270;
  c.save();
  c.translate(at.dx, at.dy);
  c.rotate(lower ? a + math.pi : a);
  paintText(c, annotation(text, ink.lineSoft, size: 6.5), Offset.zero);
  c.restore();
}

void _pointer(
  Canvas c,
  Offset centre,
  double radius,
  BlueprintInk ink,
  double angle,
  String? reading,
  double t,
  Rect? bounds,
) {
  if (t <= 0) {
    return;
  }
  final double outer = radius + blueprintProtractorBand;
  final Offset tip = centre + _polar(outer - 9, angle);
  final Offset base = centre + _polar(outer + 1, angle);
  arrowhead(
    c,
    tip,
    tip - base,
    ink.line.withValues(alpha: t),
    length: 10,
    width: 3.2,
  );
  c.drawLine(
    centre + _polar(radius, angle),
    centre + _polar(outer + 10, angle),
    strokePaint(ink.line.withValues(alpha: t), Weight.thin),
  );
  final double deg = angle * 180 / math.pi % 360;
  final String text = reading ?? '${deg.toStringAsFixed(1)}°';
  final TextPainter tp = annotation(
    text,
    ink.line,
    size: 7.5,
    weight: FontWeight.w600,
  );
  // The reading sits off the pointer's end, kept clear of the ring.
  final Offset end = centre + _polar(outer + 12, angle);
  final double sx = math.sin(angle), sy = -math.cos(angle);
  Offset at = end + Offset(sx * (tp.width / 2 + 2), sy * (tp.height / 2 + 2));
  if (bounds != null) {
    final double lo = bounds.left + tp.width / 2 + 4;
    final double hi = bounds.right - tp.width / 2 - 4;
    final double x = at.dx.clamp(lo, math.max(lo, hi));
    if (x != at.dx) {
      at = Offset(x, at.dy + tp.height + 6);
    }
    at = Offset(
      at.dx,
      at.dy.clamp(bounds.top + tp.height, bounds.bottom - tp.height),
    );
  }
  label(c, text, ink.line, at, opacity: t, size: 7.5, weight: FontWeight.w600);
}
