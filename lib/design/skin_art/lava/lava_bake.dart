import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Resting decoration kept as images. A control's crust is dozens of long
/// stroked paths that never change while it rests, and the GPU would
/// otherwise draw them again on every frame the backdrop moves. Each is
/// drawn once into images, by its look, and the images are what is shown.
abstract final class LavaBake {
  static const int _capacity = 96;
  static const int _budgetBytes = 24 << 20;

  static final LinkedHashMap<(Object, Offset), _Baked> _kept =
      LinkedHashMap<(Object, Offset), _Baked>();
  static int _bytes = 0;
  static final Paint _paint = Paint()..filterQuality = FilterQuality.low;

  /// Draws what [paint] draws within [bounds], from images kept under [key]:
  /// everything the picture depends on but where it is, which must include
  /// the size of [bounds]. [paint] is given a canvas whose origin is the
  /// top left of [bounds]. [ratio] is the screen's pixels to the point.
  /// With [border], only a frame that wide inside [bounds] is kept: for
  /// decoration that leaves the middle clear.
  static void draw(
    Canvas canvas,
    Object key,
    Rect bounds,
    double ratio, {
    double? border,
    required void Function(Canvas canvas) paint,
  }) {
    if (bounds.isEmpty) return;
    // The image starts on a whole pixel of the canvas and [bounds] sits
    // inside it where it falls, so on a layer that lies on the screen's
    // pixels nothing is resampled.
    final double left = (bounds.left * ratio).floorToDouble() / ratio;
    final double top = (bounds.top * ratio).floorToDouble() / ratio;
    final Offset within = Offset(
      ((bounds.left - left) * ratio * 16).roundToDouble() / (ratio * 16),
      ((bounds.top - top) * ratio * 16).roundToDouble() / (ratio * 16),
    );
    final (Object, Offset) placed = (key, within);
    _Baked? baked = _kept.remove(placed);
    if (baked == null) {
      baked = _Baked(bounds.size + within, ratio, border, (Canvas c) {
        c.translate(within.dx, within.dy);
        paint(c);
      });
      _bytes += baked.bytes;
    }
    _kept[placed] = baked;
    while (_kept.length > 1 &&
        (_kept.length > _capacity || _bytes > _budgetBytes)) {
      // A picture already recorded with these images keeps their pixels.
      final _Baked oldest = _kept.remove(_kept.keys.first)!;
      _bytes -= oldest.bytes;
      oldest.dispose();
    }
    canvas.save();
    canvas.translate(left, top);
    for (final (Rect area, ui.Image image) in baked.tiles) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        area,
        _paint,
      );
    }
    canvas.restore();
  }

  /// Drops every image: when the theme is put on, so nothing from another
  /// screen or an earlier run of it is held.
  static void clear() {
    for (final _Baked baked in _kept.values) {
      baked.dispose();
    }
    _kept.clear();
    _bytes = 0;
  }
}

class _Baked {
  _Baked(
    Size size,
    double scale,
    double? border,
    void Function(Canvas canvas) paint,
  ) {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    paint(Canvas(recorder));
    final ui.Picture picture = recorder.endRecording();
    // In whole pixels of the image, so the strips meet without a seam.
    final int w = (size.width * scale).ceil(), h = (size.height * scale).ceil();
    final int b = border == null ? 0 : (border * scale).ceil();
    final List<(int, int, int, int)> cuts = b == 0 || 2 * b >= w || 2 * b >= h
        ? <(int, int, int, int)>[(0, 0, w, h)]
        : <(int, int, int, int)>[
            (0, 0, w, b),
            (0, h - b, w, h),
            (0, b, b, h - b),
            (w - b, b, w, h - b),
          ];
    for (final (int left, int top, int right, int bottom) in cuts) {
      final int width = right - left, height = bottom - top;
      if (width <= 0 || height <= 0) continue;
      final ui.PictureRecorder cut = ui.PictureRecorder();
      Canvas(cut)
        ..translate(-left.toDouble(), -top.toDouble())
        ..scale(scale)
        ..drawPicture(picture);
      final ui.Picture tile = cut.endRecording();
      tiles.add((
        Rect.fromLTRB(left / scale, top / scale, right / scale, bottom / scale),
        tile.toImageSync(width, height),
      ));
      tile.dispose();
      bytes += width * height * 4;
    }
    picture.dispose();
  }

  final List<(Rect, ui.Image)> tiles = <(Rect, ui.Image)>[];
  int bytes = 0;

  void dispose() {
    for (final (Rect _, ui.Image image) in tiles) {
      image.dispose();
    }
  }
}
