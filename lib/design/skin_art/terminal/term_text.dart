import 'package:material_ui/material_ui.dart';

/// Laid-out text by string and style, so painters that redraw every frame
/// lay each label out once. Bounded: the oldest entry goes first.
class TermTextCache {
  TermTextCache({this.capacity = 96});

  final int capacity;
  final Map<(String, TextStyle), TextPainter> _painters =
      <(String, TextStyle), TextPainter>{};

  TextPainter painter(String text, TextStyle style) {
    final (String, TextStyle) key = (text, style);
    final TextPainter? hit = _painters.remove(key);
    if (hit != null) {
      _painters[key] = hit;
      return hit;
    }
    if (_painters.length >= capacity) {
      final (String, TextStyle) oldest = _painters.keys.first;
      _painters.remove(oldest)!.dispose();
    }
    final TextPainter p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    _painters[key] = p;
    return p;
  }

  /// Paints [text] with its left edge at [x] and its line box centred on [cy];
  /// returns the box painted.
  Rect paintAt(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double cy,
  ) {
    final TextPainter p = painter(text, style);
    final Offset o = Offset(x, cy - p.height / 2);
    p.paint(canvas, o);
    return o & p.size;
  }

  void dispose() {
    for (final TextPainter p in _painters.values) {
      p.dispose();
    }
    _painters.clear();
  }
}

/// Crisp lines as filled rects on whole points, the way a character cell
/// display draws them.
void termHLine(Canvas c, double x0, double x1, double y, double t, Paint p) =>
    c.drawRect(Rect.fromLTRB(x0, y, x1, y + t), p);

void termVLine(Canvas c, double x, double y0, double y1, double t, Paint p) =>
    c.drawRect(Rect.fromLTRB(x, y0, x + t, y1), p);

/// A line of dots, [pitch] apart, each [t] square.
void termDotted(
  Canvas c,
  double x0,
  double x1,
  double y,
  double t,
  double pitch,
  Paint p,
) {
  for (double x = x0; x < x1 - t / 2; x += pitch) {
    c.drawRect(Rect.fromLTWH(x, y, t, t), p);
  }
}

/// [r] grown to whole points, so 1 pt lines land on pixels.
Rect termSnap(Rect r) => Rect.fromLTRB(
  r.left.floorToDouble(),
  r.top.floorToDouble(),
  r.right.ceilToDouble(),
  r.bottom.ceilToDouble(),
);
