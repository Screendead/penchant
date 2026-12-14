import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'frost.dart';
import 'ice_kit.dart';
import 'ice_still.dart';

// What a slab of ice dresses: a card, the kinds of button, the place bar and a
// sheet. Each is the same ice, cut differently.
enum IceSlabStyle {
  // Clear ice over the ground: cards.
  card,
  // Glacier ice, deep and blue: the one filled button.
  filled,
  // A rim of clear ice round almost nothing: outlined buttons.
  outlined,
  // No slab at rest; a patch of frost under the finger: text buttons.
  quiet,
  // A small round bead: icon buttons.
  bead,
  // A thick round coin with a faceted rim: the round CircleButton.
  coin,
  // The floating place bar.
  bar,
  // A sheet's panel, rounded at the top only.
  sheet,
}

// One control's ice. Geometry (frost, grain, bubbles) is built once for the
// rect and seed; the resting chrome is kept per brightness and state as
// images (IceStill), a picture while pressed.
class IceSlab {
  IceSlab(this.rrect, {required this.style, required this.seed, double? band})
    : _bandWidth = band ?? bandFor(rrect, style),
      _ferns = FrostGeometry.band(
        rrect,
        seed: seed,
        band: band ?? bandFor(rrect, style),
        width: style == IceSlabStyle.card || style == IceSlabStyle.sheet
            ? 1.2
            : 1.0,
        corners: style == IceSlabStyle.sheet ? 0x3 : 0xF,
        // No stray twigs along the sides: frost gathers at the corners.
        density: style == IceSlabStyle.sheet ? 0.6 : 0,
      ),
      _band = Path()
        ..fillType = PathFillType.evenOdd
        ..addRRect(rrect)
        ..addRRect(rrect.deflate(band ?? bandFor(rrect, style))),
      _grain = FrostGrain(
        rrect.outerRect.deflate(1),
        seed: seed,
        density: style == IceSlabStyle.filled ? 0.5 : 1.6,
      ),
      _bubbles = _makeBubbles(rrect, seed, style);

  final RRect rrect;
  final IceSlabStyle style;
  final int seed;
  final FrostGeometry _ferns;
  // Where frost may lie: a band inside the edge, clear of the content.
  final Path _band;
  final FrostGrain _grain;
  final Float32List _bubbles;
  final double _bandWidth;
  final Map<int, IceStill> _cache = <int, IceStill>{};

  // Dress alone on a card, a sheet or the bar lies in the band inside the
  // edge and in the corners, where frost fans out (FrostGeometry.band):
  // the middle holds no paint.
  Rect? get _dressHollow {
    if (style != IceSlabStyle.card &&
        style != IceSlabStyle.sheet &&
        style != IceSlabStyle.bar) {
      return null;
    }
    final Rect b = rrect.outerRect;
    final double corner = <double>[
      _bandWidth * 3,
      rrect.tlRadiusY,
      rrect.trRadiusY,
      rrect.blRadiusY,
      rrect.brRadiusY,
    ].reduce(math.max);
    // A twig's last barb and its shade reach 5 pt past where it may grow.
    return Rect.fromLTRB(
      b.left + _bandWidth + 6,
      b.top + corner + 6,
      b.right - _bandWidth - 6,
      b.bottom - corner - 6,
    );
  }

  // How far in from the edge frost may grow: inside the padding a control
  // keeps round its content.
  static double bandFor(RRect r, IceSlabStyle s) {
    final double m = math.min(r.width, r.height);
    return switch (s) {
      IceSlabStyle.card || IceSlabStyle.sheet => math.min(10, m * 0.16),
      IceSlabStyle.bar => math.min(9, m * 0.2),
      IceSlabStyle.coin || IceSlabStyle.bead => m * 0.18,
      _ => math.min(8, m * 0.18),
    };
  }

  static Float32List _makeBubbles(RRect r, int seed, IceSlabStyle s) {
    if (s != IceSlabStyle.filled &&
        s != IceSlabStyle.coin &&
        s != IceSlabStyle.card) {
      return Float32List(0);
    }
    final IceRng g = IceRng(seed ^ 0xB0B);
    final int n = s == IceSlabStyle.card ? 4 : 6;
    final Float32List out = Float32List(n * 3);
    final Rect b = r.outerRect;
    for (int i = 0; i < n; i++) {
      double x, y;
      if (s == IceSlabStyle.coin) {
        // On the faceted rim, clear of the glyph.
        final double a = g.range(0, math.pi * 2);
        final double d = b.shortestSide / 2 * g.range(0.74, 0.86);
        x = b.center.dx + math.cos(a) * d;
        y = b.center.dy + math.sin(a) * d;
      } else {
        // Trapped air in strings near the ends, clear of the label.
        final bool left = i.isEven;
        final double band = math.min(b.width * 0.2, 44);
        x = left
            ? b.left + r.tlRadiusX * 0.5 + g.next() * band
            : b.right - r.trRadiusX * 0.5 - g.next() * band;
        y = b.top + b.height * g.range(0.3, 0.75);
      }
      out[i * 3] = x;
      out[i * 3 + 1] = y;
      out[i * 3 + 2] = g.range(0.6, s == IceSlabStyle.card ? 1.2 : 1.5);
    }
    return out;
  }

  // The resting chrome. [frost] is the corner frost's growth (0..1): it grows
  // in once when a screen appears, and back after a press shatters it.
  void paint(
    Canvas canvas,
    IceTones tones, {
    bool pressed = false,
    bool disabled = false,
    double frost = 1,
  }) => _paintCached(canvas, tones, pressed, disabled, frost, false);

  // Only what goes over a component that draws its own body: the edges, the
  // caustic and the frost in its band. Nothing over the content but light.
  void paintDress(
    Canvas canvas,
    IceTones tones, {
    bool pressed = false,
    bool disabled = false,
    double frost = 1,
  }) => _paintCached(canvas, tones, pressed, disabled, frost, true);

  void _paintCached(
    Canvas canvas,
    IceTones tones,
    bool pressed,
    bool disabled,
    double frost,
    bool dress,
  ) {
    if (frost >= 1) {
      final int key =
          (tones.dark ? 1 : 0) |
          (pressed ? 2 : 0) |
          (disabled ? 4 : 0) |
          (dress ? 8 : 0);
      // The shadow and the night glow reach past the slab; dress does not.
      final IceStill still = _cache[key] ??= IceStill(
        rrect.outerRect.inflate(dress ? 2 : 12),
        hollow: dress ? _dressHollow : null,
        images: !pressed,
      );
      still.paint(
        canvas,
        (Canvas c) => _paint(c, tones, pressed, disabled, 1, dress),
      );
      return;
    }
    _paint(canvas, tones, pressed, disabled, frost, dress);
  }

  void dispose() {
    for (final IceStill s in _cache.values) {
      s.dispose();
    }
    _cache.clear();
  }

  void _paint(
    Canvas canvas,
    IceTones t,
    bool pressed,
    bool disabled,
    double frost, [
    bool dress = false,
  ]) {
    final RRect r = rrect;
    final Rect b = r.outerRect;
    final bool quiet = style == IceSlabStyle.quiet;
    if (quiet && !pressed) return;
    final Paint p = Paint()..isAntiAlias = true;

    // Shadow: stacked, widening rims, no blur.
    if (!dress && !quiet && style != IceSlabStyle.outlined) {
      final double lift = style == IceSlabStyle.bar
          ? 6
          : (style == IceSlabStyle.card || style == IceSlabStyle.sheet)
          ? 4
          : 3;
      for (int i = 3; i >= 1; i--) {
        p.color = iceAlpha(t.shadow, 0.42 / i);
        canvas.drawRRect(
          r
              .shift(Offset(0, lift * i / 3 + (pressed ? -1 : 0)))
              .inflate(i * 1.3),
          p,
        );
      }
      if (t.dark && style == IceSlabStyle.filled && !disabled) {
        for (int i = 4; i >= 1; i--) {
          p.color = iceAlpha(t.glow, 0.05 * (pressed ? 1.6 : 1));
          canvas.drawRRect(r.inflate(i * 2.5), p);
        }
      }
    }

    canvas.save();
    canvas.clipRRect(r);
    // A paint's colour scales its shader's alpha: opaque for the shaders.
    p.color = const Color(0xFF000000);

    final bool deep = style == IceSlabStyle.filled;
    if (!dress) _body(canvas, p, t, b, deep, quiet, pressed, disabled);

    // Frost: grain in the band inside the edge, ferns along it.
    canvas.save();
    if (!disabled || dress) canvas.clipPath(_band);
    final double grain = disabled
        ? 1
        : deep
        ? 0.35
        : quiet
        ? 0.9
        : (t.dark ? 0.5 : 0.65);
    _grain.paint(
      canvas,
      deep ? iceAlpha(t.glint, 0.6) : t.speck,
      opacity: grain * math.min(1, frost * 1.4),
    );
    canvas.restore();
    if (!quiet) {
      final double g = iceEaseOut(frost);
      _ferns.paint(
        canvas,
        g,
        core: deep
            ? iceAlpha(t.glint, 0.75)
            : disabled
            ? iceAlpha(t.frost, 1)
            : t.frost,
        shade: deep ? iceAlpha(t.deepBottom, 0.6) : t.frostShade,
        shadeWidth: t.dark ? 3 : 2,
      );
    }

    if (style == IceSlabStyle.coin) _coinFacets(canvas, t, pressed);

    // Pressed: the face sinks, a shadow under the top edge.
    if (pressed && !quiet && !dress) {
      p.color = const Color(0xFF000000);
      p.shader = Gradient.linear(
        b.topCenter,
        Offset(b.center.dx, b.top + math.min(14, b.height * 0.4)),
        <Color>[iceAlpha(t.shadow, t.dark ? 0.9 : 1.4), iceAlpha(t.shadow, 0)],
      );
      canvas.drawRect(b, p);
      p.shader = null;
    }
    canvas.restore();

    if (quiet) return;
    _edges(canvas, t, pressed, disabled);
  }

  void _body(
    Canvas canvas,
    Paint p,
    IceTones t,
    Rect b,
    bool deep,
    bool quiet,
    bool pressed,
    bool disabled,
  ) {
    // Body.
    final (Color top, Color bottom) = disabled
        ? (t.milk, t.milk)
        : deep
        ? (t.deepTop, t.deepBottom)
        : quiet
        ? (t.dark
              ? (iceAlpha(t.frost, 0.14), iceAlpha(t.frost, 0.08))
              : (const Color(0x80C9E2F0), const Color(0x40C9E2F0)))
        : style == IceSlabStyle.outlined
        ? (iceAlpha(t.slabTop, 0.5), iceAlpha(t.slabBottom, 0.3))
        : style == IceSlabStyle.sheet || style == IceSlabStyle.bar
        // Over moving content: ice backed by the surface, so what passes
        // under never shows through the words.
        ? (
            Color.alphaBlend(
              t.slabTop,
              iceAlpha(
                t.palette.surface,
                style == IceSlabStyle.sheet ? 1 : 0.94,
              ),
            ),
            Color.alphaBlend(
              t.slabBottom,
              iceAlpha(
                t.palette.surface,
                style == IceSlabStyle.sheet ? 1 : 0.94,
              ),
            ),
          )
        : (t.slabTop, t.slabBottom);
    p.shader = Gradient.linear(
      b.topCenter,
      b.bottomCenter,
      pressed && !disabled
          ? <Color>[
              Color.lerp(top, bottom, 0.6)!,
              Color.lerp(bottom, t.dark ? t.glow : t.deepBottom, 0.12)!,
            ]
          : <Color>[top, bottom],
    );
    canvas.drawRect(b, p);
    p.shader = null;

    if (!disabled && !quiet) {
      // A facet: the top face of the slab catches the light, cut straight.
      final double h = b.height;
      final Path facet = Path()
        ..moveTo(b.left, b.top)
        ..lineTo(b.right, b.top)
        ..lineTo(b.right, b.top + math.min(h * (deep ? 0.34 : 0.22), 16))
        ..lineTo(b.left, b.top + math.min(h * (deep ? 0.5 : 0.42), 30))
        ..close();
      p.shader = Gradient.linear(
        b.topLeft,
        Offset(b.left + b.width * 0.7, b.bottom),
        <Color>[
          iceAlpha(t.glint, pressed ? 0.06 : (deep ? 0.28 : 0.22)),
          iceAlpha(t.glint, 0.02),
        ],
      );
      canvas.drawPath(facet, p);
      p.shader = null;

      // A second, fainter facet low on the slab.
      if (b.height > 30) {
        final double lw = math.min(b.width * 0.45, 90);
        final Path low = Path()
          ..moveTo(b.right - lw, b.bottom)
          ..lineTo(b.right, b.bottom - math.min(h * 0.46, 34))
          ..lineTo(b.right, b.bottom)
          ..close();
        p.color = iceAlpha(t.glint, deep ? 0.1 : 0.08);
        canvas.drawPath(low, p);
      }
    }

    // Trapped air.
    if (!disabled && _bubbles.isNotEmpty) {
      final Paint bp = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7;
      for (int i = 0; i < _bubbles.length; i += 3) {
        final Offset c = Offset(_bubbles[i], _bubbles[i + 1]);
        final double rad = _bubbles[i + 2];
        bp.color = iceAlpha(t.glint, deep ? 0.55 : 0.45);
        canvas.drawCircle(c, rad, bp);
        p.color = iceAlpha(t.glint, deep ? 0.8 : 0.6);
        canvas.drawCircle(c + Offset(-rad * 0.35, -rad * 0.35), rad * 0.3, p);
      }
    }
  }

  void _edges(Canvas canvas, IceTones t, bool pressed, bool disabled) {
    final RRect r = rrect;
    final Rect b = r.outerRect;
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    final bool outlined = style == IceSlabStyle.outlined;

    // Outer edge: the slab's cut face, darker below.
    s
      ..strokeWidth = outlined ? 1.4 : 1
      ..shader = Gradient.linear(b.topCenter, b.bottomCenter, <Color>[
        iceAlpha(t.edgeShade, outlined ? 1.1 : 0.7),
        iceAlpha(t.edgeShade, outlined ? 1.6 : 1.2),
      ]);
    canvas.drawRRect(r.inflate(0.5), s);

    if (disabled) {
      s
        ..shader = null
        ..strokeWidth = 1
        ..color = iceAlpha(t.frost, 0.9);
      canvas.drawRRect(r.deflate(1), s);
      return;
    }

    // Refracted highlight: bright along the top inside edge, fading down.
    s
      ..strokeWidth = outlined ? 1.6 : 1.3
      ..shader = Gradient.linear(
        b.topCenter,
        Offset(b.center.dx, b.top + b.height * 0.6),
        <Color>[
          iceAlpha(t.edgeLight, pressed ? 0.35 : 0.95),
          iceAlpha(t.edgeLight, 0),
        ],
      );
    canvas.drawRRect(r.deflate(1.2), s);

    // Caustic: light bent through the slab gathers on the lower inside edge.
    final double inset = 2.4;
    final RRect cr = r.deflate(inset);
    final Path bottom = Path()
      ..moveTo(cr.left, cr.bottom - cr.blRadiusY)
      ..arcToPoint(
        Offset(cr.left + cr.blRadiusX, cr.bottom),
        radius: Radius.elliptical(cr.blRadiusX, cr.blRadiusY),
        clockwise: false,
      )
      ..lineTo(cr.right - cr.brRadiusX, cr.bottom)
      ..arcToPoint(
        Offset(cr.right, cr.bottom - cr.brRadiusY),
        radius: Radius.elliptical(cr.brRadiusX, cr.brRadiusY),
        clockwise: false,
      );
    s
      ..strokeWidth = pressed ? 1.8 : 1.2
      ..shader = Gradient.linear(
        b.centerLeft,
        b.centerRight,
        <Color>[
          iceAlpha(t.caustic, 0),
          iceAlpha(t.caustic, pressed ? 1 : 0.85),
          iceAlpha(t.caustic, pressed ? 0.7 : 0.5),
          iceAlpha(t.caustic, 0),
        ],
        <double>[0, 0.35, 0.75, 1],
      );
    canvas.drawPath(bottom, s);

    if (style == IceSlabStyle.coin || style == IceSlabStyle.bead) return;
    // A chip of light where the facet meets the edge.
    final Paint g = Paint()..color = iceAlpha(t.glint, pressed ? 0.4 : 0.95);
    final Offset chip = Offset(
      b.left + math.min(b.width * 0.18, r.tlRadiusX + 10),
      b.top + 1.3,
    );
    canvas.drawOval(Rect.fromCenter(center: chip, width: 10, height: 1.6), g);
  }

  void _coinFacets(Canvas canvas, IceTones t, bool pressed) {
    final Rect b = rrect.outerRect;
    final Offset c = b.center;
    final double rad = b.shortestSide / 2;
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    // Twelve cuts round the rim, lit from the top left.
    for (int i = 0; i < 12; i++) {
      final double a = i * math.pi / 6;
      final double lit = 0.5 + 0.5 * math.cos(a + math.pi * 3 / 4);
      s.color = iceAlpha(t.glint, 0.15 + 0.55 * lit);
      final Offset d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + d * rad * 0.68, c + d * rad * 0.97, s);
    }
    s
      ..color = iceAlpha(t.glint, pressed ? 0.25 : 0.5)
      ..strokeWidth = 0.9;
    final Path ring = Path();
    for (int i = 0; i <= 12; i++) {
      final double a = i * math.pi / 6;
      final Offset q = c + Offset(math.cos(a), math.sin(a)) * rad * 0.68;
      if (i == 0) {
        ring.moveTo(q.dx, q.dy);
      } else {
        ring.lineTo(q.dx, q.dy);
      }
    }
    canvas.drawPath(ring, s);
  }
}

// A band of light crossing a surface at [phase] 0..1 (iceShimmerPhase says
// when). The gradient is built once per brightness and moved by the canvas,
// so a sweep allocates nothing per frame.
void paintIceShimmer(
  Canvas canvas,
  RRect rrect,
  IceTones tones,
  double phase, {
  double strength = 1,
}) {
  final Rect b = rrect.outerRect;
  final Paint p = _shimmerPaint(tones);
  final double band = math.max(28, b.height * 0.9);
  final double travel = b.width + b.height + band * 2;
  final double x = b.left - b.height - band + travel * iceEaseInOut(phase);
  // Fade the band in and out at the ends of its sweep.
  final double env = math.sin(phase * math.pi);
  canvas.save();
  canvas.clipRRect(rrect);
  canvas.translate(x, b.top);
  canvas.skew(-0.7, 0);
  canvas.scale(band, b.height);
  p.color = Color.fromRGBO(255, 255, 255, iceClamp01(env * strength));
  canvas.drawRect(const Rect.fromLTWH(0, 0, 1, 1), p);
  canvas.restore();
}

final Map<bool, Paint> _shimmerPaints = <bool, Paint>{};

Paint _shimmerPaint(IceTones t) => _shimmerPaints[t.dark] ??= Paint()
  ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver
  ..shader = Gradient.linear(
    Offset.zero,
    const Offset(1, 0),
    <Color>[
      iceAlpha(t.glint, 0),
      iceAlpha(t.glint, t.dark ? 0.16 : 0.5),
      iceAlpha(t.glint, t.dark ? 0.32 : 0.85),
      iceAlpha(t.glint, t.dark ? 0.16 : 0.5),
      iceAlpha(t.glint, 0),
    ],
    <double>[0, 0.35, 0.5, 0.65, 1],
  );
