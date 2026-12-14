import 'dart:math' as math;
import 'dart:ui' show BlendMode, Image, Picture, PictureRecorder, lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/pen.dart';
import 'package:tracker/design/skin_art/blueprint/title_block.dart';
import 'package:tracker/design/skin_art/blueprint/transitions.dart';
import 'package:tracker/design/skin_art/blueprint/backdrop.dart';
import 'package:tracker/design/tokens.dart';

// The three occasions.
//
// Launch: the grid draws in, then the title block fills in, field by field,
// then the page's lines.
//
// Theme switched: a plotter traces the new theme in line by line, its gantry
// stepping down the sheet and its pen running back and forth, the new theme
// left behind it.
//
// Entry saved: a rubber stamp, APPROVED and today's date, thunks onto the Log
// button, holds a moment and lifts.

/// Where launch stands at [t] (0 to 1, about 1.6 s): the backdrop's draw, the
/// title block's fill, and the page chrome's draw.
@immutable
class BlueprintLaunchFrame {
  const BlueprintLaunchFrame(this.backdrop, this.titleBlock, this.chrome);

  final double backdrop;
  final double titleBlock;
  final double chrome;
}

BlueprintLaunchFrame blueprintLaunchFrame(double t) => BlueprintLaunchFrame(
  span(t, 0, 0.55),
  span(t, 0.2, 0.95),
  easeOutCubic(span(t, 0.4, 1)),
);

/// The plotter's rows: one a band of about 56 px.
int _plotRows(Size size) => math.max(6, (size.height / 56).ceil());

// Row, and the pen's x, at [t]. The pen runs back and forth, easing at each
// end of a row as a plotter's carriage does.
(int, double, double) _plotAt(Size size, double t) {
  final int rows = _plotRows(size);
  final double pos = clamp01(t) * rows;
  final int row = math.min(pos.floor(), rows - 1);
  final double local = pos - row;
  final double run = easeInOutCubic(local);
  final double x = row.isEven ? run * size.width : (1 - run) * size.width;
  return (row, x, local);
}

final Path _plotted = Path();

// What the plotter has traced by [t] into [_plotted]: every row above its
// pen, and its own row as scan lines trailing the pen.
void _trace(Size size, double t) {
  final int rows = _plotRows(size);
  final double pitch = size.height / rows;
  final (int row, double x, double _) = _plotAt(size, t);
  if (row > 0) {
    _plotted.addRect(Rect.fromLTWH(0, 0, size.width, row * pitch));
  }
  addScanRow(
    _plotted,
    Rect.fromLTWH(0, row * pitch, size.width, pitch),
    row.isEven ? x / size.width : 1 - x / size.width,
    ltr: row.isEven,
  );
}

/// Clips [c] to what the plotter has traced by [t]; paint the new theme's
/// screen after it, over the old.
void clipBlueprintPlotted(Canvas c, Size size, double t) {
  if (t >= 1) {
    return;
  }
  _plotted
    ..reset()
    ..fillType = PathFillType.nonZero;
  _trace(size, t);
  c.clipPath(_plotted);
}

/// Clips [c] to what the plotter has not yet traced by [t]: the rest of the
/// row it is on and every row under it.
void clipBlueprintUnplotted(Canvas c, Size size, double t) {
  if (t <= 0) {
    return;
  }
  _plotted
    ..reset()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size);
  _trace(size, t);
  c.clipPath(_plotted);
}

/// The plotter at [t]: rails down both edges, the gantry across the row
/// being traced, the carriage and its pen at the trace's tip, and the pen's
/// coordinates.
void paintBlueprintPlotter(Canvas c, Size size, double t, BlueprintInk ink) {
  if (t <= 0 || t >= 1) {
    return;
  }
  final int rows = _plotRows(size);
  final double pitch = size.height / rows;
  final (int row, double x, double local) = _plotAt(size, t);
  // The gantry steps to the next row over the last tenth of this one.
  final double step = easeInOutCubic(span(local, 0.9, 1));
  final double gy = (row + 0.5 + (row < rows - 1 ? step : 0)) * pitch;
  final double fadeIn = span(t, 0, 0.04), fadeOut = 1 - span(t, 0.96, 1);
  final double a = fadeIn * fadeOut;
  final Color lineCol = ink.line.withValues(alpha: a);
  final Color soft = ink.lineSoft.withValues(alpha: 0.8 * a);

  // Rails, ticked a row apart.
  final Paint rail = strokePaint(soft, Weight.thin);
  for (final double rx in <double>[7, size.width - 7]) {
    c.drawLine(Offset(rx, 0), Offset(rx, size.height), rail);
    for (int i = 0; i <= rows; i++) {
      c.drawLine(Offset(rx - 3, i * pitch), Offset(rx + 3, i * pitch), rail);
    }
  }
  // The gantry: two rules across, with hatched trucks on the rails.
  // The beam is solid so it reads over either theme.
  c.drawRect(
    Rect.fromLTRB(0, gy - 6, size.width, gy + 6),
    fillPaint(ink.surface.withValues(alpha: 0.9 * a)),
  );
  final Paint g = strokePaint(lineCol, Weight.thin);
  c.drawLine(Offset(0, gy - 6), Offset(size.width, gy - 6), g);
  c.drawLine(Offset(0, gy + 6), Offset(size.width, gy + 6), g);
  for (final double rx in <double>[7, size.width - 7]) {
    final Rect truck = Rect.fromCenter(
      center: Offset(rx, gy),
      width: 12,
      height: 20,
    );
    c.drawRect(truck, fillPaint(ink.surface.withValues(alpha: a)));
    c.save();
    c.clipRect(truck);
    hatch(c, truck, ink.hatch.withValues(alpha: ink.hatch.a * a), spacing: 2.4);
    c.restore();
    c.drawRect(truck, g);
  }
  // The trace's tip: a scan line down the row being traced.
  final double ry = row * pitch;
  c.drawLine(
    Offset(x, ry),
    Offset(x, ry + pitch),
    strokePaint(ink.construction.withValues(alpha: a), Weight.outline),
  );
  // The carriage, riding the gantry over the pen.
  final Rect car = Rect.fromCenter(
    center: Offset(x, gy),
    width: 22,
    height: 18,
  );
  c.drawRect(car, fillPaint(ink.surface.withValues(alpha: 0.92 * a)));
  c.drawRect(car, strokePaint(lineCol, Weight.outline));
  final Paint cross = strokePaint(lineCol, Weight.hair);
  c.drawLine(Offset(x - 16, gy), Offset(x + 16, gy), cross);
  c.drawLine(Offset(x, gy - 13), Offset(x, gy + 13), cross);
  c.drawCircle(Offset(x, gy), 4, strokePaint(lineCol, Weight.thin));
  c.drawCircle(Offset(x, gy), 1.6, fillPaint(ink.nib.withValues(alpha: a)));
  // Its coordinates, on the side with room.
  final bool right = x < size.width - 110;
  final String text =
      'X ${x.toStringAsFixed(1).padLeft(5)}  Y ${gy.toStringAsFixed(1).padLeft(5)}';
  final TextPainter tp = transientAnnotation(
    text,
    ink.line.withValues(alpha: a),
  );
  final Offset at = Offset(
    right ? x + 18 + tp.width / 2 : x - 18 - tp.width / 2,
    gy - 17,
  );
  // On its own plate, legible over the old theme as well as the new.
  final Rect plate = Rect.fromCenter(
    center: at,
    width: tp.width + 8,
    height: tp.height + 6,
  );
  c.drawRect(plate, fillPaint(ink.surface.withValues(alpha: 0.92 * a)));
  c.drawRect(plate, strokePaint(soft, Weight.hair));
  paintText(c, tp, at);
  tp.dispose();
}

/// The moment in the entry-saved occasion (0 to 1, about 1.4 s) at which the
/// stamp strikes: the time for a firm haptic.
const double blueprintStampStrike = 0.16;

Future<void> blueprintStampHaptic() => HapticFeedback.mediumImpact();

final OnePerBrightness<Image> _stamps = OnePerBrightness<Image>(
  (Image i) => i.dispose(),
);

// Rastered at five times its size: it lands from 1.45 times, on a 3x screen.
const double _stampRatio = 5;

/// The stamp at [t] over the Log button at [logButton]: it drops from above
/// the glass (half as big again), strikes, settles, holds and lifts. [date] is lettered as given
/// (`14 DEC 2026`).
void paintBlueprintStamp(
  Canvas c,
  Rect logButton,
  double t,
  BlueprintInk ink, {
  required String date,
  String word = 'APPROVED',
}) {
  if (t <= 0 || t >= 1) {
    return;
  }
  final Image img = _stamp(word, date, ink);
  const double ratio = _stampRatio;
  final double w = img.width / ratio, h = img.height / ratio;
  const double strike = blueprintStampStrike;
  double scale;
  double alpha;
  if (t < strike) {
    final double f = t / strike;
    scale = lerpDouble(1.45, 1, f * f)!;
    alpha = clamp01(f * 2.5) * 0.55;
  } else if (t < 0.3) {
    final double f = span(t, strike, 0.3);
    // Struck: it squashes, then springs to its own size.
    scale = 1 - 0.05 * math.sin(f * math.pi) * (1 - f);
    alpha = 1;
  } else {
    scale = 1 + 0.03 * span(t, 0.8, 1);
    alpha = 1 - easeInOutCubic(span(t, 0.78, 1));
  }
  // It lands on the button's crown, its date clear of the glyph.
  final Offset o = Offset(logButton.center.dx, logButton.top - 20);
  // The impact: a ring thrown off the strike, and flecks of ink.
  if (t >= strike && t < 0.45) {
    final double f = span(t, strike, 0.45);
    final double rr = lerpDouble(w * 0.42, w * 0.7, easeOutCubic(f))!;
    c.drawOval(
      Rect.fromCenter(center: o, width: rr * 2, height: rr * 1.1),
      strokePaint(ink.stamp.withValues(alpha: 0.45 * (1 - f)), Weight.thin),
    );
    final Paint fleck = fillPaint(ink.stamp.withValues(alpha: 0.85 * (1 - f)));
    for (int i = 0; i < 10; i++) {
      final double ang = hash01(31, i) * 2 * math.pi;
      final double d =
          w * (0.42 + 0.3 * hash01(37, i)) * (0.7 + 0.3 * easeOutCubic(f));
      c.drawCircle(
        o + Offset(math.cos(ang) * d, math.sin(ang) * d * 0.55),
        0.8 + 1.4 * hash01(41, i),
        fleck,
      );
    }
  }
  c.save();
  c.translate(o.dx, o.dy);
  c.rotate(-8 * math.pi / 180);
  c.scale(scale);
  final Rect dst = Rect.fromCenter(center: Offset.zero, width: w, height: h);
  final Paint p = Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(0, 0, 0, alpha);
  c.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    dst,
    p,
  );
  c.restore();
}

// The stamp's face, inked, rastered once: a doubled
// border, the word, the date in a box, and the gaps a rubber stamp leaves.
Image _stamp(String word, String date, BlueprintInk ink) => _stamps.get(
  ink.brightness,
  Object.hash(word, date),
  () => _inkStamp(word, date, ink),
);

Image _inkStamp(String word, String date, BlueprintInk ink) {
  const double ratio = _stampRatio;
  final TextPainter big = TextPainter(
    text: TextSpan(
      text: word,
      style: TextStyle(
        fontFamily: DialFonts.display,
        fontSize: 21,
        fontWeight: FontWeight.w900,
        letterSpacing: 3.2,
        height: 1,
        color: ink.stamp,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final TextPainter small = annotation(
    date,
    ink.stamp,
    size: 8.5,
    weight: FontWeight.w700,
    tracking: 0.2,
  );
  final TextPainter sub = annotation(
    'DRG. CHECKED',
    ink.stamp,
    size: 5.5,
    weight: FontWeight.w600,
    tracking: 0.3,
  );
  final double w = big.width + 30, h = 58;
  final PictureRecorder rec = PictureRecorder();
  final Canvas c = Canvas(rec);
  c.scale(ratio);
  final Rect all = Rect.fromLTWH(0, 0, w, h);
  c.saveLayer(all.inflate(2), Paint());
  final Rect outer = all.deflate(2);
  c.drawRRect(
    RRect.fromRectAndRadius(outer, const Radius.circular(3)),
    strokePaint(ink.stamp, 2.6),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(outer.deflate(4), const Radius.circular(1.5)),
    strokePaint(ink.stamp, 0.9),
  );
  big.paint(c, Offset((w - big.width) / 2 + 1.6, 11));
  final double y = 11 + big.height + 5;
  final Rect box = Rect.fromCenter(
    center: Offset(w / 2, y + small.height / 2 + 2),
    width: small.width + 14,
    height: small.height + 6,
  );
  c.drawLine(
    Offset(outer.left + 4, box.center.dy),
    Offset(box.left, box.center.dy),
    strokePaint(ink.stamp, 0.9),
  );
  c.drawLine(
    Offset(box.right, box.center.dy),
    Offset(outer.right - 4, box.center.dy),
    strokePaint(ink.stamp, 0.9),
  );
  c.drawRect(box, strokePaint(ink.stamp, 1.1));
  small.paint(c, box.center - Offset(small.width / 2, small.height / 2));
  sub.paint(c, Offset(outer.left + 7, outer.top + 5.5));
  // The rubber's gaps: speckle and a few dry streaks.
  final Paint gap = Paint()
    ..blendMode = BlendMode.dstOut
    ..isAntiAlias = true;
  for (int i = 0; i < 520; i++) {
    gap.color = Color.fromRGBO(0, 0, 0, 0.35 + 0.65 * hash01(51, i));
    c.drawCircle(
      Offset(hash01(53, i) * w, hash01(57, i) * h),
      0.25 + 0.75 * hash01(59, i) * hash01(61, i),
      gap,
    );
  }
  gap.color = const Color.fromRGBO(0, 0, 0, 0.45);
  gap.style = PaintingStyle.stroke;
  for (int i = 0; i < 5; i++) {
    final double yy = hash01(67, i) * h;
    final double x0 = hash01(71, i) * w * 0.7;
    gap.strokeWidth = 0.4 + 0.8 * hash01(73, i);
    c.drawLine(
      Offset(x0, yy),
      Offset(x0 + 12 + 40 * hash01(79, i), yy + 1.5),
      gap,
    );
  }
  c.restore();
  final Picture pic = rec.endRecording();
  final Image img = pic.toImageSync((w * ratio).ceil(), (h * ratio).ceil());
  pic.dispose();
  big.dispose();
  return img;
}

final OnePerBrightness<Picture> _covers = OnePerBrightness<Picture>(
  (Picture p) => p.dispose(),
);

/// A fresh drawing sheet over [size]: the gridded paper, a ruled border with
/// its zones, and a title block in the lower right lettered with [date].
/// What the plotter lays down before it draws a newly picked theme in.
Picture blueprintCoverSheet(
  Size size,
  BlueprintInk ink,
  String date,
) => _covers.get(
  ink.brightness,
  Object.hash(size.width.round(), size.height.round(), date),
  () {
    final PictureRecorder rec = PictureRecorder();
    final Canvas c = Canvas(rec);
    c.drawPicture(blueprintBackdropPicture(size, ink));
    final Rect border = (Offset.zero & size).deflate(18);
    c.drawRect(border, strokePaint(ink.line, Weight.heavy));
    c.drawRect(border.deflate(5), strokePaint(ink.lineSoft, Weight.hair));
    // Zone ticks between the two rules.
    final Paint tick = strokePaint(ink.lineSoft, Weight.thin);
    for (int i = 1; i < 6; i++) {
      final double x = border.left + border.width * i / 6;
      c.drawLine(Offset(x, border.top), Offset(x, border.top + 5), tick);
      c.drawLine(Offset(x, border.bottom), Offset(x, border.bottom - 5), tick);
    }
    for (int i = 1; i < 10; i++) {
      final double y = border.top + border.height * i / 10;
      c.drawLine(Offset(border.left, y), Offset(border.left + 5, y), tick);
      c.drawLine(Offset(border.right, y), Offset(border.right - 5, y), tick);
    }
    final double w = math.min(300, border.width - 10);
    final Rect block = Rect.fromLTWH(
      border.right - 5 - w,
      border.bottom - 5 - 70,
      w,
      70,
    );
    paintBlueprintTitleBlock(
      c,
      block,
      blueprintTitleCells(block, places: 1, logWidth: 0, infoHeight: 18),
      ink,
      BlueprintTitleData(date: date),
      sheets: false,
    );
    c.drawRect(block, strokePaint(ink.line, Weight.outline));
    final TextPainter title = annotation(
      'PENCHANT',
      ink.line,
      size: 22,
      weight: FontWeight.w700,
      tracking: 0.3,
    );
    title.paint(
      c,
      Offset(block.left + 12, block.top + 18 + (52 - title.height) / 2),
    );
    final TextPainter fig = annotation(
      'FIG. 0 — THE SHEET, REDRAWN',
      ink.lineSoft,
      size: 8,
    );
    fig.paint(c, Offset(block.left, block.top - fig.height - 8));
    return rec.endRecording();
  },
);
