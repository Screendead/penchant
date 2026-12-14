import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/neon/neon_palette.dart';
import 'package:tracker/design/skin_art/neon/neon_tube.dart';

// The outrun night behind every place: a purple-black sky with a few stars,
// a banded sun low on the horizon behind wireframe mountains, and a
// perspective grid floor rolling slowly toward the viewer.
//
// Only the grid's crosswise lines, the stars' twinkle and a rare shooting
// star change from frame to frame (paintMoving); the sky, sun, mountains and
// the grid's converging lines never do (paintStill), and the app keeps those
// as an image. A moving frame is one gradient, about 30 lines and three
// point batches: no blur, no layer.

/// What the occasions vary in the sky; the rest state is all ones.
@immutable
class NeonSkyState {
  const NeonSkyState({
    this.light = 1,
    this.sunRise = 1,
    this.grid = 1,
    this.stars = 1,
    this.glint = 0,
  });

  // The whole scene's brightness: 0 is black.
  final double light;
  // 0 is the sun below the horizon, 1 in place.
  final double sunRise;
  // How far the grid has rolled out from the horizon toward the viewer.
  final double grid;
  final double stars;
  // A flare along the horizon (the sun clearing it), 0 to 1.
  final double glint;
}

/// The grid rolls one row every this many seconds; the scene loops on it.
const double neonGridRowSeconds = 1.6;

/// A frame rate that keeps the roll smooth: the nearest line moves about
/// 2.5 points a frame on an iPhone, the rest far less.
const int neonBackdropFps = 20;

class _Scene {
  _Scene(
    this.size,
    this.sky,
    this.sun,
    this.mountains,
    this.floor,
    this.stars,
    this.openStars,
    this.skyShader,
    this.artTop,
  );
  final Size size;
  final ui.Picture sky;
  final ui.Picture sun;
  final ui.Picture mountains;
  final ui.Picture floor;
  final List<Float32List> stars;
  // The stars the risen sun's disc does not hide.
  final List<Float32List> openStars;
  final ui.Shader skyShader;
  // Above this there is only the sky's gradient and stars.
  final double artTop;

  void dispose() {
    sky.dispose();
    sun.dispose();
    mountains.dispose();
    floor.dispose();
  }
}

/// The backdrop. horizon is the horizon's height as a fraction of the
/// screen's: low, so the sun sits behind the place bar's region and the grid
/// shows beneath it. It keeps what it prepared for the last three sizes;
/// dispose when done.
class NeonBackdrop {
  NeonBackdrop({
    this.horizon = 0.86,
    this.seed = 7,
    this.sunGlow = 1,
    this.sunSize = 0.36,
  });

  final double horizon;
  // How bright the sun burns, 0 to 1: behind the app's own text it is kept
  // low enough that a line crossing it still reads.
  final double sunGlow;
  // The sun's radius as a share of the width.
  final double sunSize;
  final int seed;
  // One window shows the scene at several sizes in turn (two routes in a
  // push, the places above the bar).
  static const int _room = 3;
  final List<_Scene> _scenes = <_Scene>[];

  void dispose() {
    for (final _Scene s in _scenes) {
      s.dispose();
    }
    _scenes.clear();
  }

  _Scene _sceneFor(Size size) {
    for (int i = _scenes.length - 1; i >= 0; i--) {
      final _Scene s = _scenes[i];
      if (s.size == size) {
        if (i != _scenes.length - 1) {
          _scenes
            ..removeAt(i)
            ..add(s);
        }
        return s;
      }
    }
    if (_scenes.length == _room) {
      _scenes.removeAt(0).dispose();
    }
    final _Scene s = _build(size);
    _scenes.add(s);
    return s;
  }

  double _hy(Size size) => (size.height * horizon).roundToDouble();
  double _sunRadius(Size size) =>
      math.min(size.width * sunSize, size.height * 0.2).clamp(60.0, 230.0);

  /// Where paintStill draws more than the sky's plain gradient: from the top
  /// of the sun's glow and the horizon's haze down.
  Rect stillArea(Size size) {
    final double top = _sceneFor(size).artTop;
    return Rect.fromLTRB(0, top, size.width, size.height);
  }

  /// What never changes, in the rest state: the sky, the sun, the mountains
  /// and the floor with its converging lines.
  void paintStill(Canvas canvas, Size size) {
    final _Scene scene = _sceneFor(size);
    final double hy = _hy(size);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawPicture(scene.sky)
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, size.width, hy))
      ..drawPicture(scene.sun)
      ..restore()
      ..drawPicture(scene.mountains)
      ..clipRect(Rect.fromLTRB(0, hy, size.width, size.height))
      ..drawPicture(scene.floor)
      ..restore();
  }

  /// What moves, over paintStill, in the rest state: the stars, the grid's
  /// rows and a shooting star. It paints the sky above stillArea itself, so
  /// only stillArea of paintStill need be kept. still holds it at its start
  /// (reduce motion).
  void paintMoving(Canvas canvas, Size size, double t, {bool still = false}) {
    final _Scene scene = _sceneFor(size);
    final double hy = _hy(size);
    final double time = still ? 0 : t;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(
        Rect.fromLTRB(0, 0, size.width, scene.artTop),
        _sky..shader = scene.skyShader,
      );
    _paintStars(canvas, scene.openStars, time, 1);
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, hy, size.width, size.height));
    _paintRows(canvas, size, hy, time, 1);
    canvas.restore();
    if (!still) {
      _paintShootingStar(canvas, size, hy, time, 1);
    }
    canvas.restore();
  }

  /// Paints the whole scene at t seconds. still holds the grid and the stars
  /// (reduce motion).
  void paint(
    Canvas canvas,
    Size size,
    double t, {
    NeonSkyState state = const NeonSkyState(),
    bool still = false,
  }) {
    final _Scene scene = _sceneFor(size);
    final double hy = _hy(size);
    final double time = still ? 0 : t;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawPicture(scene.sky);
    _paintStars(canvas, scene.stars, time, state.stars);
    // The sun, risen by sunRise, cut at the horizon.
    final double travel = _sunRadius(size) * 1.25;
    final double lift = (1 - state.sunRise) * travel;
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, size.width, hy))
      ..translate(0, lift)
      ..drawPicture(scene.sun)
      ..restore()
      ..drawPicture(scene.mountains);
    // The floor and its converging lines, rolled out to state.grid.
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(0, hy, size.width, hy + (size.height - hy) * state.grid),
      )
      ..drawPicture(scene.floor);
    _paintRows(canvas, size, hy, time, state.grid);
    canvas.restore();
    if (state.glint > 0) {
      _paintGlint(canvas, size, hy, state.glint);
    }
    if (!still) {
      _paintShootingStar(canvas, size, hy, time, state.stars);
    }
    if (state.light < 1) {
      canvas.drawRect(
        Offset.zero & size,
        _flat..color = NeonInk.skyTop.withValues(alpha: 1 - state.light),
      );
    }
    canvas.restore();
  }

  _Scene _build(Size size) {
    final double w = size.width, h = size.height, hy = _hy(size);
    final ui.Shader skyShader = ui.Gradient.linear(
      Offset.zero,
      Offset(0, hy),
      <Color>[NeonInk.skyTop, NeonInk.skyMid, NeonInk.skyLow],
      <double>[0, 0.55, 1],
    );
    final ui.Picture sky = _record((Canvas c) {
      c.drawRect(Offset.zero & size, Paint()..shader = skyShader);
      // Haze rising off the horizon.
      c.drawRect(
        Rect.fromLTRB(0, hy - h * 0.22, w, hy),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, hy - h * 0.22),
            Offset(0, hy),
            <Color>[
              NeonInk.haze.withValues(alpha: 0),
              NeonInk.haze.withValues(alpha: 0.16),
              NeonInk.haze.withValues(alpha: 0.38),
            ],
            <double>[0, 0.7, 1],
          ),
      );
    });

    final double r = _sunRadius(size);
    final Offset sc = Offset(w / 2, hy - r * 0.3);
    final ui.Picture sun = _record((Canvas c) {
      c.drawCircle(
        sc,
        r * 2.1,
        Paint()
          ..shader = ui.Gradient.radial(
            sc,
            r * 2.1,
            <Color>[
              NeonInk.sunMid.withValues(alpha: 0.32 * sunGlow),
              NeonInk.sunLow.withValues(alpha: 0.14 * sunGlow),
              NeonInk.sunLow.withValues(alpha: 0),
            ],
            <double>[0.42, 0.62, 1],
          ),
      );
      // Bands cut from the lower half, thickening toward the bottom.
      final Path gaps = Path();
      // Bands from just above the middle down, each gap wider and each
      // stripe narrower than the last.
      double y = sc.dy - r * 0.42;
      double gap = r * 0.012;
      double stripe = r * 0.13;
      while (y < sc.dy + r) {
        gaps.addRect(Rect.fromLTRB(sc.dx - r - 2, y, sc.dx + r + 2, y + gap));
        y += gap + stripe;
        gap *= 1.45;
        stripe *= 0.86;
      }
      final Path disc = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: sc, radius: r)),
        gaps,
      );
      c.drawPath(
        disc,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, sc.dy - r),
            Offset(0, sc.dy + r * 0.6),
            <Color>[
              NeonInk.sunTop.withValues(alpha: sunGlow),
              NeonInk.sunMid.withValues(alpha: sunGlow),
              NeonInk.sunLow.withValues(alpha: sunGlow),
            ],
            <double>[0.05, 0.5, 1],
          ),
      );
    });

    final ui.Picture mountains = _record((Canvas c) {
      // Peaks spaced by width, not counted, so a phone gets a few broad
      // ones rather than a row of teeth.
      final double tall = math.min(h * 0.13, w * 0.13);
      _range(
        c,
        size,
        hy,
        tall,
        math.max(3, (w / 120).round()),
        NeonInk.mountain,
        NeonInk.violet,
        0.5,
      );
      _range(
        c,
        size,
        hy,
        tall * 0.55,
        math.max(2, (w / 190).round()),
        NeonInk.mountainNear,
        NeonInk.cyan,
        0.75,
      );
    });

    final ui.Picture floor = _record((Canvas c) {
      c.drawRect(
        Rect.fromLTRB(0, hy, w, h),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, hy),
            Offset(0, h),
            <Color>[const Color(0xFF2A0838), NeonInk.floor, NeonInk.floor],
            <double>[0, 0.35, 1],
          ),
      );
      // Converging lines, fading out into the horizon so they never alias.
      final double vx = w / 2;
      final double spacing = math.max(36, w / 10);
      final Paint glow = Paint()
        ..strokeWidth = 4
        ..shader = ui.Gradient.linear(
          Offset(0, hy),
          Offset(0, h),
          <Color>[
            NeonInk.grid.withValues(alpha: 0),
            NeonInk.grid.withValues(alpha: 0.08),
            NeonInk.grid.withValues(alpha: 0.2),
          ],
          <double>[0, 0.3, 1],
        );
      final Paint core = Paint()
        ..strokeWidth = 1.2
        ..shader = ui.Gradient.linear(
          Offset(0, hy),
          Offset(0, h),
          <Color>[
            NeonInk.grid.withValues(alpha: 0),
            NeonInk.grid.withValues(alpha: 0.55),
            Color.lerp(NeonInk.grid, NeonInk.white, 0.25)!,
          ],
          <double>[0.02, 0.35, 1],
        );
      final int n = (w * 2.5 / spacing).ceil();
      for (int j = -n; j <= n; j++) {
        final Offset bottom = Offset(vx + j * spacing * 2.2, h + 0.0);
        final Offset top = Offset(vx + j * spacing * 0.02, hy);
        c
          ..drawLine(top, bottom, glow)
          ..drawLine(top, bottom, core);
      }
      // The horizon itself: a hot line with a glow either side.
      c.drawRect(
        Rect.fromLTRB(0, hy - 6, w, hy + 10),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, hy - 6),
            Offset(0, hy + 10),
            <Color>[
              NeonInk.haze.withValues(alpha: 0),
              NeonInk.haze.withValues(alpha: 0.55),
              NeonInk.haze.withValues(alpha: 0),
            ],
            <double>[0, 0.38, 1],
          ),
      );
      c.drawLine(
        Offset(0, hy + 0.5),
        Offset(w, hy + 0.5),
        Paint()
          ..strokeWidth = 1
          ..color = const Color(0xFFFFB0E6),
      );
    });

    final List<Float32List> stars = <Float32List>[
      for (int g = 0; g < 3; g++) _starGroup(size, hy, g),
    ];
    final List<Float32List> openStars = <Float32List>[
      for (final Float32List group in stars) _outside(group, sc, r + 2),
    ];
    final double artTop = math
        .max(0, math.min(sc.dy - r * 2.1, hy - h * 0.22))
        .floorToDouble();
    return _Scene(
      size,
      sky,
      sun,
      mountains,
      floor,
      stars,
      openStars,
      skyShader,
      artTop,
    );
  }

  static Float32List _outside(Float32List points, Offset centre, double r) {
    final List<double> kept = <double>[];
    for (int i = 0; i < points.length; i += 2) {
      final double dx = points[i] - centre.dx, dy = points[i + 1] - centre.dy;
      if (dx * dx + dy * dy > r * r) {
        kept
          ..add(points[i])
          ..add(points[i + 1]);
      }
    }
    return Float32List.fromList(kept);
  }

  // A ridge of wireframe mountains: a filled silhouette, its ridge as a
  // tube, and the wire triangles down to the horizon.
  void _range(
    Canvas c,
    Size size,
    double hy,
    double height,
    int peaks,
    Color fill,
    Color wire,
    double wireAlpha,
  ) {
    final int n = peaks * 2 + 1;
    final int s = seed * 101 + peaks;
    final List<Offset> ridge = <Offset>[
      for (int i = 0; i <= n; i++)
        Offset(
          size.width *
              (i + (i == 0 || i == n ? 0 : (neonHash(s + i) - 0.5) * 0.6)) /
              n,
          hy -
              (i.isOdd
                      ? height * (0.45 + 0.55 * neonHash(s + i * 3))
                      : height * (0.08 + 0.3 * neonHash(s + i * 5))) *
                  // Lower toward the middle, where the sun shows through.
                  (0.35 + 0.65 * (((i / n) - 0.5).abs() * 2)),
        ),
    ];
    final Path sil = Path()..moveTo(0, hy);
    for (final Offset p in ridge) {
      sil.lineTo(p.dx, p.dy);
    }
    sil
      ..lineTo(size.width, hy)
      ..close();
    c.drawPath(sil, Paint()..color = fill);
    final Paint lines = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = wire.withValues(alpha: wireAlpha * 0.4);
    for (int i = 1; i < ridge.length - 1; i++) {
      final Offset p = ridge[i];
      final double baseX = p.dx + (neonHash(s + i * 9) - 0.5) * 30;
      c
        ..drawLine(p, Offset(baseX, hy), lines)
        ..drawLine(p, Offset((p.dx + ridge[i + 1].dx) / 2, hy), lines);
    }
    final Path top = Path()..moveTo(ridge.first.dx, ridge.first.dy);
    for (final Offset p in ridge.skip(1)) {
      top.lineTo(p.dx, p.dy);
    }
    c
      ..drawPath(
        top,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round
          ..color = wire.withValues(alpha: wireAlpha * 0.25),
      )
      ..drawPath(
        top,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeJoin = StrokeJoin.round
          ..color = wire.withValues(alpha: wireAlpha),
      );
  }

  Float32List _starGroup(Size size, double hy, int g) {
    final int count = (size.width * hy / 9000).clamp(8, 60).round();
    final Float32List out = Float32List(count * 2);
    for (int i = 0; i < count; i++) {
      final int k = seed * 7001 + g * 1009 + i * 13;
      out[i * 2] = neonHash(k) * size.width;
      // Thinner toward the horizon, where the haze is.
      out[i * 2 + 1] = math.pow(neonHash(k + 1), 1.6) * hy * 0.78;
    }
    return out;
  }

  void _paintStars(
    Canvas canvas,
    List<Float32List> stars,
    double t,
    double amount,
  ) {
    if (amount <= 0) {
      return;
    }
    for (int g = 0; g < 3; g++) {
      final double tw = 0.6 + 0.4 * math.sin(t * (0.9 + g * 0.55) + g * 2.1);
      _star
        ..strokeWidth = 1.2 + g * 0.6
        ..color = NeonInk.star.withValues(
          alpha: amount * tw * (0.9 - g * 0.15),
        );
      canvas.drawRawPoints(ui.PointMode.points, stars[g], _star);
    }
  }

  void _paintRows(Canvas canvas, Size size, double hy, double t, double grid) {
    final double fh = size.height - hy;
    final double phase = (t / neonGridRowSeconds) % 1;
    // Rows at depth d = 1 + (k - phase) * step; y = hy + fh / d.
    const double step = 0.42;
    for (int k = 0; k < 40; k++) {
      final double d = 0.62 + (k - phase) * step;
      if (d <= 0.2) {
        continue;
      }
      final double y = hy + fh * 0.62 / d;
      if (y > size.height + 4 || y > hy + fh * grid + 1) {
        continue;
      }
      // Rows closer than a few points to the next merge into a band and
      // shimmer as they roll, so they fade out by their spacing.
      final double gap = y - (hy + fh * 0.62 / (d + step));
      final double fade = neonSmooth(2.5, 9, gap);
      if (fade <= 0.01) {
        break;
      }
      final double near = ((y - hy) / fh).clamp(0.0, 1.0);
      _rowGlow
        ..strokeWidth = 2 + near * 5
        ..color = NeonInk.grid.withValues(alpha: 0.2 * fade);
      _rowCore
        ..strokeWidth = 0.6 + near * 1.1
        ..color = Color.lerp(
          NeonInk.grid,
          NeonInk.white,
          0.25 * near,
        )!.withValues(alpha: 0.9 * fade);
      canvas
        ..drawLine(Offset(0, y), Offset(size.width, y), _rowGlow)
        ..drawLine(Offset(0, y), Offset(size.width, y), _rowCore);
    }
  }

  void _paintGlint(Canvas canvas, Size size, double hy, double glint) {
    final double w = size.width * (0.3 + 0.7 * glint);
    final Rect r = Rect.fromCenter(
      center: Offset(size.width / 2, hy),
      width: w,
      height: 3 + 10 * glint,
    );
    canvas.drawOval(
      r,
      _flat
        ..color = const Color(0xFFFFD9F2).withValues(alpha: 0.75 * glint)
        ..blendMode = BlendMode.plus,
    );
    _flat.blendMode = BlendMode.srcOver;
  }

  void _paintShootingStar(
    Canvas canvas,
    Size size,
    double hy,
    double t,
    double amount,
  ) {
    const double every = 9;
    final int w = (t / every).floor();
    final int k = seed * 31 + w * 17;
    if (neonHash(k) > 0.5 || amount <= 0) {
      return;
    }
    final double start = 1 + neonHash(k + 1) * (every - 2.5);
    final double p = (t - w * every - start) / 0.7;
    if (p < 0 || p > 1) {
      return;
    }
    final Offset from = Offset(
      size.width * (0.15 + 0.7 * neonHash(k + 2)),
      hy * (0.08 + 0.3 * neonHash(k + 3)),
    );
    final Offset dir = Offset.fromDirection(
      math.pi *
              (0.12 + 0.1 * neonHash(k + 4)) *
              (neonHash(k + 5) > 0.5 ? 1 : -1) +
          (neonHash(k + 5) > 0.5 ? 0 : math.pi),
      size.width * 0.45,
    );
    final Offset head = from + dir * p;
    final double a = math.sin(math.pi * p) * amount;
    for (int i = 0; i < 6; i++) {
      _streak
        ..color = NeonInk.star.withValues(alpha: a * (1 - i / 6) * 0.8)
        ..strokeWidth = 1.6 - i * 0.2;
      canvas.drawLine(
        head - dir * (0.03 * i),
        head - dir * (0.03 * (i + 1)),
        _streak,
      );
    }
  }
}

ui.Picture _record(void Function(Canvas) draw) {
  final ui.PictureRecorder r = ui.PictureRecorder();
  draw(Canvas(r));
  return r.endRecording();
}

final Paint _flat = Paint();
final Paint _sky = Paint();
final Paint _star = Paint()..strokeCap = StrokeCap.round;
final Paint _rowGlow = Paint()..blendMode = BlendMode.plus;
final Paint _rowCore = Paint()..blendMode = BlendMode.plus;
final Paint _streak = Paint()
  ..strokeCap = StrokeCap.round
  ..blendMode = BlendMode.plus;

// The veil over everything: faint scanlines and a vignette, with a soft
// bright band that rolls down the screen every 8 s like a CRT's refresh. The
// scanlines and vignette never move: the app keeps them as an image.
class NeonVeil {
  void dispose() {}

  /// The scanlines and the vignette.
  void paintStill(Canvas canvas, Size size) {
    _flat.color = const Color(0x12000000);
    for (double y = 0; y < size.height; y += 3) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), _flat);
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          size.center(Offset.zero),
          size.longestSide * 0.75,
          <Color>[const Color(0x00000000), const Color(0x59000000)],
          <double>[0.55, 1],
        ),
    );
  }

  void paint(Canvas canvas, Size size, double t, {bool still = false}) {
    paintStill(canvas, size);
    if (still) {
      return;
    }
    const double every = 8;
    final double p = (t % every) / every;
    canvas.drawRect(
      Rect.fromLTWH(0, p * (size.height + 160) - 150, size.width, 140),
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.linear(
          Offset(0, p * (size.height + 160) - 150),
          Offset(0, p * (size.height + 160) - 10),
          <Color>[
            const Color(0x00FFFFFF),
            const Color(0x0AFFFFFF),
            const Color(0x00FFFFFF),
          ],
          <double>[0, 0.5, 1],
        ),
    );
  }
}
