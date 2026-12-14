import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:tracker/design/skin_art/terminal/crt_veil.dart';
import 'package:tracker/design/skin_art/terminal/glyph_rom.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';

class _Column {
  _Column(this.x, this.cell, this.speed, this.trail, this.phase, this.depth);
  final double x;
  final double cell;
  final double speed; // rows a second
  final int trail;
  final double phase;
  final double depth; // 1 near, 0 far
}

/// The backdrop: the tube's black, a faint green bloom where the beam spends
/// most of its time, and sparse glyph rain at low alpha behind the content.
/// Columns sit on a grid and their heads step cell by cell, as a terminal
/// writes; far columns are smaller, slower and dimmer. One drawRawAtlas a
/// frame, into buffers made once per size.
class TermBackdrop {
  TermBackdrop({this.seed = 1, this.ink = TermInk.standard, this.density = 1});

  final int seed;
  final TermInk ink;
  // 1 is about one column per 30 pt of width, each resting between drops.
  final double density;

  ui.Size? _size;
  final List<_Column> _columns = <_Column>[];
  late Float32List _xf;
  late Float32List _src;
  late Int32List _colors;
  final ui.Paint _bloom = ui.Paint();
  final ui.Paint _tube = ui.Paint();
  final ui.Paint _atlasPaint = ui.Paint()..filterQuality = ui.FilterQuality.low;

  void _prepare(ui.Size size) {
    if (_size == size) {
      return;
    }
    _size = size;
    _columns.clear();
    final math.Random rnd = math.Random(seed);
    final int count = (size.width / 30 * density).round().clamp(3, 64);
    int sprites = 0;
    for (int i = 0; i < count; i++) {
      final double depth = rnd.nextDouble();
      final double cell = 9 + 6 * depth;
      final int trail = 5 + rnd.nextInt(10);
      _columns.add(
        _Column(
          // Spread evenly with jitter, snapped to whole points.
          ((i + 0.2 + rnd.nextDouble() * 0.6) * size.width / count)
              .roundToDouble(),
          cell,
          2.5 + 6 * depth * (0.6 + rnd.nextDouble() * 0.6),
          trail,
          rnd.nextDouble() * 1000,
          depth,
        ),
      );
      sprites += trail + 1;
    }
    _xf = Float32List(sprites * 4);
    _src = Float32List(sprites * 4);
    _colors = Int32List(sprites);
    _tube.color = ink.tube;
    _bloom.shader = ui.Gradient.radial(
      ui.Offset(size.width * 0.5, size.height * 0.38),
      size.longestSide * 0.7,
      <ui.Color>[
        ink.phosphor.withValues(alpha: 0.075),
        ink.phosphor.withValues(alpha: 0.02),
        ink.phosphor.withValues(alpha: 0),
      ],
      const <double>[0, 0.5, 1],
    );
  }

  void paint(
    ui.Canvas canvas,
    ui.Size size,
    double seconds, {
    double opacity = 1,
  }) {
    _prepare(size);
    final ui.Rect all = ui.Offset.zero & size;
    canvas.drawRect(all, _tube);
    canvas.drawRect(all, _bloom);
    if (opacity <= 0) {
      return;
    }
    final ui.Image atlas = GlyphRom.atlas();
    final int kana = GlyphRom.count - GlyphRom.firstKana;
    int n = 0;
    for (int c = 0; c < _columns.length; c++) {
      final _Column col = _columns[c];
      final double pitch = col.cell * 1.5;
      final int rows = (size.height / pitch).ceil();
      // A column falls, then rests off screen a while before its next drop.
      final int cycle =
          rows + col.trail + 12 + (termHash(c, seed) * 30).floor();
      final double pos = seconds * col.speed + col.phase;
      final int drop = (pos / cycle).floor();
      final int head = (pos - drop * cycle).floor();
      final double scale = GlyphRom.scaleFor(col.cell);
      final double peak = (0.12 + 0.2 * col.depth) * opacity;
      for (int k = 0; k <= col.trail; k++) {
        final int row = head - k;
        if (row < 0 || row >= rows) {
          continue;
        }
        // Each cell holds its glyph, and now and then rewrites it.
        final int epoch =
            (seconds * (1.5 + termHash(c, row) * 3) + termHash(row, c) * 9)
                .floor();
        final double pick = termHash(c * 977 + row, drop * 31 + epoch);
        final int glyph = pick < 0.62
            ? GlyphRom.firstKana + (pick / 0.62 * kana).floor()
            : ((pick - 0.62) / 0.38 * 16).floor();
        final ui.Rect s = GlyphRom.source(glyph);
        final double fade = k == 0
            ? 1
            : math.pow(1 - k / (col.trail + 1), 1.4).toDouble();
        final ui.Color color = k == 0
            ? ink.bright.withValues(alpha: (peak * 2.2).clamp(0, 1))
            : ink.phosphor.withValues(alpha: peak * fade);
        final int o = n * 4;
        _xf[o] = scale;
        _xf[o + 1] = 0;
        _xf[o + 2] = col.x - GlyphRom.cellW * scale / 2;
        _xf[o + 3] = row * pitch;
        _src[o] = s.left;
        _src[o + 1] = s.top;
        _src[o + 2] = s.right;
        _src[o + 3] = s.bottom;
        _colors[n] = color.toARGB32();
        n++;
      }
    }
    if (n == 0) {
      return;
    }
    // Sprites past n this frame draw nothing: zero scale, no colour.
    _xf.fillRange(n * 4, _xf.length, 0);
    _colors.fillRange(n, _colors.length, 0);
    canvas.drawRawAtlas(
      atlas,
      _xf,
      _src,
      _colors,
      ui.BlendMode.modulate,
      null,
      _atlasPaint,
    );
  }
}
