import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/abyss/abyss_motion.dart';
import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_sprites.dart';

enum AbyssButtonKind { filled, outlined, text, icon }

// The chrome of every Abyss control, painted from explicit inputs: the
// control's rect, how far it is pressed (0..1, the engine's eased press),
// whether it is disabled, the time in seconds for anything that breathes, and
// [light] (0..1) for launch, when the lights come on one by one. What never
// changes for a size is recorded once as a Picture; a frame adds only the
// lights that move.
abstract final class AbyssChrome {
  static final _Pictures _pictures = _Pictures();
  static final Paint _p = Paint();
  static final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  static final Paint _sprite = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  static final AbyssSpriteBatch _batch = AbyssSpriteBatch(96);

  // A soft light of [color] filling the oval [r], added to what is beneath.
  static void glowOval(Canvas canvas, Rect r, Color color, double alpha) {
    if (alpha <= 0.004) return;
    _sprite.colorFilter = ColorFilter.mode(
      color.withValues(alpha: color.a * clamp01(alpha)),
      BlendMode.modulate,
    );
    canvas.drawImageRect(AbyssSprites.atlas, AbyssSprites.glowSrc, r, _sprite);
    _sprite.colorFilter = null;
  }

  // ---- Buttons ----------------------------------------------------------

  // A button of [kind] in [rect], a pill unless [radius] says otherwise. The
  // label is the caller's: on a filled button use AbyssPalette.onBody, on
  // the others AbyssPalette.glow (disabled: AbyssPalette.disabledInk).
  static void button(
    Canvas canvas,
    Rect rect,
    AbyssButtonKind kind, {
    double press = 0,
    bool disabled = false,
    double t = 0,
    double light = 1,
    double? radius,
  }) {
    final double r = math.min(
      radius ?? rect.shortestSide / 2,
      rect.shortestSide / 2,
    );
    final RRect shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final double p = disabled ? 0 : clamp01(press);
    final double breathe = 0.5 + 0.5 * math.sin(t * 1.25 + rect.left * 0.01);
    switch (kind) {
      case AbyssButtonKind.filled:
        if (!disabled) {
          AbyssSprites.drawRim(
            canvas,
            shape,
            AbyssPalette.glow,
            (0.30 + 0.06 * breathe + 0.55 * p) * light,
            _p,
          );
        }
        _pictures.draw(
          canvas,
          (#filled, rect.size, r, disabled),
          () => _filledBody(rect.size, r, disabled),
          rect.topLeft,
        );
        if (!disabled) {
          canvas.save();
          canvas.clipRRect(shape);
          // The light inside: a pool low in the body that brightens and
          // gathers when pressed, as a photophore does.
          final double cw = rect.width * (1.05 - 0.2 * p);
          final double ch = rect.height * (1.5 - 0.25 * p);
          glowOval(
            canvas,
            Rect.fromCenter(
              center: Offset(rect.center.dx, rect.bottom - rect.height * 0.05),
              width: cw,
              height: ch,
            ),
            AbyssPalette.glow,
            (0.42 + 0.08 * breathe + 0.45 * p) * light,
          );
          glowOval(
            canvas,
            Rect.fromCenter(
              center: Offset(rect.center.dx, rect.bottom),
              width: cw * 0.5,
              height: ch * 0.45,
            ),
            AbyssPalette.glowPale,
            (0.18 + 0.4 * p) * light,
          );
          canvas.restore();
          _stroke
            ..strokeWidth = 1.2
            ..color = AbyssPalette.glowPale.withValues(
              alpha: (0.16 + 0.5 * p) * light,
            );
          canvas.drawRRect(shape.deflate(0.6), _stroke);
        }
      case AbyssButtonKind.outlined:
        _pictures.draw(
          canvas,
          (#outlined, rect.size, r, disabled),
          () => _outlinedBody(rect.size, r, disabled),
          rect.topLeft,
        );
        if (!disabled) {
          AbyssSprites.drawRim(
            canvas,
            shape,
            AbyssPalette.glow,
            (0.14 + 0.05 * breathe + 0.5 * p) * light,
            _p,
          );
          canvas.save();
          canvas.clipRRect(shape);
          glowOval(
            canvas,
            Rect.fromCenter(
              center: rect.center,
              width: rect.width * 1.1,
              height: rect.height * 1.6,
            ),
            AbyssPalette.glow,
            (0.05 + 0.4 * p) * light,
          );
          canvas.restore();
          _stroke
            ..strokeWidth = 1.4
            ..color = AbyssPalette.glow.withValues(
              alpha: (0.55 + 0.1 * breathe + 0.35 * p) * light,
            );
          canvas.drawRRect(shape.deflate(0.7), _stroke);
        }
      case AbyssButtonKind.text:
        if (!disabled && p > 0) {
          glowOval(
            canvas,
            Rect.fromCenter(
              center: rect.center,
              width: rect.width * (0.9 + 0.3 * p),
              height: rect.height * (1.0 + 0.4 * p),
            ),
            AbyssPalette.glow,
            0.38 * p * light,
          );
        }
      case AbyssButtonKind.icon:
        final Rect sq = Rect.fromCircle(
          center: rect.center,
          radius: rect.shortestSide / 2,
        );
        _pictures.draw(
          canvas,
          (#icon, sq.size, disabled),
          () => _iconBody(sq.size, disabled),
          sq.topLeft,
        );
        if (!disabled) {
          glowOval(
            canvas,
            sq.inflate(sq.width * 0.15),
            AbyssPalette.glow,
            (0.06 + 0.04 * breathe + 0.5 * p) * light,
          );
        }
    }
  }

  static ui.Picture _filledBody(Size s, double r, bool disabled) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Rect rect = Offset.zero & s;
    final RRect shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
    c.drawRRect(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          disabled
              ? const <Color>[
                  AbyssPalette.disabledBody,
                  AbyssPalette.disabledBody,
                ]
              : const <Color>[AbyssPalette.bodyTop, AbyssPalette.bodyBottom],
        ),
    );
    // A thin gleam along the top, as on wet glass.
    if (!disabled) {
      c.save();
      c.clipRRect(shape);
      c.drawRRect(
        shape.deflate(1.4).shift(const Offset(0, 1)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            Offset(0, s.height * 0.5),
            const <Color>[Color(0x66E8FFFC), Color(0x00E8FFFC)],
          ),
      );
      c.restore();
    }
    if (disabled) {
      c.drawRRect(
        shape.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x33557079),
      );
    }
    return rec.endRecording();
  }

  static ui.Picture _outlinedBody(Size s, double r, bool disabled) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Rect rect = Offset.zero & s;
    final RRect shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
    c.drawRRect(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          const <Color>[Color(0x590D2C3B), Color(0x73061523)],
        ),
    );
    if (disabled) {
      c.drawRRect(
        shape.deflate(0.7),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0x4D557079),
      );
    }
    return rec.endRecording();
  }

  static ui.Picture _iconBody(Size s, bool disabled) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Offset o = s.center(Offset.zero);
    final double r = s.shortestSide / 2;
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          o + Offset(-r * 0.3, -r * 0.4),
          r * 1.3,
          const <Color>[Color(0x8C12394A), Color(0xA6061623)],
        ),
    );
    c.drawCircle(
      o,
      r - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = disabled ? const Color(0x33557079) : const Color(0x5C9FF7EE),
    );
    return rec.endRecording();
  }

  // ---- The round button (day arrows, close, back) -------------------------

  // A photophore: a dark glass sphere with a light in it, low and to the
  // front, that flares when pressed.
  static void circleButton(
    Canvas canvas,
    Offset center,
    double diameter, {
    double press = 0,
    bool disabled = false,
    double t = 0,
    double light = 1,
  }) {
    final double r = diameter / 2;
    final double p = disabled ? 0 : clamp01(press);
    final double breathe = 0.5 + 0.5 * math.sin(t * 0.9 + center.dx * 0.03);
    if (!disabled) {
      glowOval(
        canvas,
        Rect.fromCircle(center: center, radius: r * 2.1),
        AbyssPalette.glow,
        (0.10 + 0.05 * breathe + 0.35 * p) * light,
      );
    }
    _pictures.draw(
      canvas,
      (#orb, diameter, disabled),
      () => _orb(diameter, disabled),
      center - Offset(r, r),
    );
    if (disabled) return;
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: r)),
    );
    glowOval(
      canvas,
      Rect.fromCenter(
        center: center + Offset(0, r * 0.55),
        width: r * (1.9 - 0.3 * p),
        height: r * (1.3 - 0.2 * p),
      ),
      AbyssPalette.glow,
      (0.42 + 0.1 * breathe + 0.5 * p) * light,
    );
    canvas.restore();
    _stroke
      ..strokeWidth = 1.1
      ..color = AbyssPalette.glowPale.withValues(
        alpha: (0.22 + 0.5 * p) * light,
      );
    canvas.drawCircle(center, r - 0.55, _stroke);
  }

  static ui.Picture _orb(double d, bool disabled) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final double r = d / 2;
    final Offset o = Offset(r, r);
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          o + Offset(-r * 0.25, -r * 0.35),
          r * 1.25,
          disabled
              ? const <Color>[Color(0xFF0C1E29), Color(0xFF07131C)]
              : const <Color>[Color(0xFF14404F), Color(0xFF071824)],
        ),
    );
    if (disabled) {
      c.drawCircle(
        o,
        r - 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x40557079),
      );
    } else {
      _specular(c, o, r, 0.26);
    }
    return rec.endRecording();
  }

  // The soft highlight of a glass sphere lit from above and to the left.
  static void _specular(Canvas c, Offset o, double r, double alpha) {
    final Rect spot = Rect.fromCenter(
      center: o + Offset(-r * 0.28, -r * 0.48),
      width: r * 1.0,
      height: r * 0.55,
    );
    c.drawOval(
      spot,
      Paint()
        ..shader = ui.Gradient.radial(spot.center, r * 0.5, <Color>[
          Color.fromRGBO(240, 255, 253, alpha),
          const Color(0x00F0FFFD),
        ]),
    );
  }

  // ---- Cards ------------------------------------------------------------

  // Soft glass over the deep, its rim beating slowly like a jellyfish bell:
  // a quick brightening that runs down the sides, then a long fade. [seed]
  // keeps neighbouring cards out of step.
  static void card(
    Canvas canvas,
    RRect shape, {
    double t = 0,
    int seed = 0,
    double light = 1,
  }) {
    const double beatS = 5.6;
    final double phase = t / beatS + abyssHash(seed, 71);
    final double beat = bellBeat(phase);
    final double since = (phase - phase.floorToDouble()) * beatS;
    final Rect rect = shape.outerRect;
    AbyssSprites.drawRim(
      canvas,
      shape,
      AbyssPalette.glow,
      (0.10 + 0.32 * beat) * light,
      _p,
    );
    _pictures.draw(
      canvas,
      (#card, rect.size, shape.tlRadiusX),
      () => _cardBody(rect.size, shape.tlRadiusX),
      rect.topLeft,
    );
    // The beat's light running from the top of the rim to the bottom.
    final double run = easeOutCubic(since / 1.8);
    final double y = rect.top - 40 + (rect.height + 80) * run;
    final double a = (0.18 + 0.5 * beat) * light;
    _stroke
      ..strokeWidth = 1.3
      ..shader = ui.Gradient.linear(
        Offset(0, y - rect.height * 0.55),
        Offset(0, y + rect.height * 0.25),
        <Color>[
          AbyssPalette.glow.withValues(alpha: a * 0.35),
          AbyssPalette.glowPale.withValues(alpha: a),
          AbyssPalette.glow.withValues(alpha: a * 0.2),
        ],
        const <double>[0, 0.7, 1],
      );
    canvas.drawRRect(shape.deflate(0.65), _stroke);
    _stroke.shader = null;
  }

  static ui.Picture _cardBody(Size s, double r) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Rect rect = Offset.zero & s;
    final RRect shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
    c.drawRRect(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          const <Color>[AbyssPalette.glassTop, AbyssPalette.glassBottom],
        ),
    );
    c.save();
    c.clipRRect(shape);
    // Light from far above falls on the glass's upper part.
    c.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(s.width * 0.3, -s.height * 0.2),
          math.max(s.width, s.height) * 0.8,
          const <Color>[Color(0x1A7FF7EC), Color(0x007FF7EC)],
        ),
    );
    // A gleam along the top edge, gone at the corners.
    c.drawLine(
      Offset(r * 0.8, 1.2),
      Offset(s.width - r * 0.8, 1.2),
      Paint()
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset(r * 0.8, 0),
          Offset(s.width - r * 0.8, 0),
          const <Color>[
            Color(0x00DFFFFB),
            Color(0x66DFFFFB),
            Color(0x00DFFFFB),
          ],
          const <double>[0, 0.5, 1],
        ),
    );
    c.restore();
    c.drawRRect(
      shape.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AbyssPalette.glassEdge,
    );
    return rec.endRecording();
  }

  // ---- The place bar ----------------------------------------------------

  // Dark glass along the bottom with a lit waterline at its top edge; the
  // chosen place (at [selected], fractional while it moves, of [count]) sits
  // in a pool of light with a bead beneath its icon. [iconY] is the icons'
  // centre line within [rect].
  static void placeBar(
    Canvas canvas,
    Rect rect, {
    required int count,
    required double selected,
    double iconY = 28,
    double t = 0,
    double light = 1,
  }) {
    _pictures.draw(
      canvas,
      (#bar, rect.size),
      () => _barBody(rect.size),
      rect.topLeft,
    );
    final double slot = rect.width / count;
    final double cx = rect.left + slot * (selected + 0.5);
    final double cy = rect.top + iconY;
    final double breathe = 0.5 + 0.5 * math.sin(t * 1.1);
    // A shimmer travelling along the waterline.
    final double run = (t * 0.045) % 1.3;
    final double sx = rect.left + rect.width * (run - 0.15);
    glowOval(
      canvas,
      Rect.fromCenter(
        center: Offset(sx, rect.top + 0.5),
        width: 280,
        height: 8,
      ),
      AbyssPalette.glowPale,
      0.22 * math.sin(math.pi * run / 1.3) * light,
    );
    glowOval(
      canvas,
      Rect.fromCenter(center: Offset(cx, cy), width: slot * 0.95, height: 58),
      AbyssPalette.glow,
      (0.16 + 0.05 * breathe) * light,
    );
    glowOval(
      canvas,
      Rect.fromCenter(
        center: Offset(cx, rect.top + 0.5),
        width: slot * 0.8,
        height: 14,
      ),
      AbyssPalette.glow,
      0.55 * light,
    );
    _batch
      ..add(
        AbyssSprites.glowSrc,
        cx,
        rect.top + 3,
        24,
        abyssArgb(AbyssPalette.glow, (0.6 + 0.2 * breathe) * light),
      )
      ..add(
        AbyssSprites.coreSrc,
        cx,
        rect.top + 3,
        5,
        abyssArgb(AbyssPalette.glowPale, light),
      )
      ..flush(canvas);
  }

  static ui.Picture _barBody(Size s) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Rect rect = Offset.zero & s;
    c.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          const <Color>[Color(0xE00A2130), Color(0xF5030B14)],
        ),
    );
    c.drawRect(
      Rect.fromLTWH(0, 0, s.width, 18),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 18),
          const <Color>[Color(0x1F5CF6E6), Color(0x005CF6E6)],
        ),
    );
    c.drawLine(
      const Offset(0, 0.5),
      Offset(s.width, 0.5),
      Paint()
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(s.width, 0),
          const <Color>[
            Color(0x335CF6E6),
            Color(0x995CF6E6),
            Color(0x335CF6E6),
          ],
          const <double>[0, 0.5, 1],
        ),
    );
    return rec.endRecording();
  }

  // ---- The Log button ---------------------------------------------------

  // A living lantern: a luminous teal orb ringed by a slowly turning chain of
  // lights, which draws in and flares when pressed. The glyph is the
  // caller's, in AbyssPalette.onAccent.
  static void logButton(
    Canvas canvas,
    Offset center,
    double diameter, {
    double press = 0,
    double t = 0,
    double light = 1,
  }) {
    final double r = diameter / 2;
    final double p = clamp01(press);
    final double beat = bellBeat(t / 3.2);
    glowOval(
      canvas,
      Rect.fromCircle(center: center, radius: r * (2.5 + 0.3 * beat)),
      AbyssPalette.glow,
      (0.42 + 0.15 * beat + 0.3 * p) * light,
    );
    _pictures.draw(
      canvas,
      (#log, diameter),
      () => _logBody(diameter),
      center - Offset(r, r),
    );
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: r)),
    );
    glowOval(
      canvas,
      Rect.fromCircle(
        center: center + Offset(0, r * 0.15),
        radius: r * (1.15 - 0.15 * p),
      ),
      AbyssPalette.glowPale,
      (0.5 + 0.2 * beat + 0.5 * p) * light,
    );
    canvas.restore();
    // The chain of lights.
    const int n = 14;
    final double ring = r + 7 - 4 * p;
    for (int i = 0; i < n; i++) {
      final double a = i / n * math.pi * 2 + t * 0.45;
      final double wave = 0.5 + 0.5 * math.sin(i / n * math.pi * 4 - t * 2.2);
      final double big = i.isEven ? 1 : 0.6;
      final Offset at = center + Offset(math.cos(a), math.sin(a)) * ring;
      _batch
        ..add(
          AbyssSprites.glowSrc,
          at.dx,
          at.dy,
          11 * big + 6 * p,
          abyssArgb(AbyssPalette.glow, (0.35 + 0.4 * wave + 0.3 * p) * light),
        )
        ..add(
          AbyssSprites.coreSrc,
          at.dx,
          at.dy,
          2.6 * big + 1.2 * wave,
          abyssArgb(AbyssPalette.glowPale, (0.5 + 0.5 * wave) * light),
        );
    }
    _batch.flush(canvas);
  }

  static ui.Picture _logBody(double d) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final double r = d / 2;
    final Offset o = Offset(r, r);
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          o + Offset(0, r * 0.2),
          r,
          const <Color>[
            Color(0xFFB8FFF8),
            Color(0xFF3FE3D6),
            Color(0xFF13A0A3),
          ],
          const <double>[0, 0.55, 1],
        ),
    );
    _specular(c, o, r, 0.6);
    c.drawCircle(
      o,
      r - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xE6C4FFF7),
    );
    return rec.endRecording();
  }

  // ---- Sheets -----------------------------------------------------------

  // A sheet risen from below: deep glass with a lit waterline along its top
  // edge, faint caustics just under it, and a grabber like a glowing
  // capsule.
  static const int _sheetStrips = 7;

  static void sheet(
    Canvas canvas,
    Rect rect, {
    double radius = 32,
    double t = 0,
    double light = 1,
  }) {
    final RRect shape = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(radius),
      topRight: Radius.circular(radius),
    );
    AbyssSprites.drawRim(
      canvas,
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left, rect.top, rect.width, radius * 2 + 10),
        Radius.circular(radius),
      ),
      AbyssPalette.glow,
      0.28 * light,
      _p,
    );
    _pictures.draw(
      canvas,
      (#sheet, rect.size, radius),
      () => _sheetBody(rect.size, radius),
      rect.topLeft,
    );
    // Caustics play under the top edge.
    final ui.Image tile = AbyssSprites.caustics;
    canvas.save();
    canvas.clipRRect(shape);
    _sprite.colorFilter = const ColorFilter.mode(
      Color(0xFF7FF7EC),
      BlendMode.modulate,
    );
    for (int layer = 0; layer < 2; layer++) {
      final double s = layer == 0 ? 0.7 : 1.0;
      final double w = AbyssSprites.causticTile * s;
      final double off = ((t * (layer == 0 ? 6 : -4)) % w + w) % w;
      for (double x = rect.left - off; x < rect.right; x += w) {
        for (int band = 0; band < _sheetStrips; band++) {
          // Strips fading to nothing downward.
          const double sh = 12;
          _sprite.color = Color.fromRGBO(
            255,
            255,
            255,
            0.11 * (1 - (band + 0.5) / _sheetStrips) * light,
          );
          canvas.drawImageRect(
            tile,
            Rect.fromLTWH(0, band * sh / s, AbyssSprites.causticTile, sh / s),
            Rect.fromLTWH(x, rect.top + band * sh, w, sh),
            _sprite,
          );
        }
      }
    }
    _sprite
      ..colorFilter = null
      ..color = const Color(0xFFFFFFFF);
    canvas.restore();
    // The waterline, brightest at the middle, a shimmer moving along it.
    final double sx =
        rect.left + rect.width * (0.5 + 0.42 * math.sin(t * 0.35));
    glowOval(
      canvas,
      Rect.fromCenter(center: Offset(sx, rect.top + 1), width: 180, height: 12),
      AbyssPalette.glowPale,
      0.4 * light,
    );
    // The grabber.
    final Offset g = Offset(rect.center.dx, rect.top + 10);
    final double breathe = 0.5 + 0.5 * math.sin(t * 1.4);
    glowOval(
      canvas,
      Rect.fromCenter(center: g, width: 70, height: 22),
      AbyssPalette.glow,
      (0.35 + 0.15 * breathe) * light,
    );
    _p.color = AbyssPalette.glowPale.withValues(alpha: 0.85 * light);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: g, width: 38, height: 4.5),
        const Radius.circular(3),
      ),
      _p,
    );
  }

  // ---- Pieces for the skin engine ----------------------------------------
  //
  // In the app a component draws its own body; these add Abyss's light to
  // it, or draw a Material button's whole body.

  // A filled button's body: luminous teal, lit from within and brighter low
  // down, its label in the palette's onAccent.
  static void luminousBody(
    Canvas canvas,
    RRect shape, {
    double press = 0,
    bool disabled = false,
  }) {
    final Rect rect = shape.outerRect;
    _pictures.draw(
      canvas,
      (#lum, rect.size, shape.tlRadiusX, disabled),
      () => _luminous(rect.size, shape.tlRadiusX, disabled),
      rect.topLeft,
    );
    if (disabled) return;
    canvas.save();
    canvas.clipRRect(shape);
    glowOval(
      canvas,
      Rect.fromCenter(
        center: Offset(rect.center.dx, rect.bottom),
        width: rect.width * (0.9 - 0.15 * press),
        height: rect.height * (1.3 - 0.2 * press),
      ),
      AbyssPalette.glowPale,
      0.35 + 0.5 * press,
    );
    canvas.restore();
  }

  static ui.Picture _luminous(Size s, double r, bool disabled) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Rect rect = Offset.zero & s;
    final RRect shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
    if (disabled) {
      c.drawRRect(shape, Paint()..color = AbyssPalette.disabledBody);
      c.drawRRect(
        shape.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x40557079),
      );
      return rec.endRecording();
    }
    c.drawRRect(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          const <Color>[Color(0xFF3FE0D3), Color(0xFF6FF5E8)],
        ),
    );
    c.save();
    c.clipRRect(shape);
    // The wet gleam along the top.
    c.drawRRect(
      shape.deflate(1.2).shift(const Offset(0, 1)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          Offset(0, s.height * 0.55),
          const <Color>[Color(0xB3FFFFFF), Color(0x00FFFFFF)],
        ),
    );
    c.restore();
    return rec.endRecording();
  }

  // Light inside a filled button the app has drawn: the wet gleam along its
  // top and a pool low down that brightens when pressed.
  static void innerLight(Canvas canvas, RRect shape, {double press = 0}) {
    final Rect rect = shape.outerRect;
    canvas.save();
    canvas.clipRRect(shape);
    glowOval(
      canvas,
      Rect.fromCenter(
        center: Offset(rect.center.dx, rect.bottom),
        width: rect.width * 0.8,
        height: rect.height * 0.9,
      ),
      AbyssPalette.glowPale,
      0.3 + 0.5 * press,
    );
    canvas.restore();
    _pictures.draw(
      canvas,
      (#lumGleam, rect.size, shape.tlRadiusX),
      () => _lumGleam(rect.size, shape.tlRadiusX),
      rect.topLeft,
    );
  }

  static ui.Picture _lumGleam(Size s, double r) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Rect rect = Offset.zero & s;
    final RRect shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
    c.clipRRect(shape);
    c.drawRRect(
      shape.deflate(1.2).shift(const Offset(0, 1)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          Offset(0, s.height * 0.55),
          const <Color>[Color(0xB3FFFFFF), Color(0x00FFFFFF)],
        ),
    );
    return rec.endRecording();
  }

  // An outlined button's body: dark glass.
  static void glassBody(Canvas canvas, RRect shape, {bool disabled = false}) {
    final Rect rect = shape.outerRect;
    _pictures.draw(
      canvas,
      (#outlined, rect.size, shape.tlRadiusX, disabled),
      () => _outlinedBody(rect.size, shape.tlRadiusX, disabled),
      rect.topLeft,
    );
  }

  // A lit edge round [shape].
  static void glowEdge(
    Canvas canvas,
    RRect shape,
    double alpha, {
    Color color = AbyssPalette.glow,
  }) {
    _stroke
      ..strokeWidth = 1.3
      ..color = color.withValues(alpha: clamp01(alpha));
    canvas.drawRRect(shape.deflate(0.65), _stroke);
  }

  // A card's beat: the light running down its rim, and the gleam on top.
  static void rimRun(
    Canvas canvas,
    RRect shape,
    double t,
    int seed, {
    double press = 0,
  }) {
    const double beatS = 5.6;
    final double phase = t / beatS + abyssHash(seed, 71);
    final double beat = bellBeat(phase);
    final double since = (phase - phase.floorToDouble()) * beatS;
    final Rect rect = shape.outerRect;
    final double run = easeOutCubic(since / 1.8);
    final double y = rect.top - 40 + (rect.height + 80) * run;
    final double a = clamp01(0.2 + 0.45 * beat + 0.4 * press);
    _stroke
      ..strokeWidth = 1.3
      ..shader = ui.Gradient.linear(
        Offset(0, y - rect.height * 0.55),
        Offset(0, y + rect.height * 0.25),
        <Color>[
          AbyssPalette.glow.withValues(alpha: a * 0.35),
          AbyssPalette.glowPale.withValues(alpha: a),
          AbyssPalette.glow.withValues(alpha: a * 0.2),
        ],
        const <double>[0, 0.7, 1],
      );
    canvas.drawRRect(shape.deflate(0.65), _stroke);
    _stroke.shader = null;
    final double r = shape.tlRadiusX;
    _pictures.draw(
      canvas,
      (#gleam, rect.width.round(), r),
      () => _gleam(rect.width, r),
      rect.topLeft,
    );
  }

  static ui.Picture _gleam(double w, double r) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    Canvas(rec).drawLine(
      Offset(r * 0.8, 1.2),
      Offset(w - r * 0.8, 1.2),
      Paint()
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset(r * 0.8, 0),
          Offset(w - r * 0.8, 0),
          const <Color>[
            Color(0x00DFFFFB),
            Color(0x80DFFFFB),
            Color(0x00DFFFFB),
          ],
          const <double>[0, 0.5, 1],
        ),
    );
    return rec.endRecording();
  }

  // A sheet's top edge: the lit waterline and a shimmer moving along it.
  static void sheetEdge(Canvas canvas, Rect rect, double radius, double t) {
    _pictures.draw(
      canvas,
      (#sheetEdge, rect.width.round(), radius),
      () => _sheetLine(rect.width, radius),
      rect.topLeft,
    );
    final double sx =
        rect.left + rect.width * (0.5 + 0.42 * math.sin(t * 0.35));
    glowOval(
      canvas,
      Rect.fromCenter(center: Offset(sx, rect.top + 1), width: 180, height: 12),
      AbyssPalette.glowPale,
      0.4,
    );
  }

  static ui.Picture _sheetLine(double w, double radius) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Path top = Path()
      ..moveTo(0, radius)
      ..arcToPoint(Offset(radius, 0), radius: Radius.circular(radius))
      ..lineTo(w - radius, 0)
      ..arcToPoint(Offset(w, radius), radius: Radius.circular(radius));
    Canvas(rec).drawPath(
      top.shift(const Offset(0, 0.7)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, 0),
          const <Color>[
            Color(0x405CF6E6),
            Color(0xCC9FFFF4),
            Color(0x405CF6E6),
          ],
          const <double>[0, 0.5, 1],
        ),
    );
    return rec.endRecording();
  }

  // Over a round button the app has drawn: the light low inside it, the
  // glass's highlight and a lit rim.
  static void photophore(Canvas canvas, Rect rect, {double press = 0}) {
    final Offset c = rect.center;
    final double r = rect.shortestSide / 2;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Rect.fromCircle(center: c, radius: r),
        Radius.circular(r),
      ),
    );
    glowOval(
      canvas,
      Rect.fromCenter(
        center: c + Offset(0, r * 0.62),
        width: r * (1.8 - 0.3 * press),
        height: r * (1.1 - 0.2 * press),
      ),
      AbyssPalette.glow,
      0.38 + 0.5 * press,
    );
    glowOval(
      canvas,
      Rect.fromCenter(
        center: c + Offset(-r * 0.3, -r * 0.5),
        width: r,
        height: r * 0.5,
      ),
      AbyssPalette.glowPale,
      0.16,
    );
    canvas.restore();
    _stroke
      ..strokeWidth = 1.1
      ..color = AbyssPalette.glowPale.withValues(alpha: 0.28 + 0.5 * press);
    canvas.drawCircle(c, r - 0.55, _stroke);
  }

  // The Log button's turning chain of lights and its inner glow, over the
  // app's own button.
  static void logChain(
    Canvas canvas,
    Offset center,
    double diameter, {
    double t = 0,
    double press = 0,
  }) {
    final double r = diameter / 2;
    final double beat = bellBeat(t / 3.2);
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Rect.fromCircle(center: center, radius: r),
        Radius.circular(r),
      ),
    );
    glowOval(
      canvas,
      Rect.fromCircle(center: center + Offset(0, r * 0.35), radius: r * 0.9),
      AbyssPalette.glowPale,
      0.25 + 0.15 * beat + 0.45 * press,
    );
    canvas.restore();
    _stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xE6C4FFF7);
    canvas.drawCircle(center, r - 0.6, _stroke);
    const int n = 14;
    final double ring = r + 7 - 4 * press;
    for (int i = 0; i < n; i++) {
      final double a = i / n * math.pi * 2 + t * 0.45;
      final double wave = 0.5 + 0.5 * math.sin(i / n * math.pi * 4 - t * 2.2);
      final double big = i.isEven ? 1 : 0.6;
      final Offset at = center + Offset(math.cos(a), math.sin(a)) * ring;
      _batch
        ..add(
          AbyssSprites.glowSrc,
          at.dx,
          at.dy,
          11 * big + 6 * press,
          abyssArgb(AbyssPalette.glow, 0.35 + 0.4 * wave + 0.3 * press),
        )
        ..add(
          AbyssSprites.coreSrc,
          at.dx,
          at.dy,
          2.6 * big + 1.2 * wave,
          abyssArgb(AbyssPalette.glowPale, 0.5 + 0.5 * wave),
        );
    }
    _batch.flush(canvas);
  }

  // The place bar's top edge: a lit waterline with a shimmer running along.
  static void waterline(Canvas canvas, Rect rect, double t) {
    _pictures.draw(
      canvas,
      (#waterline, rect.width.round()),
      () => _waterlinePicture(rect.width),
      rect.topLeft,
    );
    final double run = (t * 0.045) % 1.3;
    glowOval(
      canvas,
      Rect.fromCenter(
        center: Offset(rect.left + rect.width * (run - 0.15), rect.top + 0.5),
        width: 280,
        height: 8,
      ),
      AbyssPalette.glowPale,
      0.3 * math.sin(math.pi * run / 1.3),
    );
  }

  static ui.Picture _waterlinePicture(double w) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    c.drawRect(
      Rect.fromLTWH(0, 0, w, 18),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 18),
          const <Color>[Color(0x245CF6E6), Color(0x005CF6E6)],
        ),
    );
    c.drawLine(
      const Offset(0, 0.5),
      Offset(w, 0.5),
      Paint()
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, 0),
          const <Color>[
            Color(0x405CF6E6),
            Color(0xB35CF6E6),
            Color(0x405CF6E6),
          ],
          const <double>[0, 0.5, 1],
        ),
    );
    return rec.endRecording();
  }

  static ui.Picture _sheetBody(Size s, double radius) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Rect rect = Offset.zero & s;
    final RRect shape = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(radius),
      topRight: Radius.circular(radius),
    );
    c.drawRRect(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          Offset(0, math.min(s.height, 420)),
          const <Color>[Color(0xFF0C2434), Color(0xFF040E18)],
        ),
    );
    final Path top = Path()
      ..moveTo(0, radius)
      ..arcToPoint(Offset(radius, 0), radius: Radius.circular(radius))
      ..lineTo(s.width - radius, 0)
      ..arcToPoint(Offset(s.width, radius), radius: Radius.circular(radius));
    c.drawPath(
      top.shift(const Offset(0, 0.7)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(s.width, 0),
          const <Color>[
            Color(0x405CF6E6),
            Color(0xCC9FFFF4),
            Color(0x405CF6E6),
          ],
          const <double>[0, 0.5, 1],
        ),
    );
    return rec.endRecording();
  }
}

// A small cache of recorded Pictures keyed by what shapes them. Oldest out
// past 48.
class _Pictures {
  final LinkedHashMap<Object, ui.Picture> _map =
      LinkedHashMap<Object, ui.Picture>();

  void draw(Canvas canvas, Object key, ui.Picture Function() make, Offset at) {
    ui.Picture? pic = _map.remove(key);
    pic ??= make();
    _map[key] = pic;
    if (_map.length > 48) {
      _map.remove(_map.keys.first)!.dispose();
    }
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.drawPicture(pic);
    canvas.restore();
  }
}
