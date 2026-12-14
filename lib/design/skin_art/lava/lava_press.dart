import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_noise.dart';
import 'lava_palette.dart';

/// A press on a Lava control, as functions of the press effect's progress
/// [t] (0..1 over [duration]): the crust flares and magma surges through the
/// cracks, the slab sinks and settles with a thud, and heat shimmers round
/// it. Particles come from LavaSpawn.press at t = 0; the haptic is
/// LavaPalette.pressHaptic.
abstract final class LavaPress {
  static const Duration duration = Duration(milliseconds: 1000);

  /// The surge to hand a chrome painter's press: a flare to 1.4 within 60 ms
  /// that cools away over the second; while [held] it never falls below 1.
  static double surge(double t, {bool held = false}) {
    final double x = lavaClamp01(t);
    final double rise = lavaSmoothstep(0, 0.06, x);
    final double cool = math.exp(-math.max(0, x - 0.06) * 4.2);
    final double s = 1.4 * rise * cool;
    return held ? math.max(1, s) : s * (1 - lavaSmoothstep(0.85, 1, x));
  }

  /// The control's scale: it sinks 3.5% under the blow and springs back
  /// with one small overshoot.
  static double scale(double t) {
    final double x = lavaClamp01(t);
    if (x < 0.07) return 1 - 0.035 * lavaSmoothstep(0, 0.07, x);
    final double u = (x - 0.07) / 0.93;
    return 1 - 0.035 * math.exp(-u * 7) * math.cos(u * 11);
  }

  /// A vertical jolt in points, the thud of rock on rock.
  static double jolt(double t) {
    final double x = lavaClamp01(t);
    return 1.4 * math.sin(x * 46) * math.exp(-x * 11);
  }
}

/// Heat shimmer round a pressed control: a refractive ripple that runs out
/// from it and rising wobble above it. Given a snapshot of what lies behind
/// (the [backdrop], [backdropScale] pixels a point), it bends that picture
/// through a mesh in one draw, leaving the control's own box untouched (a
/// snapshot taken once at the press's start will do); without one, it draws
/// the faint light and dark edges of rising heat instead. One instance reuses
/// its buffers.
class LavaShimmer {
  static const int _nx = 18, _ny = 14;
  final Float32List _pos = Float32List(_nx * _ny * 2);
  final Float32List _tex = Float32List(_nx * _ny * 2);
  final Int32List _col = Int32List(_nx * _ny);
  late final Uint16List _idx = _indices();
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;
  final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Path _path = Path();
  ui.Image? _shaderImage;
  ui.ImageShader? _shader;

  static Uint16List _indices() {
    final Uint16List out = Uint16List((_nx - 1) * (_ny - 1) * 6);
    int k = 0;
    for (int j = 0; j < _ny - 1; j++) {
      for (int i = 0; i < _nx - 1; i++) {
        final int a = j * _nx + i, b = a + 1, c = a + _nx, d = c + 1;
        out[k++] = a;
        out[k++] = b;
        out[k++] = c;
        out[k++] = b;
        out[k++] = d;
        out[k++] = c;
      }
    }
    return out;
  }

  /// The area the shimmer may touch round [control].
  static Rect region(Rect control) => Rect.fromLTRB(
    control.left - 34,
    control.top - 84,
    control.right + 34,
    control.bottom + 26,
  );

  void paint(
    Canvas canvas,
    Rect control,
    double t, {
    ui.Image? backdrop,
    double backdropScale = 1,
  }) {
    if (t <= 0 || t >= 1) return;
    if (backdrop == null) {
      _paintEdges(canvas, control, t);
      return;
    }
    if (!identical(backdrop, _shaderImage)) {
      _shaderImage = backdrop;
      _shader = ui.ImageShader(
        backdrop,
        TileMode.clamp,
        TileMode.clamp,
        Float64List.fromList(<double>[
          1, 0, 0, 0, //
          0, 1, 0, 0, //
          0, 0, 1, 0, //
          0, 0, 0, 1,
        ]),
        filterQuality: FilterQuality.medium,
      );
    }
    final Rect area = region(control);
    final Offset c = control.center;
    final double fade = 1 - lavaSmoothstep(0.55, 1, t);
    final double ringR = 8 + t * 80;
    final double halfW = control.width / 2, halfH = control.height / 2;
    for (int j = 0; j < _ny; j++) {
      for (int i = 0; i < _nx; i++) {
        final double u = i / (_nx - 1), v = j / (_ny - 1);
        final double x = area.left + u * area.width;
        final double y = area.top + v * area.height;
        final int o = (j * _nx + i) * 2;
        _pos[o] = x;
        _pos[o + 1] = y;
        // Distance from the control's box, so the ripple hugs its shape.
        final double qx = math.max((x - c.dx).abs() - halfW, 0);
        final double qy = math.max((y - c.dy).abs() - halfH, 0);
        final double d = math.sqrt(qx * qx + qy * qy);
        final double edge =
            lavaSmoothstep(0, 0.18, u) *
            lavaSmoothstep(0, 0.18, 1 - u) *
            lavaSmoothstep(0, 0.14, v) *
            lavaSmoothstep(0, 0.14, 1 - v);
        final double band = (d - ringR) / 12;
        final double ripple =
            math.sin((d - ringR) * 0.45) * math.exp(-band * band) * 3.2;
        final double above = lavaSmoothstep(c.dy, area.top + 10, y);
        final double wobble =
            math.sin(y * 0.16 - t * 26 + x * 0.04) * 1.8 * above;
        final double len = math.max(d, 0.001);
        final double dirX = qx > 0 ? (x - c.dx).sign * qx / len : 0;
        final double dirY = qy > 0 ? (y - c.dy).sign * qy / len : 0;
        final double k = fade * edge;
        // The control itself is left alone: it is animating on its own.
        // Faded out with the ripple, so what lies behind is never left
        // frozen when the shimmer ends.
        _col[j * _nx + i] =
            ((lavaSmoothstep(0, 7, d) * fade * edge * 255).round() << 24) |
            0x00FFFFFF;
        _tex[o] = (x + (dirX * ripple + wobble) * k) * backdropScale;
        _tex[o + 1] =
            (y +
                (dirY * ripple + math.cos(x * 0.1 + t * 20) * 0.8 * above) *
                    k) *
            backdropScale;
      }
    }
    _paint.shader = _shader;
    canvas.drawVertices(
      ui.Vertices.raw(
        ui.VertexMode.triangles,
        _pos,
        textureCoordinates: _tex,
        colors: _col,
        indices: _idx,
      ),
      BlendMode.modulate,
      _paint,
    );
  }

  void _paintEdges(Canvas canvas, Rect control, double t) {
    final double fade = (1 - t) * lavaSmoothstep(0, 0.08, t);
    for (int i = 0; i < 4; i++) {
      final double rise = t * 56 + i * 11;
      final double y = control.top - 6 - rise;
      final double half = control.width * (0.32 - i * 0.04);
      _path.reset();
      for (int s = 0; s <= 14; s++) {
        final double x = control.center.dx - half + 2 * half * s / 14;
        final double dy = math.sin(s * 0.9 + t * 22 + i * 1.7) * 2.2;
        if (s == 0) {
          _path.moveTo(x, y + dy);
        } else {
          _path.lineTo(x, y + dy);
        }
      }
      final double a = fade * (1 - i * 0.2);
      _line
        ..strokeWidth = 1.6
        ..color = const Color(0xFF000000).withValues(alpha: 0.16 * a);
      canvas.save();
      canvas.translate(0, 1.2);
      canvas.drawPath(_path, _line);
      canvas.restore();
      _line
        ..strokeWidth = 1.1
        ..color = LavaInk.goldWhite.withValues(alpha: 0.08 * a);
      canvas.drawPath(_path, _line);
    }
  }
}
