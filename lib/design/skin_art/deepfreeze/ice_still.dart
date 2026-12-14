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
  // A piece is shown at a few scales at once at most (the Day Dial and a
  // small copy of it). Past that its scale is changing: it is drawn from
  // its picture, and an image made again this often (ms) at most.
  static const int _scales = 3;
  static const int _settle = 500;

  /// Draws every piece from its picture, for a test to compare the images
  /// with.
  static bool picturesOnly = false;

  /// The bytes of image all pieces hold between them.
  static int get held => _held;

  static int _held = 0;
  // Oldest shown first.
  static final LinkedHashSet<_Kept> _kept = LinkedHashSet<_Kept>();
  static final Stopwatch _clock = Stopwatch()..start();
  static final Paint _blit = Paint()..filterQuality = FilterQuality.low;

  Picture? _picture;
  // Most recently made last.
  final List<_Kept> _mine = <_Kept>[];

  /// Paints what [draw] paints. [draw] runs only when the piece has to be
  /// recorded again, so it must always paint the same thing.
  void paint(Canvas canvas, void Function(Canvas canvas) draw) {
    final _Kept? kept = images && !picturesOnly ? _keptFor(canvas, draw) : null;
    if (kept == null) {
      canvas.drawPicture(_picture ??= _record(draw));
      return;
    }
    kept.shown = _clock.elapsedMilliseconds;
    _kept
      ..remove(kept)
      ..add(kept);
    for (final (Rect area, Image image) in kept.tiles) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        area,
        _blit,
      );
    }
  }

  void dispose() {
    for (final _Kept kept in _mine.toList()) {
      _release(kept);
    }
    _picture?.dispose();
    _picture = null;
  }

  _Kept? _keptFor(Canvas canvas, void Function(Canvas canvas) draw) {
    final Float64List m = canvas.getTransform();
    final double sx = m[0], sy = m[5];
    // Only an upright, evenly scaled canvas maps onto the screen's pixels.
    if (m[1] != 0 || m[4] != 0 || sx <= 0 || (sx - sy).abs() > 1e-6) {
      return null;
    }
    final double ratio =
        PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 2;
    final double scale = (sx * ratio * 1024).round() / 1024;
    for (final _Kept kept in _mine) {
      if (kept.scale == scale) return kept;
    }
    final int now = _clock.elapsedMilliseconds;
    if (_mine.length == _scales) {
      if (now - _mine.last.made < _settle) return null;
      _Kept oldest = _mine.first;
      for (final _Kept kept in _mine) {
        if (kept.shown < oldest.shown) oldest = kept;
      }
      _release(oldest);
    }
    return _bake(draw, scale, m[12] * ratio, m[13] * ratio, now);
  }

  static void _release(_Kept kept) {
    for (final (Rect _, Image image) in kept.tiles) {
      image.dispose();
    }
    _held -= kept.bytes;
    _kept.remove(kept);
    kept.piece._mine.remove(kept);
  }

  static Picture _record(void Function(Canvas canvas) draw) {
    final PictureRecorder recorder = PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  // [scale] is this canvas's units to the screen's pixels; [dx], [dy] where
  // its origin lies, in pixels.
  _Kept? _bake(
    void Function(Canvas canvas) draw,
    double scale,
    double dx,
    double dy,
    int now,
  ) {
    // Out to whole pixels of this canvas's layer. A layer that itself sits
    // on whole pixels (the usual case) shows the image unresampled; one
    // part-way between them, as in mid-scroll, shows it filtered.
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
      if (w <= 0 || h <= 0 || w > _longest || h > _longest) return null;
      bytes += w * h * 4;
    }
    if (bytes > _most) return null;
    while (_held + bytes > _cap) {
      final _Kept oldest = _kept.first;
      if (now - oldest.shown < _fresh) return null;
      _release(oldest);
    }
    final Picture picture = _picture ??= _record(draw);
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
    final _Kept kept = _Kept(this, scale, tiles, bytes, now);
    _mine.add(kept);
    _held += bytes;
    return kept;
  }
}

// One piece's images at one scale.
class _Kept {
  _Kept(this.piece, this.scale, this.tiles, this.bytes, this.made);

  final IceStill piece;
  // The piece's units to the screen's pixels.
  final double scale;
  final List<(Rect, Image)> tiles;
  final int bytes;
  final int made;
  int shown = 0;
}
