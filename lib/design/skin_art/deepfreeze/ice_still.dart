import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui';

// A piece of ice that does not move (a slab's resting chrome, the dial's rim,
// a row of icicles), kept as images at the screen's own pixels: a frame then
// shows it with a few image draws instead of replaying thousands of strokes.
// All pieces share one memory cap; past it, and wherever an image would not
// serve, a piece is drawn from its recorded picture.
class IceStill {
  IceStill(this.bounds, {this.hollow, this.images = true});

  // Everything the piece paints lies inside this, in its own coordinates.
  final Rect bounds;
  // Inside [bounds], where the piece paints nothing (a card's middle, the
  // dial's face): no image is kept for it.
  final Rect? hollow;
  // False keeps the picture only, for a state shown too briefly to be worth
  // an image (a control under the finger).
  final bool images;

  static const int _cap = 40 << 20;
  // One piece may take a quarter of the cap at most.
  static const int _most = _cap ~/ 4;
  // The longest side of an image, in pixels: under any GPU's texture limit.
  static const int _longest = 4096;
  // A piece shown this recently (ms) is on screen: never dropped for another.
  static const int _fresh = 2000;
  // Under a scale that is changing, the images are redrawn this often (ms)
  // at most and stretched in between.
  static const int _settle = 500;

  /// Draws every piece from its picture, for a test to compare the images
  /// with.
  static bool picturesOnly = false;

  /// The bytes of image all pieces hold between them.
  static int get held => _held;

  static int _held = 0;
  // Oldest shown first.
  static final LinkedHashSet<IceStill> _kept = LinkedHashSet<IceStill>();
  static final Stopwatch _clock = Stopwatch()..start();
  static final Paint _blit = Paint()..filterQuality = FilterQuality.low;

  Picture? _picture;
  List<(Rect, Image)>? _tiles;
  double _scale = 0;
  int _bytes = 0;
  int _shown = 0;
  int _bakedAt = 0;

  /// Paints what [draw] paints. [draw] runs only when the piece has to be
  /// recorded again, so it must always paint the same thing.
  void paint(Canvas canvas, void Function(Canvas canvas) draw) {
    if (!images || picturesOnly) {
      canvas.drawPicture(_picture ??= _record(draw));
      return;
    }
    final Float64List m = canvas.getTransform();
    final double sx = m[0], sy = m[5];
    // Only an upright, evenly scaled canvas maps onto the screen's pixels.
    final bool upright =
        m[1] == 0 && m[4] == 0 && sx > 0 && (sx - sy).abs() < 1e-6;
    final double ratio =
        PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 2;
    final double scale = upright ? (sx * ratio * 1024).round() / 1024 : 0;
    final int now = _clock.elapsedMilliseconds;
    if (scale > 0 &&
        scale != _scale &&
        (_tiles == null || now - _bakedAt >= _settle)) {
      _release();
      _bake(draw, scale, m[12] * ratio, m[13] * ratio, now);
    }
    final List<(Rect, Image)>? tiles = _tiles;
    if (tiles == null) {
      canvas.drawPicture(_picture ??= _record(draw));
      return;
    }
    _shown = now;
    _kept
      ..remove(this)
      ..add(this);
    for (final (Rect area, Image image) in tiles) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        area,
        _blit,
      );
    }
  }

  void dispose() {
    _release();
    _picture?.dispose();
    _picture = null;
  }

  static Picture _record(void Function(Canvas canvas) draw) {
    final PictureRecorder recorder = PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  void _release() {
    final List<(Rect, Image)>? tiles = _tiles;
    if (tiles == null) return;
    for (final (Rect _, Image image) in tiles) {
      image.dispose();
    }
    _tiles = null;
    _scale = 0;
    _held -= _bytes;
    _bytes = 0;
    _kept.remove(this);
  }

  // [scale] is this canvas's units to the screen's pixels; [dx], [dy] where
  // its origin lies, in pixels.
  void _bake(
    void Function(Canvas canvas) draw,
    double scale,
    double dx,
    double dy,
    int now,
  ) {
    // Out to whole pixels of the screen, so no image is resampled.
    double down(double v, double d) => ((v * scale + d).floor() - d) / scale;
    double up(double v, double d) => ((v * scale + d).ceil() - d) / scale;
    final Rect all = Rect.fromLTRB(
      down(bounds.left, dx),
      down(bounds.top, dy),
      up(bounds.right, dx),
      up(bounds.bottom, dy),
    );
    List<Rect> areas = <Rect>[all];
    final Rect? hollow = this.hollow;
    if (hollow != null) {
      final Rect h = Rect.fromLTRB(
        up(hollow.left, dx),
        up(hollow.top, dy),
        down(hollow.right, dx),
        down(hollow.bottom, dy),
      );
      if (h.left > all.left &&
          h.top > all.top &&
          h.right < all.right &&
          h.bottom < all.bottom &&
          h.width * scale >= 48 &&
          h.height * scale >= 48) {
        areas = <Rect>[
          Rect.fromLTRB(all.left, all.top, all.right, h.top),
          Rect.fromLTRB(all.left, h.bottom, all.right, all.bottom),
          Rect.fromLTRB(all.left, h.top, h.left, h.bottom),
          Rect.fromLTRB(h.right, h.top, all.right, h.bottom),
        ];
      }
    }
    int bytes = 0;
    for (final Rect a in areas) {
      final int w = (a.width * scale).round(), h = (a.height * scale).round();
      if (w <= 0 || h <= 0 || w > _longest || h > _longest) return;
      bytes += w * h * 4;
    }
    if (bytes > _most) return;
    while (_held + bytes > _cap) {
      final IceStill oldest = _kept.first;
      if (now - oldest._shown < _fresh) return;
      oldest._release();
    }
    final Picture picture = _picture ?? _record(draw);
    _picture = null;
    final List<(Rect, Image)> tiles = <(Rect, Image)>[];
    for (final Rect a in areas) {
      final PictureRecorder cut = PictureRecorder();
      Canvas(cut)
        ..scale(scale)
        ..translate(-a.left, -a.top)
        ..clipRect(a)
        ..drawPicture(picture);
      final Picture tile = cut.endRecording();
      tiles.add((
        a,
        tile.toImageSync((a.width * scale).round(), (a.height * scale).round()),
      ));
      tile.dispose();
    }
    picture.dispose();
    _tiles = tiles;
    _scale = scale;
    _bytes = bytes;
    _held += bytes;
    _bakedAt = now;
  }
}
