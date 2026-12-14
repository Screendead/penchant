import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/crt_veil.dart';
import 'package:tracker/design/skin_art/terminal/glyph_rom.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';

/// A press is one second long: the control inverts for two frames
/// (termInvert), glitches for a dozen (termGlitchAmount) and throws a burst
/// of characters that scatter and burn out (TermBurst).
abstract final class TermPress {
  static const Duration length = Duration(milliseconds: 1000);

  /// The haptic: a crisp double tick.
  static Future<void> haptic() async {
    await HapticFeedback.selectionClick();
    await Future<void>.delayed(const Duration(milliseconds: 55));
    await HapticFeedback.selectionClick();
  }
}

/// How hard the glitch pulls at [press] (0..1 of the press): a full tear
/// for four frames, then quieter aftershocks a frame or two apart, as a sync
/// fault would be.
double termGlitchAmount(double press) {
  if (press < 0 || press > 0.27) {
    return 0;
  }
  // It starts once the inverted frames (termInvert) have passed.
  final int f = (press * 60).floor();
  if (f < 3) {
    return 0;
  }
  if (f <= 6) {
    return 1;
  }
  if (f <= 10) {
    return f.isOdd ? 0.45 : 0;
  }
  if (f <= 13) {
    return f == 12 || f == 13 ? 0.3 : 0;
  }
  return f == 16 ? 0.15 : 0;
}

final Float64List _redGun = Float64List.fromList(<double>[
  0.35, 0.6, 0.05, 0, 0, //
  0, 0, 0, 0, 0, //
  0, 0, 0, 0, 0, //
  0, 0, 0, 1, 0,
]);
final Float64List _blueGun = Float64List.fromList(<double>[
  0, 0, 0, 0, 0, //
  0, 0, 0, 0, 0, //
  0.35, 0.6, 0.05, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// Draws [content] torn by a glitch of [amount] (termGlitchAmount): the
/// rect is cut into horizontal slices that jump sideways, and the red and
/// blue guns slip either side of the green. [seed] and the frame pick the
/// slices, so a sequence is the same every time. Two layers while it runs;
/// none at rest.
void paintTermGlitch(
  Canvas canvas,
  Rect rect,
  double amount,
  int seed,
  void Function(Canvas canvas) content, {
  int frame = 0,
}) {
  if (amount <= 0) {
    content(canvas);
    return;
  }
  final double tear = 16 * amount;
  final double split = (3.5 * amount).clamp(1, 4);
  final Rect bounds = rect.inflate(tear + split + 8);
  void slices(Canvas c, double shift) {
    double y = bounds.top;
    int i = 0;
    while (y < bounds.bottom) {
      final double h = 3 + termHash(seed + i * 13, frame) * rect.height * 0.32;
      final double r = termHash(seed * 7 + i, frame * 3 + 1);
      final double dx = r < 0.35 ? 0 : (r - 0.5) * 2 * tear;
      c.save();
      c.clipRect(Rect.fromLTRB(bounds.left, y, bounds.right, y + h));
      c.translate(dx + shift, 0);
      content(c);
      c.restore();
      y += h;
      i++;
    }
  }

  slices(canvas, 0);
  for (final (Float64List gun, double shift) in <(Float64List, double)>[
    (_redGun, -split),
    (_blueGun, split),
  ]) {
    canvas.saveLayer(
      bounds,
      Paint()
        ..blendMode = BlendMode.plus
        ..colorFilter = ColorFilter.matrix(gun),
    );
    slices(canvas, shift);
    canvas.restore();
  }
}

/// The characters a press throws: 0s and 1s, hex and katakana scattering
/// from the touch point and off the control's edges, rewriting themselves
/// as they fly and burning out unevenly, as phosphor does. Positions are a
/// closed-form function of time (drag and a little gravity), so any frame
/// can be drawn alone; buffers are made once.
class TermBurst {
  TermBurst({this.capacity = 40, this.ink = TermInk.standard})
    : _x0 = Float32List(capacity),
      _y0 = Float32List(capacity),
      _vx = Float32List(capacity),
      _vy = Float32List(capacity),
      _life = Float32List(capacity),
      _size = Float32List(capacity),
      _kind = Int32List(capacity),
      _xf = Float32List(capacity * 4),
      _src = Float32List(capacity * 4),
      _colors = Int32List(capacity);

  final int capacity;
  final TermInk ink;
  final Float32List _x0, _y0, _vx, _vy, _life, _size;
  final Int32List _kind;
  final Float32List _xf, _src;
  final Int32List _colors;
  int _count = 0;
  int _seed = 0;
  final Paint _paint = Paint()..filterQuality = ui.FilterQuality.low;

  static const double _drag = 3.4;
  static const double _gravity = 90;

  /// Rules: about one character per 12 pt of the control's edge, 14 to 36;
  /// a third fly from the touch point, the rest leave the edges, all pushed
  /// away from the touch at 110 to 410 pt/s with a lift; each lives 0.4 to
  /// 0.95 s.
  void spawn(Rect control, Offset touch, int seed) {
    _seed = seed;
    final math.Random rnd = math.Random(seed);
    final double perimeter = 2 * (control.width + control.height);
    _count = (perimeter / 12).round().clamp(14, math.min(36, capacity));
    for (int i = 0; i < _count; i++) {
      Offset p;
      if (i < _count / 3) {
        p = touch + Offset(rnd.nextDouble() * 10 - 5, rnd.nextDouble() * 6 - 3);
      } else {
        final double d = rnd.nextDouble() * perimeter;
        final double w = control.width, h = control.height;
        p = d < w
            ? Offset(control.left + d, control.top)
            : d < w + h
            ? Offset(control.right, control.top + d - w)
            : d < 2 * w + h
            ? Offset(control.right - (d - w - h), control.bottom)
            : Offset(control.left, control.bottom - (d - 2 * w - h));
      }
      Offset dir = p - touch;
      if (dir.distance < 1) {
        final double a = rnd.nextDouble() * 2 * math.pi;
        dir = Offset(math.cos(a), math.sin(a));
      }
      final double spread = (rnd.nextDouble() - 0.5) * 0.9;
      final double base = math.atan2(dir.dy, dir.dx) + spread;
      final double speed = 110 + rnd.nextDouble() * 300;
      _x0[i] = p.dx;
      _y0[i] = p.dy;
      _vx[i] = math.cos(base) * speed;
      _vy[i] = math.sin(base) * speed - 50;
      _life[i] = 0.4 + rnd.nextDouble() * 0.55;
      _size[i] = 8 + rnd.nextDouble() * 6;
      final double k = rnd.nextDouble();
      _kind[i] = k < 0.45 ? 0 : (k < 0.7 ? 1 : 2);
    }
  }

  bool finished(double seconds) => seconds > 0.96;

  /// Draws the burst [seconds] after the press.
  void paint(Canvas canvas, double seconds) {
    if (_count == 0 || seconds < 0) {
      return;
    }
    final ui.Image atlas = GlyphRom.atlas();
    final int kana = GlyphRom.count - GlyphRom.firstKana;
    final double ease = (1 - math.exp(-_drag * seconds)) / _drag;
    final int frame = (seconds * 60).floor();
    for (int i = 0; i < capacity; i++) {
      final int o = i * 4;
      final double u = i < _count ? seconds / _life[i] : 2;
      // Burnt out, or flickering off for a frame as it dies.
      if (u >= 1 || (u > 0.55 && termHash(i + _seed, frame) < u - 0.45)) {
        _xf[o] = 0;
        _xf[o + 1] = 0;
        _colors[i] = 0;
        continue;
      }
      final double x = _x0[i] + _vx[i] * ease;
      final double y =
          _y0[i] + _vy[i] * ease + 0.5 * _gravity * seconds * seconds;
      // Each character rewrites itself every 4 to 7 frames.
      final int epoch = (frame / (4 + (i % 4))).floor();
      final double pick = termHash(i * 31 + _seed, epoch);
      final int glyph = switch (_kind[i]) {
        0 => pick < 0.5 ? GlyphRom.zero : GlyphRom.one,
        1 => (pick * 16).floor(),
        _ => GlyphRom.firstKana + (pick * kana).floor(),
      };
      final double scale = GlyphRom.scaleFor(_size[i]);
      _xf[o] = scale;
      _xf[o + 1] = 0;
      _xf[o + 2] = x - GlyphRom.cellW * scale / 2;
      _xf[o + 3] = y - GlyphRom.cellH * scale / 2;
      final Rect s = GlyphRom.source(glyph);
      _src[o] = s.left;
      _src[o + 1] = s.top;
      _src[o + 2] = s.right;
      _src[o + 3] = s.bottom;
      final double alpha = math.pow(1 - u, 1.2).toDouble();
      _colors[i] = (seconds < 0.08 ? ink.hot : ink.phosphor)
          .withValues(alpha: alpha)
          .toARGB32();
    }
    canvas.drawRawAtlas(
      atlas,
      _xf,
      _src,
      _colors,
      BlendMode.modulate,
      null,
      _paint,
    );
  }
}
