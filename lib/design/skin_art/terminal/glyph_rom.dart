import 'dart:ui' as ui;

// A character generator ROM: 5x7 dot glyphs (hex digits and half-width
// katakana, as on an HD44780) rasterised once into a white atlas, so the rain
// and the press burst draw hundreds of glyphs in one drawRawAtlas call, tinted
// per glyph. Red Hat Mono has no katakana, and the dots read as the tube's own
// hardware rather than as type.
abstract final class GlyphRom {
  // Rows top to bottom, five bits each, the leftmost dot the highest bit.
  static const List<List<int>> _rows = <List<int>>[
    // 0-9
    <int>[14, 17, 19, 21, 25, 17, 14],
    <int>[4, 12, 4, 4, 4, 4, 14],
    <int>[14, 17, 1, 2, 4, 8, 31],
    <int>[31, 2, 4, 2, 1, 17, 14],
    <int>[2, 6, 10, 18, 31, 2, 2],
    <int>[31, 16, 30, 1, 1, 17, 14],
    <int>[6, 8, 16, 30, 17, 17, 14],
    <int>[31, 1, 2, 4, 8, 8, 8],
    <int>[14, 17, 17, 14, 17, 17, 14],
    <int>[14, 17, 17, 15, 1, 2, 12],
    // A-F
    <int>[14, 17, 17, 17, 31, 17, 17],
    <int>[30, 17, 17, 30, 17, 17, 30],
    <int>[14, 17, 16, 16, 16, 17, 14],
    <int>[28, 18, 17, 17, 17, 18, 28],
    <int>[31, 16, 16, 30, 16, 16, 31],
    <int>[31, 16, 16, 30, 16, 16, 16],
    // katakana: a i u e o ka ki ku ke ko sa shi su tsu te na ha mu ri wa n ra
    <int>[31, 1, 5, 6, 4, 4, 8],
    <int>[1, 2, 4, 12, 20, 4, 4],
    <int>[4, 31, 17, 17, 1, 2, 4],
    <int>[0, 31, 4, 4, 4, 31, 0],
    <int>[2, 31, 2, 6, 10, 18, 2],
    <int>[8, 31, 9, 9, 9, 9, 18],
    <int>[4, 31, 4, 31, 4, 4, 4],
    <int>[0, 15, 9, 17, 1, 2, 12],
    <int>[8, 15, 18, 2, 2, 2, 4],
    <int>[0, 31, 1, 1, 1, 31, 0],
    <int>[10, 31, 10, 10, 2, 4, 8],
    <int>[0, 24, 1, 25, 1, 2, 28],
    <int>[0, 31, 1, 2, 4, 10, 17],
    <int>[0, 21, 21, 1, 2, 4, 8],
    <int>[14, 0, 31, 4, 4, 4, 8],
    <int>[4, 31, 4, 4, 4, 8, 16],
    <int>[0, 10, 10, 10, 17, 17, 17],
    <int>[4, 4, 8, 8, 18, 31, 1],
    <int>[17, 17, 17, 1, 2, 4, 8],
    <int>[31, 17, 17, 1, 2, 4, 8],
    <int>[0, 16, 9, 1, 2, 4, 24],
    <int>[14, 0, 31, 1, 2, 4, 8],
  ];

  static int get count => _rows.length;

  /// The binary digits, for the press burst's 0s and 1s.
  static const int zero = 0;
  static const int one = 1;

  /// Hex digits are 0..15; katakana follow.
  static const int firstKana = 16;

  // Device pixels per dot in the atlas, and the glow margin round a glyph.
  static const double dotPx = 6;
  static const double padPx = 7;
  static const int _cols = 8;

  static const double cellW = 5 * dotPx + 2 * padPx;
  static const double cellH = 7 * dotPx + 2 * padPx;

  /// The scale that draws a glyph [height] logical points tall (the 7 dots).
  static double scaleFor(double height) => height / (7 * dotPx);

  static ui.Image? _atlas;
  static final List<ui.Rect> _sources = <ui.Rect>[
    for (int i = 0; i < _rows.length; i++)
      ui.Rect.fromLTWH((i % _cols) * cellW, (i ~/ _cols) * cellH, cellW, cellH),
  ];

  static ui.Rect source(int glyph) => _sources[glyph % _sources.length];

  /// White glyphs with their bloom, drawn once.
  static ui.Image atlas() => _atlas ??= _build();

  static ui.Image _build() {
    final int rows = (_rows.length + _cols - 1) ~/ _cols;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    final ui.Path dots = ui.Path();
    for (int i = 0; i < _rows.length; i++) {
      final ui.Rect cell = _sources[i];
      for (int r = 0; r < 7; r++) {
        final int bits = _rows[i][r];
        for (int c = 0; c < 5; c++) {
          if (bits & (16 >> c) == 0) {
            continue;
          }
          dots.addRRect(
            ui.RRect.fromRectAndRadius(
              ui.Rect.fromLTWH(
                cell.left + padPx + c * dotPx + 0.5,
                cell.top + padPx + r * dotPx + 0.5,
                dotPx - 1,
                dotPx - 1,
              ),
              const ui.Radius.circular(1.5),
            ),
          );
        }
      }
    }
    canvas.drawPath(
      dots,
      ui.Paint()
        ..color = const ui.Color(0x8CFFFFFF)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3.2),
    );
    canvas.drawPath(dots, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    return recorder.endRecording().toImageSync(
      (_cols * cellW).ceil(),
      (rows * cellH).ceil(),
    );
  }
}
