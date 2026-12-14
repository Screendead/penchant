import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';

/// Integer hash to 0..1, for noise that is a pure function of its inputs.
double termHash(int a, [int b = 0]) {
  int h = a * 0x27d4eb2d ^ (b + 0x165667b1) * 0x9e3779b1;
  h = (h ^ (h >> 15)) * 0x85ebca6b;
  h = (h ^ (h >> 13)) * 0xc2b2ae35;
  h ^= h >> 16;
  return (h & 0xFFFFFF) / 0x1000000;
}

/// The glass over everything: scanlines, the curved tube's vignette and a
/// sheen, which never move ([paintGlass]), and over them a refresh band that
/// rolls down every few seconds and now and then a dip in brightness
/// ([paintBeam]).
class CrtVeil {
  CrtVeil({
    this.ink = TermInk.standard,
    this.scanPitch = 3,
    this.scanAlpha = 0.17,
    this.bandPeriod = 7,
    this.bandTravel = 2.4,
  }) {
    final ui.Color line = const ui.Color(
      0xFF000000,
    ).withValues(alpha: scanAlpha);
    const ui.Color clear = ui.Color(0x00000000);
    _scan.shader = ui.Gradient.linear(
      ui.Offset.zero,
      ui.Offset(0, scanPitch),
      <ui.Color>[clear, clear, line, line],
      <double>[0, 0.58, 0.62, 1],
      ui.TileMode.repeated,
    );
    // The band is drawn in a unit-height space and moved with a matrix, so
    // one shader serves every frame and every size.
    _band.shader = ui.Gradient.linear(
      ui.Offset.zero,
      const ui.Offset(0, 1),
      <ui.Color>[
        ink.phosphor.withValues(alpha: 0),
        ink.phosphor.withValues(alpha: 0.025),
        ink.hot.withValues(alpha: 0.06),
        const ui.Color(0x14000000),
        const ui.Color(0x00000000),
      ],
      const <double>[0, 0.7, 0.93, 0.96, 1],
    );
    _edge.color = ink.hot.withValues(alpha: 0.06);
    _dip.color = const ui.Color(0xFF000000).withValues(alpha: dipAlpha);
  }

  final TermInk ink;
  // Points from one scanline to the next, and how dark a line is.
  final double scanPitch;
  final double scanAlpha;
  // A band starts every [bandPeriod] seconds and takes [bandTravel] to fall.
  final double bandPeriod;
  final double bandTravel;

  /// How much a dip darkens the screen.
  static const double dipAlpha = 0.045;
  // A dip may fall in any beat of this length and lasts [_dipSpan] of it.
  static const double _beat = 1 / 2.3;
  static const double _dipSpan = 0.14;

  final ui.Paint _scan = ui.Paint();
  final ui.Paint _band = ui.Paint();
  final ui.Paint _edge = ui.Paint();
  final ui.Paint _dip = ui.Paint();
  final Float64List _bandMatrix = Float64List(16);

  /// The band's leading edge as a fraction of the height, or null between
  /// bands.
  double? bandFront(double seconds) {
    final double phase = seconds % bandPeriod;
    if (phase > bandTravel) {
      return null;
    }
    final double u = phase / bandTravel;
    return -0.15 + 1.3 * u;
  }

  static bool _dipBeat(int beat) => termHash(beat, 11) > 0.93;

  /// Whether the picture is dipped at [seconds]: a few times a minute, for a
  /// couple of frames.
  static bool dipped(double seconds) {
    final double beats = seconds / _beat;
    final int beat = beats.floor();
    return (beats - beat) * _beat < _dipSpan && _dipBeat(beat);
  }

  /// Seconds from [seconds] until the band or a dip next shows; zero while
  /// either does.
  double nextMove(double seconds) {
    if (bandFront(seconds) != null || dipped(seconds)) {
      return 0;
    }
    double next = bandPeriod - seconds % bandPeriod;
    final int beat = (seconds / _beat).floor();
    for (int b = beat + 1; (b * _beat - seconds) < next; b++) {
      if (_dipBeat(b)) {
        next = b * _beat - seconds;
        break;
      }
    }
    return next;
  }

  /// What never moves: scanlines, vignette and sheen.
  void paintGlass(ui.Canvas canvas, ui.Size size) {
    final ui.Rect all = ui.Offset.zero & size;
    canvas.drawRect(all, _scan);
    final double r = math.sqrt(
      size.width * size.width + size.height * size.height,
    );
    canvas.drawRect(
      all,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          size.center(ui.Offset.zero),
          r / 2,
          const <ui.Color>[
            ui.Color(0x00000000),
            ui.Color(0x00000000),
            ui.Color(0x2E000000),
            ui.Color(0x99000000),
          ],
          const <double>[0, 0.55, 0.8, 1],
        ),
    );
    canvas.drawRect(
      all,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset.zero,
          ui.Offset(size.width * 0.6, size.height * 0.35),
          const <ui.Color>[ui.Color(0x0DFFFFFF), ui.Color(0x00FFFFFF)],
        ),
    );
  }

  /// What moves, over [paintGlass]: the refresh band and the dip. Between
  /// them it draws nothing.
  void paintBeam(ui.Canvas canvas, ui.Size size, double seconds) {
    final double? front = bandFront(seconds);
    if (front != null) {
      final double h = size.height * 0.18;
      final double top = front * size.height - h;
      _bandMatrix
        ..fillRange(0, 16, 0)
        ..[0] = 1
        ..[5] = h
        ..[10] = 1
        ..[13] = top
        ..[15] = 1;
      canvas.save();
      canvas.transform(_bandMatrix);
      canvas.drawRect(ui.Rect.fromLTWH(0, 0, size.width, 1), _band);
      canvas.restore();
      canvas.drawRect(
        ui.Rect.fromLTWH(0, top + h * 0.93, size.width, 0.8),
        _edge,
      );
    }
    if (dipped(seconds)) {
      canvas.drawRect(ui.Offset.zero & size, _dip);
    }
  }

  void paint(
    ui.Canvas canvas,
    ui.Size size,
    double seconds, {
    double intensity = 1,
  }) {
    paintGlass(canvas, size);
    if (intensity > 0) {
      paintBeam(canvas, size, seconds);
    }
  }
}
