import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:tracker/design/skin_art/abyss/abyss_creatures.dart';
import 'package:tracker/design/skin_art/abyss/abyss_motion.dart';
import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_sprites.dart';

// A touch that set the plankton alight: where, and when (seconds on the same
// clock as the backdrop's).
@immutable
class AbyssPulse {
  const AbyssPulse(this.center, this.start, {this.strength = 1});
  final Offset center;
  final double start;
  final double strength;

  // How long a pulse matters; drop older ones.
  static const double lifetime = 4;
}

// The deep behind every screen, as a function of time: the water column's
// gradient, light shafts from far above, caustics shimmering at the top,
// marine snow sinking in three layers of parallax, plankton that twinkle and
// answer a touch with a spreading wave of light, and now and then a far
// creature gliding past. One instance per backdrop: it owns its buffers.
class AbyssBackdropArt {
  AbyssBackdropArt({this.seed = 0, this.causticLayers = 2});

  final int seed;
  // How many sheets of caustics cross at the top: 2 shimmer, 1 drifts.
  final int causticLayers;

  static const int _snowMax = 150;
  // Far, middle and near layers of marine snow.
  static const List<double> _snowSpeed = <double>[3.5, 8, 15];
  static const List<double> _snowParallax = <double>[0.08, 0.22, 0.5];
  static const List<double> _snowSize = <double>[1.6, 2.6, 4.4];
  static const List<double> _snowAlpha = <double>[0.22, 0.34, 0.42];
  static const int _planktonMax = 64;
  final AbyssSpriteBatch _batch = AbyssSpriteBatch(
    _snowMax + _planktonMax * 3 + 64,
  );
  final Paint _paint = Paint();
  final Paint _beamPaint = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(
      AbyssPalette.glowPale,
      BlendMode.modulate,
    );
  final Paint _causticPaint = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(
      Color(0xFF7FF7EC),
      BlendMode.modulate,
    );
  final AbyssCreatures _creatures = AbyssCreatures();

  // The surface light as two small images for each size it is asked at,
  // one above the other so the window is covered once: the caustics with
  // the shafts' heads behind them, and the shafts alone below. Drawn
  // straight, they are six blended passes on every frame.
  final List<_Light> _lights = <_Light>[];
  static const int _lightRoom = 3;
  // Each image's pixels to the point. An offscreen draw costs the raster
  // thread by the pixel, so neither is finer than its light: the caustic
  // net is soft at about a texel to the point, and a shaft is a gradient
  // 60 points wide at its narrowest.
  static const double _causticScale = 0.5;
  static const double _shaftScale = 0.25;
  // Each is redrawn only once it is this many seconds stale, whatever rate
  // paint is called at: the caustics drift 8 points a second, a shaft's
  // foot swings under 3.
  static const double _causticStep = 0.15;
  static const double _shaftStep = 0.5;
  // The brightest a shaft gets. Its image holds the shafts this much
  // brighter than they are shown, keeping its 8 bits for the gradient.
  static const double _shaftPeak = 0.085;
  final Paint _lightPaint = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;

  static ui.Image? _band;
  static const double _bandH = 320;

  // [light] dims everything, each light coming on at its own moment as it
  // rises (launch). [parallax] is how far the content has scrolled; nearer
  // layers move further. [creatures] off keeps the far deep empty. [water]
  // off leaves out the water column, for a caller that has drawn
  // [paintWater] already.
  void paint(
    Canvas canvas,
    Size size,
    double t, {
    List<AbyssPulse> pulses = const <AbyssPulse>[],
    double light = 1,
    Offset parallax = Offset.zero,
    bool creatures = true,
    bool water = true,
  }) {
    if (size.isEmpty) return;
    if (water) paintWater(canvas, size);
    if (light < 1) {
      // Before the lights come on the water itself is dark.
      _paint.color = Color.fromRGBO(1, 4, 9, 1 - smoothstep(0.2, 1, light));
      canvas.drawRect(Offset.zero & size, _paint);
    }
    if (light <= 0) return;
    // The light from the surface comes last.
    final double surface = smoothstep(0.5, 1, light);
    if (surface > 0) _light(canvas, size, t, surface);
    if (creatures) _creatures.paint(canvas, size, t, light: light);
    _snow(canvas, size, t, light, parallax);
    _plankton(canvas, size, t, pulses, light, parallax);
  }

  // The water column: everything of the deep that never moves.
  static void paintWater(Canvas canvas, Size size) {
    final Rect all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const <Color>[
            AbyssPalette.deepTop,
            AbyssPalette.deepUpper,
            AbyssPalette.deepMid,
            AbyssPalette.deepFloor,
          ],
          const <double>[0, 0.28, 0.62, 1],
        ),
    );
    // A broad glow where the light comes down, a little off centre.
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 0.38, -size.height * 0.08),
          size.height * 0.62,
          const <Color>[Color(0x2E2FD4C8), Color(0x00000000)],
        ),
    );
  }

  void _light(Canvas canvas, Size size, double t, double surface) {
    _Light? light;
    for (final _Light l in _lights) {
      if (l.size == size) {
        light = l;
        break;
      }
    }
    if (light == null) {
      if (_lights.length == _lightRoom) _lights.removeAt(0).dispose();
      _lights.add(light = _Light(size));
    }
    final bool shaftsStale =
        light.shafts == null || (t - light.shaftsAt).abs() >= _shaftStep;
    if (shaftsStale) {
      final ui.PictureRecorder rec = ui.PictureRecorder();
      _paintShafts(Canvas(rec)..scale(_shaftScale), size, t);
      final ui.Picture picture = rec.endRecording();
      light.shafts?.dispose();
      light
        ..shafts = picture.toImageSync(
          (size.width * _shaftScale).ceil(),
          (size.height * _lightReach * _shaftScale).ceil(),
        )
        ..shaftsAt = t;
      picture.dispose();
    }
    final ui.Image shafts = light.shafts!;
    final Rect shaftsSrc = Rect.fromLTWH(
      0,
      0,
      shafts.width.toDouble(),
      shafts.height.toDouble(),
    );
    final Rect shaftsDst = Rect.fromLTWH(
      0,
      0,
      shafts.width / _shaftScale,
      shafts.height / _shaftScale,
    );
    // The shafts' heads are in the caustics' image as they were when it was
    // made, so the two are made together.
    if (shaftsStale || (t - light.causticsAt).abs() >= _causticStep) {
      final ui.PictureRecorder rec = ui.PictureRecorder();
      final Canvas c = Canvas(rec)..scale(_causticScale);
      _lightPaint.color = const Color.fromRGBO(255, 255, 255, _shaftPeak);
      c.drawImageRect(shafts, shaftsSrc, shaftsDst, _lightPaint);
      _caustics(c, size, t);
      final ui.Picture picture = rec.endRecording();
      light.caustics?.dispose();
      light
        ..caustics = picture.toImageSync(
          (size.width * _causticScale).ceil(),
          (_causticReach(size) * _causticScale).ceil(),
        )
        ..causticsAt = t;
      picture.dispose();
    }
    final ui.Image caustics = light.caustics!;
    final Rect head = Rect.fromLTWH(
      0,
      0,
      caustics.width / _causticScale,
      caustics.height / _causticScale,
    );
    _lightPaint.color = Color.fromRGBO(255, 255, 255, surface);
    canvas.drawImageRect(
      caustics,
      Rect.fromLTWH(
        0,
        0,
        caustics.width.toDouble(),
        caustics.height.toDouble(),
      ),
      head,
      _lightPaint,
    );
    _lightPaint.color = Color.fromRGBO(255, 255, 255, _shaftPeak * surface);
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(0, head.bottom, shaftsDst.right, shaftsDst.bottom),
    );
    canvas.drawImageRect(shafts, shaftsSrc, shaftsDst, _lightPaint);
    canvas.restore();
  }

  // How far down the window the surface light reaches: the shafts' length.
  static const double _lightReach = 0.8;

  static const List<(double, double, double, double)> _beams =
      <(double, double, double, double)>[
        // x, width, tilt, phase
        (0.16, 80, 0.20, 0.0),
        (0.40, 150, 0.12, 1.7),
        (0.62, 60, 0.07, 3.1),
        (0.84, 120, -0.02, 4.6),
      ];

  void _paintShafts(Canvas canvas, Size size, double t) {
    final ui.Image beam = AbyssSprites.beam;
    final Rect src = Rect.fromLTWH(
      0,
      0,
      beam.width.toDouble(),
      beam.height.toDouble(),
    );
    final double length = size.height * _lightReach;
    for (final (double x, double w, double tilt, double ph) in _beams) {
      final double breathe = 0.55 + 0.45 * math.sin(t * 0.21 + ph);
      final double a = (0.05 + 0.035 * breathe) / _shaftPeak;
      _beamPaint.color = Color.fromRGBO(255, 255, 255, a);
      canvas.save();
      canvas.translate(size.width * x, -20);
      canvas.rotate(tilt + 0.035 * math.sin(t * 0.13 + ph * 1.3));
      canvas.drawImageRect(
        beam,
        src,
        Rect.fromLTWH(-w / 2, 0, w * (0.85 + 0.3 * breathe), length),
        _beamPaint,
      );
      canvas.restore();
    }
  }

  // The tiling caustic net, faded downward and baked once as a band one tile
  // wide, so a frame draws a few images and no layer.
  static ui.Image _causticBand() {
    if (_band != null) return _band!;
    final ui.Image tile = AbyssSprites.caustics;
    const double tw = AbyssSprites.causticTile;
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    const Rect all = Rect.fromLTWH(0, 0, tw, _bandH);
    c.saveLayer(all, Paint());
    for (double y = 0; y < _bandH; y += tw) {
      c.drawImage(tile, Offset(0, y), Paint());
    }
    c.drawRect(
      all,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, _bandH),
          const <Color>[
            Color(0xFFFFFFFF),
            Color(0x99FFFFFF),
            Color(0x33FFFFFF),
            Color(0x00FFFFFF),
          ],
          const <double>[0, 0.3, 0.65, 1],
        ),
    );
    c.restore();
    return _band = rec.endRecording().toImageSync(tw.toInt(), _bandH.toInt());
  }

  // How far down the window the caustics reach.
  static double _causticReach(Size size) => math.min(size.height * 0.42, 380);

  void _caustics(Canvas canvas, Size size, double t) {
    final ui.Image band = _causticBand();
    const double tw = AbyssSprites.causticTile;
    final double h = _causticReach(size);
    final Rect src = const Rect.fromLTWH(0, 0, tw, _bandH);
    // Two layers at different scales, drifting against each other; where
    // their filaments cross the light gathers and wanders.
    for (int layer = 0; layer < causticLayers; layer++) {
      final double s = (h / _bandH) * (layer == 0 ? 1 : 1.42);
      final double w = tw * s;
      final double speed = layer == 0 ? 7.5 : -5.2;
      final double sway = 10 * math.sin(t * 0.37 + layer * 2.1);
      final double off = ((t * speed + sway) % w + w) % w;
      final double a =
          (layer == 0 ? 0.13 : 0.10) *
          (0.7 + 0.3 * math.sin(t * 0.9 + layer * 1.9));
      _causticPaint.color = Color.fromRGBO(255, 255, 255, a);
      final double dy = -6 + 4 * math.sin(t * 0.53 + layer);
      canvas.save();
      if (layer == 1) {
        canvas.translate(size.width, 0);
        canvas.scale(-1, 1);
      }
      for (double x = -off; x < size.width; x += w) {
        canvas.drawImageRect(
          band,
          src,
          Rect.fromLTWH(x, dy, w + 0.5, h * (layer == 0 ? 1 : 0.86)),
          _causticPaint,
        );
      }
      canvas.restore();
    }
  }

  // Makes the caustic band now, so the first frame that shows it does no
  // work.
  static void prewarm() => _causticBand();

  // Each light's moment to come on during launch, and its brightness then:
  // dark, a flash as it catches, then steady.
  static double ignite(double light, int i, int salt) {
    if (light >= 1) return 1;
    final double at = 0.08 + 0.8 * abyssHash(i, salt);
    final double age = (light - at) * 6;
    if (age <= 0) return 0;
    return clamp01(1 + 0.8 * math.exp(-age * 3) - math.exp(-age * 6));
  }

  void _snow(
    Canvas canvas,
    Size size,
    double t,
    double light,
    Offset parallax,
  ) {
    final int count = math.min(
      _snowMax,
      (size.width * size.height / 2600).round(),
    );
    final double fall = size.height + 20;
    for (int i = 0; i < count; i++) {
      final double depth = abyssHash(i, 11 + seed); // 0 far .. 1 near
      final int layer = depth < 0.6 ? 0 : (depth < 0.9 ? 1 : 2);
      final double speed = _snowSpeed[layer] * (0.7 + 0.6 * depth);
      final double px = _snowParallax[layer];
      final double sway = (3 + 7 * abyssHash(i, 13)) * (1 + layer);
      final double x =
          abyssHash(i, 12 + seed) * (size.width + 20) -
          10 +
          sway * math.sin(t * (0.2 + 0.25 * abyssHash(i, 14)) + i) -
          parallax.dx * px;
      final double y =
          ((abyssHash(i, 15 + seed) * fall + speed * t - parallax.dy * px) %
                      fall +
                  fall) %
              fall -
          10;
      final double size0 = _snowSize[layer] * (0.75 + 0.5 * abyssHash(i, 16));
      final double a =
          _snowAlpha[layer] *
          (0.7 + 0.3 * math.sin(t * 0.7 + i * 1.3)) *
          ignite(light, i, 17);
      _batch.add(
        AbyssSprites.coreSrc,
        x,
        y,
        size0 * 2.2,
        abyssArgb(AbyssPalette.snow, a),
      );
    }
    _batch.flush(canvas);
  }

  // Where plankton cell [i] is at [t], before parallax.
  static Offset planktonAt(int i, Size size, double t, int seed) {
    final double bx = abyssHash(i, 21 + seed);
    final double by = abyssHash(i, 22 + seed);
    final double ph = abyssHash(i, 23) * math.pi * 2;
    return Offset(
      bx * size.width + 14 * math.sin(t * 0.11 + ph),
      by * size.height + 10 * math.sin(t * 0.09 + ph * 1.7),
    );
  }

  void _plankton(
    Canvas canvas,
    Size size,
    double t,
    List<AbyssPulse> pulses,
    double light,
    Offset parallax,
  ) {
    final int count = math.min(
      _planktonMax,
      (size.width * size.height / 6000).round(),
    );
    for (int i = 0; i < count; i++) {
      final double near = abyssHash(i, 24);
      final Offset base = planktonAt(i, size, t, seed);
      final Offset at = base - parallax * (0.15 + 0.3 * near);
      final bool magenta = abyssHash(i, 25) < 0.09;
      final bool violet = !magenta && abyssHash(i, 26) < 0.08;
      final Color hue = magenta
          ? AbyssPalette.magenta
          : (violet
                ? AbyssPalette.violet
                : (abyssHash(i, 27) < 0.5
                      ? AbyssPalette.glow
                      : AbyssPalette.teal));
      // A slow twinkle, and now and then a cell's own brief flash.
      final double rate = 0.05 + 0.08 * abyssHash(i, 28);
      final double cyc = t * rate + abyssHash(i, 29);
      final double own = flash(
        (cyc - cyc.floorToDouble()) / rate - 2,
        decay: 0.7,
      );
      double lit = 0.16 + 0.12 * math.sin(t * (0.6 + near) + i) + 0.9 * own;
      // The answer to a touch: a ring of light running outward, each cell
      // flaring as it passes and fading after.
      double wave = 0;
      for (final AbyssPulse p in pulses) {
        final double d = (at - p.center).distance;
        final double arrive = p.start + d / 520;
        final double reach = math.exp(-d / 420) * p.strength;
        wave = math.max(wave, flash(t - arrive, decay: 1.2) * reach);
      }
      lit = (lit + wave * 1.6) * ignite(light, i, 30);
      if (lit <= 0.01) continue;
      final double r = 7 + 9 * near + 14 * wave;
      _batch.add(
        AbyssSprites.glowSrc,
        at.dx,
        at.dy,
        r * 2.4,
        abyssArgb(hue, math.min(0.55, lit * 0.45)),
      );
      _batch.add(
        AbyssSprites.coreSrc,
        at.dx,
        at.dy,
        2.6 + 1.8 * near + 3 * wave,
        abyssArgb(
          Color.lerp(hue, AbyssPalette.glowPale, 0.5 + 0.5 * wave)!,
          math.min(1, lit * 1.1),
        ),
      );
      if (wave > 0.35) {
        _batch.add(
          AbyssSprites.flareSrc,
          at.dx,
          at.dy,
          18 + 26 * wave,
          abyssArgb(AbyssPalette.glowPale, (wave - 0.35) * 0.8),
          rotation: i * 0.7,
        );
      }
    }
    _batch.flush(canvas);
  }

  void dispose() {
    for (final _Light l in _lights) {
      l.dispose();
    }
    _lights.clear();
  }
}

class _Light {
  _Light(this.size);

  final Size size;
  ui.Image? shafts;
  ui.Image? caustics;
  double shaftsAt = 0;
  double causticsAt = 0;

  void dispose() {
    shafts?.dispose();
    caustics?.dispose();
  }
}

// The foreground veil: a vignette closing in at the edges and the floor, and a
// few out-of-focus motes drifting very near the eye. Faint enough to read
// through.
class AbyssVeilArt {
  // [floor] darkens the foot of the window too; off where the app's own
  // labels sit there.
  AbyssVeilArt({this.floor = true});

  final bool floor;
  final AbyssSpriteBatch _batch = AbyssSpriteBatch(8);

  // The vignette: all of the veil that never moves.
  static void paintVignette(Canvas canvas, Size size, {bool floor = true}) {
    final Rect all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width / 2, size.height * 0.42),
          size.longestSide * 0.72,
          const <Color>[
            Color(0x00000000),
            Color(0x00000000),
            Color(0x8C00040A),
          ],
          const <double>[0, 0.55, 1],
        ),
    );
    if (floor) {
      canvas.drawRect(
        Rect.fromLTWH(0, size.height * 0.78, size.width, size.height * 0.22),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, size.height * 0.78),
            Offset(0, size.height),
            const <Color>[Color(0x0000040A), Color(0x6600040A)],
          ),
      );
    }
  }

  // [vignette] off leaves it out, for a caller that has drawn
  // [paintVignette] already.
  void paint(
    Canvas canvas,
    Size size,
    double t, {
    double light = 1,
    bool vignette = true,
  }) {
    if (size.isEmpty) return;
    if (vignette) paintVignette(canvas, size, floor: floor);
    for (int i = 0; i < 5; i++) {
      final double ph = abyssHash(i, 41) * math.pi * 2;
      final double x =
          (abyssHash(i, 42) * 1.4 - 0.2) * size.width +
          30 * math.sin(t * 0.05 + ph);
      final double y =
          ((abyssHash(i, 43) * size.height - t * (2 + 3 * abyssHash(i, 44))) %
                  size.height +
              size.height) %
          size.height;
      _batch.add(
        AbyssSprites.glowSrc,
        x,
        y,
        90 + 110 * abyssHash(i, 45),
        abyssArgb(
          AbyssPalette.glow,
          (0.035 + 0.03 * math.sin(t * 0.4 + ph)) * light,
        ),
      );
    }
    _batch.flush(canvas);
  }
}

// The backdrop as a CustomPainter, repainting on [time] (seconds).
class AbyssBackdropPainter extends CustomPainter {
  AbyssBackdropPainter({
    required this.art,
    required this.time,
    this.pulses = const <AbyssPulse>[],
    this.light = 1,
  }) : super(repaint: time);

  final AbyssBackdropArt art;
  final ValueListenable<double> time;
  final List<AbyssPulse> pulses;
  final double light;

  @override
  void paint(Canvas canvas, Size size) =>
      art.paint(canvas, size, time.value, pulses: pulses, light: light);

  @override
  bool shouldRepaint(AbyssBackdropPainter old) =>
      old.art != art ||
      old.time != time ||
      old.pulses != pulses ||
      old.light != light;
}
