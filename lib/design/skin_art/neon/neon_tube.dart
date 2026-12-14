import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/neon/neon_palette.dart';

// The neon tube every lit piece of the theme is drawn with: a glass tube that
// shows when unlit, a coloured core, a white-hot centre line, and a bloom.
//
// The bloom is the costly part (two Gaussian blurs), so it is rasterised once
// per shape, size and colour into an image (NeonGlowCache) and replayed with
// an alpha and BlendMode.plus; a frame never blurs. The core lines are plain
// strokes, cheap to draw every frame.
//
// Power is one number for how lit a tube is: 0 is off (glass only), 1 is lit,
// above 1 is a flash (more bloom, a thicker hot line), up to about 2.

/// A colour, or a two-colour gradient, a tube is lit in.
@immutable
class NeonTubeInk {
  const NeonTubeInk(this.a, [this.b, this.sweep = false]);

  final Color a;
  final Color? b;
  // A sweep around the shape's centre (rings), else a diagonal.
  final bool sweep;

  static const NeonTubeInk pink = NeonTubeInk(NeonInk.pink);
  static const NeonTubeInk cyan = NeonTubeInk(NeonInk.cyan);
  static const NeonTubeInk dusk = NeonTubeInk(NeonInk.pink, NeonInk.cyan);

  Shader? shaderFor(Rect bounds) {
    final Color? second = b;
    if (second == null) {
      return null;
    }
    if (sweep) {
      return SweepGradient(
        colors: <Color>[a, NeonInk.violet, second, a],
        stops: const <double>[0, 0.35, 0.7, 1],
      ).createShader(bounds);
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[a, second],
    ).createShader(bounds);
  }

  @override
  bool operator ==(Object other) =>
      other is NeonTubeInk &&
      other.a == a &&
      other.b == b &&
      other.sweep == sweep;

  @override
  int get hashCode => Object.hash(a, b, sweep);
}

/// The path a tube follows, laid out from the origin so one shape serves a
/// control wherever it sits. Its metrics and shaders are built once.
class NeonShape {
  NeonShape._(this.key, this.path, this.bounds, [this.rrectRadius]);

  factory NeonShape.rrect(Size size, double radius) {
    final double r = math.min(radius, size.shortestSide / 2);
    return NeonShape._(
      ('rrect', size, r),
      Path()..addRRect(RRect.fromRectXY(Offset.zero & size, r, r)),
      Offset.zero & size,
      r,
    );
  }

  factory NeonShape.circle(double radius) {
    final Rect bounds = Rect.fromCircle(
      center: Offset(radius, radius),
      radius: radius,
    );
    return NeonShape._(('circle', radius), Path()..addOval(bounds), bounds);
  }

  // key must name the path's geometry: two shapes with one key share a glow.
  factory NeonShape.path(Object key, Path path) =>
      NeonShape._(('path', key), path, path.getBounds());

  final Object key;
  final Path path;
  final Rect bounds;
  // A rounded rect's corner radius: its glow is nine-sliced from one small
  // image whatever its size.
  final double? rrectRadius;

  late final List<ui.PathMetric> metrics = path.computeMetrics().toList(
    growable: false,
  );
  late final double length = metrics.fold<double>(
    0,
    (double sum, ui.PathMetric m) => sum + m.length,
  );

  final Map<NeonTubeInk, Shader?> _shaders = <NeonTubeInk, Shader?>{};
  Shader? shaderFor(NeonTubeInk ink) =>
      _shaders.putIfAbsent(ink, () => ink.shaderFor(bounds));

  /// The point and direction at a fraction of the way along the first contour.
  ui.Tangent? at(double fraction) {
    if (metrics.isEmpty) {
      return null;
    }
    final ui.PathMetric m = metrics.first;
    return m.getTangentForOffset((fraction % 1) * m.length);
  }

  /// The fraction along the first contour nearest to point (sampled).
  double nearest(Offset point, {int samples = 96}) {
    double best = 0, bestD = double.infinity;
    for (int i = 0; i < samples; i++) {
      final double f = i / samples;
      final Offset? p = at(f)?.position;
      if (p == null) {
        continue;
      }
      final double d = (p - point).distanceSquared;
      if (d < bestD) {
        bestD = d;
        best = f;
      }
    }
    return best;
  }
}

/// How far a lit tube's bloom reaches past its path, in logical pixels: what a
/// host must leave unclipped round a control for the glow to read.
/// spread scales the outer halo: below 1 for a control boxed in by a clip.
double neonGlowOutset(double width, [double spread = 1]) =>
    width * 1.5 + _haloSigma(width, spread) * 2.6 + 2;

double _haloSigma(double width, [double spread = 1]) =>
    (5 + width * 2) * spread;
double _bloomSigma(double width) => 1 + width * 0.8;

class _Glow {
  _Glow(this.image, this.center);
  final ui.Image image;
  // The stretchable middle, in image pixels, for a nine-slice; else null and
  // the image is drawn whole over the shape's glow rect.
  final Rect? center;
}

// A gradient card's glow cannot be nine-sliced (its colour changes along
// it), so it is drawn for its size rounded up to this step and stretched:
// a soft glow hides the difference and nearby sizes share one image.
const double _snapStep = 24;
double _snap(double v) => (v / _snapStep).ceil() * _snapStep;

/// Bloom images by shape, ink and width. Holds at most capacity images and
/// disposes those it drops. pixelRatio is the raster's density: the bloom is
/// soft, so below the screen's own density is fine.
class NeonGlowCache {
  NeonGlowCache({this.pixelRatio = 2, this.capacity = 64});

  final double pixelRatio;
  final int capacity;
  final LinkedHashMap<Object, _Glow> _glows = LinkedHashMap<Object, _Glow>();

  _Glow _glow(
    NeonShape shape,
    NeonTubeInk ink,
    double width, [
    double spread = 1,
  ]) {
    final double? r = shape.rrectRadius;
    final bool nine = r != null && ink.b == null;
    final NeonShape source;
    final Object key;
    if (nine) {
      // Stretched along an axis only where the shape is long enough that
      // its far edge's inner glow never reaches the near corner; along a
      // short axis (a pill's height) the image is the shape's own size.
      final double long = 2 * r + 2 * neonGlowOutset(width, spread) + 1;
      final Size canon = Size(
        math.min(shape.bounds.width, long),
        math.min(shape.bounds.height, long),
      );
      source = NeonShape.rrect(canon, r);
      key = ('nine', r, canon, ink, width, spread, pixelRatio);
    } else if (r != null) {
      final Size snapped = Size(
        _snap(shape.bounds.width),
        _snap(shape.bounds.height),
      );
      source = NeonShape.rrect(snapped, r);
      key = ('snap', snapped, r, ink, width, spread, pixelRatio);
    } else {
      source = shape;
      key = (shape.key, ink, width, spread, pixelRatio);
    }
    final _Glow? hit = _glows.remove(key);
    if (hit != null) {
      _glows[key] = hit;
      return hit;
    }
    final double outset = neonGlowOutset(width, spread);
    final Rect rect = source.bounds.inflate(outset);
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder)
      ..scale(pixelRatio)
      ..translate(-rect.left, -rect.top);
    final Shader? shader = source.shaderFor(ink);
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = ink.a
      ..shader = shader;
    canvas
      ..drawPath(
        source.path,
        paint
          ..strokeWidth = width * 3
          ..color = ink.a.withValues(alpha: 0.5)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            _haloSigma(width, spread),
          ),
      )
      ..drawPath(
        source.path,
        paint
          ..strokeWidth = width * 1.8
          ..color = ink.a.withValues(alpha: 0.95)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, _bloomSigma(width)),
      );
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = picture.toImageSync(
      (rect.width * pixelRatio).ceil(),
      (rect.height * pixelRatio).ceil(),
    );
    picture.dispose();
    final _Glow glow = _Glow(
      image,
      nine
          ? Rect.fromLTWH(
              ((outset + source.bounds.width / 2) * pixelRatio).floorToDouble(),
              ((outset + source.bounds.height / 2) * pixelRatio)
                  .floorToDouble(),
              1,
              1,
            )
          : null,
    );
    _glows[key] = glow;
    while (_glows.length > capacity) {
      final Object oldest = _glows.keys.first;
      _glows.remove(oldest)!.image.dispose();
    }
    return glow;
  }

  void clear() {
    for (final _Glow g in _glows.values) {
      g.image.dispose();
    }
    _glows.clear();
  }
}

final Paint _glassPaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..isAntiAlias = true;
final Paint _corePaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final Paint _hotPaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final Paint _imagePaint = Paint()
  ..blendMode = BlendMode.plus
  ..filterQuality = FilterQuality.low;

/// Paints one tube along shape, placed at at. bloom scales the glow about the
/// shape's centre (a pulse); glass false leaves the unlit tube out (a tube
/// that fades in from nothing rather than lighting up).
void paintNeonTube(
  Canvas canvas,
  NeonShape shape,
  Offset at,
  NeonTubeInk ink,
  double power, {
  required NeonGlowCache cache,
  double width = 2,
  double bloom = 1,
  bool glass = true,
  double spread = 1,
}) {
  // A boxed control's flash stays inside its room, as its halo does.
  final double reach = spread;
  final double lit = power.clamp(0.0, 1.0);
  final double flash = math.max(0, power - 1);
  canvas
    ..save()
    ..translate(at.dx, at.dy);
  if (glass) {
    canvas.drawPath(
      shape.path,
      _glassPaint
        ..strokeWidth = width + 1.2
        ..color = NeonInk.glass.withValues(alpha: 0.9 - 0.5 * lit),
    );
  }
  if (lit > 0.01) {
    final _Glow glow = cache._glow(shape, ink, width, spread);
    final Rect base = shape.bounds.inflate(neonGlowOutset(width, spread));
    final Rect dst = bloom == 1
        ? base
        : base.inflate((bloom - 1) * base.shortestSide / 2);
    _imagePaint.color = Color.fromRGBO(255, 255, 255, lit * 0.85);
    _drawGlow(canvas, glow, dst, cache.pixelRatio);
    if (flash > 0) {
      _imagePaint.color = Color.fromRGBO(
        255,
        255,
        255,
        math.min(1, flash * 1.3),
      );
      _drawGlow(canvas, glow, dst.inflate(4 * flash * reach), cache.pixelRatio);
      _imagePaint.color = Color.fromRGBO(
        255,
        255,
        255,
        math.min(1, flash * 0.7),
      );
      _drawGlow(
        canvas,
        glow,
        dst.inflate(14 * flash * reach),
        cache.pixelRatio,
      );
    }
    final Shader? shader = shape.shaderFor(ink);
    canvas.drawPath(
      shape.path,
      _corePaint
        ..shader = shader
        ..color =
            (shader == null ? Color.lerp(ink.a, NeonInk.white, 0.18)! : ink.a)
                .withValues(alpha: lit)
        ..strokeWidth = width,
    );
    final double hot = _smooth(0.45, 1, power);
    if (hot > 0) {
      canvas.drawPath(
        shape.path,
        _hotPaint
          ..color = NeonInk.white.withValues(alpha: 0.85 * hot)
          ..strokeWidth = width * (0.38 + 0.4 * math.min(1, flash)),
      );
    }
  }
  canvas.restore();
}

void _drawGlow(Canvas canvas, _Glow glow, Rect dst, double pixelRatio) {
  final Rect? center = glow.center;
  if (center != null) {
    // A nine-slice draws its corners at the image's own pixel size, so it is
    // drawn in image pixels.
    final double k = 1 / pixelRatio;
    canvas
      ..save()
      ..scale(k)
      ..drawImageNine(
        glow.image,
        center,
        Rect.fromLTRB(
          dst.left * pixelRatio,
          dst.top * pixelRatio,
          dst.right * pixelRatio,
          dst.bottom * pixelRatio,
        ),
        _imagePaint,
      )
      ..restore();
  } else {
    canvas.drawImageRect(
      glow.image,
      Rect.fromLTWH(
        0,
        0,
        glow.image.width.toDouble(),
        glow.image.height.toDouble(),
      ),
      dst,
      _imagePaint,
    );
  }
}

double _smooth(double a, double b, double x) {
  final double t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Smoothstep, exposed for the rest of the theme's art.
double neonSmooth(double a, double b, double x) => _smooth(a, b, x);

/// A deterministic 0..1 value for an integer: the theme's only randomness.
double neonHash(int n) {
  int x = (n ^ 0x9E3779B9) & 0x7FFFFFFF;
  x = ((x >> 16) ^ x) * 0x45d9f3b & 0x7FFFFFFF;
  x = ((x >> 16) ^ x) * 0x45d9f3b & 0x7FFFFFFF;
  x = (x >> 16) ^ x;
  return (x & 0xFFFFFF) / 0x1000000;
}
