import 'dart:math' as math;
import 'dart:ui' show Brightness;

import 'package:flutter/painting.dart';
import 'package:tracker/design/tokens.dart';

// The drafting primitives every Blueprint piece draws with. Paints and paths
// are reused across calls (the UI thread is single), so a frame allocates
// nothing but what Canvas itself does.

/// Line weights, in logical pixels, after drafting convention.
abstract final class Weight {
  static const double outline = 1.25;
  static const double heavy = 1.75;
  static const double thin = 0.6;
  static const double hair = 0.5;
}

final Paint _stroke = Paint()
  ..isAntiAlias = true
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.butt;
final Paint _fill = Paint()
  ..isAntiAlias = true
  ..style = PaintingStyle.fill;
final Path _path = Path();

/// The shared stroke paint, set to [color] and [width].
Paint strokePaint(Color color, double width, {StrokeCap cap = StrokeCap.butt}) {
  _stroke
    ..color = color
    ..strokeWidth = width
    ..strokeCap = cap;
  return _stroke;
}

/// The shared fill paint, set to [color].
Paint fillPaint(Color color) => _fill..color = color;

/// A stable value in [0, 1) from a seed and a salt; the same inputs always give
/// the same line, so nothing shimmers from frame to frame.
double hash01(int seed, int salt) {
  int h = (seed * 0x27d4eb2d) ^ (salt * 0x165667b1) ^ 0x9e3779b9;
  h = (h ^ (h >> 15)) * 0x2c1b3c6d;
  h = (h ^ (h >> 12)) * 0x297a2d39;
  h ^= h >> 15;
  return (h & 0xFFFFFF) / 0x1000000;
}

double clamp01(double t) => t < 0 ? 0 : (t > 1 ? 1 : t);

/// [t] mapped from [a, b] to [0, 1], clamped.
double span(double t, double a, double b) => clamp01((t - a) / (b - a));

double easeOutCubic(double t) {
  final double u = 1 - t;
  return 1 - u * u * u;
}

double easeInOutCubic(double t) =>
    t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

double easeOutExpo(double t) =>
    t >= 1 ? 1 : 1 - math.pow(2, -10 * t).toDouble();

/// A spring that overshoots once and settles, for things that land.
double easeOutBack(double t, [double s = 1.9]) {
  final double u = t - 1;
  return 1 + (s + 1) * u * u * u + s * u * u;
}

/// How far a drafted line runs past a corner: 3 to 6.5, by seed and corner.
double overshoot(int seed, int corner) => 3 + 3.5 * hash01(seed, corner + 11);

/// The segment from [a] to [b], of which the first [reveal] is drawn.
void line(Canvas c, Offset a, Offset b, Paint p, [double reveal = 1]) {
  if (reveal <= 0) {
    return;
  }
  c.drawLine(a, reveal >= 1 ? b : Offset.lerp(a, b, reveal)!, p);
}

/// A dashed segment. [phase] shifts the pattern along the line.
void dashed(
  Canvas c,
  Offset a,
  Offset b,
  Paint p, {
  double dash = 4,
  double gap = 3,
  double phase = 0,
  double reveal = 1,
}) {
  final double len = (b - a).distance * clamp01(reveal);
  if (len <= 0) {
    return;
  }
  final double full = (b - a).distance;
  final double dx = (b.dx - a.dx) / full, dy = (b.dy - a.dy) / full;
  final double period = dash + gap;
  double s = -(phase % period);
  while (s < len) {
    final double s0 = math.max(s, 0), s1 = math.min(s + dash, len);
    if (s1 > s0) {
      c.drawLine(
        Offset(a.dx + dx * s0, a.dy + dy * s0),
        Offset(a.dx + dx * s1, a.dy + dy * s1),
        p,
      );
    }
    s += period;
  }
}

/// A centre line: long dash, short dash, after drafting convention.
void centreLine(Canvas c, Offset a, Offset b, Paint p, {double reveal = 1}) {
  final double len = (b - a).distance * clamp01(reveal);
  if (len <= 0) {
    return;
  }
  final double full = (b - a).distance;
  final double dx = (b.dx - a.dx) / full, dy = (b.dy - a.dy) / full;
  double s = 0;
  bool long = true;
  while (s < len) {
    final double d = long ? 9.0 : 2.0;
    final double s1 = math.min(s + d, len);
    c.drawLine(
      Offset(a.dx + dx * s, a.dy + dy * s),
      Offset(a.dx + dx * s1, a.dy + dy * s1),
      p,
    );
    s += d + 2.5;
    long = !long;
  }
}

/// A slim drafting arrowhead with its tip at [tip], pointing along [dir].
void arrowhead(
  Canvas c,
  Offset tip,
  Offset dir,
  Color color, {
  double length = 6,
  double width = 1.9,
}) {
  final double d = dir.distance;
  if (d == 0) {
    return;
  }
  final double ux = dir.dx / d, uy = dir.dy / d;
  final double bx = tip.dx - ux * length, by = tip.dy - uy * length;
  _path
    ..reset()
    ..moveTo(tip.dx, tip.dy)
    ..lineTo(bx - uy * width, by + ux * width)
    ..lineTo(bx + uy * width, by - ux * width)
    ..close();
  c.drawPath(_path, fillPaint(color));
}

/// A rectangle drafted as four lines that each run past both corners. With
/// [draw] under 1, a pen runs round it from the top left and flicks the
/// overruns out last; [dashes] draws them as hidden lines.
void draftRect(
  Canvas c,
  Rect r,
  Color color, {
  double width = Weight.outline,
  int seed = 0,
  double draw = 1,
  double overshootScale = 1,
  bool dashes = false,
}) {
  if (draw <= 0) {
    return;
  }
  final Paint p = strokePaint(color, width);
  if (dashes) {
    for (int i = 0; i < 4; i++) {
      dashed(c, corner(r, i), corner(r, i + 1), p, reveal: draw);
    }
    return;
  }
  // One pen run round from the top left, then the overruns flicked out.
  final double run = span(draw, 0, 0.85);
  if (run < 1) {
    perimeterRun(c, r, 0, 2 * (r.width + r.height) * run, p);
  } else {
    c.drawRect(r, p);
  }
  final double ext = span(draw, 0.85, 1) * overshootScale;
  if (ext <= 0) {
    return;
  }
  for (int i = 0; i < 4; i++) {
    final Offset a = corner(r, i), b = corner(r, i + 1);
    final Offset u = (b - a) / (b - a).distance;
    c.drawLine(a, a - u * overshoot(seed, i * 2) * ext, p);
    c.drawLine(b, b + u * overshoot(seed, i * 2 + 1) * ext, p);
  }
}

/// Corner [i] of [r], clockwise from the top left, wrapping.
Offset corner(Rect r, int i) => switch (i % 4) {
  0 => r.topLeft,
  1 => r.topRight,
  2 => r.bottomRight,
  _ => r.bottomLeft,
};

/// A dimension line between [a] and [b], set [offset] away from them on the
/// side [normal] points to, with extension lines, arrowheads and
/// [text] centred in a break of the line.
void dimension(
  Canvas c,
  Offset a,
  Offset b,
  Offset normal,
  double offset,
  String text,
  Color color, {
  double draw = 1,
  double size = 8,
}) {
  if (draw <= 0) {
    return;
  }
  final Offset n = normal / normal.distance;
  final Paint p = strokePaint(color, Weight.thin);
  final double ext = clamp01(draw * 2.2);
  line(c, a + n * 2, a + n * (offset + 3), p, ext);
  line(c, b + n * 2, b + n * (offset + 3), p, ext);
  final Offset da = a + n * offset, db = b + n * offset;
  final Offset mid = Offset.lerp(da, db, 0.5)!;
  final TextPainter tp = annotation(text, color, size: size);
  final double half = (db - da).distance / 2;
  final double gapHalf = math.min(tp.width / 2 + 4, half - 8);
  final Offset u = (db - da) / (db - da).distance;
  final double t = clamp01((draw - 0.25) / 0.75);
  // Each half grows from the label out to its arrow.
  line(c, mid - u * gapHalf, mid - u * (gapHalf + (half - gapHalf) * t), p);
  line(c, mid + u * gapHalf, mid + u * (gapHalf + (half - gapHalf) * t), p);
  if (t >= 1) {
    arrowhead(c, da, da - db, color, length: 5, width: 1.6);
    arrowhead(c, db, db - da, color, length: 5, width: 1.6);
  }
  label(c, text, color, mid, opacity: (draw - 0.1) / 0.5, size: size);
}

/// A registration mark: a small circle crossed by lines that overrun it.
void registration(
  Canvas c,
  Offset o,
  double r,
  Color color, {
  double draw = 1,
}) {
  if (draw <= 0) {
    return;
  }
  final Paint p = strokePaint(color, Weight.thin);
  c.drawArc(
    Rect.fromCircle(center: o, radius: r),
    -math.pi / 2,
    2 * math.pi * clamp01(draw),
    false,
    p,
  );
  final double e = r * 1.8 * clamp01(draw * 1.5);
  c.drawLine(o.translate(-e, 0), o.translate(e, 0), p);
  c.drawLine(o.translate(0, -e), o.translate(0, e), p);
}

/// Section hatching at 45° across [area], [spacing] apart. The caller clips.
void hatch(
  Canvas c,
  Rect area,
  Color color, {
  double spacing = 3.5,
  double width = Weight.hair,
  double phase = 0,
}) {
  final Paint p = strokePaint(color, width);
  final double h = area.height;
  for (
    double x = area.left - h + (phase % spacing);
    x < area.right;
    x += spacing
  ) {
    c.drawLine(Offset(x, area.bottom), Offset(x + h, area.top), p);
  }
}

/// A point at distance [s] along the perimeter of [r], clockwise from its
/// top-left corner.
Offset perimeterPoint(Rect r, double s) {
  final double w = r.width, h = r.height, per = 2 * (w + h);
  double d = s % per;
  if (d < 0) {
    d += per;
  }
  if (d < w) {
    return Offset(r.left + d, r.top);
  }
  d -= w;
  if (d < h) {
    return Offset(r.right, r.top + d);
  }
  d -= h;
  if (d < w) {
    return Offset(r.right - d, r.bottom);
  }
  d -= w;
  return Offset(r.left, r.bottom - d);
}

/// The perimeter distance of the point of [r]'s edge nearest [p].
double perimeterOf(Rect r, Offset p) {
  final double w = r.width, h = r.height;
  final double dl = (p.dx - r.left).abs(),
      dr = (p.dx - r.right).abs(),
      dt = (p.dy - r.top).abs(),
      db = (p.dy - r.bottom).abs();
  final double m = math.min(math.min(dl, dr), math.min(dt, db));
  final double x = p.dx.clamp(r.left, r.right) - r.left;
  final double y = p.dy.clamp(r.top, r.bottom) - r.top;
  if (m == dt) {
    return x;
  }
  if (m == dr) {
    return w + y;
  }
  if (m == db) {
    return w + h + (w - x);
  }
  return 2 * w + h + (h - y);
}

/// The perimeter of [r] from distance [s0] to [s1] (s1 may be less than s0,
/// for a trace running anticlockwise), corners included.
void perimeterRun(Canvas c, Rect r, double s0, double s1, Paint p) {
  if (s0 == s1) {
    return;
  }
  final double per = 2 * (r.width + r.height);
  final List<double> corners = <double>[
    0,
    r.width,
    r.width + r.height,
    2 * r.width + r.height,
  ];
  final double lo = math.min(s0, s1), hi = math.max(s0, s1);
  _path
    ..reset()
    ..moveTo(perimeterPoint(r, lo).dx, perimeterPoint(r, lo).dy);
  // Corners strictly between lo and hi, in order, across every lap they span.
  final int lapLo = (lo / per).floor(), lapHi = (hi / per).floor();
  for (int lap = lapLo; lap <= lapHi; lap++) {
    for (final double k in corners) {
      final double s = lap * per + k;
      if (s > lo && s < hi) {
        final Offset q = perimeterPoint(r, s);
        _path.lineTo(q.dx, q.dy);
      }
    }
  }
  final Offset end = perimeterPoint(r, hi);
  _path.lineTo(end.dx, end.dy);
  c.drawPath(_path, p);
}

final Map<int, TextPainter> _annotations = <int, TextPainter>{};

/// Engineering lettering in Red Hat Mono, upper case, tracked, laid out once
/// and cached by text, size, weight and colour.
TextPainter annotation(
  String text,
  Color color, {
  double size = 8,
  FontWeight weight = FontWeight.w500,
  double tracking = 0.12,
  // Drafting lettering is Red Hat Mono whatever faces a skin sets.
  String family = 'Red Hat Mono',
}) {
  final int key = Object.hash(
    text,
    size,
    weight.value,
    color.toARGB32(),
    tracking,
    family,
  );
  final TextPainter? hit = _annotations[key];
  if (hit != null) {
    return hit;
  }
  if (_annotations.length > 400) {
    // Dropped, not disposed: a caller may still hold one it was given.
    _annotations.clear();
  }
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: family,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: size * tracking,
        color: color,
        height: 1,
        fontFeatures: DialFonts.tabular,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  _annotations[key] = tp;
  return tp;
}

final Map<int, TextPainter> _figures = <int, TextPainter>{};

TextPainter _figure(int char, Color color, double size) => _figures.putIfAbsent(
  Object.hash(char, color.toARGB32(), size, DialFonts.mono),
  () => TextPainter(
    text: TextSpan(
      text: String.fromCharCode(char),
      style: TextStyle(
        fontFamily: DialFonts.mono,
        fontSize: size,
        fontWeight: FontWeight.w500,
        letterSpacing: size * 0.12,
        color: color,
        height: 1,
        fontFeatures: DialFonts.tabular,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(),
);

/// The space [text] takes lettered by [reading].
Size readingSize(String text, {double size = 7}) {
  final TextPainter zero = _figure(0x30, const Color(0xFF000000), size);
  return Size(zero.width * text.length, zero.height);
}

/// Lettering for a reading that changes every frame (a plotter's
/// coordinates), centred on [centre]. The face is monospaced, so it is set
/// one character at a time from characters laid out once each, and nothing
/// is laid out as the figures change. Opacity is stepped in twelfths, as
/// [label]'s is.
void reading(
  Canvas c,
  String text,
  Color color,
  Offset centre, {
  double size = 7,
}) {
  final double q = (clamp01(color.a) * 12).roundToDouble() / 12;
  if (q <= 0) {
    return;
  }
  final Color stepped = color.withValues(alpha: q);
  final Size all = readingSize(text, size: size);
  final double advance = all.width / text.length;
  final Offset origin = centre - Offset(all.width / 2, all.height / 2);
  for (int i = 0; i < text.length; i++) {
    final int char = text.codeUnitAt(i);
    if (char != 0x20) {
      _figure(char, stepped, size).paint(c, origin + Offset(advance * i, 0));
    }
  }
}

/// A few cached values per brightness, each under its own key (a size, as a
/// rule): a sheet is drawn at more than one size in the same frame (two
/// routes in a push, the shell's places against the window), and room for
/// one would make it again on every paint. The least recently used goes,
/// disposed, when a key beyond [room] arrives.
class PerBrightness<T> {
  PerBrightness(this._dispose, {this.room = 3});

  final void Function(T) _dispose;
  final int room;
  final Map<Brightness, Map<int, T>> _slots = <Brightness, Map<int, T>>{};

  T get(Brightness b, int key, T Function() make) {
    // A map literal keeps insertion order, so its first key is the oldest.
    final Map<int, T> kept = _slots.putIfAbsent(b, () => <int, T>{});
    final T? hit = kept.remove(key);
    if (hit != null) {
      kept[key] = hit;
      return hit;
    }
    while (kept.length >= room) {
      _dispose(kept.remove(kept.keys.first) as T);
    }
    return kept[key] = make();
  }
}

/// [tp] centred on [centre].
void paintText(Canvas c, TextPainter tp, Offset centre) =>
    tp.paint(c, centre - Offset(tp.width / 2, tp.height / 2));

/// [text] lettered centred on [centre] at [opacity]. Opacity is stepped in
/// twelfths, each step laid out once, so a fade costs no layer.
void label(
  Canvas c,
  String text,
  Color color,
  Offset centre, {
  double opacity = 1,
  double size = 8,
  FontWeight weight = FontWeight.w500,
}) {
  final double q = (clamp01(opacity) * 12).roundToDouble() / 12;
  if (q <= 0) {
    return;
  }
  paintText(
    c,
    annotation(
      text,
      color.withValues(alpha: color.a * q),
      size: size,
      weight: weight,
    ),
    centre,
  );
}

/// [tp] painted from [left]-[top], clipped to its first [reveal] of width, as
/// a plotter would letter it.
void letter(Canvas c, TextPainter tp, Offset topLeft, {double reveal = 1}) {
  if (reveal <= 0) {
    return;
  }
  if (reveal >= 1) {
    tp.paint(c, topLeft);
    return;
  }
  c.save();
  c.clipRect(
    Rect.fromLTWH(
      topLeft.dx - 1,
      topLeft.dy - 2,
      tp.width * reveal + 1,
      tp.height + 4,
    ),
  );
  tp.paint(c, topLeft);
  c.restore();
}
