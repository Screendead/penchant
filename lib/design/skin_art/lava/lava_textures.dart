import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_noise.dart';
import 'lava_palette.dart';

// The three bitmaps every Lava painter shares, baked once on first use with
// toImageSync (so the first use must come after the engine has a GPU
// context): a tiling basalt crust, a tiling flow of magma, and a small sprite
// sheet of soft glows for blobs and embers. Everything else is vector.
abstract final class LavaTextures {
  static const int _crustPx = 224;
  // Texture pixels per logical point.
  static const double _crustDensity = 2;
  static const int _moltenW = 192, _moltenH = 96;
  static const double _moltenDensity = 0.8;

  static ui.Image? _crust, _molten, _sprites;

  /// The molten texture's tile, in points.
  static const Size moltenTile = Size(
    _moltenW / _moltenDensity,
    _moltenH / _moltenDensity,
  );
  static ui.ImageShader? _crustShader, _moltenShader;

  /// Bakes all three now, so the first frame that needs them does not:
  /// call when the theme is chosen or the app opens in it.
  static void warm() {
    crust;
    molten;
    sprites;
  }

  /// The sprite sheet: a soft blob glow and a small ember glow, both white, to
  /// be tinted by drawAtlas colours.
  static ui.Image get sprites => _sprites ??= _bakeSprites();
  static const Rect blobSprite = Rect.fromLTWH(0, 0, 128, 128);
  static const Rect emberSprite = Rect.fromLTWH(128, 0, 32, 32);
  static const Rect flakeSprite = Rect.fromLTWH(160, 0, 32, 32);

  /// Basalt, tiling every 112 pt, in local coordinates.
  static ui.ImageShader get crust => _crustShader ??= ui.ImageShader(
    _crust ??= _bakeCrust(),
    TileMode.repeated,
    TileMode.repeated,
    _scale(1 / _crustDensity),
    filterQuality: FilterQuality.medium,
  );

  /// Molten rock in streaks along x, veined with cooler skin, tiling every
  /// 240 by 120 pt.
  static ui.ImageShader get molten => _moltenShader ??= ui.ImageShader(
    _molten ??= _bakeMolten(),
    TileMode.repeated,
    TileMode.repeated,
    _scale(1 / _moltenDensity),
    filterQuality: FilterQuality.medium,
  );

  static Float64List _scale(double s) => Float64List.fromList(<double>[
    s, 0, 0, 0, //
    0, s, 0, 0, //
    0, 0, 1, 0, //
    0, 0, 0, 1,
  ]);

  static ui.Image _bakeCrust() {
    const int n = _crustPx;
    const int levels = 22;
    final List<List<double>> buckets = List<List<double>>.generate(
      levels,
      (_) => <double>[],
    );
    for (int y = 0; y < n; y++) {
      for (int x = 0; x < n; x++) {
        final double u = x / n, v = y / n;
        // Fine crisp grain over a gentle mottle; nothing broad enough to
        // show the tile repeating.
        final double mottle = lavaFbm2(u * 7, v * 7, 5, octaves: 3, period: 7);
        final double grain = lavaHash2(x, y, 13);
        final double lum = 0.55 * mottle + 0.45 * grain * grain;
        final int b = (lum * levels).floor().clamp(0, levels - 1);
        buckets[b]
          ..add(x + 0.5)
          ..add(y + 0.5);
      }
    }
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Paint p = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square;
    for (int b = 0; b < levels; b++) {
      final double t = b / (levels - 1);
      // Cold basalt: near-black with a warm brown lift in the ridges.
      p.color = Color.lerp(
        const Color(0xFF0B0807),
        const Color(0xFF2E241F),
        math.pow(t, 1.5).toDouble(),
      )!;
      c.drawRawPoints(ui.PointMode.points, Float32List.fromList(buckets[b]), p);
    }
    // Vesicles (gas pits) and the odd mineral glint, wrapped at the tile edge.
    final LavaRandom r = LavaRandom(77);
    final Paint pit = Paint()..color = const Color(0xD0050302);
    final Paint rim = Paint()..color = const Color(0x40594840);
    final Paint glint = Paint()..color = const Color(0x7A6E5A50);
    void wrapped(double x, double y, void Function(double, double) draw) {
      for (final double ox in <double>[-n.toDouble(), 0, n.toDouble()]) {
        for (final double oy in <double>[-n.toDouble(), 0, n.toDouble()]) {
          draw(x + ox, y + oy);
        }
      }
    }

    for (int i = 0; i < 150; i++) {
      final double x = r.range(0, n.toDouble()), y = r.range(0, n.toDouble());
      final double rad = r.range(0.4, 1.4);
      wrapped(x, y, (double px, double py) {
        c.drawCircle(Offset(px + 0.5, py + 0.6), rad, rim);
        c.drawCircle(Offset(px, py), rad, pit);
      });
    }
    for (int i = 0; i < 46; i++) {
      final double x = r.range(0, n.toDouble()), y = r.range(0, n.toDouble());
      wrapped(x, y, (double px, double py) {
        c.drawCircle(Offset(px, py), r.range(0.35, 0.7), glint);
      });
    }
    final ui.Picture pic = rec.endRecording();
    final ui.Image img = pic.toImageSync(n, n);
    pic.dispose();
    return img;
  }

  static ui.Image _bakeMolten() {
    const int w = _moltenW, h = _moltenH;
    const int levels = 28;
    final List<List<double>> buckets = List<List<double>>.generate(
      levels,
      (_) => <double>[],
    );
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final double u = x / w, v = y / h;
        final double warp = lavaFbm2(u * 3, v * 3, 41, octaves: 2, period: 3);
        final double flow = lavaFbm2(
          u * 4 + warp * 1.1,
          v * 6,
          43,
          octaves: 3,
          period: 4,
        );
        // Thin veins of cooler skin where the flow folds.
        final double fold =
            1 -
            (2 * lavaNoise2(u * 6 + warp * 2, v * 9, 47, period: 6) - 1).abs();
        final double vein = math.pow(fold, 7).toDouble();
        final double heat = lavaClamp01(0.6 + 0.5 * flow - 0.3 * vein);
        final int b = (heat * levels).floor().clamp(0, levels - 1);
        buckets[b]
          ..add(x + 0.5)
          ..add(y + 0.5);
      }
    }
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Paint p = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square;
    for (int b = 0; b < levels; b++) {
      if (buckets[b].isEmpty) continue;
      p.color = LavaHeat.exact(b / (levels - 1));
      c.drawRawPoints(ui.PointMode.points, Float32List.fromList(buckets[b]), p);
    }
    final ui.Picture pic = rec.endRecording();
    final ui.Image img = pic.toImageSync(w, h);
    pic.dispose();
    return img;
  }

  static ui.Image _bakeSprites() {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    void glow(Rect r, List<double> stops, List<double> alphas) {
      c.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.radial(r.center, r.width / 2, <Color>[
            for (final double a in alphas)
              const Color(0xFFFFFFFF).withValues(alpha: a),
          ], stops),
      );
    }

    glow(
      blobSprite,
      <double>[0, 0.4, 0.6, 0.78, 1],
      <double>[1, 0.9, 0.55, 0.12, 0],
    );
    glow(
      emberSprite,
      <double>[0, 0.14, 0.32, 0.6, 1],
      <double>[1, 0.85, 0.32, 0.08, 0],
    );
    // A crisp, irregular ash flake.
    final Path flake = Path()
      ..moveTo(176, 5)
      ..lineTo(187, 12)
      ..lineTo(185, 24)
      ..lineTo(172, 27)
      ..lineTo(164, 17)
      ..lineTo(168, 8)
      ..close();
    c.drawPath(flake, Paint()..color = const Color(0xFFFFFFFF));
    final ui.Picture pic = rec.endRecording();
    final ui.Image img = pic.toImageSync(192, 128);
    pic.dispose();
    return img;
  }
}
