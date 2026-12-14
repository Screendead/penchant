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

class _Field {
  _Field(this.size, this.columns, int sprites)
    : xf = Float32List(sprites * 4),
      src = Float32List(sprites * 4),
      colors = Int32List(sprites);
  final ui.Size size;
  final List<_Column> columns;
  final Float32List xf;
  final Float32List src;
  final Int32List colors;
}

/// The backdrop: the tube's black and a faint green bloom where the beam
/// spends most of its time, which never move ([paintGround]), and sparse
/// glyph rain at low alpha behind the content ([paintRain]). Columns sit on a
/// grid and their heads step cell by cell, as a terminal writes; far columns
/// are smaller, slower and dimmer. One drawRawAtlas a frame, into buffers
/// kept for each size.
class TermBackdrop {
  TermBackdrop({this.seed = 1, this.ink = TermInk.standard, this.density = 1});

  final int seed;
  final TermInk ink;
  // 1 is about one column per 30 pt of width, each resting between drops.
  final double density;

  // One layer is shown at several sizes in a frame (two routes in a push).
  static const int _room = 3;
  final List<_Field> _fields = <_Field>[];
  final ui.Paint _atlasPaint = ui.Paint()..filterQuality = ui.FilterQuality.low;

  _Field _field(ui.Size size) {
    for (int i = 0; i < _fields.length; i++) {
      if (_fields[i].size == size) {
        final _Field found = _fields.removeAt(i);
        _fields.add(found);
        return found;
      }
    }
    if (_fields.length == _room) {
      _fields.removeAt(0);
    }
    final math.Random rnd = math.Random(seed);
    final int count = (size.width / 30 * density).round().clamp(3, 64);
    final List<_Column> columns = <_Column>[];
    int sprites = 0;
    for (int i = 0; i < count; i++) {
      final double depth = rnd.nextDouble();
      final double cell = 9 + 6 * depth;
      final int trail = 5 + rnd.nextInt(10);
      columns.add(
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
    final _Field made = _Field(size, columns, sprites);
    _fields.add(made);
    return made;
  }

  /// What never moves: the tube and its bloom.
  void paintGround(ui.Canvas canvas, ui.Size size) {
    final ui.Rect all = ui.Offset.zero & size;
    canvas.drawRect(all, ui.Paint()..color = ink.tube);
    canvas.drawRect(
      all,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          ui.Offset(size.width * 0.5, size.height * 0.38),
          size.longestSide * 0.7,
          <ui.Color>[
            ink.phosphor.withValues(alpha: 0.075),
            ink.phosphor.withValues(alpha: 0.02),
            ink.phosphor.withValues(alpha: 0),
          ],
          const <double>[0, 0.5, 1],
        ),
    );
  }

  void paint(
    ui.Canvas canvas,
    ui.Size size,
    double seconds, {
    double opacity = 1,
  }) {
    paintGround(canvas, size);
    paintRain(canvas, size, seconds, opacity: opacity);
  }

  /// The rain alone, over [paintGround].
  void paintRain(
    ui.Canvas canvas,
    ui.Size size,
    double seconds, {
    double opacity = 1,
  }) {
    if (opacity <= 0) {
      return;
    }
    final _Field field = _field(size);
    final List<_Column> columns = field.columns;
    final Float32List xf = field.xf;
    final Float32List src = field.src;
    final Int32List colors = field.colors;
    final ui.Image atlas = GlyphRom.atlas();
    final int kana = GlyphRom.count - GlyphRom.firstKana;
    int n = 0;
    for (int c = 0; c < columns.length; c++) {
      final _Column col = columns[c];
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
        xf[o] = scale;
        xf[o + 1] = 0;
        xf[o + 2] = col.x - GlyphRom.cellW * scale / 2;
        xf[o + 3] = row * pitch;
        src[o] = s.left;
        src[o + 1] = s.top;
        src[o + 2] = s.right;
        src[o + 3] = s.bottom;
        colors[n] = color.toARGB32();
        n++;
      }
    }
    if (n == 0) {
      return;
    }
    // Sprites past n this frame draw nothing: zero scale, no colour.
    xf.fillRange(n * 4, xf.length, 0);
    colors.fillRange(n, colors.length, 0);
    canvas.drawRawAtlas(
      atlas,
      xf,
      src,
      colors,
      ui.BlendMode.modulate,
      null,
      _atlasPaint,
    );
  }
}
