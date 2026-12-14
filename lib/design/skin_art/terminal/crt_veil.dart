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

/// The glass over everything: scanlines, the curved tube's vignette, a
/// refresh band that rolls down every few seconds and a flicker too faint to
/// notice except as life. All shaders are made once per size; a frame is five
/// rect fills and no allocation.
class CrtVeil {
  CrtVeil({
    this.ink = TermInk.standard,
    this.scanPitch = 3,
    this.scanAlpha = 0.17,
    this.bandPeriod = 7,
    this.bandTravel = 2.4,
  });

  final TermInk ink;
  // Points from one scanline to the next, and how dark a line is.
  final double scanPitch;
  final double scanAlpha;
  // A band starts every [bandPeriod] seconds and takes [bandTravel] to fall.
  final double bandPeriod;
  final double bandTravel;

  ui.Size? _size;
  final ui.Paint _scan = ui.Paint();
  final ui.Paint _vignette = ui.Paint();
  final ui.Paint _glass = ui.Paint();
  final ui.Paint _band = ui.Paint();
  final ui.Paint _edge = ui.Paint();
  final ui.Paint _flicker = ui.Paint();
  final Float64List _bandMatrix = Float64List(16);

  void _prepare(ui.Size size) {
    if (_size == size) {
      return;
    }
    _size = size;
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
    final double r = math.sqrt(
      size.width * size.width + size.height * size.height,
    );
    _vignette.shader = ui.Gradient.radial(
      size.center(ui.Offset.zero),
      r / 2,
      const <ui.Color>[
        ui.Color(0x00000000),
        ui.Color(0x00000000),
        ui.Color(0x2E000000),
        ui.Color(0x99000000),
      ],
      const <double>[0, 0.55, 0.8, 1],
    );
    _glass.shader = ui.Gradient.linear(
      ui.Offset.zero,
      ui.Offset(size.width * 0.6, size.height * 0.35),
      const <ui.Color>[ui.Color(0x0DFFFFFF), ui.Color(0x00FFFFFF)],
    );
    // The band is drawn in a unit-height space and moved with a matrix, so
    // one shader serves every frame.
    _band.shader = ui.Gradient.linear(
      ui.Offset.zero,
      const ui.Offset(0, 1),
      <ui.Color>[
        ink.phosphor.withValues(alpha: 0),
        ink.phosphor.withValues(alpha: 0.035),
        ink.hot.withValues(alpha: 0.075),
        const ui.Color(0x14000000),
        const ui.Color(0x00000000),
      ],
      const <double>[0, 0.7, 0.93, 0.96, 1],
    );
    _edge.color = ink.hot.withValues(alpha: 0.06);
  }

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

  /// Brightness wobble, 0 (steady) to about 0.06: a 60 Hz shimmer with now
  /// and then a dip of a couple of frames.
  static double flicker(double seconds) {
    final int frame = (seconds * 60).floor();
    final double shimmer = termHash(frame, 7) * 0.012;
    final int beat = (seconds * 2.3).floor();
    final bool dip = termHash(beat, 11) > 0.93 && termHash(frame, 3) > 0.5;
    return shimmer + (dip ? 0.045 : 0);
  }

  void paint(
    ui.Canvas canvas,
    ui.Size size,
    double seconds, {
    double intensity = 1,
  }) {
    _prepare(size);
    final ui.Rect all = ui.Offset.zero & size;
    canvas.drawRect(all, _scan);
    final double? front = bandFront(seconds);
    if (front != null && intensity > 0) {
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
    final double f = flicker(seconds) * intensity;
    if (f > 0.001) {
      _flicker.color = const ui.Color(0xFF000000).withValues(alpha: f);
      canvas.drawRect(all, _flicker);
    }
    canvas.drawRect(all, _vignette);
    canvas.drawRect(all, _glass);
  }
}
