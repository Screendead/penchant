import 'dart:math' as math;
import 'dart:ui';

import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/pen.dart';

// The sheet behind every screen: the paper, and a grid. The cyanotype's paper
// is mottled where the wash took unevenly; drafting paper is plain. Settled,
// it is one Picture per size and brightness and needs no ticker. On its first
// appearance the grid draws in, the major lines ahead of the minor, and zone
// letters and numbers fill the margin as on a drawing's border.

/// Grid pitch: a minor square, and the minor squares to a major one.
const double blueprintGridMinor = 10;
const int blueprintGridMajorEvery = 5;

final PerBrightness<Picture> _sheets = PerBrightness<Picture>(
  (Picture p) => p.dispose(),
);
final PerBrightness<Picture> _papers = PerBrightness<Picture>(
  (Picture p) => p.dispose(),
);

int _sizeKey(Size size) => Object.hash(size.width.round(), size.height.round());

/// The backdrop over [size]. [draw] is the first appearance (1 settled): the
/// paper is one recorded Picture throughout, and only the grid animates.
void paintBlueprintBackdrop(
  Canvas c,
  Size size,
  BlueprintInk ink, {
  double draw = 1,
}) {
  if (draw >= 1) {
    c.drawPicture(blueprintBackdropPicture(size, ink));
    return;
  }
  c.drawPicture(
    _papers.get(ink.brightness, _sizeKey(size), () {
      final PictureRecorder rec = PictureRecorder();
      _paper(Canvas(rec), size, ink);
      return rec.endRecording();
    }),
  );
  _grid(c, size, ink, draw);
}

/// The settled backdrop as a Picture, for a shader or a raster cache.
Picture blueprintBackdropPicture(Size size, BlueprintInk ink) =>
    _sheets.get(ink.brightness, _sizeKey(size), () {
      final PictureRecorder rec = PictureRecorder();
      final Canvas c = Canvas(rec);
      _paper(c, size, ink);
      _grid(c, size, ink, 1);
      return rec.endRecording();
    });

// Where the grid starts so that a major line runs down the middle.
double _origin(double extent) {
  const double major = blueprintGridMinor * blueprintGridMajorEvery;
  return (extent / 2) % major;
}

// Down the sheet the grid is measured from the top, not the middle: the
// shell's places show the sheet at their own height (the window's less the
// bar) and a pushed page and the eraser's paper at the window's, all from
// the same top edge, and their rules have to meet.
const double _originDown = 22;

// The wash and the dust are laid out over this height, not the sheet's own,
// for the same reason: a shorter sheet is then the top of a taller one.
double _laidOver(Size size) => (size.height / 1000).ceil() * 1000;

void _paper(Canvas c, Size size, BlueprintInk ink) {
  c.drawRect(Offset.zero & size, fillPaint(ink.paper));
  if (ink.brightness == Brightness.dark) {
    _mottle(c, size, ink, 1);
  } else {
    _tooth(c, size, ink, 1);
  }
}

void _grid(Canvas c, Size size, BlueprintInk ink, double draw) {
  final double ox = _origin(size.width);
  const double oy = _originDown;
  const int every = blueprintGridMajorEvery;
  const double minor = blueprintGridMinor;
  // Majors draw over the first 55%, minors from 30% on; each line starts a
  // little after the one before it, so the grid sweeps in from the top left.
  for (final bool major in <bool>[false, true]) {
    final Paint p = strokePaint(
      major ? ink.gridMajor : ink.gridMinor,
      Weight.hair,
    );
    final double a = major ? 0 : 0.3, half = (major ? 0.55 : 0.7) / 2;
    for (double x = ox % minor; x <= size.width; x += minor) {
      if ((((x - ox) / minor).round() % every == 0) != major) {
        continue;
      }
      final double from = a + half * x / size.width;
      final double t = draw >= 1
          ? 1
          : easeOutCubic(span(draw, from, from + half));
      if (t > 0) {
        final double sx = (x * 2).roundToDouble() / 2;
        c.drawLine(Offset(sx, 0), Offset(sx, size.height * t), p);
      }
    }
    for (double y = oy % minor; y <= size.height; y += minor) {
      if ((((y - oy) / minor).round() % every == 0) != major) {
        continue;
      }
      final double from = a + half * y / size.height;
      final double t = draw >= 1
          ? 1
          : easeOutCubic(span(draw, from, from + half));
      if (t > 0) {
        final double sy = (y * 2).roundToDouble() / 2;
        c.drawLine(Offset(0, sy), Offset(size.width * t, sy), p);
      }
    }
  }
  _zones(c, size, ink, ox, oy, span(draw, 0.55, 1));
}

// Zone letters down the left margin and numbers along the right, a major
// square apart, as a drawing's border is zoned.
void _zones(
  Canvas c,
  Size size,
  BlueprintInk ink,
  double ox,
  double oy,
  double t,
) {
  if (t <= 0) {
    return;
  }
  const double major = blueprintGridMinor * blueprintGridMajorEvery;
  final Color col = ink.lineSoft.withValues(alpha: 0.42);
  int n = 0;
  for (double y = oy + major; y < size.height - major * 0.5; y += major) {
    final double cy = y - major / 2;
    label(
      c,
      String.fromCharCode(65 + n % 26),
      col,
      Offset(5, cy),
      opacity: t,
      size: 6,
    );
    label(c, '${n + 1}', col, Offset(size.width - 5, cy), opacity: t, size: 6);
    final Paint p = strokePaint(col, Weight.hair);
    c.drawLine(Offset(0, y), Offset(9 * t, y), p);
    c.drawLine(Offset(size.width, y), Offset(size.width - 9 * t, y), p);
    n++;
  }
}

// The cyanotype's mottle: broad soft patches where the wash ran lighter, and
// a fine speckle, laid out from a fixed seed.
void _mottle(Canvas c, Size size, BlueprintInk ink, double t) {
  if (t <= 0) {
    return;
  }
  final Paint p = Paint()..isAntiAlias = true;
  final double tall = _laidOver(size);
  final int patches = (size.width * tall / 26000).round().clamp(8, 90);
  for (int i = 0; i < patches; i++) {
    final double x = hash01(7, i * 3) * size.width;
    final double y = hash01(7, i * 3 + 1) * tall;
    final double r = 60 + hash01(7, i * 3 + 2) * 170;
    if (y - r > size.height) {
      continue;
    }
    final double a = (0.16 + 0.26 * hash01(9, i)) * t;
    p.shader = Gradient.radial(Offset(x, y), r, <Color>[
      ink.paperMottle.withValues(alpha: a),
      ink.paperMottle.withValues(alpha: 0),
    ]);
    c.drawCircle(Offset(x, y), r, p);
  }
  p.shader = null;
  // A darker pooling towards the edges, as a print dried from its middle.
  p.shader = Gradient.radial(
    size.center(Offset.zero),
    math.max(size.width, size.height) * 0.75,
    <Color>[const Color(0x00000000), Color.fromRGBO(2, 10, 28, 0.32 * t)],
    <double>[0.55, 1],
  );
  c.drawRect(Offset.zero & size, p);
  final Paint dot = fillPaint(ink.line.withValues(alpha: 0.05 * t));
  final int specks = (size.width * tall / 900).round();
  for (int i = 0; i < specks; i++) {
    final double y = hash01(13, i * 2 + 1) * tall;
    if (y <= size.height + 1) {
      c.drawCircle(
        Offset(hash01(13, i * 2) * size.width, y),
        0.35 + hash01(17, i) * 0.55,
        dot,
      );
    }
  }
}

// Drafting paper's tooth: the faintest graphite dust.
void _tooth(Canvas c, Size size, BlueprintInk ink, double t) {
  if (t <= 0) {
    return;
  }
  final Paint dot = fillPaint(ink.line.withValues(alpha: 0.035 * t));
  final double tall = _laidOver(size);
  final int specks = (size.width * tall / 700).round();
  for (int i = 0; i < specks; i++) {
    final double y = hash01(21, i * 2 + 1) * tall;
    if (y <= size.height + 1) {
      c.drawCircle(
        Offset(hash01(21, i * 2) * size.width, y),
        0.3 + hash01(23, i) * 0.5,
        dot,
      );
    }
  }
}
