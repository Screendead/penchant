import 'dart:math' as math;
import 'package:flutter/painting.dart';

import 'package:flutter/foundation.dart';
import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/pen.dart';

// The place bar as a drawing's title block: a ruled strip of fields along its
// top (drawn by, scale, sheet, date) over a row of cells, one per place and
// the Log button's in the middle. The place shown is the sheet: SHEET 2 OF 4
// when the second place is open, and its cell is framed twice.

/// What a title block says. [date] is lettered as given (e.g. `14.12.26`).
@immutable
class BlueprintTitleData {
  const BlueprintTitleData({
    required this.date,
    this.drawnBy = 'PENCHANT',
    this.scale = '1:1',
  });

  final String date;
  final String drawnBy;
  final String scale;
}

/// The bar's cells: one per place, left to right, with the Log button's cell
/// ([log]) set into the middle of the row. [info] is the strip of fields.
@immutable
class BlueprintTitleCells {
  const BlueprintTitleCells(this.info, this.places, this.log);

  final Rect info;
  final List<Rect> places;
  final Rect log;
}

/// Lays out [bar] as PlaceBar does: [inset] each side, [places] equal cells,
/// [logWidth] for the Log button in the middle; [infoHeight] along the top
/// holds the fields, and [rowHeight] the cells under it (the rest is the
/// home indicator's).
BlueprintTitleCells blueprintTitleCells(
  Rect bar, {
  int places = 4,
  double logWidth = 76,
  double inset = 6,
  double infoHeight = 15,
  double rowHeight = 60,
}) {
  final Rect info = Rect.fromLTWH(bar.left, bar.top, bar.width, infoHeight);
  final double top = bar.top + infoHeight;
  final double bottom = math.min(bar.bottom, top + rowHeight);
  final double cell = (bar.width - 2 * inset - logWidth) / places;
  final List<Rect> out = <Rect>[];
  double x = bar.left + inset;
  Rect log = Rect.zero;
  for (int i = 0; i < places; i++) {
    if (i == places ~/ 2) {
      log = Rect.fromLTRB(x, top, x + logWidth, bottom);
      x += logWidth;
    }
    out.add(Rect.fromLTRB(x, top, x + cell, bottom));
    x += cell;
  }
  return BlueprintTitleCells(info, out, log);
}

/// The title block. [selected] may be fractional while the place changes,
/// sliding the double frame between cells. [fill] is the launch occasion: the
/// rules are drawn, then each field is lettered in, a pen at its tip.
/// Without [ground] the bar's own fill shows; without [sheets] (where the
/// place shown is not known here) the third field counts the sheets and no
/// cell is framed.
void paintBlueprintTitleBlock(
  Canvas c,
  Rect bar,
  BlueprintTitleCells cells,
  BlueprintInk ink,
  BlueprintTitleData data, {
  double selected = 0,
  double fill = 1,
  bool ground = true,
  bool sheets = true,
}) {
  if (ground) {
    c.drawRect(bar, fillPaint(ink.surface));
  }
  final double rules = easeOutCubic(span(fill, 0, 0.45));
  final Paint heavy = strokePaint(ink.line, Weight.heavy);
  final Paint thin = strokePaint(
    ink.lineSoft.withValues(alpha: 0.8),
    Weight.thin,
  );
  final double yTop = bar.top + Weight.heavy / 2;
  final double yInfo = cells.info.bottom;
  line(c, Offset(bar.left, yTop), Offset(bar.right, yTop), heavy, rules);
  line(c, Offset(bar.right, yInfo), Offset(bar.left, yInfo), thin, rules);

  // Fields along the strip: each a caption and a value.
  final int n = cells.places.length;
  final int sheet = selected.round().clamp(0, n - 1) + 1;
  final List<(String, String)> fields = <(String, String)>[
    ('DRN', data.drawnBy),
    ('SCALE', data.scale),
    if (sheets) ('SHEET', '$sheet OF $n') else ('SHEETS', '$n'),
    ('DATE', data.date),
  ];
  // Widths in proportion to what each field holds, as a title block's are.
  const List<double> share = <double>[0.3, 0.2, 0.27, 0.23];
  double x = bar.left;
  for (int i = 0; i < fields.length; i++) {
    final double w = bar.width * share[i];
    if (i > 0) {
      final double drop = span(rules, 0.3 + 0.1 * i, 0.7 + 0.1 * i);
      line(c, Offset(x, yTop), Offset(x, yInfo), thin, drop);
    }
    final double write = span(fill, 0.4 + 0.12 * i, 0.62 + 0.12 * i);
    final TextPainter cap = annotation(fields[i].$1, ink.lineSoft, size: 6);
    final TextPainter val = annotation(
      fields[i].$2,
      ink.line,
      size: 7.5,
      weight: FontWeight.w600,
    );
    final double cy = (yTop + yInfo) / 2;
    final Offset capAt = Offset(x + 5, cy - cap.height / 2);
    final Offset valAt = Offset(capAt.dx + cap.width + 4, cy - val.height / 2);
    letter(c, cap, capAt, reveal: span(write, 0, 0.35));
    final double vr = span(write, 0.3, 1);
    letter(c, val, valAt, reveal: vr);
    if (vr > 0 && vr < 1) {
      _nib(c, Offset(valAt.dx + val.width * vr, cy + val.height / 2), ink);
    }
    x += w;
  }

  // The cells: rules between places, numbered in their corners.
  final double cellsIn = span(fill, 0.2, 0.7);
  for (int i = 0; i < n; i++) {
    final Rect r = cells.places[i];
    final double a = span(cellsIn, i * 0.12, 0.6 + i * 0.12);
    if (a <= 0) {
      continue;
    }
    final bool rightOfLog = i == n ~/ 2;
    if (i > 0 && !rightOfLog) {
      line(c, Offset(r.left, yInfo), Offset(r.left, r.bottom - 6), thin, a);
    }
    label(
      c,
      (i + 1).toString().padLeft(2, '0'),
      ink.lineSoft,
      Offset(r.left + 8, yInfo + 4.5),
      opacity: a * 0.85,
      size: 5.5,
    );
  }
  // The Log button's cell is set off by heavier rules.
  final double logIn = span(cellsIn, 0.2, 0.8);
  line(
    c,
    Offset(cells.log.left, yInfo),
    Offset(cells.log.left, cells.log.bottom - 2),
    thin,
    logIn,
  );
  line(
    c,
    Offset(cells.log.right, yInfo),
    Offset(cells.log.right, cells.log.bottom - 2),
    thin,
    logIn,
  );

  // The sheet shown: its cell framed twice, the frame sliding between cells.
  final double sel = sheets ? span(fill, 0.55, 0.9) : 0;
  if (sel > 0) {
    final int lo = selected.floor().clamp(0, n - 1);
    final int hi = math.min(lo + 1, n - 1);
    final Rect a = cells.places[lo], b = cells.places[hi];
    final Rect f = Rect.lerp(a, b, selected - lo)!.deflate(4);
    final Rect frame = Rect.fromLTRB(f.left, yInfo + 3, f.right, f.bottom - 2);
    draftRect(
      c,
      frame,
      ink.line.withValues(alpha: sel),
      width: Weight.thin,
      overshootScale: 0.6,
      draw: sel,
    );
    // The sheet's own rule, heavy along the frame's head.
    line(
      c,
      Offset(frame.left + 16, frame.top),
      Offset(frame.right - 8, frame.top),
      strokePaint(ink.line.withValues(alpha: sel), Weight.heavy),
      sel,
    );
  }
}

void _nib(Canvas c, Offset at, BlueprintInk ink) {
  c.drawCircle(at, 1.6, fillPaint(ink.nib));
  c.drawCircle(
    at,
    3.6,
    strokePaint(ink.nib.withValues(alpha: 0.35), Weight.hair),
  );
}
