import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoRouteTransitionMixin;
import 'package:tracker/design/skin_art/abyss/abyss_backdrop.dart';
import 'package:tracker/design/skin_art/abyss/abyss_chrome.dart';
import 'package:tracker/design/skin_art/abyss/abyss_dial_rim.dart';
import 'package:tracker/design/skin_art/abyss/abyss_motion.dart';
import 'package:tracker/design/skin_art/abyss/abyss_occasions.dart';
import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_press.dart';
import 'package:tracker/design/skin_art/abyss/abyss_sprites.dart';
import 'package:tracker/design/skin_art/abyss/abyss_transitions.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

// Abyss wired into the skin engine: the deep sea at night. Buttons glow from
// within and a press squishes them like a jelly, rings ripple out, bubbles
// stream up and the plankton in the backdrop answer in a spreading wave of
// light; cards are glass whose rims beat like a jellyfish bell; the dial's
// rim is a siphonophore; pages sink into the deep as the next rises; the
// theme floods in from the top; an entry saved blooms from the Log button.

// What a press and a save leave for the backdrop and the occasions to read:
// the plankton wave's sources, and where the Log button was last seen. Kept
// here because the engine hands a press only to the skin.
abstract final class AbyssLive {
  static final Stopwatch _clock = Stopwatch()..start();
  static final List<({Offset at, double start, double strength})> _pulses =
      <({Offset at, double start, double strength})>[];

  static double get now => _clock.elapsedMicroseconds / 1e6;

  // The Log button's centre in window coordinates, once it has been pressed.
  static Offset? logAt;

  static void pulse(Offset at, {double strength = 1}) {
    _pulses.removeWhere(
      (({Offset at, double start, double strength}) p) =>
          now - p.start > AbyssPulse.lifetime,
    );
    if (_pulses.length >= 6) _pulses.removeAt(0);
    _pulses.add((at: at, start: now, strength: strength));
  }

  // The live pulses on a layer clock reading [t], written into [into].
  static List<AbyssPulse> pulsesAt(double t, List<AbyssPulse> into) {
    into.clear();
    final double n = now;
    for (final ({Offset at, double start, double strength}) p in _pulses) {
      final double age = n - p.start;
      if (age < AbyssPulse.lifetime) {
        into.add(AbyssPulse(p.at, t - age, strength: p.strength));
      }
    }
    return into;
  }

  // Makes every texture the theme draws, so its first frame does no work.
  static void prewarm() {
    AbyssSprites.atlas;
    AbyssSprites.caustics;
    AbyssSprites.beam;
    AbyssBackdropArt.prewarm();
  }
}

// Particle kinds.
const int _bubble = 0;
const int _spark = 1;
const int _bloom = 2;

class AbyssSkin extends Skin {
  const AbyssSkin();

  static const Set<SkinPart> _dressed = <SkinPart>{
    SkinPart.filledButton,
    SkinPart.outlinedButton,
    SkinPart.trainFilled,
    SkinPart.trainOutline,
    SkinPart.trainQuiet,
    SkinPart.card,
    SkinPart.tile,
    SkinPart.pill,
    SkinPart.circleButton,
    SkinPart.placeBar,
    SkinPart.placeButton,
    SkinPart.logButton,
    SkinPart.sheet,
    SkinPart.dial,
    SkinPart.chip,
    SkinPart.textButton,
    SkinPart.iconButton,
    SkinPart.row,
    SkinPart.strip,
    SkinPart.fanTile,
    SkinPart.themeTile,
  };

  @override
  bool skins(SkinPart part) => _dressed.contains(part);

  @override
  EdgeInsets get buttonRoom => const EdgeInsets.fromLTRB(6, 6, 6, 6);

  @override
  Duration get pressSpan => AbyssPress.rippleDuration;

  // Card rims beat, the bar's waterline shimmers, the Log button's chain of
  // lights turns.
  @override
  bool animates(SkinPart part) =>
      part == SkinPart.card ||
      part == SkinPart.tile ||
      part == SkinPart.placeBar ||
      part == SkinPart.logButton;

  // The backdrop's rate, so these add no frame of their own; the bar's
  // shimmer takes half a minute to cross.
  @override
  int ambientFps(SkinPart part) => part == SkinPart.placeBar ? 6 : 12;

  @override
  SkinHaptic haptic(SkinPart part) => switch (part) {
    SkinPart.pill || SkinPart.placeButton => SkinHaptic.selection,
    _ => SkinHaptic.light,
  };

  // Particles are buoyant or neutral: each sets its own share of this.
  @override
  SkinPhysics get physics => const SkinPhysics(gravity: 80);

  @override
  SkinLayer get backdrop => const _Deep();

  @override
  SkinLayer get veil => const _Veil();

  @override
  PageTransitionsBuilder get pageTransitions => const _SinkAndRise();

  @override
  Duration get placeSwitchDuration => AbyssTransitions.placeDuration;

  @override
  SkinPlaceSwitch get placeSwitch =>
      (BuildContext context, Animation<double> t, Widget child) =>
          _PlaceRise(t: t, child: child);

  // The place left sinks and dims into the deep as the next one rises, a
  // curtain of plankton lighting across between them.
  @override
  SkinPlaceReveal get placeReveal =>
      (
        BuildContext context,
        Animation<double> t,
        Widget incoming,
        ui.Image outgoing,
      ) => _PlaceReveal(t: t, outgoing: outgoing, child: incoming);

  static bool _button(SkinPart p) =>
      p == SkinPart.filledButton ||
      p == SkinPart.outlinedButton ||
      p == SkinPart.trainFilled ||
      p == SkinPart.trainOutline ||
      p == SkinPart.trainQuiet;

  static bool _poolsOnPress(SkinPart p) =>
      p == SkinPart.card ||
      p == SkinPart.tile ||
      p == SkinPart.row ||
      p == SkinPart.chip ||
      p == SkinPart.pill ||
      p == SkinPart.placeButton ||
      p == SkinPart.sheet ||
      p == SkinPart.strip ||
      p == SkinPart.themeTile ||
      p == SkinPart.trainQuiet;

  static bool _glass(SkinPart p) =>
      p == SkinPart.card || p == SkinPart.tile || p == SkinPart.sheet;

  // A Material button in a colour of the call site's own (a destructive
  // one) keeps that colour and takes no glow.
  static bool _ownFill(SkinSurface s) =>
      s.part == SkinPart.filledButton &&
      s.fill != null &&
      s.fill != s.palette.accent;

  static double _press(SkinSurface s) =>
      s.sincePress.isInfinite ? 0 : AbyssPress.glow(s.sincePress);

  // ---- Chrome -------------------------------------------------------------

  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    if (s.clipped) return;
    final double p = _press(s);
    switch (s.part) {
      case SkinPart.filledButton || SkinPart.trainFilled:
        if (!s.disabled && !_ownFill(s)) {
          AbyssSprites.drawRim(
            canvas,
            s.rrect,
            AbyssPalette.glow,
            0.34 + 0.5 * p,
            _scratch,
          );
        }
      case SkinPart.outlinedButton || SkinPart.trainOutline:
        if (!s.disabled) {
          AbyssSprites.drawRim(
            canvas,
            s.rrect,
            AbyssPalette.glow,
            0.14 + 0.5 * p,
            _scratch,
          );
        }
      case SkinPart.card || SkinPart.tile || SkinPart.sheet:
        final double beat = s.part == SkinPart.sheet ? 0.4 : _beat(s);
        AbyssSprites.drawRim(
          canvas,
          s.part == SkinPart.sheet
              ? RRect.fromRectAndRadius(
                  Rect.fromLTWH(
                    s.rect.left,
                    s.rect.top,
                    s.rect.width,
                    s.radius * 2 + 10,
                  ),
                  Radius.circular(s.radius),
                )
              : s.rrect,
          AbyssPalette.glow,
          0.1 + 0.32 * beat + 0.3 * p + 0.6 * _appear(s),
          _scratch,
        );
      case SkinPart.circleButton:
        if (!s.disabled) {
          AbyssChrome.glowOval(
            canvas,
            Rect.fromCircle(
              center: s.rect.center,
              radius: s.rect.shortestSide * 1.05,
            ),
            AbyssPalette.glow,
            0.14 + 0.35 * p,
          );
        }
      case SkinPart.logButton:
        final double beat = bellBeat(s.time / 3.2);
        AbyssChrome.glowOval(
          canvas,
          Rect.fromCircle(
            center: s.rect.center,
            radius: s.rect.shortestSide * (1.25 + 0.15 * beat),
          ),
          AbyssPalette.glow,
          0.42 + 0.15 * beat + 0.3 * p,
        );
      case SkinPart.strip:
        AbyssSprites.drawRim(
          canvas,
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              s.rect.left,
              s.rect.top,
              s.rect.width,
              s.radius * 2 + 10,
            ),
            Radius.circular(s.radius),
          ),
          AbyssPalette.glow,
          0.3 + 0.3 * p,
          _scratch,
        );
      case SkinPart.fanTile:
        // Each wedge opens on a soft bloom of light behind it.
        AbyssChrome.glowOval(
          canvas,
          Rect.fromCenter(
            center: s.rect.center,
            width: s.rect.width * 1.1,
            height: s.rect.height * 1.1,
          ),
          AbyssPalette.glow,
          0.16 + 0.04 * ((s.index ?? 0) % 3) + 0.35 * p,
        );
      case SkinPart.themeTile:
        if (s.selected) {
          AbyssSprites.drawRim(
            canvas,
            s.rrect,
            AbyssPalette.glow,
            0.45 + 0.3 * p,
            _scratch,
          );
        }
      case SkinPart.placeButton || SkinPart.pill || SkinPart.chip:
        if (s.selected) {
          AbyssChrome.glowOval(
            canvas,
            s.rect.inflate(s.rect.shortestSide * 0.35),
            AbyssPalette.glow,
            0.2 + 0.3 * p,
          );
        }
      default:
        break;
    }
  }

  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    if (s.clipped) {
      Skin.paintPlainBody(canvas, s);
      return;
    }
    switch (s.part) {
      case SkinPart.filledButton:
        // A colour of the call site's own (a destructive button) keeps it.
        if (!s.disabled && _ownFill(s)) {
          Skin.paintPlainBody(canvas, s);
          return;
        }
        AbyssChrome.luminousBody(
          canvas,
          s.rrect,
          press: _press(s),
          disabled: s.disabled,
        );
      case SkinPart.outlinedButton:
        AbyssChrome.glassBody(canvas, s.rrect, disabled: s.disabled);
      default:
        Skin.paintPlainBody(canvas, s);
    }
  }

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    final double p = _press(s);
    final Offset? touch = s.touch;
    switch (s.part) {
      case SkinPart.card || SkinPart.tile:
        AbyssChrome.rimRun(
          canvas,
          s.rrect,
          s.time,
          s.seed,
          press: math.max(p, _appear(s)),
        );
      case SkinPart.chip:
        if (s.selected) AbyssChrome.glowEdge(canvas, s.rrect, 0.55 + 0.35 * p);
      case SkinPart.textButton || SkinPart.iconButton:
        // Nothing at rest; a press lights a pool inside the control's shape.
        if (p > 0 && !s.disabled) {
          AbyssChrome.glowOval(
            canvas,
            s.rect.inflate(s.rect.shortestSide * 0.1),
            AbyssPalette.glow,
            0.34 * p,
          );
        }
      case SkinPart.sheet || SkinPart.strip:
        AbyssChrome.sheetEdge(canvas, s.rect, s.radius, s.time);
      case SkinPart.themeTile:
        if (s.selected) AbyssChrome.glowEdge(canvas, s.rrect, 0.8);
      case SkinPart.fanTile:
        // Each wedge's edge catches the light; a press lights it from
        // within where the finger is, kept inside the wedge.
        final Path? wedge = s.shape;
        if (wedge != null) {
          _fanEdge.color = AbyssPalette.glowPale.withValues(
            alpha: 0.28 + 0.4 * p,
          );
          canvas.drawPath(wedge, _fanEdge);
          if (p > 0 && touch != null) {
            canvas.save();
            canvas.clipPath(wedge);
            AbyssChrome.glowOval(
              canvas,
              Rect.fromCircle(center: touch, radius: s.rect.shortestSide * 0.6),
              AbyssPalette.glowPale,
              0.3 * p,
            );
            canvas.restore();
          }
        } else if (p > 0 && touch != null) {
          AbyssChrome.glowOval(
            canvas,
            Rect.fromCircle(center: touch, radius: s.rect.shortestSide * 0.45),
            AbyssPalette.glowPale,
            0.3 * p,
          );
        }
      case SkinPart.outlinedButton || SkinPart.trainOutline:
        if (!s.disabled) {
          AbyssChrome.glowEdge(canvas, s.rrect, 0.6 + 0.35 * p);
        }
      case SkinPart.filledButton || SkinPart.trainFilled:
        if (s.part == SkinPart.trainFilled && !s.disabled) {
          AbyssChrome.innerLight(canvas, s.rrect, press: p);
        }
        if (!s.disabled && !_ownFill(s)) {
          AbyssChrome.glowEdge(
            canvas,
            s.rrect,
            0.25 + 0.5 * p,
            color: AbyssPalette.glowPale,
          );
        }
      case SkinPart.circleButton:
        if (!s.disabled) {
          AbyssChrome.photophore(canvas, s.rect, press: p);
        }
      case SkinPart.logButton:
        AbyssChrome.logChain(
          canvas,
          s.rect.center,
          s.rect.shortestSide,
          t: s.time,
          press: p,
        );
      case SkinPart.placeBar:
        AbyssChrome.waterline(canvas, s.rect, s.time);
      default:
        break;
    }
    // Surfaces with no glow of their own light from within where pressed.
    if (p > 0 && !s.disabled && touch != null && _poolsOnPress(s.part)) {
      canvas.save();
      canvas.clipRRect(s.rrect);
      final double r = math.min(140, math.max(s.rect.shortestSide, 60));
      AbyssChrome.glowOval(
        canvas,
        Rect.fromCircle(center: touch, radius: r),
        AbyssPalette.glow,
        0.3 * p,
      );
      canvas.restore();
    }
    // The ripple from the touch, over every pressed control.
    // A wedge of the fan is the habit's own colour: it takes the light
    // from within, not the rings' dark troughs.
    if (touch != null &&
        s.sincePress.isFinite &&
        !s.disabled &&
        s.part != SkinPart.fanTile) {
      AbyssPress.ripple(
        canvas,
        s.rrect,
        touch,
        s.sincePress / (AbyssPress.rippleDuration.inMicroseconds / 1e6),
        reach: s.clipped || _button(s.part) ? 0.3 : 1,
      );
    }
  }

  static final Paint _scratch = Paint();
  static final Paint _fanEdge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeJoin = StrokeJoin.round;

  // A card's rim catches with a flash the first time it shows.
  @override
  Duration appearSpan(SkinPart part) =>
      part == SkinPart.card || part == SkinPart.tile
      ? const Duration(milliseconds: 900)
      : Duration.zero;

  static double _appear(SkinSurface s) =>
      s.sinceShown.isFinite ? flash(s.sinceShown, decay: 0.3) : 0;

  static double _beat(SkinSurface s) =>
      bellBeat(s.time / 5.6 + abyssHash(s.seed, 71));

  // The control gives under the finger and springs back like a jelly.
  @override
  Matrix4? pressTransform(SkinSurface s) {
    final double t = s.sincePress;
    if (t > AbyssPress.squishDuration.inMicroseconds / 1e6) return null;
    if (_glass(s.part) || s.part == SkinPart.placeButton) {
      // Big surfaces barely give.
      final double give = math.exp(-t * 14) * smoothstep(0, 0.05, t) * 0.012;
      final Offset c = s.rect.center;
      return Matrix4.identity()
        ..translateByDouble(c.dx, c.dy, 0, 1)
        ..scaleByDouble(1 - give, 1 - give, 1, 1)
        ..translateByDouble(-c.dx, -c.dy, 0, 1);
    }
    final ({double sx, double sy}) q = AbyssPress.squish(t);
    final Offset c = s.rect.center;
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(q.sx, q.sy, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }

  // The undo bar: dark glass with a lit rim, its words in pale light.
  @override
  SkinBar undoBar(DialPalette palette) => const SkinBar(
    fill: Color(0xFF0B2533),
    ink: AbyssPalette.glowPale,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
      side: BorderSide(color: Color(0x995CF6E6)),
    ),
  );

  // ---- Presses and particles ---------------------------------------------

  @override
  void onPress(SkinPress press, SkinFx fx) {
    if (press.part == SkinPart.logButton) AbyssLive.logAt = press.rect.center;
    AbyssLive.pulse(press.touch, strength: _glass(press.part) ? 0.6 : 1);
    if (fx.still) return;
    final math.Random r = fx.random;
    final Rect rect = press.rect;
    final bool small =
        press.part == SkinPart.placeButton || press.part == SkinPart.pill;
    final int bubbles = small ? 3 : (4 + rect.width / 45).clamp(4, 10).round();
    for (int i = 0; i < bubbles; i++) {
      final double spread =
          (r.nextDouble() - 0.5) *
          math.min(rect.width * 0.9, i < bubbles * 0.6 ? 60 : rect.width);
      fx.emit(
        kind: _bubble,
        at: Offset(
          (press.touch.dx + spread).clamp(rect.left + 6, rect.right - 6),
          rect.top + rect.height * 0.3 * r.nextDouble(),
        ),
        velocity: Offset(
          (r.nextDouble() - 0.5) * 18,
          -(34 + 56 * r.nextDouble()),
        ),
        size: 2.4 + 4.2 * math.pow(r.nextDouble(), 1.6).toDouble(),
        life: 1.1 + 1.0 * r.nextDouble(),
        gravity: -0.9,
        delay: r.nextDouble() * 0.25,
        color: Color.lerp(
          AbyssPalette.glowPale,
          AbyssPalette.glow,
          r.nextDouble() * 0.6,
        ),
      );
    }
    if (small) return;
    // Plankton just outside the control, catching as the wave reaches them.
    for (int i = 0; i < 14; i++) {
      final double a = r.nextDouble() * math.pi * 2;
      final double reach = 14 + 60 * math.pow(r.nextDouble(), 0.8).toDouble();
      final Offset at = Offset(
        rect.center.dx + math.cos(a) * (rect.width / 2 + reach),
        rect.center.dy + math.sin(a) * (rect.height / 2 + reach),
      );
      fx.emit(
        kind: _spark,
        at: at,
        velocity: Offset((r.nextDouble() - 0.5) * 6, -4 - 6 * r.nextDouble()),
        size: 1.8 + 2 * r.nextDouble(),
        life: 1.4 + 0.8 * r.nextDouble(),
        gravity: 0,
        delay: (at - press.touch).distance / 520,
        color: r.nextDouble() < 0.12
            ? AbyssPalette.magenta
            : (r.nextDouble() < 0.5 ? AbyssPalette.glow : AbyssPalette.teal),
      );
    }
  }

  static final Paint _sprite = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  static final Map<int, ColorFilter> _tints = <int, ColorFilter>{};

  static void _dot(
    Canvas canvas,
    Rect src,
    Offset at,
    double size,
    Color c,
    double alpha,
  ) {
    if (alpha <= 0.01) return;
    final int key = c.toARGB32() | 0xFF000000;
    _sprite
      ..colorFilter = _tints[key] ??= ColorFilter.mode(
        Color(key),
        BlendMode.modulate,
      )
      ..color = Color.fromRGBO(255, 255, 255, clamp01(alpha));
    canvas.drawImageRect(
      AbyssSprites.atlas,
      src,
      Rect.fromCircle(center: at, radius: size / 2),
      _sprite,
    );
  }

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    final double age = p.age;
    switch (p.kind) {
      case _bubble:
        // Rocking as it rises; it swells and pops at the end.
        final double rock =
            math.sin(age * (7 + p.seed % 4) + p.seed) *
            (1.5 + 2.5 * math.sqrt(math.max(0, age)));
        final Offset at = Offset(p.x + rock, p.y);
        final double pop = smoothstep(0.86, 1, p.t);
        final double s = p.size * (1 + 0.25 * p.t + 0.6 * pop);
        final double a = smoothstep(0, 0.08, age) * (1 - pop);
        _dot(
          canvas,
          AbyssSprites.glowSrc,
          at,
          s * 3.4,
          AbyssPalette.glow,
          0.22 * a,
        );
        _dot(canvas, AbyssSprites.bubbleSrc, at, s * 2.2, p.color, 0.9 * a);
      case _spark:
        final double f = flash(age, decay: p.life * 0.35) * (1 - p.t);
        final Offset at = Offset(p.x, p.y);
        _dot(canvas, AbyssSprites.glowSrc, at, p.size * 9, p.color, 0.5 * f);
        _dot(
          canvas,
          AbyssSprites.coreSrc,
          at,
          p.size * 1.6,
          Color.lerp(p.color, AbyssPalette.glowPale, 0.6)!,
          f,
        );
      default:
        final double tw = 0.75 + 0.25 * math.sin(age * 11 + p.seed);
        final double f =
            smoothstep(0, 0.05, age) * (1 - smoothstep(0.45, 1, p.t)) * tw;
        final Offset at = Offset(p.x, p.y);
        _dot(canvas, AbyssSprites.glowSrc, at, p.size * 8, p.color, 0.7 * f);
        _dot(
          canvas,
          AbyssSprites.coreSrc,
          at,
          p.size * 1.5,
          Color.lerp(p.color, AbyssPalette.glowPale, 0.55)!,
          f,
        );
    }
  }

  // ---- Moments ------------------------------------------------------------

  static Offset _logAt(Size screen, [SkinOccasionContext? where]) =>
      where?.origin ??
      where?.logButton?.center ??
      AbyssLive.logAt ??
      Offset(screen.width / 2, screen.height - 64);

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    AbyssLive.prewarm();
    final math.Random r = fx.random;
    final Size screen = fx.screen;
    switch (occasion) {
      case SkinOccasion.entrySaved:
        final Offset origin = _logAt(screen, fx.where);
        AbyssLive.pulse(origin, strength: 1.4);
        for (int i = 0; i < 80; i++) {
          final double a =
              -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.5;
          final double speed =
              170 + 430 * math.pow(r.nextDouble(), 0.7).toDouble();
          final double c = r.nextDouble();
          fx.emit(
            kind: _bloom,
            at: origin,
            velocity: Offset(math.cos(a), math.sin(a)) * speed,
            size: 2.2 + 3.4 * math.pow(r.nextDouble(), 1.5).toDouble(),
            life: 1.5 + 1.3 * r.nextDouble(),
            gravity: -0.4,
            drag: 1.7,
            delay: r.nextDouble() * 0.12,
            color: c < 0.1
                ? AbyssPalette.magenta
                : (c < 0.18
                      ? AbyssPalette.violet
                      : (c < 0.4 ? AbyssPalette.teal : AbyssPalette.glow)),
          );
        }
      case SkinOccasion.launch:
        // Stray cells kindle in the dark before anything else.
        for (int i = 0; i < 28; i++) {
          fx.emit(
            kind: _spark,
            at: Offset(
              screen.width * r.nextDouble(),
              screen.height * r.nextDouble(),
            ),
            velocity: Offset(0, -4 - 6 * r.nextDouble()),
            size: 2 + 2 * r.nextDouble(),
            life: 1.8,
            gravity: 0,
            delay: 0.05 + 1.3 * r.nextDouble(),
            color: r.nextDouble() < 0.1
                ? AbyssPalette.magenta
                : AbyssPalette.glow,
          );
        }
      case SkinOccasion.themeChosen:
        // Bubbles left behind by the flood, rising as the deep clears.
        for (int i = 0; i < 46; i++) {
          fx.emit(
            kind: _bubble,
            at: Offset(
              screen.width * r.nextDouble(),
              screen.height * (0.3 + 0.75 * r.nextDouble()),
            ),
            velocity: Offset(0, -(40 + 80 * r.nextDouble())),
            size: 2.4 + 5 * math.pow(r.nextDouble(), 1.6).toDouble(),
            life: 1.4 + 0.9 * r.nextDouble(),
            gravity: -1.2,
            delay: 1.05 + 0.5 * r.nextDouble(),
            color: AbyssPalette.glowPale,
          );
        }
    }
  }

  @override
  SkinOverlay? overlayAt(SkinOccasion occasion, SkinOccasionContext where) =>
      switch (occasion) {
        SkinOccasion.launch => _LightsOn(where),
        SkinOccasion.themeChosen => const _Flood(),
        SkinOccasion.entrySaved => _BloomFlash(
          where.origin ?? where.logButton?.center ?? AbyssLive.logAt,
        ),
      };

  // ---- The Day Dial -------------------------------------------------------

  static final AbyssDialRim _rim = AbyssDialRim();

  // The rim as a siphonophore: crests of light chase round it while the dial
  // is on screen; held at one moment under reduce motion.
  @override
  bool get animatesDial => true;

  @override
  int get dialFps => 12;

  @override
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) => _rim.paint(
    canvas,
    disc.center,
    disc.width / 2 + 6,
    t: still ? 7.3 : 7.3 + time,
  );
}

// ---- Layers -----------------------------------------------------------------

class _Deep extends SkinLayer {
  const _Deep();

  static final AbyssBackdropArt _art = AbyssBackdropArt();
  static final List<AbyssPulse> _pulses = <AbyssPulse>[];

  @override
  bool get animated => true;

  // The near snow falls 20 points a second.
  @override
  int get fps => 12;

  @override
  bool get hasStatic => true;

  // Two smooth gradients.
  @override
  double get bakeScale => 0.5;

  @override
  void paintStatic(Canvas canvas, Size size, SkinLayerState state) =>
      AbyssBackdropArt.paintWater(canvas, size);

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) => _art.paint(
    canvas,
    size,
    state.time,
    pulses: state.still
        ? const <AbyssPulse>[]
        : AbyssLive.pulsesAt(state.time, _pulses),
    creatures: !state.still,
    water: false,
  );
}

class _Veil extends SkinLayer {
  const _Veil();

  static final AbyssVeilArt _art = AbyssVeilArt(floor: false);

  @override
  bool get animated => true;

  // Five wide glows drifting at most 5 points a second.
  @override
  int get fps => 6;

  @override
  bool get hasStatic => true;

  @override
  double get bakeScale => 0.5;

  @override
  void paintStatic(Canvas canvas, Size size, SkinLayerState state) =>
      AbyssVeilArt.paintVignette(canvas, size, floor: false);

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _art.paint(canvas, size, state.time, vignette: false);
}

// ---- Transitions ------------------------------------------------------------

// Abyss's own sink and rise, with no fade-through (its scaled page would
// leave a band of bare ground round the page). On iOS the page also goes
// back on a drag from the left edge, as the app's own builder does it: the
// edge detector is reachable only through CupertinoRouteTransitionMixin, so
// its slide stays in the tree, still at rest and driven only while a swipe
// moves the page; the sink and rise stand aside meanwhile. Under reduce
// motion a page fades in over the app's short fade.
class _SinkAndRise extends PageTransitionsBuilder {
  const _SinkAndRise();

  static final Curve _reduced = Interval(
    0,
    DialMotion.reducedFade.inMicroseconds /
        AbyssTransitions.pageDuration.inMicroseconds,
  );

  @override
  Duration get transitionDuration => AbyssTransitions.pageDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    final bool swiping = route.popGestureInProgress;
    Widget posed(Animation<double> a, Animation<double> b) => reduced
        ? FadeTransition(
            opacity: CurvedAnimation(parent: a, curve: _reduced),
            child: child,
          )
        : _Posed(
            t: b,
            pose: AbyssTransitions.pageOld,
            child: _Posed(
              t: a,
              pose: AbyssTransitions.pageNew,
              ripple: true,
              child: child,
            ),
          );
    if (Theme.of(context).platform != TargetPlatform.iOS ||
        route.fullscreenDialog) {
      return posed(animation, secondaryAnimation);
    }
    return IgnorePointer(
      ignoring:
          reduced && !swiping && animation.status == AnimationStatus.reverse,
      child: CupertinoRouteTransitionMixin.buildPageTransitions<T>(
        route,
        context,
        swiping ? animation : kAlwaysCompleteAnimation,
        swiping && !reduced ? secondaryAnimation : kAlwaysDismissedAnimation,
        posed(
          swiping ? kAlwaysCompleteAnimation : animation,
          swiping ? kAlwaysDismissedAnimation : secondaryAnimation,
        ),
      ),
    );
  }
}

class _Posed extends AnimatedWidget {
  const _Posed({
    required Animation<double> t,
    required this.pose,
    required this.child,
    this.ripple = false,
  }) : super(listenable: t);

  final AbyssScreenPose Function(double p, Size size) pose;
  final bool ripple;
  final Widget child;

  // The same widgets at rest as in motion, so a page is never remounted
  // when a transition starts or ends.
  @override
  Widget build(BuildContext context) {
    final double raw = (listenable as Animation<double>).value;
    final bool moving = raw > 0 && raw < 1;
    // At rest the page is plain: an old page before it sinks, a new one
    // once it has risen.
    final double p = moving ? raw : (ripple ? 1 : 0);
    final Size size = MediaQuery.sizeOf(context);
    final AbyssScreenPose q = pose(p, size);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Behind a page in motion, the deep at the same depth, so nothing
        // but water shows round a sinking page or above a rising one.
        IgnorePointer(
          child: CustomPaint(
            painter: moving ? _DeepFill(q, rising: ripple) : null,
          ),
        ),
        Transform(
          transform: Matrix4.identity()
            ..translateByDouble(
              size.width / 2 + q.dx,
              size.height / 2 + q.dy,
              0,
              1,
            )
            ..scaleByDouble(q.scale, q.scale, 1, 1)
            ..translateByDouble(-size.width / 2, -size.height / 2, 0, 1),
          child: Opacity(
            opacity: q.opacity.clamp(0, 1),
            child: CustomPaint(
              foregroundPainter: _DepthPainter(
                q.dim,
                ripple && moving ? p : -1,
              ),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class _DeepFill extends CustomPainter {
  _DeepFill(this.q, {required this.rising});

  final AbyssScreenPose q;
  // Under a rising page the water shows only where the page is not yet,
  // and only as much as the page itself shows, so the sinking page beneath
  // stays in view until the new one covers it.
  final bool rising;
  static final AbyssBackdropArt _art = AbyssBackdropArt();
  static final Paint _layer = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect all = Offset.zero & size;
    if (!rising) {
      _art.paint(canvas, size, AbyssLive.now, creatures: false);
      AbyssTransitions.depth(canvas, all, q.dim);
      return;
    }
    final double a = q.opacity.clamp(0, 1);
    if (a <= 0.01) return;
    final Rect page = Rect.fromCenter(
      center: Offset(size.width / 2 + q.dx, size.height / 2 + q.dy),
      width: size.width * q.scale,
      height: size.height * q.scale,
    );
    _layer.color = Color.fromRGBO(0, 0, 0, a);
    final double t = AbyssLive.now;
    // A layer for each strip of water round the page, not one the size of
    // the window that the page then covers.
    final double top = page.top.clamp(0, size.height);
    final double bottom = page.bottom.clamp(top, size.height);
    for (final Rect strip in <Rect>[
      Rect.fromLTRB(0, 0, size.width, top),
      Rect.fromLTRB(0, bottom, size.width, size.height),
      Rect.fromLTRB(0, top, page.left.clamp(0, size.width), bottom),
      Rect.fromLTRB(page.right.clamp(0, size.width), top, size.width, bottom),
    ]) {
      if (strip.isEmpty) continue;
      canvas.save();
      canvas.clipRect(strip);
      canvas.saveLayer(strip, _layer);
      _art.paint(canvas, size, t, creatures: false);
      AbyssTransitions.depth(canvas, strip, q.dim);
      canvas.restore();
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DeepFill old) => true;
}

class _DepthPainter extends CustomPainter {
  const _DepthPainter(this.dim, this.ripple);

  final double dim;
  final double ripple;

  @override
  void paint(Canvas canvas, Size size) {
    AbyssTransitions.depth(canvas, Offset.zero & size, dim);
    if (ripple >= 0) AbyssTransitions.pageRipple(canvas, size, ripple);
  }

  @override
  bool shouldRepaint(_DepthPainter old) =>
      old.dim != dim || old.ripple != ripple;
}

// The engine animates only the place arriving; it rises out of the murk as
// a curtain of plankton lights across the window.
class _PlaceRise extends AnimatedWidget {
  const _PlaceRise({required Animation<double> t, required this.child})
    : super(listenable: t);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double p = (listenable as Animation<double>).value;
    if (p >= 1) return child;
    final AbyssScreenPose q = AbyssTransitions.placeNew(
      p,
      MediaQuery.sizeOf(context),
      1,
    );
    return Transform.translate(
      offset: Offset(0, q.dy),
      child: Opacity(
        opacity: q.opacity.clamp(0, 1),
        child: CustomPaint(
          foregroundPainter: _SweepPainter(p, ripple: true),
          child: child,
        ),
      ),
    );
  }
}

class _SweepPainter extends CustomPainter {
  const _SweepPainter(this.p, {this.ripple = false});

  final double p;
  final bool ripple;

  @override
  void paint(Canvas canvas, Size size) {
    AbyssTransitions.placeSweep(canvas, size, p, 1);
    if (ripple) AbyssTransitions.placeRipple(canvas, size, p);
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.p != p;
}

class _PlaceReveal extends AnimatedWidget {
  const _PlaceReveal({
    required Animation<double> t,
    required this.outgoing,
    required this.child,
  }) : super(listenable: t);

  final ui.Image outgoing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double p = (listenable as Animation<double>).value;
    if (p >= 1) return child;
    final Size size = MediaQuery.sizeOf(context);
    final AbyssScreenPose q = AbyssTransitions.placeNew(p, size, 1);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IgnorePointer(
          child: CustomPaint(painter: _OutgoingPainter(outgoing, p)),
        ),
        Transform.translate(
          offset: Offset(q.dx, q.dy),
          child: Opacity(opacity: q.opacity.clamp(0, 1), child: child),
        ),
        IgnorePointer(
          child: CustomPaint(painter: _SweepPainter(p, ripple: true)),
        ),
      ],
    );
  }
}

class _OutgoingPainter extends CustomPainter {
  _OutgoingPainter(this.image, this.p);

  final ui.Image image;
  final double p;
  static final Paint _paint = Paint()..filterQuality = FilterQuality.low;

  @override
  void paint(Canvas canvas, Size size) {
    final AbyssScreenPose q = AbyssTransitions.placeOld(p, size, 1);
    if (q.opacity <= 0) return;
    canvas.save();
    canvas.translate(size.width / 2 + q.dx, size.height / 2 + q.dy);
    canvas.scale(q.scale);
    canvas.translate(-size.width / 2, -size.height / 2);
    _paint.color = Color.fromRGBO(0, 0, 0, q.opacity.clamp(0, 1));
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      _paint,
    );
    // The deep closing over it, only where it is.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = const Color(
          0xFF010812,
        ).withValues(alpha: (q.dim * q.opacity).clamp(0, 1)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OutgoingPainter old) =>
      old.p != p || !identical(old.image, image);
}

// ---- Overlays ---------------------------------------------------------------

// Launch: dark, then the lights come on one by one: the dial, the cards, the
// Log button and the bar, each catching where Today keeps it.
class _LightsOn extends SkinOverlay {
  const _LightsOn(this.where);

  final SkinOccasionContext where;

  @override
  Duration get duration => AbyssLaunch.duration;

  // The dial, then the cards between it and the bar, the Log button and the
  // bar, where they are; a fixed guess at Today only where the engine has
  // none.
  List<Rect> _anchors(Size size) {
    final double w = size.width, h = size.height;
    final Rect dial =
        where.dial ??
        Rect.fromCenter(
          center: Offset(w / 2, h * 0.3),
          width: w * 0.7,
          height: w * 0.7,
        );
    final Rect bar = where.placeBar ?? Rect.fromLTWH(0, h - 96, w, 96);
    final Rect log =
        where.logButton ??
        Rect.fromCenter(
          center: Offset(w / 2, bar.top + 30),
          width: 56,
          height: 56,
        );
    final double top = dial.bottom + 8, bottom = bar.top - 8;
    return <Rect>[
      dial,
      if (bottom - top > 60) ...<Rect>[
        Rect.fromLTRB(16, top, w - 16, (top + bottom) / 2),
        Rect.fromLTRB(16, (top + bottom) / 2, w - 16, bottom),
      ],
      log,
      bar,
    ];
  }

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      AbyssLaunch.paint(canvas, size, t, _anchors(size));
}

// Picking Abyss: a waterline sweeps down with a refracting edge, the deep
// filling the window above it; the theme changes once the water covers
// everything, and the water clears to show it.
class _Flood extends SkinOverlay {
  const _Flood();

  static final AbyssBackdropArt _art = AbyssBackdropArt(seed: 3);
  static final Path _clip = Path();
  static final Paint _layer = Paint();

  // The fall takes this much of the overlay; the rest is the clearing.
  static const double _fall = 0.58;

  @override
  Duration get duration => const Duration(milliseconds: 2000);

  @override
  Duration get swapAfter => Duration(milliseconds: (2000 * _fall).round() + 20);

  // How much of the page the deep hides: it sinks out of sight but never
  // vanishes, so nothing is wiped away and nothing pops back.
  static const double _depth = 0.74;

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final double secs = t * 2;
    final Rect all = Offset.zero & size;
    if (t < _fall) {
      final double p = t / _fall;
      AbyssFlood.paintShadow(canvas, size, p);
      // The layer is only as tall as the water has come.
      final Rect above = AbyssFlood.above(
        p,
        size,
        _clip,
      ).getBounds().intersect(all);
      canvas.save();
      canvas.clipPath(_clip);
      // Deeper the longer the water has stood: the page sinks under it.
      final double y = AbyssFlood.level(p, size);
      _layer.color = Color.fromRGBO(
        0,
        0,
        0,
        _depth * (0.75 + 0.25 * clamp01(y / size.height)),
      );
      canvas.saveLayer(above, _layer);
      _art.paint(canvas, size, secs, creatures: false);
      canvas.restore();
      canvas.restore();
      AbyssFlood.paintEdge(canvas, size, p);
      return;
    }
    // The theme has changed under the water, which clears from it.
    final double c = (t - _fall) / (1 - _fall);
    final double fade = _depth * (1 - easeInOutCubic(c));
    if (fade <= 0.01) return;
    _layer.color = Color.fromRGBO(0, 0, 0, fade);
    canvas.saveLayer(all, _layer);
    _art.paint(canvas, size, secs, creatures: false);
    canvas.restore();
  }
}

// An entry saved: a flash and two rings of light leave the Log button as the
// bloom (particles) bursts from it.
class _BloomFlash extends SkinOverlay {
  const _BloomFlash(this.origin);

  final Offset? origin;

  @override
  Duration get duration => const Duration(milliseconds: 900);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      AbyssBloom.paintFlash(
        canvas,
        origin ?? Offset(size.width / 2, size.height - 64),
        t * 0.9,
      );
}
