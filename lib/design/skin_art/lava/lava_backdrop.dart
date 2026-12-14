import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_controls.dart';
import 'lava_noise.dart';
import 'lava_palette.dart';
import 'lava_textures.dart';

/// The ambient ground: obsidian with slow lava-lamp blobs of magma far
/// below, their outlines wavering in the heat, and the occasional ember
/// rising. The ground is a cached gradient. The blobs are soft and slow, so
/// they are drawn small into an image a few times a second and that image
/// is stretched over the ground; the embers are one drawRawAtlas call on
/// every frame. One instance reuses its buffers and keeps its images per
/// size.
class LavaBackdrop {
  LavaBackdrop({this.seed = 0});

  final int seed;

  static const int _blobs = 5, _lobes = 5, _embers = 16;
  static const int _blobSprites = _blobs * (_lobes + 1);

  /// The blob image's pixels to the point, and how often it is redrawn.
  static const double blobScale = 0.25;
  static const double blobsPerSecond = 10;

  // A layer is painted at several sizes in one frame (two routes in a
  // push), so each size keeps its own image.
  static const int _room = 3;

  final Float32List _xf = Float32List(_blobSprites * 4);
  final Float32List _rects = Float32List(_blobSprites * 4);
  final Int32List _colors = Int32List(_blobSprites);
  final Float32List _emberXf = Float32List(_embers * 4);
  final Float32List _emberRects = Float32List(_embers * 4);
  final Int32List _emberColors = Int32List(_embers);
  final Paint _ground = Paint();
  final Paint _add = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.medium;
  final Paint _stretch = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  final List<_BlobImage> _kept = <_BlobImage>[];
  Size? _size;
  ui.Shader? _groundShader;

  void paint(Canvas canvas, Size size, double time, {double intensity = 1}) {
    if (size.isEmpty) return;
    if (size != _size) {
      _size = size;
      _groundShader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.height),
        const <Color>[Color(0xFF080605), Color(0xFF0A0706), Color(0xFF150906)],
        const <double>[0, 0.55, 1],
      );
    }
    _ground.shader = _groundShader;
    canvas.drawRect(Offset.zero & size, _ground);

    final ui.Image blobs = _blobImage(size, time, intensity);
    canvas.drawImageRect(
      blobs,
      Rect.fromLTWH(0, 0, blobs.width.toDouble(), blobs.height.toDouble()),
      Offset.zero & size,
      _stretch,
    );

    final double w = size.width, h = size.height;
    for (int e = 0; e < _embers; e++) {
      final double period = 7 + 7 * lavaHash1(e, seed + 11);
      final double u =
          ((time + lavaHash1(e, seed + 12) * period) % period) / period;
      final double rise = h * (0.45 + 0.35 * lavaHash1(e, seed + 13));
      final double x =
          w * lavaHash1(e, seed + 14) +
          10 * math.sin(time * 1.3 + e * 2.3) +
          18 * u;
      final double y = h + 8 - rise * u;
      final double flicker = 0.7 + 0.3 * math.sin(time * 17 + e * 5.1);
      final double alpha =
          lavaSmoothstep(0, 0.12, u) *
          (1 - lavaSmoothstep(0.55, 1, u)) *
          flicker *
          intensity;
      lavaAtlasPut(
        _emberXf,
        _emberRects,
        e,
        LavaTextures.emberSprite,
        x,
        y,
        0.45 + 0.3 * lavaHash1(e, seed + 15),
        0,
      );
      _emberColors[e] = LavaHeat.color(0.97 - 0.35 * u, alpha).toARGB32();
    }
    canvas.drawRawAtlas(
      LavaTextures.sprites,
      _emberXf,
      _emberRects,
      _emberColors,
      BlendMode.modulate,
      null,
      _add,
    );
  }

  // The blobs at [size], as they stand at the last tenth of a second.
  ui.Image _blobImage(Size size, double time, double intensity) {
    final int step = (time * blobsPerSecond).floor();
    _BlobImage? kept;
    for (final _BlobImage k in _kept) {
      if (k.size == size && k.intensity == intensity) {
        kept = k;
        break;
      }
    }
    if (kept != null && kept.step == step) return kept.image;
    final int pw = (size.width * blobScale).ceil();
    final int ph = (size.height * blobScale).ceil();
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder)
      ..scale(pw / size.width, ph / size.height);
    _paintBlobs(canvas, size, step / blobsPerSecond, intensity);
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = picture.toImageSync(pw, ph);
    picture.dispose();
    if (kept != null) {
      // A picture already recorded with the old image keeps its pixels.
      kept.image.dispose();
      kept
        ..image = image
        ..step = step;
      return image;
    }
    if (_kept.length == _room) _kept.removeAt(0).image.dispose();
    _kept.add(_BlobImage(size, intensity, step, image));
    return image;
  }

  void _paintBlobs(Canvas canvas, Size size, double time, double intensity) {
    final double w = size.width, h = size.height;
    final double unit = math.min(w, h);
    int n = 0;
    for (int b = 0; b < _blobs; b++) {
      final double hx = lavaHash1(b, seed + 1), hy = lavaHash1(b, seed + 2);
      final double py = 46 + 34 * lavaHash1(b, seed + 3);
      final double px = 23 + 19 * lavaHash1(b, seed + 4);
      // Lava-lamp motion: mostly a slow rise and fall, a little sway.
      final double cx =
          w * (0.15 + 0.7 * hx) + w * 0.12 * math.sin(6.2832 * time / px + b);
      final double cy = h * (0.5 + 0.5 * math.sin(6.2832 * (time / py + hy)));
      final double r =
          unit *
          (0.27 + 0.14 * lavaHash1(b, seed + 5)) *
          (1 + 0.1 * math.sin(time * 0.37 + b * 2.1));
      // Brighter when deep (near the bottom, nearer the heat).
      final double depth = lavaClamp01(cy / h);
      final double heat = 0.36 + 0.12 * depth;
      final double alpha = (0.09 + 0.07 * depth) * intensity;
      // Wax rising stretches tall; lobes stack along its length.
      final double rising = math.cos(6.2832 * (time / py + hy));
      for (int l = 0; l < _lobes; l++) {
        final double along =
            (l / (_lobes - 1) - 0.5) * r * (0.7 + 0.35 * rising.abs());
        final double a = l * 2.4 + time * (0.13 + 0.05 * hx) + b;
        final double off = r * 0.16 * math.sin(a);
        final double ly = cy + along;
        // Heat haze: each lobe wavers sideways with height.
        final double haze = 2.2 * math.sin(time * 2.7 + ly * 0.05 + l);
        final double lr =
            r *
            (0.55 + 0.2 * lavaHash1(l, seed + b)) *
            (1 - 0.25 * (2 * l / (_lobes - 1) - 1).abs());
        lavaAtlasPut(
          _xf,
          _rects,
          n,
          LavaTextures.blobSprite,
          cx + off + haze,
          ly,
          lr * 2 / 128,
          0,
        );
        _colors[n++] = LavaHeat.color(heat, alpha).toARGB32();
      }
      lavaAtlasPut(
        _xf,
        _rects,
        n,
        LavaTextures.blobSprite,
        cx,
        cy,
        r * 0.55 * 2 / 128,
        0,
      );
      _colors[n++] = LavaHeat.color(heat + 0.14, alpha * 0.7).toARGB32();
    }
    canvas.drawRawAtlas(
      LavaTextures.sprites,
      _xf,
      _rects,
      _colors,
      BlendMode.modulate,
      null,
      _add,
    );
  }
}

class _BlobImage {
  _BlobImage(this.size, this.intensity, this.step, this.image);

  final Size size;
  final double intensity;
  int step;
  ui.Image image;
}

/// The foreground veil: heat glowing up from the bottom edge, breathing
/// slowly, and the corners falling to black. Cheap enough to sit over
/// everything: two cached gradients.
class LavaVeil {
  final Paint _glow = Paint();
  final Paint _corners = Paint();
  Size? _size;

  void paint(Canvas canvas, Size size, double time, {double intensity = 1}) {
    if (size != _size) {
      _size = size;
      _glow.shader = ui.Gradient.linear(
        Offset(0, size.height),
        Offset(0, size.height * 0.78),
        <Color>[LavaHeat.exact(0.46), LavaHeat.exact(0.3).withValues(alpha: 0)],
      );
      _corners.shader = ui.Gradient.radial(
        size.center(Offset.zero),
        size.longestSide * 0.62,
        const <Color>[Color(0x00000000), Color(0x00000000), Color(0x73000000)],
        const <double>[0, 0.6, 1],
      );
    }
    final double breath = 0.5 + 0.5 * math.sin(6.2832 * time / 5.5);
    _glow.color = Color.fromRGBO(
      255,
      255,
      255,
      (0.14 + 0.06 * breath) * intensity,
    );
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * 0.78, size.width, size.height),
      _glow,
    );
    _corners.color = Color.fromRGBO(255, 255, 255, intensity);
    canvas.drawRect(Offset.zero & size, _corners);
  }
}
