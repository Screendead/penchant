import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:tracker/design/skin_art/neon/neon_palette.dart';
import 'package:tracker/design/skin_art/neon/neon_press.dart';
import 'package:tracker/design/skin_art/neon/neon_tube.dart';

// The chrome of every control, drawn as neon tubes over flat dark glass.
// Each painter takes the control's rect and its power (neon_tube.dart): 1 at
// rest, the press curve while pressed (neon_press.dart), the ignition curve
// during the theme-switched occasion (neon_occasions.dart), 0 disabled.

enum NeonButtonKind { filled, outlined, text, icon, circle }

/// The shapes, glows and pictures the chrome reuses. One per app; clear it
/// when the device pixel ratio changes or the theme leaves.
class NeonChrome {
  NeonChrome({double pixelRatio = 2})
    : glows = NeonGlowCache(pixelRatio: pixelRatio);

  final NeonGlowCache glows;
  final LinkedHashMap<Object, NeonShape> _shapes =
      LinkedHashMap<Object, NeonShape>();
  final LinkedHashMap<Object, ui.Picture> _pictures =
      LinkedHashMap<Object, ui.Picture>();

  NeonShape shape(Object key, NeonShape Function() build) {
    final NeonShape? hit = _shapes.remove(key);
    final NeonShape s = hit ?? build();
    _shapes[key] = s;
    if (_shapes.length > 96) {
      _shapes.remove(_shapes.keys.first);
    }
    return s;
  }

  NeonShape rrect(Size size, double radius) =>
      shape(('rrect', size, radius), () => NeonShape.rrect(size, radius));

  NeonShape circle(double radius) =>
      shape(('circle', radius), () => NeonShape.circle(radius));

  final LinkedHashMap<Object, Shader> _shaders =
      LinkedHashMap<Object, Shader>();

  // Gradients built at the origin: callers translate to place them.
  Shader shader(Object key, Shader Function() build) {
    final Shader s = _shaders.remove(key) ?? build();
    _shaders[key] = s;
    if (_shaders.length > 32) {
      _shaders.remove(_shaders.keys.first);
    }
    return s;
  }

  ui.Picture picture(Object key, void Function(Canvas) draw) {
    final ui.Picture? hit = _pictures.remove(key);
    if (hit != null) {
      _pictures[key] = hit;
      return hit;
    }
    final ui.PictureRecorder r = ui.PictureRecorder();
    draw(Canvas(r));
    final ui.Picture p = r.endRecording();
    _pictures[key] = p;
    if (_pictures.length > 32) {
      _pictures.remove(_pictures.keys.first)!.dispose();
    }
    return p;
  }

  void clear() {
    glows.clear();
    _shapes.clear();
    _shaders.clear();
    for (final ui.Picture p in _pictures.values) {
      p.dispose();
    }
    _pictures.clear();
  }
}

/// A rect button's corner radius: a pill up to 52 pt high, then 18.
double neonButtonRadius(Size size) => size.height <= 52 ? size.height / 2 : 18;

/// The tube a kind of control is lit in.
NeonTubeInk neonInkFor(NeonButtonKind kind) => switch (kind) {
  NeonButtonKind.filled || NeonButtonKind.text => NeonTubeInk.pink,
  NeonButtonKind.outlined ||
  NeonButtonKind.icon ||
  NeonButtonKind.circle => NeonTubeInk.cyan,
};

final Paint _fill = Paint();

// A held press keeps the tube bright, but never over the flicker's dark
// beats: those are what make it read as a buzz.
double _held(double power, bool pressed) =>
    pressed && power >= 1 ? math.max(power, 1.45) : power;

/// A button's chrome: flat dark glass and its tube. power is 1 at rest, the
/// press curve while pressed and 0 disabled; pressed holds the glass brighter
/// while the finger is down. Text and icon buttons show no tube at rest: a
/// text button's underline and an icon button's ring light only under power
/// above 1 or while pressed.
void paintNeonButton(
  Canvas canvas,
  Rect rect,
  NeonButtonKind kind, {
  required NeonChrome chrome,
  double power = 1,
  bool pressed = false,
  double bloom = 1,
}) {
  final NeonTubeInk ink = neonInkFor(kind);
  final double lit = power.clamp(0.0, 1.0);
  switch (kind) {
    case NeonButtonKind.filled:
    case NeonButtonKind.outlined:
      final double r = neonButtonRadius(rect.size);
      final RRect rr = RRect.fromRectXY(rect, r, r);
      canvas.drawRRect(
        rr,
        _fill
          ..shader = null
          ..color = kind == NeonButtonKind.filled
              ? NeonPalette.dark.surface
              : NeonPalette.dark.bg.withValues(alpha: 0.82),
      );
      if (kind == NeonButtonKind.filled && lit > 0) {
        final double wash =
            (pressed && power >= 1 ? 0.34 : 0.2) * math.min(power, 1.6);
        canvas
          ..save()
          ..translate(rect.left, rect.top)
          ..drawRRect(
            rr.shift(-rect.topLeft),
            _fill
              ..color = Color.fromRGBO(0, 0, 0, wash.clamp(0.0, 1.0))
              ..shader = chrome.shader(
                ('wash', rect.height),
                () => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    NeonInk.pink.withValues(alpha: 0.35),
                    NeonInk.pink,
                  ],
                ).createShader(Rect.fromLTWH(0, 0, 1, rect.height)),
              ),
          )
          ..restore();
        _fill.shader = null;
      }
      paintNeonTube(
        canvas,
        chrome.rrect(rect.size, r),
        rect.topLeft,
        ink,
        _held(power, pressed),
        cache: chrome.glows,
        bloom: bloom,
      );
    case NeonButtonKind.text:
      final double p = pressed && power >= 1 ? math.max(power, 1.2) : power - 1;
      if (p > 0) {
        final double w = math.min(rect.width - 16, 160);
        final NeonShape line = chrome.shape(
          ('underline', w),
          () => NeonShape.path(
            ('underline', w),
            Path()
              ..moveTo(0, 0)
              ..lineTo(w, 0),
          ),
        );
        paintNeonTube(
          canvas,
          line,
          Offset(rect.center.dx - w / 2, rect.bottom - 7),
          ink,
          p,
          cache: chrome.glows,
          width: 1.6,
          glass: false,
        );
      }
    case NeonButtonKind.icon:
      final double p = pressed && power >= 1 ? math.max(power, 1.2) : power - 1;
      if (p > 0) {
        final double radius = math.min(rect.shortestSide / 2 - 2, 20);
        paintNeonTube(
          canvas,
          chrome.circle(radius),
          rect.center - Offset(radius, radius),
          ink,
          p,
          cache: chrome.glows,
          width: 1.6,
          glass: false,
          bloom: bloom,
        );
      }
    case NeonButtonKind.circle:
      final double radius = rect.shortestSide / 2;
      canvas.drawCircle(
        rect.center,
        radius,
        _fill
          ..shader = null
          ..color = NeonPalette.dark.surface,
      );
      paintNeonTube(
        canvas,
        chrome.circle(radius),
        rect.center - Offset(radius, radius),
        ink,
        _held(power, pressed),
        cache: chrome.glows,
        bloom: bloom,
      );
  }
}

/// The colour of a button's label at a power: the tube's colour washed
/// towards white as it lights, the glass's when off.
Color neonLabelColor(NeonButtonKind kind, double power) {
  final Color tube = neonInkFor(kind).a;
  final Color lit = Color.lerp(tube, NeonInk.white, 0.62)!;
  final Color off = NeonPalette.dark.muted.withValues(alpha: 0.5);
  return Color.lerp(off, lit, power.clamp(0.0, 1.0))!;
}

/// A label's glow: two soft shadows in the tube's colour.
List<Shadow> neonGlowShadows(Color tube, double power) {
  final double p = power.clamp(0.0, 1.6);
  if (p <= 0.02) {
    return const <Shadow>[];
  }
  return <Shadow>[
    Shadow(color: tube.withValues(alpha: math.min(1, 0.8 * p)), blurRadius: 5),
    Shadow(
      color: tube.withValues(alpha: math.min(1, 0.45 * p)),
      blurRadius: 14,
    ),
  ];
}

/// A card: flat dark glass in a pink-to-cyan tube, lit lower than a button
/// so the controls on it lead.
void paintNeonCard(
  Canvas canvas,
  Rect rect, {
  required NeonChrome chrome,
  double power = 1,
  double radius = 20,
  NeonTubeInk ink = NeonTubeInk.dusk,
}) {
  final RRect rr = RRect.fromRectXY(rect, radius, radius);
  canvas.drawRRect(
    rr,
    _fill
      ..shader = null
      ..color = NeonPalette.dark.surface.withValues(alpha: 0.94),
  );
  paintNeonTube(
    canvas,
    chrome.rrect(rect.size, radius),
    rect.topLeft,
    ink,
    power * 0.72,
    cache: chrome.glows,
    width: 1.5,
  );
}

/// An item of the place bar as an ageing neon sign: the place shown is lit
/// (1), the others glow dimly (about 0.28) and now and then stutter, as old
/// tubes do. Deterministic in t (seconds) and the slot.
double neonSignPower(int slot, bool selected, double t, {int seed = 0}) {
  if (selected) {
    return 1;
  }
  const double dim = 0.4;
  const double window = 7;
  final int w = (t / window).floor();
  final int key = seed * 977 + slot * 131 + w * 7919;
  if (neonHash(key) > 0.42) {
    return dim;
  }
  final double at = 0.5 + neonHash(key + 1) * (window - 1.5);
  final double k = t - w * window - at;
  if (k < 0 || k >= 0.48) {
    return dim;
  }
  const List<double> stutter = <double>[0.06, 0.7, 0.0, 0.55, 0.1, 0.85];
  return stutter[(k / 0.08).floor()];
}

/// The place bar: a dark panel under a long pink tube, and the lit place's
/// pill. slots are the places' rects (the Log button's gap excluded); the
/// labels and icons are the host's, coloured by neonSignLabel.
void paintNeonPlaceBar(
  Canvas canvas,
  Rect bar,
  List<Rect> slots,
  int selected, {
  required NeonChrome chrome,
  double power = 1,
  double t = 0,
}) {
  canvas
    ..save()
    ..translate(bar.left, bar.top)
    ..drawRect(
      Offset.zero & bar.size,
      _fill
        ..color = NeonInk.white
        ..shader = chrome.shader(
          ('bar', bar.height),
          () => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              NeonPalette.dark.bg.withValues(alpha: 0.62),
              NeonInk.skyTop.withValues(alpha: 0.9),
            ],
          ).createShader(Rect.fromLTWH(0, 0, 1, bar.height)),
        ),
    )
    ..restore();
  _fill.shader = null;
  final double w = bar.width;
  final NeonShape edge = chrome.shape(
    ('barEdge', w),
    () => NeonShape.path(
      ('barEdge', w),
      Path()
        ..moveTo(0, 0)
        ..lineTo(w, 0),
    ),
  );
  paintNeonTube(
    canvas,
    edge,
    bar.topLeft,
    NeonTubeInk.pink,
    power * 0.6,
    cache: chrome.glows,
    width: 1.2,
  );
  if (selected >= 0 && selected < slots.length) {
    final Rect pill = slots[selected].deflate(6);
    paintNeonTube(
      canvas,
      chrome.rrect(pill.size, 16),
      pill.topLeft,
      NeonTubeInk.pink,
      power,
      cache: chrome.glows,
      width: 1.6,
    );
  }
}

/// The colour of a place's label and icon at its sign power: lit is near
/// white with a pink cast, dim (0.4) a muted pink still easily read, off the
/// glass.
Color neonSignLabel(double power) {
  final Color lit = Color.lerp(NeonInk.pink, NeonInk.white, 0.62)!;
  final Color dim = Color.lerp(NeonPalette.dark.muted, NeonInk.pink, 0.35)!;
  if (power <= 0.4) {
    return Color.lerp(NeonInk.glass, dim, (power / 0.4).clamp(0.0, 1.0))!;
  }
  return Color.lerp(dim, lit, ((power - 0.4) / 0.6).clamp(0.0, 1.0))!;
}

final Paint _glint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..blendMode = BlendMode.plus;

/// The Log button: a disc in two rings, pink outside and cyan in, round a
/// plus, with a glint running round the outer ring every 4 s.
void paintNeonLogButton(
  Canvas canvas,
  Offset centre,
  double radius, {
  required NeonChrome chrome,
  double power = 1,
  double t = 0,
  double bloom = 1,
}) {
  canvas
    ..save()
    ..translate(centre.dx, centre.dy)
    ..drawCircle(
      Offset.zero,
      radius,
      _fill
        ..color = NeonInk.white
        ..shader = chrome.shader(
          ('logFill', radius),
          () => RadialGradient(
            colors: <Color>[
              Color.lerp(NeonPalette.dark.surface2, NeonInk.pink, 0.22)!,
              NeonPalette.dark.surface,
            ],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius)),
        ),
    )
    ..restore();
  _fill.shader = null;
  paintNeonTube(
    canvas,
    chrome.circle(radius),
    centre - Offset(radius, radius),
    NeonTubeInk.pink,
    power,
    cache: chrome.glows,
    width: 2.2,
    bloom: bloom,
  );
  final double inner = radius - 6;
  paintNeonTube(
    canvas,
    chrome.circle(inner),
    centre - Offset(inner, inner),
    NeonTubeInk.cyan,
    power * 0.75,
    cache: chrome.glows,
    width: 1.2,
  );
  final double arm = radius * 0.36;
  final NeonShape plus = chrome.shape(
    ('plus', arm),
    () => NeonShape.path(
      ('plus', arm),
      Path()
        ..moveTo(arm, 0)
        ..lineTo(arm, arm * 2)
        ..moveTo(0, arm)
        ..lineTo(arm * 2, arm),
    ),
  );
  paintNeonTube(
    canvas,
    plus,
    centre - Offset(arm, arm),
    const NeonTubeInk(Color(0xFFFFB3EE)),
    power,
    cache: chrome.glows,
    width: 2.6,
  );
  final double lit = power.clamp(0.0, 1.0);
  if (lit > 0) {
    final double a = (t % 4) / 4 * 2 * math.pi - math.pi / 2;
    final Rect ring = Rect.fromCircle(center: centre, radius: radius);
    for (int i = 0; i < 6; i++) {
      _glint
        ..color = NeonInk.white.withValues(alpha: lit * 0.7 * (1 - i / 6))
        ..strokeWidth = 2.2 - i * 0.2;
      canvas.drawArc(ring, a - (i + 1) * 0.09, 0.09, false, _glint);
    }
  }
}

/// A sheet's chrome: dark glass whose top edge is a cyan tube that bends
/// down at the corners, with a short pink grabber.
void paintNeonSheet(
  Canvas canvas,
  Rect rect, {
  required NeonChrome chrome,
  double power = 1,
  double radius = 28,
}) {
  final RRect rr = RRect.fromRectAndCorners(
    rect,
    topLeft: Radius.circular(radius),
    topRight: Radius.circular(radius),
  );
  canvas.drawRRect(
    rr,
    _fill
      ..shader = null
      ..color = NeonPalette.dark.surface,
  );
  final double w = rect.width;
  final double drop = radius + 18;
  final NeonShape edge = chrome.shape(
    ('sheetEdge', w, radius),
    () => NeonShape.path(
      ('sheetEdge', w, radius),
      Path()
        ..moveTo(0, drop)
        ..lineTo(0, radius)
        ..arcToPoint(Offset(radius, 0), radius: Radius.circular(radius))
        ..lineTo(w - radius, 0)
        ..arcToPoint(Offset(w, radius), radius: Radius.circular(radius))
        ..lineTo(w, drop),
    ),
  );
  paintNeonTube(
    canvas,
    edge,
    rect.topLeft,
    NeonTubeInk.cyan,
    power,
    cache: chrome.glows,
    width: 1.6,
  );
  final NeonShape grab = chrome.shape(
    'grabber',
    () => NeonShape.path(
      'grabber',
      Path()
        ..moveTo(0, 0)
        ..lineTo(34, 0),
    ),
  );
  paintNeonTube(
    canvas,
    grab,
    Offset(rect.center.dx - 17, rect.top + 12),
    NeonTubeInk.pink,
    power,
    cache: chrome.glows,
    width: 3,
  );
}

final Paint _tick = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round;

/// The Day Dial's rim: a ring tube sweeping pink through violet to cyan,
/// hour ticks inside it, and a comet of white light that runs round it once
/// every 6 s. width is the tube's.
void paintNeonDialRim(
  Canvas canvas,
  Offset centre,
  double radius, {
  required NeonChrome chrome,
  double power = 1,
  double t = 0,
  double width = 2.6,
  bool reduceMotion = false,
}) {
  final double lit = power.clamp(0.0, 1.0);
  if (lit > 0) {
    final ui.Picture ticks = chrome.picture(('ticks', radius), (Canvas c) {
      for (int h = 0; h < 24; h++) {
        final double a = h / 24 * 2 * math.pi - math.pi / 2;
        final bool major = h % 6 == 0;
        final Offset dir = Offset(math.cos(a), math.sin(a));
        _tick
          ..color = NeonInk.cyan.withValues(alpha: major ? 0.75 : 0.32)
          ..strokeWidth = major ? 1.8 : 1.1;
        c.drawLine(
          dir * (radius - (major ? 15 : 11)),
          dir * (radius - 7),
          _tick,
        );
      }
    });
    canvas
      ..save()
      ..translate(centre.dx, centre.dy);
    if (lit < 1) {
      canvas.saveLayer(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        Paint()..color = Color.fromRGBO(0, 0, 0, lit),
      );
    }
    canvas.drawPicture(ticks);
    if (lit < 1) {
      canvas.restore();
    }
    canvas.restore();
  }
  paintNeonTube(
    canvas,
    chrome.shape(
      ('ring', radius),
      () => NeonShape.path(
        ('ring', radius),
        Path()..addOval(
          Rect.fromCircle(center: Offset(radius, radius), radius: radius),
        ),
      ),
    ),
    centre - Offset(radius, radius),
    const NeonTubeInk(NeonInk.pink, NeonInk.cyan, true),
    power,
    cache: chrome.glows,
    width: width,
  );
  if (lit <= 0) {
    return;
  }
  final double a = reduceMotion
      ? -math.pi / 2
      : (t % 6) / 6 * 2 * math.pi - math.pi / 2;
  final Rect ring = Rect.fromCircle(center: centre, radius: radius);
  const int segments = 14;
  for (int i = 0; i < segments; i++) {
    final double k = i / segments;
    _glint
      ..color = Color.lerp(
        NeonInk.white,
        NeonInk.cyan,
        k,
      )!.withValues(alpha: lit * 0.85 * (1 - k) * (1 - k))
      ..strokeWidth = width * (1.5 - k);
    canvas.drawArc(ring, a - (i + 1) * 0.085, 0.09, false, _glint);
  }
  paintNeonSprite(
    canvas,
    centre + Offset(math.cos(a), math.sin(a)) * radius,
    width * 4.5,
    NeonInk.cyan,
    lit,
  );
}

/// The chrome of a large heading: sky blue to white, cut sharp at the middle
/// to violet and up to pink, as 80s chrome lettering is. rect is the line's
/// box, top to baseline and a little below.
Shader neonChromeShader(Rect rect) => LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: NeonInk.chrome,
  stops: NeonInk.chromeStops,
).createShader(rect);

/// A heading in chrome with a pink glow behind it.
class NeonChromeText extends StatelessWidget {
  const NeonChromeText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Stack(
    children: <Widget>[
      Text(
        text,
        style: style.copyWith(
          color: NeonInk.pink.withValues(alpha: 0.0),
          shadows: neonGlowShadows(NeonInk.pink, 0.9),
        ),
      ),
      ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: neonChromeShader,
        child: Text(text, style: style.copyWith(color: NeonInk.white)),
      ),
    ],
  );
}
