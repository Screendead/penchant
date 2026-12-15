import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/skin_art/terminal/term_text.dart';

enum TermButtonKind { filled, outlined, text, icon, circle }

/// The block cursor's blink: on for the first half of each second, so four
/// frames a second show it evenly.
bool termCursorOn(double seconds) => seconds % 1 < 0.5;

/// How inverted a pressed control is (1: a phosphor block with tube-black
/// text), as a function of the press's progress 0..1 over its one second.
/// A hard two-frame flash, with no easing: a terminal has none.
double termInvert(double press) => press >= 0 && press < 0.045 ? 1 : 0;

/// The label colour a button's foreground takes for its state.
Color termButtonLabel({
  required TermButtonKind kind,
  TermInk ink = TermInk.standard,
  bool held = false,
  double press = -1,
  bool disabled = false,
}) {
  if (disabled) {
    return ink.dim.withValues(alpha: 0.75);
  }
  if (termInvert(press) > 0) {
    return ink.tube;
  }
  if (held) {
    return ink.hot;
  }
  return kind == TermButtonKind.outlined || kind == TermButtonKind.text
      ? ink.phosphor
      : ink.bright;
}

/// A button as a bracketed command, `[ MOVE A SESSION ]`, drawn in thin pixel
/// lines. [label] is where the label sits (for the cursor and the text
/// kind's prompt); [cursor] blinks a block after it, for the focused or
/// primary button. [held] (a finger down) lights it and pulls the brackets
/// in; in the press's first two frames it inverts.
void paintTermButton(
  Canvas canvas,
  Rect rect, {
  required TermButtonKind kind,
  TermInk ink = TermInk.standard,
  bool held = false,
  double press = -1,
  bool disabled = false,
  bool cursor = false,
  double seconds = 0,
  Rect? label,
}) {
  final bool inverted = !disabled && termInvert(press) > 0;
  final bool lit = held && !disabled;
  final Color edge = disabled
      ? ink.faint
      : (kind == TermButtonKind.outlined ? ink.dim : ink.phosphor);
  final Paint p = Paint()..color = edge;
  final Rect r = Rect.fromLTRB(
    rect.left.roundToDouble(),
    rect.top.roundToDouble(),
    rect.right.roundToDouble(),
    rect.bottom.roundToDouble(),
  ).deflate(lit && kind != TermButtonKind.circle ? 2 : 0);
  switch (kind) {
    case TermButtonKind.filled:
    case TermButtonKind.outlined:
      _commandBox(canvas, r, ink, p, kind, inverted, disabled, lit);
    case TermButtonKind.text:
      _prompt(canvas, r, ink, p, inverted, lit, disabled, label);
    case TermButtonKind.icon:
      _iconBrackets(canvas, r, ink, p, inverted, lit, disabled);
    case TermButtonKind.circle:
      paintPixelRing(
        canvas,
        r.center,
        r.shortestSide / 2,
        color: edge,
        fill: inverted
            ? ink.phosphor
            : (lit ? ink.phosphor.withValues(alpha: 0.3) : null),
        glow: disabled ? null : ink.phosphor,
      );
  }
  if (cursor && !disabled && label != null && termCursorOn(seconds)) {
    final double h = (label.height + 2).roundToDouble();
    final Rect block = Rect.fromLTWH(
      (label.right + 4).roundToDouble(),
      (label.center.dy - h / 2).roundToDouble(),
      (h * 0.58).roundToDouble(),
      h,
    );
    final Color c = inverted ? ink.tube : ink.phosphor;
    canvas.drawRect(
      block.inflate(2),
      Paint()..color = c.withValues(alpha: inverted ? 0 : 0.18),
    );
    canvas.drawRect(block, Paint()..color = c);
  }
}

void _commandBox(
  Canvas canvas,
  Rect r,
  TermInk ink,
  Paint p,
  TermButtonKind kind,
  bool inverted,
  bool disabled,
  bool held,
) {
  final bool filled = kind == TermButtonKind.filled;
  if (inverted) {
    canvas.drawRect(
      r.inflate(3),
      Paint()..color = ink.phosphor.withValues(alpha: 0.25),
    );
    canvas.drawRect(r, Paint()..color = ink.phosphor);
    return;
  }
  if (held) {
    canvas.drawRect(r, Paint()..color = ink.phosphor.withValues(alpha: 0.3));
  } else if (filled && !disabled) {
    canvas.drawRect(
      r.deflate(1),
      Paint()..color = ink.phosphor.withValues(alpha: 0.1),
    );
  } else if (disabled && filled) {
    _dither(canvas, r.deflate(3), ink.faint.withValues(alpha: 0.7), 3);
  }
  final double serif = math.min(10, r.width / 6).roundToDouble();
  final double t = filled ? 2 : 1.5;
  void brackets(Paint line, double grow) {
    final double g = grow;
    termVLine(canvas, r.left - g, r.top - g, r.bottom + g, t + 2 * g, line);
    termVLine(
      canvas,
      r.right - t - g,
      r.top - g,
      r.bottom + g,
      t + 2 * g,
      line,
    );
    for (final double y in <double>[r.top - g, r.bottom - t - g]) {
      termHLine(canvas, r.left - g, r.left + serif + g, y, t + 2 * g, line);
      termHLine(canvas, r.right - serif - g, r.right + g, y, t + 2 * g, line);
    }
  }

  // [ ... ], with the glow a bright line throws on the glass round it.
  if (!disabled) {
    brackets(Paint()..color = ink.phosphor.withValues(alpha: 0.14), 2);
  }
  brackets(p, 0);
  if (filled) {
    // The span between the brackets, dotted: a box drawn in characters.
    final Paint dots = Paint()..color = p.color.withValues(alpha: 0.55);
    for (final double y in <double>[r.top, r.bottom - 1]) {
      termDotted(
        canvas,
        r.left + serif + 3,
        r.right - serif - 2,
        y,
        1,
        3,
        dots,
      );
    }
  }
}

void _prompt(
  Canvas canvas,
  Rect r,
  TermInk ink,
  Paint p,
  bool inverted,
  bool held,
  bool disabled,
  Rect? label,
) {
  final Rect l = label ?? r.deflate(8);
  if (inverted || held) {
    canvas.drawRect(
      Rect.fromLTRB(l.left - 22, r.top + 6, l.right + 6, r.bottom - 6),
      Paint()..color = ink.phosphor.withValues(alpha: inverted ? 1 : 0.25),
    );
  }
  final Paint c = Paint()..color = inverted ? ink.tube : p.color;
  // A pixel chevron, `>`, in 2 pt cells.
  final double cy = l.center.dy.roundToDouble();
  final double x = (l.left - 16).roundToDouble();
  for (int i = 0; i < 4; i++) {
    canvas.drawRect(Rect.fromLTWH(x + i * 2, cy - 7 + i * 2, 2, 2), c);
    canvas.drawRect(Rect.fromLTWH(x + i * 2, cy + 5 - i * 2, 2, 2), c);
  }
  canvas.drawRect(Rect.fromLTWH(x + 8, cy - 1, 2, 2), c);
  if (!inverted) {
    termDotted(
      canvas,
      l.left,
      l.right,
      (l.bottom + 2).roundToDouble(),
      1,
      2,
      Paint()..color = p.color.withValues(alpha: disabled ? 0.4 : 0.6),
    );
  }
}

void _iconBrackets(
  Canvas canvas,
  Rect r,
  TermInk ink,
  Paint p,
  bool inverted,
  bool held,
  bool disabled,
) {
  final Rect box = termSnap(
    Rect.fromCenter(
      center: r.center,
      width: math.min(r.width, 40),
      height: math.min(r.height, 36),
    ),
  );
  if (inverted) {
    canvas.drawRect(box, Paint()..color = ink.phosphor);
    return;
  }
  if (held) {
    canvas.drawRect(box, Paint()..color = ink.phosphor.withValues(alpha: 0.3));
  }
  const double serif = 6;
  const double t = 1.5;
  termVLine(canvas, box.left, box.top, box.bottom, t, p);
  termHLine(canvas, box.left, box.left + serif, box.top, t, p);
  termHLine(canvas, box.left, box.left + serif, box.bottom - t, t, p);
  termVLine(canvas, box.right - t, box.top, box.bottom, t, p);
  termHLine(canvas, box.right - serif, box.right, box.top, t, p);
  termHLine(canvas, box.right - serif, box.right, box.bottom - t, t, p);
}

/// A circle as a raster would draw it: square cells on a [cell] grid, lit
/// where the ring passes. [fill] lights the inside too.
void paintPixelRing(
  Canvas canvas,
  Offset center,
  double radius, {
  required Color color,
  Color? fill,
  Color? glow,
  double cell = 3,
}) {
  final Path ring = Path();
  final Path inner = Path();
  final int n = (radius / cell).ceil() + 1;
  final double rr = radius - cell * 0.6;
  final Offset c = Offset(
    (center.dx / cell).roundToDouble() * cell,
    (center.dy / cell).roundToDouble() * cell,
  );
  for (int i = -n; i < n; i++) {
    for (int j = -n; j < n; j++) {
      final double dx = (i + 0.5) * cell, dy = (j + 0.5) * cell;
      final double d = math.sqrt(dx * dx + dy * dy);
      final Rect cellRect = Rect.fromLTWH(
        c.dx + i * cell,
        c.dy + j * cell,
        cell - 0.6,
        cell - 0.6,
      );
      if ((d - rr).abs() <= cell * 0.55) {
        ring.addRect(cellRect);
      } else if (fill != null && d < rr) {
        inner.addRect(cellRect);
      }
    }
  }
  if (glow != null) {
    canvas.drawPath(
      ring,
      Paint()
        ..color = glow.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
  }
  if (fill != null) {
    canvas.drawPath(inner, Paint()..color = fill);
  }
  canvas.drawPath(ring, Paint()..color = color);
}

void _dither(Canvas canvas, Rect r, Color color, double pitch) {
  final Paint p = Paint()..color = color;
  int row = 0;
  for (double y = r.top; y < r.bottom; y += pitch, row++) {
    for (
      double x = r.left + (row.isOdd ? pitch / 2 : 0);
      x < r.right;
      x += pitch
    ) {
      canvas.drawRect(Rect.fromLTWH(x, y, 1, 1), p);
    }
  }
}

/// A gap in a border holding a caption, closed by ticks: `┤ TODAY ├`.
/// Returns the caption's box.
Rect _caption(
  Canvas canvas,
  TermTextCache text,
  String caption,
  TextStyle style,
  double x,
  double y,
  Paint tick, {
  bool alignRight = false,
}) {
  final TextPainter tp = text.painter(caption, style);
  final double left = alignRight ? x - tp.width - 7 : x + 7;
  final Rect box = Rect.fromLTWH(left, y - tp.height / 2, tp.width, tp.height);
  termVLine(canvas, left - 6, y - 3, y + 4, 1, tick);
  termVLine(canvas, box.right + 5, y - 3, y + 4, 1, tick);
  tp.paint(canvas, box.topLeft);
  return box;
}

/// A card as a pane: a 1 pt border in phosphor whose corners burn brighter,
/// an ASCII title bar, `┌─┤ TODAY ├──────┤ 0x1F ├─┐`, and an optional
/// footer in the bottom border.
void paintTermPane(
  Canvas canvas,
  Rect rect, {
  required TermTextCache text,
  String? title,
  String? coord,
  String? footer,
  TermInk ink = TermInk.standard,
  double focus = 0,
  bool fill = true,
}) {
  final Rect r = termSnap(rect);
  if (fill) {
    canvas.drawRect(r, Paint()..color = ink.pane.withValues(alpha: 0.93));
  }
  canvas.drawRect(
    r.inflate(1.5),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = ink.phosphor.withValues(alpha: 0.05 + 0.05 * focus),
  );
  final Paint edge = Paint()
    ..color = ink.phosphor.withValues(alpha: 0.42 + 0.3 * focus);
  final Paint corner = Paint()..color = ink.phosphor;
  final TextStyle titleStyle = TermType.command(11, color: ink.hot, bloom: 0.8);
  final TextStyle small = TermType.glow(
    9.5,
    color: ink.dim,
    tracking: 0.6,
    bloom: 0,
  );
  final double top = r.top;
  final Rect t = title == null
      ? Rect.fromLTRB(r.left + 6, top, r.left - 6, top)
      : _caption(
          canvas,
          text,
          title.toUpperCase(),
          titleStyle,
          r.left + 8,
          top + 0.5,
          corner,
        );
  Rect? c;
  if (coord != null) {
    c = _caption(
      canvas,
      text,
      coord,
      small,
      r.right - 8,
      top + 0.5,
      edge,
      alignRight: true,
    );
  }
  termHLine(canvas, r.left, t.left - 6, top, 1, edge);
  termHLine(
    canvas,
    t.right + 6,
    c == null ? r.right : c.left - 6,
    top,
    1,
    edge,
  );
  if (c != null) {
    termHLine(canvas, c.right + 6, r.right, top, 1, edge);
  }
  final double bottom = r.bottom - 1;
  if (footer != null) {
    final Rect f = _caption(
      canvas,
      text,
      footer,
      small,
      r.left + 8,
      bottom + 0.5,
      edge,
    );
    termHLine(canvas, r.left, f.left - 6, bottom, 1, edge);
    termHLine(canvas, f.right + 6, r.right, bottom, 1, edge);
  } else {
    termHLine(canvas, r.left, r.right, bottom, 1, edge);
  }
  termVLine(canvas, r.left, top, r.bottom, 1, edge);
  termVLine(canvas, r.right - 1, top, r.bottom, 1, edge);
  // ┌ ┐ └ ┘ burnt in at 2 pt.
  const double leg = 7;
  termHLine(canvas, r.left, r.left + leg, top, 2, corner);
  termVLine(canvas, r.left, top, top + leg, 2, corner);
  termHLine(canvas, r.right - leg, r.right, top, 2, corner);
  termVLine(canvas, r.right - 2, top, top + leg, 2, corner);
  termHLine(canvas, r.left, r.left + leg, r.bottom - 2, 2, corner);
  termVLine(canvas, r.left, r.bottom - leg, r.bottom, 2, corner);
  termHLine(canvas, r.right - leg, r.right, r.bottom - 2, 2, corner);
  termVLine(canvas, r.right - 2, r.bottom - leg, r.bottom, 2, corner);
}

/// The place bar as a tmux status line: a green band of windows,
/// `0:today*  1:train-`, the current one inverted, a gap for the Log button
/// in the middle, and under it the session's name and the clock.
void paintTermStatusLine(
  Canvas canvas,
  Rect rect, {
  required List<String> places,
  required int current,
  required TermTextCache text,
  int? previous,
  String session = 'penchant',
  String clock = '',
  double logGap = 76,
  TermInk ink = TermInk.standard,
}) {
  final Rect r = termSnap(rect);
  canvas.drawRect(r, Paint()..color = ink.tube.withValues(alpha: 0.97));
  termHLine(
    canvas,
    r.left,
    r.right,
    r.top,
    1,
    Paint()..color = ink.phosphor.withValues(alpha: 0.5),
  );
  const double bandH = 24;
  final double bandTop = r.top + 14;
  final Rect band = Rect.fromLTWH(r.left, bandTop, r.width, bandH);
  canvas.drawRect(band, Paint()..color = ink.phosphor.withValues(alpha: 0.13));
  final double cy = band.center.dy;
  final int half = (places.length + 1) ~/ 2;
  final double mid = r.center.dx;
  final double leftSpan = mid - logGap / 2 - r.left;
  final double rightStart = mid + logGap / 2;
  final double rightSpan = r.right - rightStart;
  for (int i = 0; i < places.length; i++) {
    final bool left = i < half;
    final int slots = left ? half : places.length - half;
    final int k = left ? i : i - half;
    final double span = left ? leftSpan : rightSpan;
    final double x0 = (left ? r.left : rightStart) + span * k / slots;
    final double slotCentre = x0 + span / slots / 2;
    final String flag = i == current ? '*' : (i == previous ? '-' : ' ');
    final String label = '$i:${places[i]}$flag';
    final bool on = i == current;
    final TextStyle style = TermType.glow(
      12.5,
      weight: on ? FontWeight.w700 : FontWeight.w500,
      color: on ? ink.tube : ink.phosphor,
      bloom: on ? 0 : 0.7,
    );
    final TextPainter tp = text.painter(label, style);
    final double x = (slotCentre - tp.width / 2).roundToDouble();
    if (on) {
      canvas.drawRect(
        Rect.fromLTWH(x - 6, bandTop, tp.width + 12, bandH),
        Paint()..color = ink.phosphor,
      );
      canvas.drawRect(
        Rect.fromLTWH(x - 6, bandTop - 2, tp.width + 12, bandH + 4),
        Paint()..color = ink.phosphor.withValues(alpha: 0.16),
      );
    }
    tp.paint(canvas, Offset(x, cy - tp.height / 2));
  }
  final TextStyle dim = TermType.glow(
    10,
    color: ink.dim,
    bloom: 0,
    tracking: 0.4,
  );
  final double row2 = bandTop + bandH + 12;
  text.paintAt(canvas, '[$session]', dim, r.left + 12, row2);
  if (clock.isNotEmpty) {
    final TextPainter tp = text.painter(clock, dim);
    tp.paint(canvas, Offset(r.right - 12 - tp.width, row2 - tp.height / 2));
  }
}

/// The Log button: a disc rasterised in phosphor cells with a plus cut out
/// of it, haloed by the cells the beam bleeds into. Held, it inverts.
/// The Log button as a square block of [side], centred on the origin: the
/// phosphor filled in, the plus cut out of it in the tube's black, square
/// brackets standing off it and a faint square of glow. No curve anywhere.
void paintTermLogBlock(
  Canvas canvas,
  double side, {
  TermInk ink = TermInk.standard,
}) {
  final double h = (side / 2).roundToDouble();
  final Rect box = Rect.fromLTRB(-h, -h, h, h);
  canvas.drawRect(
    box.inflate(6),
    Paint()..color = ink.phosphor.withValues(alpha: 0.07),
  );
  canvas.drawRect(
    box.inflate(3),
    Paint()..color = ink.phosphor.withValues(alpha: 0.12),
  );
  canvas.drawRect(box, Paint()..color = ink.phosphor);
  // Scanlines across the block, as on every lit surface of the tube.
  final Paint scan = Paint()..color = ink.tube.withValues(alpha: 0.18);
  for (double y = box.top + 2; y < box.bottom; y += 3) {
    canvas.drawRect(Rect.fromLTWH(box.left, y, box.width, 1), scan);
  }
  final double arm = (side * 0.24).roundToDouble();
  const double t = 4;
  final Paint cut = Paint()..color = ink.tube;
  canvas.drawRect(Rect.fromLTRB(-arm, -t / 2, arm, t / 2), cut);
  canvas.drawRect(Rect.fromLTRB(-t / 2, -arm, t / 2, arm), cut);
  final Paint edge = Paint()..color = ink.bright;
  final double g = h + 4, serif = (side * 0.2).roundToDouble();
  for (final double x in <double>[-g, g - 2]) {
    termVLine(canvas, x, -g, g, 2, edge);
  }
  for (final double y in <double>[-g, g - 2]) {
    termHLine(canvas, -g, -g + serif, y, 2, edge);
    termHLine(canvas, g - serif, g, y, 2, edge);
  }
}

void paintTermLogButton(
  Canvas canvas,
  Offset center,
  double diameter, {
  TermInk ink = TermInk.standard,
  bool held = false,
  double press = -1,
  double seconds = 0,
}) {
  const double cell = 4;
  final bool inverted = held || termInvert(press) > 0;
  final int n = (diameter / cell / 2).ceil() + 3;
  final double r = diameter / 2;
  final Offset c = Offset(
    (center.dx / cell).roundToDouble() * cell,
    (center.dy / cell).roundToDouble() * cell,
  );
  final Path body = Path(), halo = Path(), halo2 = Path();
  final Path rim = Path();
  final double arm = (r * 0.5 / cell).roundToDouble() * cell;
  // Rows the idle scan is lighting, two at a time, every 3.6 s.
  final double scan = (seconds % 3.6) / 0.9;
  final int scanRow = scan < 1 ? (-n + scan * 2 * n).floor() : 1 << 20;
  final Path lit = Path();
  for (int i = -n; i < n; i++) {
    for (int j = -n; j < n; j++) {
      final double dx = (i + 0.5) * cell, dy = (j + 0.5) * cell;
      final double d = math.sqrt(dx * dx + dy * dy);
      final Rect cr = Rect.fromLTWH(
        c.dx + i * cell + 0.4,
        c.dy + j * cell + 0.4,
        cell - 0.8,
        cell - 0.8,
      );
      if (d <= r) {
        final bool inPlus =
            (dx.abs() < cell && dy.abs() < arm) ||
            (dy.abs() < cell && dx.abs() < arm);
        if (inPlus) {
          continue;
        } else if (d > r - cell) {
          rim.addRect(cr);
        } else if ((j - scanRow).abs() <= 0 || j == scanRow + 1) {
          lit.addRect(cr);
        } else {
          body.addRect(cr);
        }
      } else if (d <= r + cell) {
        halo.addRect(cr);
      } else if (d <= r + 2 * cell) {
        halo2.addRect(cr);
      }
    }
  }
  canvas.drawCircle(
    c,
    r + cell * 3,
    Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          ink.phosphor.withValues(alpha: inverted ? 0.1 : 0.22),
          ink.phosphor.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r + cell * 3)),
  );
  // The tube behind the disc, so nothing shows between its cells.
  canvas.drawCircle(c, r + cell * 2, Paint()..color = ink.tube);
  canvas.drawPath(halo, Paint()..color = ink.phosphor.withValues(alpha: 0.2));
  canvas.drawPath(halo2, Paint()..color = ink.phosphor.withValues(alpha: 0.06));
  // The plus, cut clean out of the disc.
  final Rect bar = Rect.fromCenter(center: c, width: cell * 2, height: arm * 2);
  final Paint plusPaint = Paint()..color = inverted ? ink.hot : ink.tube;
  final Color cellColor = inverted ? ink.tube : ink.phosphor;
  canvas.drawPath(body, Paint()..color = cellColor);
  canvas.drawPath(lit, Paint()..color = inverted ? ink.tube : ink.bright);
  canvas.drawPath(rim, Paint()..color = inverted ? ink.phosphor : ink.bright);
  canvas.drawRect(bar, plusPaint);
  canvas.drawRect(
    Rect.fromCenter(center: c, width: arm * 2, height: cell * 2),
    plusPaint,
  );
}

/// A sheet's chrome: a double rule across the top, `╔═╡ RECORD ╞══╗`, a
/// grabber of three blocks, single rules down the sides.
void paintTermSheet(
  Canvas canvas,
  Rect rect, {
  required TermTextCache text,
  String? title,
  TermInk ink = TermInk.standard,
  bool fill = true,
  bool grabber = true,
}) {
  final Rect r = termSnap(rect);
  if (fill) {
    canvas.drawRect(r, Paint()..color = ink.pane);
  }
  canvas.drawRect(
    Rect.fromLTWH(r.left, r.top - 14, r.width, 14),
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: <Color>[
          ink.phosphor.withValues(alpha: 0.1),
          ink.phosphor.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(r.left, r.top - 14, r.width, 14)),
  );
  final Paint rule = Paint()..color = ink.phosphor.withValues(alpha: 0.8);
  final Paint side = Paint()..color = ink.phosphor.withValues(alpha: 0.35);
  final Paint hot = Paint()..color = ink.hot;
  Rect? cap;
  if (title != null) {
    cap = _caption(
      canvas,
      text,
      title.toUpperCase(),
      TermType.command(11, color: ink.hot, bloom: 0.8),
      r.left + 14,
      r.top + 2,
      hot,
    );
  }
  for (final double y in <double>[r.top, r.top + 4]) {
    if (cap == null) {
      termHLine(canvas, r.left, r.right, y, 1, rule);
    } else {
      termHLine(canvas, r.left, cap.left - 6, y, 1, rule);
      termHLine(canvas, cap.right + 6, r.right, y, 1, rule);
    }
  }
  termVLine(canvas, r.left, r.top, r.bottom, 1, side);
  termVLine(canvas, r.right - 1, r.top, r.bottom, 1, side);
  termVLine(canvas, r.left + 3, r.top + 4, r.top + 12, 1, rule);
  termVLine(canvas, r.right - 4, r.top + 4, r.top + 12, 1, rule);
  // The grabber.
  for (int i = -1; grabber && i <= 1; i++) {
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(r.center.dx + i * 9, r.top + 15),
        width: 6,
        height: 3,
      ),
      Paint()..color = ink.dim,
    );
  }
}
