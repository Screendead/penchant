import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/press.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/skin_art/terminal/term_text.dart';

abstract final class TermTransitions {
  /// A pushed page types itself in over the old one.
  static const Duration page = Duration(milliseconds: 180);

  /// A place switch is a hard cut with one torn frame between: three frames.
  static const Duration placeSwitch = Duration(milliseconds: 50);
}

/// The typing head of a type-in at [progress]: the rows written in full,
/// and how far across the row being written the cursor has got.
({int rows, double x}) termTypeHead(double progress, Size size, double line) {
  final int total = (size.height / line).ceil();
  final double head = progress.clamp(0.0, 1.0) * total;
  final int rows = head.floor();
  return (rows: rows, x: ((head - rows) * size.width).roundToDouble());
}

/// A page transition: the new screen writes itself in line by line from the
/// top, a block cursor at the typing head, over what was there (dimmed, as a
/// terminal redraw overwrites the old rows).
void paintTermTypeIn(
  Canvas canvas,
  Size size,
  double progress,
  void Function(Canvas canvas) incoming, {
  void Function(Canvas canvas)? outgoing,
  TermInk ink = TermInk.standard,
  double line = 18,
}) {
  if (progress >= 1) {
    incoming(canvas);
    return;
  }
  final ({int rows, double x}) head = termTypeHead(progress, size, line);
  final double y = head.rows * line;
  canvas.drawRect(Offset.zero & size, Paint()..color = ink.tube);
  if (outgoing != null) {
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, y, size.width, size.height));
    outgoing(canvas);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = ink.tube.withValues(alpha: 0.55),
    );
    canvas.restore();
    // The row being overwritten is cleared ahead of the cursor.
    canvas.drawRect(
      Rect.fromLTWH(0, y, size.width, line),
      Paint()..color = ink.tube,
    );
  }
  final Path written = Path()
    ..addRect(Rect.fromLTWH(0, 0, size.width, y))
    ..addRect(Rect.fromLTWH(0, y, head.x, line));
  canvas.save();
  canvas.clipPath(written, doAntiAlias: false);
  incoming(canvas);
  canvas.restore();
  final Rect cursor = Rect.fromLTWH(head.x, y + 2, line * 0.55, line - 4);
  canvas.drawRect(
    cursor.inflate(3),
    Paint()..color = ink.phosphor.withValues(alpha: 0.25),
  );
  canvas.drawRect(cursor, Paint()..color = ink.hot);
}

/// A place switch: the old place, one torn frame (the new place glitched,
/// with bands of the old one left in it), then the new place.
void paintTermPlaceSwitch(
  Canvas canvas,
  Size size,
  double progress,
  void Function(Canvas canvas) outgoing,
  void Function(Canvas canvas) incoming, {
  int seed = 0,
  TermInk ink = TermInk.standard,
}) {
  if (progress < 0.34) {
    outgoing(canvas);
    return;
  }
  if (progress >= 0.67) {
    incoming(canvas);
    return;
  }
  final Rect all = Offset.zero & size;
  canvas.save();
  canvas.clipRect(all);
  canvas.drawRect(all, Paint()..color = ink.tube);
  paintTermGlitch(canvas, all, 0.9, seed, incoming, frame: seed);
  final math.Random rnd = math.Random(seed);
  for (int i = 0; i < 3; i++) {
    final double top = rnd.nextDouble() * size.height;
    final double h = 6 + rnd.nextDouble() * 40;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, top, size.width, h));
    canvas.translate((rnd.nextDouble() - 0.5) * 60, 0);
    outgoing(canvas);
    canvas.restore();
  }
  canvas.restore();
}

/// How much of [full] is typed at [progress], at an even rate.
String termTyped(String full, double progress) =>
    full.substring(0, (full.length * progress.clamp(0.0, 1.0)).ceil());

/// A heading typing itself in when its screen first appears: the typed part
/// and, while typing, a block cursor after it. Returns the painted width.
double paintTermTypedLine(
  Canvas canvas,
  Offset at,
  String full,
  double progress,
  TextStyle style,
  TermTextCache text, {
  TermInk ink = TermInk.standard,
  bool cursorAfter = false,
  double seconds = 0,
}) {
  final String shown = termTyped(full, progress);
  final TextPainter tp = text.painter(shown, style);
  tp.paint(canvas, at);
  final bool typing = progress < 1;
  if (typing || (cursorAfter && seconds % 1.06 < 0.53)) {
    final double h = (style.fontSize ?? 14) * 0.95;
    final Rect block = Rect.fromLTWH(
      at.dx + tp.width + 2,
      at.dy + (tp.height - h) / 2,
      h * 0.55,
      h,
    );
    canvas.drawRect(block, Paint()..color = typing ? ink.hot : ink.phosphor);
  }
  return tp.width;
}
