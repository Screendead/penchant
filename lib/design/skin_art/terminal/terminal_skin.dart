import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/chrome.dart';
import 'package:tracker/design/skin_art/terminal/crt_veil.dart';
import 'package:tracker/design/skin_art/terminal/glyph_rain.dart';
import 'package:tracker/design/skin_art/terminal/glyph_rom.dart';
import 'package:tracker/design/skin_art/terminal/occasions.dart';
import 'package:tracker/design/skin_art/terminal/press.dart';
import 'package:tracker/design/skin_art/terminal/term_text.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

// Terminal: a CRT. Controls are bracketed commands that invert and tear when
// pressed and throw characters; cards are panes; the bar is a tmux status
// line; the dial is a radar scope; glyph rain falls behind everything and
// the glass over it has scanlines and a rolling refresh band.

const TermInk _ink = TermInk.standard;
final TermTextCache _text = TermTextCache();

// Particle kinds: what a character is drawn from.
const int _binary = 0;
const int _hex = 1;
const int _kana = 2;

class TerminalSkin extends Skin {
  const TerminalSkin();

  static const Set<SkinPart> _dressed = <SkinPart>{
    SkinPart.filledButton,
    SkinPart.outlinedButton,
    SkinPart.trainFilled,
    SkinPart.trainOutline,
    SkinPart.card,
    SkinPart.tile,
    SkinPart.circleButton,
    SkinPart.placeBar,
    SkinPart.placeButton,
    SkinPart.logButton,
    SkinPart.sheet,
    SkinPart.pill,
    SkinPart.dial,
  };

  static bool _filled(SkinPart p) =>
      p == SkinPart.filledButton || p == SkinPart.trainFilled;

  @override
  bool skins(SkinPart part) => _dressed.contains(part);

  // The brackets' glow, and the serifs that stand proud of the box.
  @override
  EdgeInsets get buttonRoom => const EdgeInsets.fromLTRB(3, 3, 3, 3);

  @override
  Duration get pressSpan => const Duration(milliseconds: 300);

  // The primary command's cursor blinks.
  @override
  bool animates(SkinPart part) => _filled(part);

  @override
  SkinHaptic haptic(SkinPart part) => SkinHaptic.selection;

  @override
  SkinPhysics get physics => const SkinPhysics(gravity: 90);

  @override
  SkinType get type => const SkinType(
    text: DialFonts.mono,
    display: DialFonts.mono,
    mono: DialFonts.mono,
    upperCaseLabels: true,
  );

  @override
  SkinLayer get backdrop => const _Rain();

  @override
  SkinLayer get veil => const _Glass();

  @override
  PageTransitionsBuilder get pageTransitions => const _TypeIn();

  @override
  Duration get placeSwitchDuration => const Duration(milliseconds: 50);

  // A hard cut with one torn frame between.
  @override
  SkinPlaceSwitch get placeSwitch =>
      (BuildContext context, Animation<double> t, Widget child) =>
          _Tear(t: t, child: child);

  // Cards and sheets are square panes: the corners the app rounds are
  // filled back in behind it.
  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    switch (s.part) {
      case SkinPart.card || SkinPart.tile || SkinPart.sheet:
        canvas.drawRect(s.rect, Paint()..color = s.palette.surface);
      case SkinPart.trainFilled:
        canvas.drawRect(
          termSnap(s.rect),
          Paint()..color = s.disabled ? s.palette.surface2 : s.palette.accent,
        );
      case SkinPart.trainOutline:
        canvas.drawRect(
          s.rect,
          Paint()..color = s.palette.bg.withValues(alpha: 0.85),
        );
      default:
    }
  }

  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    final Rect r = termSnap(s.rect);
    if (s.part == SkinPart.filledButton) {
      final Color fill = s.fill ?? s.palette.accent;
      canvas.drawRect(r, Paint()..color = fill);
      return;
    }
    // Outlined: the tube through the box, so the rain does not cross the
    // label.
    canvas.drawRect(r, Paint()..color = s.palette.bg.withValues(alpha: 0.85));
  }

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    final Rect r = termSnap(s.rect);
    switch (s.part) {
      case SkinPart.card || SkinPart.tile || SkinPart.sheet:
        _squareOff(canvas, s, s.palette.surface);
      case SkinPart.trainOutline:
        _squareOff(canvas, s, s.palette.bg);
      default:
    }
    switch (s.part) {
      case SkinPart.filledButton || SkinPart.trainFilled:
        _brackets(canvas, r, s, filled: true);
        if (!s.disabled && !s.pressed && (s.still || termCursorOn(s.time))) {
          // The cursor waits at the end of the command line.
          final double h = math.min(16, r.height * 0.4).roundToDouble();
          canvas.drawRect(
            Rect.fromLTWH(
              r.right - 10 - h * 0.6,
              (r.center.dy - h / 2).roundToDouble(),
              (h * 0.6).roundToDouble(),
              h,
            ),
            Paint()..color = s.palette.onAccent,
          );
        }
      case SkinPart.outlinedButton || SkinPart.trainOutline:
        _brackets(canvas, r, s, filled: false);
      case SkinPart.card:
        paintTermPane(
          canvas,
          r,
          text: _text,
          coord:
              '0x${(s.seed & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0')}',
          fill: false,
        );
      case SkinPart.tile:
        paintTermPane(canvas, r, text: _text, fill: false);
      case SkinPart.sheet:
        paintTermSheet(canvas, r, text: _text, fill: false, grabber: false);
      case SkinPart.circleButton:
        paintPixelRing(
          canvas,
          r.center,
          r.shortestSide / 2,
          color: s.disabled ? _ink.faint : _ink.phosphor,
          glow: s.disabled ? null : _ink.phosphor,
        );
      case SkinPart.logButton:
        _logDisc(canvas, r);
      case SkinPart.placeBar:
        _statusLine(canvas, r);
      case SkinPart.placeButton || SkinPart.pill:
        if (s.selected) {
          // The current window, inverted: a phosphor block, its label black.
          _invert(canvas, s.part == SkinPart.pill ? r : _windowRect(r));
        }
      default:
    }
    _press(canvas, r, s);
  }

  // The app's rounded edge, covered: the band between its rounded shape and
  // the square box, filled in the body's colour, so the pane's square frame
  // is the only edge.
  static void _squareOff(Canvas canvas, SkinSurface s, Color color) {
    if (s.radius < 1) {
      return;
    }
    final Rect box = termSnap(s.rect);
    final double inset = math.min(2.5, s.radius);
    final Path band = Path.combine(
      PathOperation.difference,
      Path()..addRect(box),
      Path()..addRRect(
        RRect.fromRectAndRadius(
          box.deflate(inset),
          Radius.circular(math.max(0, s.radius - inset)),
        ),
      ),
    );
    canvas.drawPath(band, Paint()..color = color);
  }

  static Rect _windowRect(Rect r) => Rect.fromCenter(
    center: r.center,
    width: math.min(r.width - 6, 80),
    height: r.height - 8,
  );

  static final Paint _difference = Paint()
    ..blendMode = BlendMode.difference
    ..color = _ink.phosphor;

  static void _invert(Canvas canvas, Rect r) => canvas.drawRect(r, _difference);

  static void _brackets(
    Canvas canvas,
    Rect r,
    SkinSurface s, {
    required bool filled,
  }) {
    final bool disabled = s.disabled;
    final Color? own = s.part == SkinPart.filledButton ? s.fill : null;
    final Color c = disabled
        ? _ink.faint
        : (own != null && own.r > own.g ? own : _ink.phosphor);
    final double serif = math.min(10, r.width / 6).roundToDouble();
    final double t = filled ? 2 : 1.5;
    void draw(Paint p, double g) {
      termVLine(
        canvas,
        r.left - 3 - g,
        r.top - 3 - g,
        r.bottom + 3 + g,
        t + 2 * g,
        p,
      );
      termVLine(
        canvas,
        r.right + 3 - t - g,
        r.top - 3 - g,
        r.bottom + 3 + g,
        t + 2 * g,
        p,
      );
      for (final double y in <double>[r.top - 3 - g, r.bottom + 3 - t - g]) {
        termHLine(canvas, r.left - 3 - g, r.left + serif + g, y, t + 2 * g, p);
        termHLine(
          canvas,
          r.right - serif - g,
          r.right + 3 + g,
          y,
          t + 2 * g,
          p,
        );
      }
    }

    if (!disabled) {
      draw(Paint()..color = c.withValues(alpha: 0.16), 1.5);
    }
    draw(Paint()..color = c, 0);
  }

  // The press: two frames inverted, then the tear.
  static void _press(Canvas canvas, Rect r, SkinSurface s) {
    final double t = s.sincePress;
    if (t.isInfinite || s.still) {
      return;
    }
    final double p = t / 1.0;
    if (termInvert(p) > 0) {
      _invert(canvas, r);
      return;
    }
    final double amount = termGlitchAmount(p);
    if (amount <= 0) {
      return;
    }
    final int frame = (p * 30).floor();
    double y = r.top;
    int i = 0;
    // Torn slices: bands of the control inverted and thrown sideways.
    while (y < r.bottom) {
      final double h = 2 + termHash(s.seed + i * 13, frame) * r.height * 0.3;
      final double k = termHash(s.seed * 7 + i, frame * 3 + 1);
      if (k > 0.55) {
        final double dx = (k - 0.75) * 2 * 18 * amount;
        canvas.drawRect(
          Rect.fromLTRB(
            r.left + dx,
            y,
            r.right + dx,
            math.min(r.bottom, y + h),
          ),
          _difference,
        );
      }
      y += h;
      i++;
    }
    // The red and blue guns slipping either side of the green.
    final double split = 3 * amount;
    final Paint gun = Paint()..blendMode = BlendMode.plus;
    gun.color = _ink.red.withValues(alpha: 0.55 * amount);
    canvas.drawRect(Rect.fromLTWH(r.left - split, r.top, 2, r.height), gun);
    gun.color = _ink.blue.withValues(alpha: 0.55 * amount);
    canvas.drawRect(
      Rect.fromLTWH(r.right + split - 2, r.top, 2, r.height),
      gun,
    );
  }

  // The whole control jumps sideways with the tear.
  @override
  Matrix4? pressTransform(SkinSurface s) {
    final double amount = termGlitchAmount(s.sincePress);
    if (amount <= 0) {
      return null;
    }
    final int frame = (s.sincePress * 60).floor();
    final double dx = (termHash(s.seed, frame) - 0.5) * 6 * amount;
    return Matrix4.translationValues(dx.roundToDouble(), 0, 0);
  }

  @override
  void onPress(SkinPress press, SkinFx fx) {
    // A crisp double tick: the engine's tick, then a second.
    Timer(
      const Duration(milliseconds: 55),
      () => fx.haptic(SkinHaptic.selection),
    );
    final math.Random rnd = fx.random;
    final Rect rect = press.rect;
    final bool small =
        press.part == SkinPart.placeButton || press.part == SkinPart.pill;
    final double perimeter = 2 * (rect.width + rect.height);
    final int count = small ? 8 : (perimeter / 12).round().clamp(14, 36);
    for (int i = 0; i < count; i++) {
      Offset at;
      if (i < count / 3) {
        at =
            press.touch +
            Offset(rnd.nextDouble() * 10 - 5, rnd.nextDouble() * 6 - 3);
      } else {
        final double d = rnd.nextDouble() * perimeter;
        final double w = rect.width, h = rect.height;
        at = d < w
            ? Offset(rect.left + d, rect.top)
            : d < w + h
            ? Offset(rect.right, rect.top + d - w)
            : d < 2 * w + h
            ? Offset(rect.right - (d - w - h), rect.bottom)
            : Offset(rect.left, rect.bottom - (d - 2 * w - h));
      }
      Offset dir = at - press.touch;
      if (dir.distance < 1) {
        final double a = rnd.nextDouble() * 2 * math.pi;
        dir = Offset(math.cos(a), math.sin(a));
      }
      final double angle =
          math.atan2(dir.dy, dir.dx) + (rnd.nextDouble() - 0.5) * 0.9;
      final double speed = (small ? 60 : 110) + rnd.nextDouble() * 300;
      final double k = rnd.nextDouble();
      fx.emit(
        kind: k < 0.45 ? _binary : (k < 0.7 ? _hex : _kana),
        at: at,
        velocity: Offset(math.cos(angle), math.sin(angle) - 0.4) * speed,
        size: 8 + rnd.nextDouble() * 6,
        life: 0.4 + rnd.nextDouble() * 0.55,
        drag: 3.4,
      );
    }
  }

  static final Paint _glyph = Paint()..filterQuality = FilterQuality.low;

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    final double u = p.t;
    final int frame = (p.age * 60).floor();
    // Dying phosphor flickers off a frame at a time.
    if (u > 0.55 && termHash(p.seed, frame) < u - 0.45) {
      return;
    }
    final int kana = GlyphRom.count - GlyphRom.firstKana;
    final int epoch = frame ~/ (4 + p.seed % 4);
    final double pick = termHash(p.seed, epoch);
    final int glyph = switch (p.kind) {
      _binary => pick < 0.5 ? GlyphRom.zero : GlyphRom.one,
      _hex => (pick * 16).floor(),
      _ => GlyphRom.firstKana + (pick * kana).floor(),
    };
    final double scale = GlyphRom.scaleFor(p.size);
    final Rect src = GlyphRom.source(glyph);
    final Color c = (p.age < 0.08 ? _ink.hot : _ink.phosphor).withValues(
      alpha: math.pow(1 - u, 1.2).toDouble(),
    );
    _glyph.colorFilter = ColorFilter.mode(c, BlendMode.modulate);
    canvas.drawImageRect(
      GlyphRom.atlas(),
      src,
      Rect.fromCenter(
        center: Offset(p.x, p.y),
        width: src.width * scale,
        height: src.height * scale,
      ),
      _glyph,
    );
  }

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    if (occasion != SkinOccasion.entrySaved) {
      return;
    }
    // A spray of bits off the committed line's [ ok ].
    final math.Random rnd = fx.random;
    final Offset ok = Offset(fx.screen.width - 40, fx.screen.height - 118);
    for (int i = 0; i < 14; i++) {
      final double a = -math.pi / 2 + (rnd.nextDouble() - 0.5) * 2.2;
      fx.emit(
        kind: rnd.nextDouble() < 0.6 ? _binary : _hex,
        at: ok,
        velocity:
            Offset(math.cos(a), math.sin(a)) * (80 + rnd.nextDouble() * 200),
        size: 8 + rnd.nextDouble() * 4,
        life: 0.5 + rnd.nextDouble() * 0.5,
        drag: 3,
        delay: 0.55,
      );
    }
  }

  @override
  SkinOverlay? overlay(SkinOccasion occasion) => switch (occasion) {
    SkinOccasion.launch => const _Boot(),
    SkinOccasion.themeChosen => const _PowerCycle(),
    SkinOccasion.entrySaved => const _Commit(),
  };

  @override
  void paintDial(Canvas canvas, Rect disc, DialPalette palette) =>
      _scope(canvas, disc);
}

// The Log button: the disc in phosphor cells, recorded once per size.
final Map<int, ui.Picture> _discs = <int, ui.Picture>{};

void _logDisc(Canvas canvas, Rect r) {
  final double d = r.shortestSide;
  final ui.Picture disc = _discs.putIfAbsent(d.round(), () {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    paintTermLogButton(Canvas(rec), Offset.zero, d, seconds: 1);
    return rec.endRecording();
  });
  canvas.save();
  canvas.translate(r.center.dx.roundToDouble(), r.center.dy.roundToDouble());
  canvas.drawPicture(disc);
  canvas.restore();
}

// The bar's status line: a green band across, the top rule lit, the session
// name in the corner.
void _statusLine(Canvas canvas, Rect r) {
  termHLine(
    canvas,
    r.left,
    r.right,
    r.top,
    1,
    Paint()..color = _ink.phosphor.withValues(alpha: 0.55),
  );
  canvas.drawRect(
    Rect.fromLTWH(r.left, r.top + 1, r.width, 3),
    Paint()..color = _ink.phosphor.withValues(alpha: 0.07),
  );
}

// The dial as a scope: range rings and a crosshair in dots, the afterglow
// of a sweep, and the beam, recorded once per size.
final Map<int, ui.Picture> _scopes = <int, ui.Picture>{};

void _scope(Canvas canvas, Rect disc) {
  final double radius = disc.width / 2;
  canvas.save();
  canvas.translate(disc.center.dx, disc.center.dy);
  canvas.drawPicture(
    _scopes.putIfAbsent(radius.round(), () {
      final ui.PictureRecorder rec = ui.PictureRecorder();
      _recordScope(Canvas(rec), radius);
      return rec.endRecording();
    }),
  );
  canvas.restore();
}

void _recordScope(Canvas c, double radius) {
  final Paint dot = Paint()..color = _ink.phosphor.withValues(alpha: 0.22);
  for (final double f in <double>[0.36, 0.68]) {
    final double rr = radius * f;
    final int steps = (2 * math.pi * rr / 5).floor();
    for (int i = 0; i < steps; i++) {
      final double a = i / steps * 2 * math.pi;
      c.drawRect(
        Rect.fromCenter(
          center: Offset(math.cos(a), math.sin(a)) * rr,
          width: 1.2,
          height: 1.2,
        ),
        dot,
      );
    }
  }
  for (double d = -radius; d <= radius; d += 5) {
    c.drawRect(Rect.fromLTWH(d, -0.6, 1.2, 1.2), dot);
    c.drawRect(Rect.fromLTWH(-0.6, d, 1.2, 1.2), dot);
  }
  // The sweep's afterglow, trailing anticlockwise from a beam held at two
  // o'clock on the scope.
  const double trail = math.pi * 0.42;
  const double beam = -math.pi / 2 + math.pi / 3;
  c.save();
  c.rotate(beam);
  final Path wedge = Path()
    ..moveTo(0, 0)
    ..lineTo(radius, 0)
    ..arcTo(
      Rect.fromCircle(center: Offset.zero, radius: radius),
      0,
      -trail,
      false,
    )
    ..close();
  c.drawPath(
    wedge,
    Paint()
      ..shader = ui.Gradient.sweep(
        Offset.zero,
        <Color>[
          _ink.phosphor.withValues(alpha: 0),
          _ink.phosphor.withValues(alpha: 0.05),
          _ink.phosphor.withValues(alpha: 0.3),
        ],
        const <double>[0, 0.6, 1],
        TileMode.clamp,
        2 * math.pi - trail,
        2 * math.pi,
      ),
  );
  c.drawLine(
    Offset.zero,
    Offset(radius, 0),
    Paint()
      ..strokeWidth = 5
      ..color = _ink.phosphor.withValues(alpha: 0.18),
  );
  c.drawLine(
    Offset.zero,
    Offset(radius, 0),
    Paint()
      ..strokeWidth = 1.4
      ..color = _ink.hot.withValues(alpha: 0.9),
  );
  c.restore();
}

// The ground: the tube, its bloom and the glyph rain.
class _Rain extends SkinLayer {
  const _Rain();

  static final TermBackdrop _rain = TermBackdrop(seed: 7);

  @override
  bool get animated => true;

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _rain.paint(canvas, size, state.time, opacity: state.still ? 0.7 : 1);
}

// The glass: scanlines, vignette, and while motion is allowed the refresh
// band and the odd flicker.
class _Glass extends SkinLayer {
  const _Glass();

  static final CrtVeil _veil = CrtVeil();

  @override
  bool get animated => true;

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) => _veil.paint(
    canvas,
    size,
    state.still ? 3 : state.time,
    intensity: state.still ? 0 : 1,
  );
}

// A pushed page types itself in, line by line from the top, over the old one.
class _TypeIn extends PageTransitionsBuilder {
  const _TypeIn();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    // However long the route runs, the typing takes its first 180 ms; under
    // reduce motion the page fades in over its first 150 ms.
    final int ms = math.max(1, route.transitionDuration.inMilliseconds);
    Widget page(Animation<double> a) => reduced
        ? FadeTransition(
            opacity: CurvedAnimation(
              parent: a,
              curve: Interval(0, math.min(1, 150 / ms)),
            ),
            child: child,
          )
        : _TypeInView(
            progress: CurvedAnimation(
              parent: a,
              curve: Interval(0, math.min(1, 180 / ms)),
            ),
            child: child,
          );
    if (Theme.of(context).platform != TargetPlatform.iOS ||
        route.fullscreenDialog) {
      return page(animation);
    }
    // The iOS back swipe lives only inside CupertinoRouteTransitionMixin, as
    // in DialPageTransitionsBuilder: held still at rest, following the finger
    // while a swipe moves it.
    final bool swiping = route.popGestureInProgress;
    return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
      route,
      context,
      swiping ? animation : kAlwaysCompleteAnimation,
      swiping && !reduced ? secondaryAnimation : kAlwaysDismissedAnimation,
      page(swiping ? kAlwaysCompleteAnimation : animation),
    );
  }
}

class _TypeInView extends AnimatedWidget {
  const _TypeInView({required this.progress, required this.child})
    : super(listenable: progress);

  final Animation<double> progress;
  final Widget child;

  static const double _line = 18;

  @override
  Widget build(BuildContext context) {
    final double p = progress.value;
    if (p >= 1) {
      return child;
    }
    return CustomPaint(
      foregroundPainter: _CursorPainter(p),
      child: ClipPath(clipper: _Written(p), child: child),
    );
  }
}

class _Written extends CustomClipper<Path> {
  _Written(this.p);
  final double p;

  @override
  Path getClip(Size size) {
    final int total = (size.height / _TypeInView._line).ceil();
    final double head = p * total;
    final int rows = head.floor();
    final double y = rows * _TypeInView._line;
    return Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, y))
      ..addRect(
        Rect.fromLTWH(0, y, (head - rows) * size.width, _TypeInView._line),
      );
  }

  @override
  bool shouldReclip(_Written old) => old.p != p;
}

class _CursorPainter extends CustomPainter {
  _CursorPainter(this.p);
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    if (p <= 0) {
      return;
    }
    const double line = _TypeInView._line;
    final int total = (size.height / line).ceil();
    final double head = p * total;
    final int rows = head.floor();
    final Rect cursor = Rect.fromLTWH(
      ((head - rows) * size.width).roundToDouble(),
      rows * line + 2,
      line * 0.55,
      line - 4,
    );
    canvas.drawRect(
      cursor.inflate(3),
      Paint()..color = _ink.phosphor.withValues(alpha: 0.25),
    );
    canvas.drawRect(cursor, Paint()..color = _ink.hot);
  }

  @override
  bool shouldRepaint(_CursorPainter old) => old.p != p;
}

// The place switch's torn frame: the new place jolted sideways, with bands
// of it inverted.
class _Tear extends AnimatedWidget {
  const _Tear({required this.t, required this.child}) : super(listenable: t);

  final Animation<double> t;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double v = t.value;
    final bool torn = v > 0 && v < 0.67;
    return CustomPaint(
      foregroundPainter: torn ? _TearPainter((v * 3).floor()) : null,
      child: Transform.translate(offset: Offset(torn ? 6 : 0, 0), child: child),
    );
  }
}

class _TearPainter extends CustomPainter {
  _TearPainter(this.frame);
  final int frame;

  @override
  void paint(Canvas canvas, Size size) {
    final math.Random rnd = math.Random(frame + 3);
    final Paint invert = Paint()
      ..blendMode = BlendMode.difference
      ..color = _ink.phosphor;
    for (int i = 0; i < 6; i++) {
      final double y = rnd.nextDouble() * size.height;
      final double h = 2 + rnd.nextDouble() * 22;
      final double dx = (rnd.nextDouble() - 0.5) * 80;
      canvas.drawRect(Rect.fromLTWH(dx, y, size.width, h), invert);
    }
    final Paint gun = Paint()..blendMode = BlendMode.plus;
    gun.color = _ink.red.withValues(alpha: 0.12);
    canvas.drawRect(Offset.zero & size, gun);
  }

  @override
  bool shouldRepaint(_TearPainter old) => old.frame != frame;
}

// Launch: the boot log, then the beam wipes down onto the app.
class _Boot extends SkinOverlay {
  const _Boot();

  @override
  Duration get duration => TermBoot.length;

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      TermBoot.paint(canvas, size, t, _text);
}

// Theme chosen: the old picture shrinks to a line and a dot, the tube goes
// dark, the new theme swaps in, and the picture opens from a green line.
class _PowerCycle extends SkinOverlay {
  const _PowerCycle();

  @override
  Duration get duration => TermPowerCycle.length;

  @override
  Duration get swapAfter => const Duration(milliseconds: 560);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final Offset c = size.center(Offset.zero);
    final Paint black = Paint()..color = const Color(0xFF000000);
    double open;
    if (t < 0.2) {
      open = 1 - Curves.easeInCubic.transform(t / 0.2);
    } else if (t < 0.6) {
      open = 0;
    } else {
      open = Curves.easeOutCubic.transform(((t - 0.6) / 0.18).clamp(0, 1));
    }
    final double h = size.height * open / 2;
    // The tube outside the slit the picture shows through.
    canvas.drawRect(Rect.fromLTRB(0, 0, size.width, c.dy - h), black);
    canvas.drawRect(Rect.fromLTRB(0, c.dy + h, size.width, size.height), black);
    if (t < 0.2) {
      canvas.drawRect(
        Rect.fromLTRB(0, c.dy - h, size.width, c.dy + h),
        Paint()..color = Color.fromRGBO(255, 255, 255, 0.85 * t / 0.2),
      );
    } else if (t < 0.6) {
      canvas.drawRect(Rect.fromLTRB(0, c.dy - 1, size.width, c.dy + 1), black);
      final double u = (t - 0.2) / 0.4;
      // Collapse to a dot, dark, then the green dot and line.
      TermPowerCycle.paint(
        canvas,
        size,
        0.2 + u * 0.4,
        (Canvas _) {},
        (Canvas _) {},
      );
    } else {
      final double over = 1 - ((t - 0.62) / 0.33).clamp(0.0, 1.0);
      canvas.drawRect(
        Rect.fromLTRB(0, c.dy - h, size.width, c.dy + h),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = _ink.phosphor.withValues(alpha: 0.5 * over * over),
      );
      if (open < 1) {
        canvas.drawRect(
          Rect.fromCenter(center: c, width: size.width, height: 2),
          Paint()..color = _ink.hot.withValues(alpha: 1 - open),
        );
      }
    }
  }
}

// Entry saved: the commit line at the foot of the window.
class _Commit extends SkinOverlay {
  const _Commit();

  @override
  Duration get duration => TermCommit.length;

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      TermCommit.paint(canvas, size, t, _text, bottom: 96, seed: 9);
}
