import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/skins/midwinter/snow_cap.dart';
import 'package:tracker/design/skins/midwinter/snowfall.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

// Midwinter. Snow lies in drifts on buttons, cards, the bar and the Log
// button; a press shakes the control and the drift breaks into clumps and
// flakes that tumble off the screen, then slowly settles back. Snow falls
// at three depths behind every place over a line of pines, fairy lights
// twinkle along the bar, frost grows in from the window's corners, a saved
// entry brings a flurry, and picking the theme snows the window over.

// Particle kinds.
const int _clump = 0;
const int _flake = 1;
const int _glint = 2;

class MidwinterSkin extends Skin {
  const MidwinterSkin();

  static const Set<SkinPart> _capped = <SkinPart>{
    SkinPart.filledButton,
    SkinPart.outlinedButton,
    SkinPart.trainFilled,
    SkinPart.trainOutline,
    SkinPart.card,
    SkinPart.tile,
    SkinPart.circleButton,
    SkinPart.placeBar,
    SkinPart.logButton,
    SkinPart.sheet,
    SkinPart.strip,
  };

  @override
  bool skins(SkinPart part) =>
      _capped.contains(part) ||
      part == SkinPart.placeButton ||
      part == SkinPart.pill ||
      part == SkinPart.chip ||
      part == SkinPart.textButton ||
      part == SkinPart.dial;

  @override
  EdgeInsets get buttonRoom => const EdgeInsets.fromLTRB(6, 10, 6, 2);

  // The bar keeps a band the height of its drift, painted as open ground, so
  // the drift lies inside the bar and no control is under it.
  @override
  EdgeInsets get placeBarRoom => const EdgeInsets.only(top: _band);

  static const double _band = 14;

  @override
  Duration get pressSpan => const Duration(milliseconds: 5200);

  @override
  bool animates(SkinPart part) => part == SkinPart.placeBar;

  // The bar's lights twinkle over a second or more; a drift settling back
  // after a press grows over four.
  @override
  int ambientFps(SkinPart part) => part == SkinPart.placeBar ? 8 : 15;

  @override
  SkinHaptic haptic(SkinPart part) => switch (part) {
    SkinPart.pill ||
    SkinPart.chip ||
    SkinPart.placeButton => SkinHaptic.selection,
    _ => SkinHaptic.light,
  };

  @override
  SkinPhysics get physics => const SkinPhysics(gravity: 820, wind: 14);

  @override
  SkinLayer get backdrop => const Snowfall();

  @override
  SkinLayer get veil => const Frost();

  @override
  PageTransitionsBuilder get pageTransitions => const _SettleIn();

  @override
  Duration get placeSwitchDuration => const Duration(milliseconds: 420);

  // The place being left is swept off downward under a falling bank of snow.
  @override
  SkinPlaceReveal get placeReveal =>
      (
        BuildContext context,
        Animation<double> t,
        Widget incoming,
        ui.Image outgoing,
      ) => Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          incoming,
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _SnowSweep(
                  t,
                  outgoing,
                  SnowColors.of(Theme.of(context).brightness),
                ),
              ),
            ),
          ),
        ],
      );

  // A place settles in: it fades up as it sinks the last few points.
  @override
  SkinPlaceSwitch get placeSwitch =>
      (BuildContext context, Animation<double> t, Widget child) {
        final Animation<double> eased = CurvedAnimation(
          parent: t,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: Tween<double>(begin: 0.25, end: 1).animate(eased),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.012),
              end: Offset.zero,
            ).animate(eased),
            child: child,
          ),
        );
      };

  static SnowCapShape _shape(SkinPart part) => switch (part) {
    SkinPart.card || SkinPart.sheet || SkinPart.strip => SnowCapShape.card,
    SkinPart.tile => SnowCapShape.tile,
    SkinPart.placeBar => SnowCapShape.bar,
    SkinPart.circleButton || SkinPart.pill => SnowCapShape.small,
    SkinPart.chip => SnowCapShape.compact,
    _ => SnowCapShape.button,
  };

  // A disc takes a cap on its crown, whatever part it is.
  static SnowCapShape _shapeOn(SkinSurface s) =>
      s.rect.width < s.rect.height * 1.3 &&
          s.radius >= s.rect.shortestSide / 2 - 1 &&
          s.rect.height > 44
      ? SnowCapShape.crown
      : s.rect.height < 46 && _shape(s.part) == SnowCapShape.button
      ? SnowCapShape.compact
      : _shape(s.part);

  /// How much of the drift lies on a control [t] seconds after a press: it
  /// holds a beat, breaks away, then settles back over four seconds.
  static double snowLeft(double t) {
    if (t.isInfinite) return 1;
    if (t < 0.07) return 1;
    if (t < 0.24) return 1 - 0.88 * Curves.easeIn.transform((t - 0.07) / 0.17);
    if (t < 1.1) return 0.12;
    return 0.12 +
        0.88 * Curves.easeInOutCubic.transform(((t - 1.1) / 4.1).clamp(0, 1));
  }

  // An outline button lets the falling snow show through it; a ground keeps
  // its label clear.
  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    if (s.part == SkinPart.trainOutline) {
      canvas.drawRRect(
        s.rrect,
        Paint()..color = s.palette.bg.withValues(alpha: 0.9),
      );
    }
  }

  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    if (s.part == SkinPart.outlinedButton && s.fill == null) {
      canvas.drawRRect(
        s.rrect,
        Paint()..color = s.palette.bg.withValues(alpha: 0.9),
      );
    }
    Skin.paintPlainBody(canvas, s);
    if (s.pressed) {
      // Held, the pill darkens a little under the snow.
      canvas.drawRRect(
        s.rrect,
        Paint()..color = s.palette.text.withValues(alpha: 0.1),
      );
    }
  }

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    final bool dark = s.palette.brightness == Brightness.dark;
    Rect rect = s.rect;
    if (s.part == SkinPart.placeBar) {
      // The band over the bar's edge reads as the ground behind it.
      canvas.drawRect(
        Rect.fromLTWH(rect.left, rect.top - 1, rect.width, _band + 1),
        Paint()..color = s.palette.bg,
      );
      rect = Rect.fromLTRB(
        rect.left,
        rect.top + _band,
        rect.right,
        rect.bottom,
      );
      canvas.drawLine(
        rect.topLeft,
        rect.topRight,
        Paint()..color = s.palette.line,
      );
      paintFairyLights(
        canvas,
        Rect.fromLTWH(rect.left, rect.top + 5, rect.width, 0),
        s.still ? 0 : s.time,
        dark: dark,
      );
    }
    // A full-height chip wears a drift; a small one only when it is chosen.
    final bool chip =
        (s.part == SkinPart.pill && s.selected) ||
        (s.part == SkinPart.chip && (s.selected || s.rect.height >= 44));
    if (!_capped.contains(s.part) && !chip) return;
    if (s.clipped) return;
    paintSnowCap(
      canvas,
      rect,
      s.radius,
      s.seed,
      SnowColors.of(s.palette.brightness),
      shape: _shapeOn(s),
      amount: snowLeft(s.sincePress),
    );
  }

  // A short shiver: the control rocks about its middle and dips, dying away
  // in a third of a second.
  @override
  Matrix4? pressTransform(SkinSurface s) {
    final double t = s.sincePress;
    if (t > 0.42) return null;
    final double decay = math.exp(-t * 9);
    // A Material button is clipped to its box, which leaves less room to
    // rock in.
    final bool boxed =
        s.part == SkinPart.filledButton || s.part == SkinPart.outlinedButton;
    final double swing = math.min(
      0.045,
      (boxed ? 1.8 : 4) / math.max(40, s.rect.width / 2),
    );
    final double angle = swing * math.sin(t * 2 * math.pi * 8) * decay;
    final Offset c = s.rect.center;
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy + 1.6 * decay, 0, 1)
      ..rotateZ(angle)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }

  @override
  void onPress(SkinPress press, SkinFx fx) {
    final math.Random r = fx.random;
    final Rect rect = press.rect;
    final bool bare =
        press.part == SkinPart.textButton ||
        press.part == SkinPart.placeButton ||
        press.part == SkinPart.pill ||
        (press.part == SkinPart.chip && press.rect.height < 44);
    if (bare) {
      // Nothing lies on these; a pinch of snow jumps from under the finger.
      for (int i = 0; i < 5; i++) {
        fx.emit(
          kind: _flake,
          at: press.touch + Offset(r.nextDouble() * 16 - 8, -6),
          velocity: Offset(r.nextDouble() * 80 - 40, -60 - r.nextDouble() * 60),
          size: 2 + r.nextDouble() * 2,
          life: 1.6,
          gravity: 0.5,
          drag: 1.2,
        );
      }
      return;
    }
    final SnowCapShape shape = _shape(press.part);
    final double width = rect.width;
    // The drift breaks where it lay: clumps kicked up and outward from the
    // top edge, more from near the finger, and a cloud of fine flakes.
    final int clumps = (width / 13).round().clamp(5, 24);
    for (int i = 0; i < clumps; i++) {
      final double x = rect.left + width * (i + r.nextDouble()) / clumps;
      final double away = ((x - press.touch.dx) / width).clamp(-1, 1);
      fx.emit(
        kind: _clump,
        at: Offset(x, rect.top - shape.lift * 0.3 * r.nextDouble()),
        // A small hop off the edge and outward, then down past the label
        // and away: shaken snow falls.
        velocity: Offset(
          away * 120 + r.nextDouble() * 90 - 45,
          -55 + r.nextDouble() * 70,
        ),
        size: 4.5 + r.nextDouble() * 6.5,
        life: 3.2,
        rotation: r.nextDouble() * 6.283,
        spin: r.nextDouble() * 9 - 4.5,
        drag: 0.25,
        delay: 0.06 + r.nextDouble() * 0.1,
      );
    }
    final int flakes = (width / 7).round().clamp(8, 44);
    for (int i = 0; i < flakes; i++) {
      final double x = rect.left + width * r.nextDouble();
      fx.emit(
        kind: _flake,
        at: Offset(x, rect.top - r.nextDouble() * shape.lift),
        velocity: Offset(r.nextDouble() * 170 - 85, -60 + r.nextDouble() * 90),
        size: 1.4 + r.nextDouble() * 2.4,
        life: 2.6 + r.nextDouble() * 1.6,
        gravity: 0.22 + r.nextDouble() * 0.2,
        drag: 1.4,
        delay: 0.05 + r.nextDouble() * 0.14,
      );
    }
    for (int i = 0; i < 3; i++) {
      fx.emit(
        kind: _glint,
        at: Offset(rect.left + width * r.nextDouble(), rect.top - 4),
        velocity: Offset(r.nextDouble() * 60 - 30, -90 - r.nextDouble() * 60),
        size: 3 + r.nextDouble() * 2,
        life: 0.9 + r.nextDouble() * 0.5,
        gravity: 0.3,
        drag: 1,
        delay: 0.08,
      );
    }
  }

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    final SnowColors snow = SnowColors.of(palette.brightness);
    final Offset at = Offset(p.x, p.y);
    switch (p.kind) {
      case _clump:
        // A lump of three mounds that turns as it falls, its shadow under.
        final double a = p.alpha;
        canvas
          ..save()
          ..translate(p.x, p.y)
          ..rotate(p.rotation);
        final double s = p.size;
        final double k = snowHash(p.seed, 1);
        final List<(Offset, double)> mounds = <(Offset, double)>[
          (Offset.zero, s * 0.5),
          (Offset(s * (0.34 + 0.2 * k), s * 0.1), s * 0.36),
          (Offset(-s * 0.3, s * (0.12 + 0.2 * k)), s * 0.32),
        ];
        final Paint shade = Paint()
          ..color = snow.foot.withValues(alpha: a)
          ..style = PaintingStyle.fill;
        final Paint body = Paint()..color = snow.top.withValues(alpha: a);
        for (final (Offset o, double radius) in mounds) {
          canvas.drawCircle(o + const Offset(1, 1.5), radius * 1.06, shade);
        }
        for (final (Offset o, double radius) in mounds) {
          canvas.drawCircle(o, radius, body);
        }
        canvas.restore();
      case _glint:
        final double a = math.sin(p.t * math.pi);
        final double size = p.size * (0.5 + 0.5 * a);
        final double k = size * 0.2;
        canvas.drawPath(
          Path()
            ..moveTo(p.x, p.y - size)
            ..quadraticBezierTo(p.x + k, p.y - k, p.x + size, p.y)
            ..quadraticBezierTo(p.x + k, p.y + k, p.x, p.y + size)
            ..quadraticBezierTo(p.x - k, p.y + k, p.x - size, p.y)
            ..quadraticBezierTo(p.x - k, p.y - k, p.x, p.y - size)
            ..close(),
          Paint()..color = snow.gold.withValues(alpha: a),
        );
      default:
        // A flake flutters: it swings a little as it drifts down.
        final double sway = math.sin(p.age * 5 + p.seed) * p.size * 0.9;
        final Offset c = at + Offset(sway, 0);
        final double a = p.alpha;
        canvas.drawCircle(
          c,
          p.size * 0.8,
          Paint()..color = snow.flake.withValues(alpha: 0.95 * a),
        );
    }
  }

  // A flurry down the whole window.
  static void _flurry(
    SkinFx fx,
    int count, {
    double over = 1.2,
    double life = 5,
  }) {
    final math.Random r = fx.random;
    final Size screen = fx.screen;
    for (int i = 0; i < count; i++) {
      final bool big = r.nextDouble() < 0.3;
      fx.emit(
        kind: big ? _clump : _flake,
        at: Offset(screen.width * r.nextDouble(), -12 - r.nextDouble() * 60),
        velocity: Offset(r.nextDouble() * 60 - 30, 120 + r.nextDouble() * 200),
        size: big ? 5 + r.nextDouble() * 5 : 2.4 + r.nextDouble() * 3,
        life: life,
        rotation: r.nextDouble() * 6.283,
        spin: r.nextDouble() * 6 - 3,
        gravity: big ? 0.5 : 0.16,
        drag: big ? 0.6 : 1.1,
        delay: r.nextDouble() * over,
      );
    }
  }

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    switch (occasion) {
      case SkinOccasion.entrySaved:
        _flurry(fx, 80, over: 0.9, life: 3.5);
        final math.Random r = fx.random;
        for (int i = 0; i < 9; i++) {
          fx.emit(
            kind: _glint,
            at: Offset(
              fx.screen.width * r.nextDouble(),
              fx.screen.height * (0.1 + 0.5 * r.nextDouble()),
            ),
            size: 4 + r.nextDouble() * 4,
            life: 0.9 + r.nextDouble() * 0.6,
            gravity: 0.05,
            delay: 0.15 + r.nextDouble() * 0.9,
          );
        }
      case SkinOccasion.launch:
        _flurry(fx, 36, over: 1.6);
      case SkinOccasion.themeChosen:
        // The slab of snow sheds these as it slides away.
        _flurry(fx, 110, over: 1.5);
    }
  }

  @override
  SkinOverlay? overlay(SkinOccasion occasion) =>
      occasion == SkinOccasion.themeChosen ? const _SnowOver() : null;

  // A thin drift along the top of the dial, outside its rim.
  @override
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) {
    final SnowColors snow = SnowColors.of(palette.brightness);
    final Offset c = disc.center;
    final double r = disc.width / 2;
    const double from = -math.pi * 0.84;
    const double to = -math.pi * 0.16;
    const int n = 48;
    final List<Offset> outer = <Offset>[];
    final List<Offset> inner = <Offset>[];
    for (int i = 0; i <= n; i++) {
      final double u = i / n;
      final double angle = from + (to - from) * u;
      final double taper = math.sqrt((math.min(u, 1 - u) * 5).clamp(0, 1));
      final double lump =
          0.35 +
          0.4 * (math.sin(u * 19) * 0.5 + 0.5) +
          0.25 * (math.sin(u * 47 + 1) * 0.5 + 0.5);
      // Snow piles straight up, so it is deepest at the crown.
      final double up = -math.sin(angle);
      final Offset dir = Offset(math.cos(angle), math.sin(angle));
      outer.add(c + dir * (r + 1) + Offset(0, -7 * lump * taper * up));
      inner.add(c + dir * (r - 1.5 * taper));
    }
    final Path path = Path()..moveTo(outer.first.dx, outer.first.dy);
    for (final Offset o in outer.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    for (final Offset o in inner.reversed) {
      path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas
      ..drawPath(path.shift(const Offset(0, 1.5)), Paint()..color = snow.shadow)
      ..drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(c.dx, c.dy - r - 8),
            Offset(c.dx, c.dy - r * 0.5),
            <Color>[snow.top, snow.foot],
          ),
      );
    if (snow.rim.a > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = snow.rim,
      );
    }
  }
}

// Picking Midwinter: a slab of snow slides down over the window with a
// lumpy leading edge, the theme changes under it, and it slides on off the
// foot of the window.
class _SnowOver extends SkinOverlay {
  const _SnowOver();

  @override
  Duration get duration => const Duration(milliseconds: 1700);

  @override
  Duration get swapAfter => const Duration(milliseconds: 520);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final SnowColors snow = SnowColors.of(palette.brightness);
    final double h = size.height + 80;
    // The leading edge reaches the foot at 0.28; the trailing edge leaves
    // the top at 0.46 and the foot at 1.
    final double lead = Curves.easeIn.transform((t / 0.28).clamp(0, 1)) * h;
    final double trail =
        Curves.easeInOutCubic.transform(((t - 0.46) / 0.54).clamp(0, 1)) * h -
        40;
    Path edge(double y, int seed, double depth) {
      final Path p = Path()..moveTo(0, y);
      const int n = 14;
      for (int i = 0; i < n; i++) {
        final double x0 = size.width * i / n;
        final double x1 = size.width * (i + 1) / n;
        final double bulge = depth * (0.35 + 0.65 * snowHash(seed, i));
        p.quadraticBezierTo((x0 + x1) / 2, y + bulge * 2, x1, y);
      }
      return p;
    }

    final Path slab = edge(lead, 3, 26)
      ..lineTo(size.width, trail)
      ..lineTo(0, trail)
      ..close();
    final Path top = edge(trail, 8, -14)
      ..lineTo(size.width, trail + 40)
      ..lineTo(0, trail + 40)
      ..close();
    canvas
      ..drawPath(slab.shift(const Offset(0, 10)), Paint()..color = snow.shadow)
      ..drawPath(
        Path.combine(PathOperation.union, slab, top),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, trail),
            Offset(0, lead + 40),
            <Color>[snow.top, snow.top, snow.foot],
            const <double>[0, 0.82, 1],
          ),
      );
  }
}

// A pushed page arrives as the app's pages do, and sinks the last few points
// into place like snow settling. The app's own transition does the rest,
// back gesture included.
class _SettleIn extends PageTransitionsBuilder {
  const _SettleIn();

  static const DialPageTransitionsBuilder _plain = DialPageTransitionsBuilder();
  static const DialPageTransitionsBuilder _swipe = DialPageTransitionsBuilder(
    backGesture: true,
  );

  @override
  Duration get transitionDuration => _plain.transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final bool settle =
        !MediaQuery.disableAnimationsOf(context) && !route.popGestureInProgress;
    return (Theme.of(context).platform == TargetPlatform.iOS ? _swipe : _plain)
        .buildTransitions<T>(
          route,
          context,
          animation,
          secondaryAnimation,
          SlideTransition(
            position: settle
                ? Tween<Offset>(
                    begin: const Offset(0, -0.014),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  )
                : const AlwaysStoppedAnimation<Offset>(Offset.zero),
            child: child,
          ),
        );
  }
}

// One place swept away: what is below the falling bank is still the old
// place, and the bank itself is a band of snow with a lumpy leading edge.
class _SnowSweep extends CustomPainter {
  _SnowSweep(this.t, this.outgoing, this.snow) : super(repaint: t);

  final Animation<double> t;
  final ui.Image outgoing;
  final SnowColors snow;

  @override
  void paint(Canvas canvas, Size size) {
    final double k = Curves.easeInOutCubic.transform(t.value);
    const double band = 26;
    final double y = -band + (size.height + band * 2) * k;
    Path edge(double at, double depth, int seed) {
      final Path p = Path()..moveTo(0, at);
      const int n = 9;
      for (int i = 0; i < n; i++) {
        final double x0 = size.width * i / n;
        final double x1 = size.width * (i + 1) / n;
        p.quadraticBezierTo(
          (x0 + x1) / 2,
          at + depth * (0.4 + 1.2 * snowHash(seed, i)),
          x1,
          at,
        );
      }
      return p;
    }

    final Path below = edge(y, 9, 5)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas
      ..save()
      ..clipPath(below)
      ..drawImageRect(
        outgoing,
        Offset.zero &
            Size(outgoing.width.toDouble(), outgoing.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.low,
      )
      ..restore();
    final Path bank = edge(y - band, -8, 9)
      ..lineTo(size.width, y)
      ..lineTo(0, y)
      ..close();
    final Path lower = edge(y, 9, 5)
      ..lineTo(size.width, y - band)
      ..lineTo(0, y - band)
      ..close();
    final Path snowBank = Path.combine(PathOperation.union, bank, lower);
    canvas
      ..drawPath(
        snowBank.shift(const Offset(0, 4)),
        Paint()..color = snow.shadow,
      )
      ..drawPath(
        snowBank,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, y - band - 8),
            Offset(0, y + 14),
            <Color>[snow.top, snow.top, snow.foot],
            <double>[0, 0.45, 1],
          ),
      );
  }

  @override
  bool shouldRepaint(_SnowSweep old) =>
      !identical(old.outgoing, outgoing) || old.snow != snow;
}
