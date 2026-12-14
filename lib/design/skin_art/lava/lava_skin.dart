import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart' show PaintingContextCallback;
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/lava/lava_backdrop.dart';
import 'package:tracker/design/skin_art/lava/lava_bake.dart';
import 'package:tracker/design/skin_art/lava/lava_controls.dart';
import 'package:tracker/design/skin_art/lava/lava_crust.dart';
import 'package:tracker/design/skin_art/lava/lava_dial.dart';
import 'package:tracker/design/skin_art/lava/lava_drips.dart';
import 'package:tracker/design/skin_art/lava/lava_noise.dart';
import 'package:tracker/design/skin_art/lava/lava_occasions.dart';
import 'package:tracker/design/skin_art/lava/lava_palette.dart';
import 'package:tracker/design/skin_art/lava/lava_particles.dart';
import 'package:tracker/design/skin_art/lava/lava_press.dart';
import 'package:tracker/design/skin_art/lava/lava_textures.dart';
import 'package:tracker/design/skin_art/lava/lava_transitions.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

// Lava. Every surface is cooled basalt with magma glowing through the cracks
// at its edge; the primary button is a fissure onto the melt; a press flares
// the crust, sinks the slab with a thud and spits sparks and heat; magma
// blobs drift far below every place; pages melt away onto the next one
// arriving red-hot; picking the theme cracks the window, floods it and
// crusts it over.

// Particle kinds, as SkinFx carries them.
const int _spark = 0;
const int _ember = 1;
const int _ash = 2;
const int _blob = 3;
const int _haze = 4;

// The gravity the particles are tuned to, in points a second squared.
const double _g = 900;

class LavaSkin extends Skin {
  const LavaSkin();

  static const Set<SkinPart> _parts = <SkinPart>{
    SkinPart.filledButton,
    SkinPart.outlinedButton,
    SkinPart.trainFilled,
    SkinPart.trainOutline,
    SkinPart.trainQuiet,
    SkinPart.card,
    SkinPart.tile,
    SkinPart.pill,
    SkinPart.chip,
    SkinPart.textButton,
    SkinPart.iconButton,
    SkinPart.strip,
    SkinPart.fanTile,
    SkinPart.themeTile,
    SkinPart.circleButton,
    SkinPart.placeBar,
    SkinPart.placeButton,
    SkinPart.logButton,
    SkinPart.sheet,
    SkinPart.dial,
  };

  @override
  bool skins(SkinPart part) => _parts.contains(part);

  // Above for the flare, below for a bead of magma hanging from the pill.
  @override
  EdgeInsets get buttonRoom => const EdgeInsets.fromLTRB(4, 4, 4, 9);

  @override
  Duration get pressSpan => LavaPress.duration;

  // The bar's drips and flow front, and the Log button's breathing vent.
  @override
  bool animates(SkinPart part) =>
      part == SkinPart.placeBar || part == SkinPart.logButton;

  // Slabs arrive hot and their seams cool over most of a second.
  @override
  Duration appearSpan(SkinPart part) => switch (part) {
    SkinPart.card ||
    SkinPart.tile ||
    SkinPart.placeBar ||
    SkinPart.sheet => const Duration(milliseconds: 900),
    _ => Duration.zero,
  };

  static double _arrival(SkinSurface s) => s.sinceShown.isInfinite
      ? 0
      : 0.9 * math.pow(1 - lavaClamp01(s.sinceShown / 0.9), 1.6);

  @override
  SkinHaptic haptic(SkinPart part) => switch (part) {
    SkinPart.placeButton || SkinPart.pill => SkinHaptic.selection,
    SkinPart.trainQuiet => SkinHaptic.light,
    _ => SkinHaptic.heavy,
  };

  @override
  SkinPhysics get physics => const SkinPhysics(gravity: _g);

  @override
  SkinLayer get backdrop => const _Ground();

  @override
  SkinLayer get veil => const _Veil();

  @override
  PageTransitionsBuilder get pageTransitions =>
      const LavaPageTransitionsBuilder();

  @override
  SkinPlaceSwitch get placeSwitch => lavaPlaceSwitch;

  @override
  SkinPlaceReveal get placeReveal => lavaPlaceReveal;

  @override
  Duration get placeSwitchDuration => const Duration(milliseconds: 440);

  static double _surge(SkinSurface s) {
    if (s.still || s.sincePress.isInfinite) return s.pressed ? 1 : 0;
    final double t = s.sincePress / LavaPress.duration.inMicroseconds * 1e6;
    return LavaPress.surge(t, held: s.pressed);
  }

  // A card whose fill is not the plain surface (a Train card's tint).
  static bool _tinted(SkinSurface s) {
    final Color? f = s.fill;
    if (f == null || f.a == 0) return false;
    final Color p = s.palette.surface;
    final double d = math.max(
      (f.r - p.r).abs(),
      math.max((f.g - p.g).abs(), (f.b - p.b).abs()),
    );
    return d > 0.06;
  }

  // A filled button in a colour of its own (filledIn), as against the
  // accent or the accent tinted by a press or hover.
  static bool _ownColour(SkinSurface s) {
    final Color? f = s.fill;
    if (f == null || s.disabled) return false;
    final Color a = s.palette.accent;
    final double d = math.max(
      (f.r - a.r).abs(),
      math.max((f.g - a.g).abs(), (f.b - a.b).abs()),
    );
    return d > 0.19;
  }

  // Resting decoration is static, so its slow pulse is caught at one
  // moment, different for every control.
  static double _rest(SkinSurface s) => s.time + (s.seed % 97) * 0.13;

  // The pill of a Material button. At rest it is shown from an image
  // (LavaBake), bead and all.
  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    final double surge = _surge(s);
    if (s.part == SkinPart.filledButton && _ownColour(s)) {
      // A button in a colour of its own (a destructive one) keeps it, and
      // takes a glowing rim.
      Skin.paintPlainBody(canvas, s);
      _rim(canvas, s, surge);
      if (!s.disabled && !s.clipped) _hangingBead(canvas, s, s.rect);
      return;
    }
    if (surge != 0) {
      _pill(canvas, s, s.rect, surge);
      return;
    }
    final double ratio = _ratio;
    // Past the pill: the flare's glow, and the bead's halo underneath.
    const EdgeInsets room = EdgeInsets.fromLTRB(6, 6, 6, 15);
    LavaBake.draw(
      canvas,
      (
        s.part,
        s.rect.width,
        s.rect.height,
        s.radius,
        s.seed,
        _rest(s),
        s.disabled,
        s.clipped,
        ratio,
      ),
      room.inflateRect(s.rect),
      ratio,
      paint: (Canvas c) =>
          _pill(c, s, (Offset.zero & s.rect.size).shift(room.topLeft), 0),
    );
  }

  static void _pill(Canvas canvas, SkinSurface s, Rect rect, double surge) {
    if (s.part == SkinPart.filledButton) {
      paintLavaFilledButton(
        canvas,
        rect,
        time: _rest(s),
        press: surge,
        disabled: s.disabled,
        seed: s.seed,
        radius: s.radius,
        drips: false,
      );
    } else {
      paintLavaOutlinedButton(
        canvas,
        rect,
        time: _rest(s),
        press: surge,
        disabled: s.disabled,
        seed: s.seed,
        radius: s.radius,
        drips: false,
      );
    }
    if (!s.disabled && !s.clipped) _hangingBead(canvas, s, rect);
  }

  // One still bead of magma under a button, where its seed puts it.
  static void _hangingBead(Canvas canvas, SkinSurface s, Rect r) {
    final double span = r.width - 2 * s.radius;
    if (span < 12 || lavaHash1(s.seed, 3) < 0.12) return;
    final double x =
        r.left + s.radius + span * (0.2 + 0.6 * lavaHash1(s.seed, 4));
    paintLavaBead(
      canvas,
      Offset(x, r.bottom - 0.5),
      2.8 + 0.7 * lavaHash1(s.seed, 5),
      hang: 0.5 + lavaHash1(s.seed, 6),
      heat: s.part == SkinPart.filledButton ? 0.86 : 0.72,
    );
  }

  static void _rim(Canvas canvas, SkinSurface s, double surge) => _crust(
    canvas,
    s,
    heat: 0.8,
    surge: surge,
    disabled: s.disabled,
    style: LavaCrackStyle.rim,
  );

  // The screen's pixels to the point, which a surface does not carry.
  static double get _ratio {
    final Iterable<ui.FlutterView> views =
        WidgetsBinding.instance.platformDispatcher.views;
    return views.isEmpty ? 3 : views.first.devicePixelRatio.clamp(1, 3);
  }

  // Cracks over a component that draws its own body. At rest they never
  // change, so they are shown from images (LavaBake) and only a press or an
  // arrival is painted live.
  static void _crust(
    Canvas canvas,
    SkinSurface s, {
    required double heat,
    required double surge,
    required LavaCrackStyle style,
    bool disabled = false,
    bool hairlines = true,
  }) {
    final double time = _rest(s);
    if (surge != 0) {
      paintLavaCrust(
        canvas,
        s.rect,
        radius: s.radius,
        time: time,
        seed: s.seed,
        heat: heat,
        surge: surge,
        disabled: disabled,
        style: style,
        body: false,
        hairlines: hairlines,
      );
      return;
    }
    final double ratio = _ratio;
    final Size size = s.rect.size;
    final double band = LavaCracks.of(size, s.radius, s.seed, style).band;
    // Glow reaches a little past the rim, and the cracks and their heat no
    // further in than this.
    const double out = 4;
    LavaBake.draw(
      canvas,
      (
        style,
        size.width,
        size.height,
        s.radius,
        s.seed,
        heat,
        time,
        disabled,
        hairlines,
        ratio,
      ),
      s.rect.inflate(out),
      ratio,
      border: out + 2.2 * band + 9,
      paint: (Canvas c) => paintLavaCrust(
        c,
        (Offset.zero & size).shift(const Offset(out, out)),
        radius: s.radius,
        time: time,
        seed: s.seed,
        heat: heat,
        disabled: disabled,
        style: style,
        body: false,
        hairlines: hairlines,
      ),
    );
  }

  // Behind the Log button: its cone of crust and the heat round it.
  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    if (s.part == SkinPart.fanTile) {
      // Heat glowing out from behind each wedge's edge, never on it.
      final Path? shape = s.shape;
      if (shape == null) return;
      _under
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 9
        ..color = LavaHeat.color(0.42, 0.28);
      canvas.drawPath(shape, _under);
      _under
        ..strokeWidth = 4.5
        ..color = LavaHeat.color(0.5, 0.35);
      canvas.drawPath(shape, _under);
      _under.style = PaintingStyle.fill;
      return;
    }
    if (s.part != SkinPart.logButton) return;
    final Offset c = s.rect.center;
    final double r = s.rect.shortestSide / 2;
    paintLavaLogButton(
      canvas,
      c,
      r + 7,
      time: s.still ? 0 : s.time,
      press: _surge(s),
      seed: s.seed,
    );
  }

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    final double surge = _surge(s);
    final double time = _rest(s);
    switch (s.part) {
      case SkinPart.card when _tinted(s):
        // A card in a tint of its own keeps it: only the seam glows.
        _rim(canvas, s, surge + _arrival(s));
      case SkinPart.card:
      case SkinPart.tile:
        _crust(
          canvas,
          s,
          heat: s.part == SkinPart.tile ? 0.5 : 0.6,
          surge: surge + _arrival(s),
          style: LavaCrackStyle.plates,
          hairlines: s.part == SkinPart.card,
        );
      case SkinPart.trainFilled:
      case SkinPart.trainOutline:
        _rim(canvas, s, surge);
      case SkinPart.iconButton:
        // Inside its own shape: heat welling up under the finger.
        if (surge > 0.01) paintLavaHeatPool(canvas, s.rect, surge);
      case SkinPart.trainQuiet:
      case SkinPart.textButton:
        paintLavaTextButton(
          canvas,
          s.rect,
          time: time,
          press: surge,
          disabled: s.disabled,
          seed: s.seed,
        );
      case SkinPart.pill:
      case SkinPart.chip:
        if (s.selected || surge > 0) _rim(canvas, s, surge);
      case SkinPart.circleButton:
        _crust(
          canvas,
          s,
          heat: 0.6,
          surge: surge,
          disabled: s.disabled,
          style: LavaCrackStyle.plates,
          hairlines: false,
        );
      case SkinPart.placeBar:
        paintLavaPlaceBarEdge(
          canvas,
          s.rect,
          time: s.still ? 0 : s.time,
          radius: s.radius,
          seed: s.seed,
          drips: !s.still,
          surge: _arrival(s),
        );
      case SkinPart.placeButton:
        if (s.selected) paintLavaVent(canvas, s.rect, time: time, seed: s.seed);
        if (surge > 0.01) paintLavaHeatPool(canvas, s.rect, surge);
      case SkinPart.logButton:
        paintLavaLogRim(
          canvas,
          s.rect.center,
          s.rect.shortestSide / 2,
          time: s.still ? 0 : s.time,
          press: surge,
          seed: s.seed,
        );
      // Today's Trends strip: a slab like the cards.
      case SkinPart.strip:
        _crust(
          canvas,
          s,
          heat: 0.6,
          surge: surge + _arrival(s),
          style: LavaCrackStyle.plates,
          hairlines: false,
        );
      // The theme picker: every tile has a glowing rim; the one chosen is
      // ringed in crust plates and runs hot.
      case SkinPart.themeTile when s.selected:
        _crust(
          canvas,
          s,
          heat: 0.9,
          surge: surge,
          style: LavaCrackStyle.plates,
          hairlines: false,
        );
      case SkinPart.themeTile:
        _crust(
          canvas,
          s,
          heat: 0.4,
          surge: surge,
          style: LavaCrackStyle.plates,
          hairlines: false,
        );
      // A Log fan wedge keeps its habit's colour; a press wells up as heat.
      case SkinPart.fanTile:
        final Path? shape = s.shape;
        if (shape == null) break;
        // A press wells up as heat inside the wedge, over its colour only
        // for the moment it plays; the edge is a seam of magma.
        if (surge > 0.01) {
          canvas.save();
          canvas.clipPath(shape);
          paintLavaHeatPool(canvas, s.rect, surge * 0.7);
          canvas.restore();
        }
        lavaStrokeGlow(canvas, shape, 0.35 + 0.6 * surge, 0.55);
      case SkinPart.sheet:
        paintLavaSheet(
          canvas,
          s.rect,
          time: time,
          radius: s.radius,
          seed: s.seed,
          handle: false,
          body: false,
          surge: _arrival(s),
        );
      default:
    }
  }

  // The slab sinks under the blow and springs back, with a jolt.
  @override
  Matrix4? pressTransform(SkinSurface s) {
    final double t = s.sincePress / LavaPress.duration.inMicroseconds * 1e6;
    if (t > 0.6) return null;
    final bool boxed =
        s.part == SkinPart.filledButton || s.part == SkinPart.outlinedButton;
    final double k = LavaPress.scale(t);
    final double scale = boxed ? 1 - (1 - k) * 0.7 : k;
    final Offset c = s.rect.center;
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy + LavaPress.jolt(t), 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }

  @override
  void onPress(SkinPress press, SkinFx fx) {
    if (press.part == SkinPart.logButton) lastVent = press.rect;
    final math.Random r = fx.random;
    final Rect rect = press.rect;
    final bool small =
        press.part == SkinPart.placeButton ||
        press.part == SkinPart.pill ||
        press.part == SkinPart.chip ||
        press.part == SkinPart.themeTile ||
        press.part == SkinPart.trainQuiet ||
        press.part == SkinPart.textButton ||
        press.part == SkinPart.iconButton;
    final double tx = press.touch.dx.clamp(rect.left, rect.right);
    final double ty = rect.top + rect.height * 0.3;
    final double area = math.sqrt(rect.width * rect.height);
    final int sparks = small ? 6 : (area / 3.2).round().clamp(14, 26);
    for (int i = 0; i < sparks; i++) {
      final double a = -math.pi / 2 + _gauss(r) * 0.45;
      final double v = (small ? 160 : 230) + r.nextDouble() * 350;
      fx.emit(
        kind: _spark,
        at: Offset(tx + _gauss(r) * rect.width * 0.12, ty),
        velocity: Offset(math.cos(a), math.sin(a)) * v,
        rotation: a,
        size: 1.1 + r.nextDouble() * 0.9,
        life: 0.45 + r.nextDouble() * 0.55,
        gravity: 560 / _g,
        drag: _sparkDrag,
        delay: r.nextDouble() * 0.03,
      );
    }
    final int embers = small ? 3 : 5 + r.nextInt(4);
    for (int i = 0; i < embers; i++) {
      fx.emit(
        kind: _ember,
        at: Offset(tx + _gauss(r) * rect.width * 0.18, ty),
        velocity: Offset(_gauss(r) * 30, -50 - r.nextDouble() * 80),
        size: 1.1 + r.nextDouble() * 0.9,
        life: 1 + r.nextDouble() * 0.9,
        gravity: -46 / _g,
        drag: 1.3,
      );
    }
    if (small) return;
    for (int i = 0; i < 3; i++) {
      final double a = -math.pi / 2 + _gauss(r) * 0.7;
      final double v = 60 + r.nextDouble() * 70;
      fx.emit(
        kind: _ash,
        at: Offset(tx + _gauss(r) * 6, ty),
        velocity: Offset(math.cos(a), math.sin(a)) * v,
        size: 2.2 + r.nextDouble() * 1.2,
        life: 0.9 + r.nextDouble() * 0.5,
        rotation: r.nextDouble() * 6.28,
        spin: r.nextDouble() * 14 - 7,
        gravity: 70 / _g,
        drag: 2.6,
      );
    }
    // Heat shimmer: a few wavering lines that rise off the slab.
    for (int i = 0; i < 3; i++) {
      fx.emit(
        kind: _haze,
        at: Offset(rect.center.dx, rect.top - 4 - i * 9),
        velocity: Offset(0, -46 - i * 6),
        size: rect.width * (0.62 - i * 0.08),
        life: 0.85,
        drag: 0.5,
        gravity: 0,
        delay: i * 0.05,
      );
    }
  }

  static const double _sparkDrag = 1.15;

  static double _gauss(math.Random r) =>
      (r.nextDouble() + r.nextDouble() + r.nextDouble() - 1.5) * 2;

  static final LavaParticle _view = LavaParticle();
  static final Paint _under = Paint();
  static final Paint _haze1 = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.6;
  static final Path _hazePath = Path();

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    if (p.kind == _haze) {
      _paintHaze(canvas, p);
      return;
    }
    final LavaParticle v = _view
      ..x = p.x
      ..y = p.y
      ..age = p.age
      ..life = p.life
      ..size = p.size
      ..rotation = p.rotation
      ..phase = (p.seed % 628) / 100
      ..kind = switch (p.kind) {
        _ember => LavaParticleKind.ember,
        _ash => LavaParticleKind.ash,
        _blob => LavaParticleKind.blob,
        _ => LavaParticleKind.spark,
      };
    if (p.kind == _spark || p.kind == _blob) {
      // The engine keeps no velocity for us: rebuild the heading from the
      // launch angle (the rotation) and the age, under the same drag and
      // gravity the particle was thrown with.
      final double drag = p.kind == _spark ? _sparkDrag : 0.35;
      final double g = p.kind == _spark ? 560 : 820;
      final double speed = p.kind == _spark ? 380 : 400;
      final double keep = math.exp(-drag * p.age);
      v
        ..vx = math.cos(p.rotation) * speed * keep
        ..vy = math.sin(p.rotation) * speed * keep + g * (1 - keep) / drag;
    }
    if (p.kind == _ember) {
      v.x += math.sin(p.age * 5.5 + v.phase) * 5;
    }
    paintLavaParticle(canvas, v);
  }

  static void _paintHaze(Canvas canvas, SkinParticle p) {
    final double fade = math.sin(math.pi * p.t);
    if (fade <= 0) return;
    final double half = p.size / 2;
    _hazePath.reset();
    for (int s = 0; s <= 14; s++) {
      final double x = p.x - half + p.size * s / 14;
      final double dy = math.sin(s * 0.9 + p.age * 22 + p.seed) * 2.2;
      if (s == 0) {
        _hazePath.moveTo(x, p.y + dy);
      } else {
        _hazePath.lineTo(x, p.y + dy);
      }
    }
    canvas.save();
    canvas.translate(0, 1.2);
    _haze1.color = Color.fromRGBO(0, 0, 0, 0.18 * fade);
    canvas.drawPath(_hazePath, _haze1);
    canvas.restore();
    _haze1.color = LavaInk.goldWhite.withValues(alpha: 0.1 * fade);
    canvas.drawPath(_hazePath, _haze1);
  }

  /// Where the Log button was last pressed, in the window: the vent an
  /// entry saved erupts from.
  static Rect? lastVent;

  // Where an entry erupts from: where it was logged, else the last Log
  // button pressed, else the foot of the window.
  static Offset _ventAt(SkinOccasionContext where, Size screen) =>
      where.logButton?.center ??
      where.origin ??
      lastVent?.center ??
      Offset(screen.width / 2, screen.height - 64);

  static double _ventRadius(SkinOccasionContext where) =>
      ((where.logButton ?? where.source ?? lastVent)?.shortestSide ?? 56).clamp(
        24,
        72,
      ) /
      2;

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    LavaTextures.warm();
    if (occasion == SkinOccasion.themeChosen) LavaBake.clear();
    if (occasion != SkinOccasion.entrySaved) return;
    final Offset vent = _ventAt(fx.where, fx.screen);
    final double radius = _ventRadius(fx.where);
    final math.Random r = fx.random;
    for (int i = 0; i < 16; i++) {
      final double a = -math.pi / 2 + _gauss(r) * 0.42;
      final double v = 240 + r.nextDouble() * 300;
      fx.emit(
        kind: _blob,
        at: vent + Offset(_gauss(r) * radius * 0.25, -radius * 0.2),
        velocity: Offset(math.cos(a), math.sin(a)) * v,
        rotation: a,
        size: 2.2 + r.nextDouble() * 3.4,
        life: 1 + r.nextDouble() * 0.5,
        gravity: 820 / _g,
        drag: 0.35,
        delay: r.nextDouble() * 0.05,
      );
    }
    for (int i = 0; i < 30; i++) {
      final double a = -math.pi / 2 + _gauss(r) * 0.75;
      final double v = 200 + r.nextDouble() * 420;
      fx.emit(
        kind: _spark,
        at: vent + Offset(_gauss(r) * radius * 0.3, -radius * 0.2),
        velocity: Offset(math.cos(a), math.sin(a)) * v,
        rotation: a,
        size: 1.1 + r.nextDouble(),
        life: 0.5 + r.nextDouble() * 0.6,
        gravity: 560 / _g,
        drag: _sparkDrag,
        delay: r.nextDouble() * 0.04,
      );
    }
    for (int i = 0; i < 9; i++) {
      fx.emit(
        kind: _ember,
        at: vent + Offset(_gauss(r) * radius * 0.4, -radius * 0.3),
        velocity: Offset(_gauss(r) * 40, -70 - r.nextDouble() * 100),
        size: 1.2 + r.nextDouble(),
        life: 1.2 + r.nextDouble(),
        gravity: -46 / _g,
        drag: 1.3,
      );
    }
  }

  // The undo bar: a slab of basalt with a glowing crack round its rim.
  @override
  SkinBar undoBar(DialPalette palette) => SkinBar(
    fill: palette.surface2,
    ink: palette.text,
    shape: const _CrackedBar(),
  );

  @override
  SkinOverlay? overlay(SkinOccasion occasion) =>
      overlayAt(occasion, SkinOccasionContext.nowhere);

  @override
  SkinOverlay? overlayAt(SkinOccasion occasion, SkinOccasionContext where) =>
      switch (occasion) {
        SkinOccasion.launch => const _Launch(),
        SkinOccasion.themeChosen => _Cover(where.origin),
        SkinOccasion.entrySaved => _Eruption(where),
      };

  @override
  bool get animatesDial => true;

  // The rim turns once in 100 s and the vent's glow breathes over 2.4 s.
  // The bar keeps 20 for its drips, which fall fast.
  @override
  int get dialFps => 12;

  @override
  int ambientFps(SkinPart part) => part == SkinPart.logButton ? 12 : 20;

  // A ring of magma just outside the disc, its plates of crust drifting on
  // the flow.
  @override
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) {
    final double r = disc.width / 2;
    paintLavaDialRim(
      canvas,
      disc.center,
      r + 4.5,
      9,
      time: still ? 7 : time + 7,
      seed: 5,
    );
  }
}

// The ground: obsidian with magma blobs drifting far below, and embers.
class _Ground extends SkinLayer {
  const _Ground();

  static final LavaBackdrop _art = LavaBackdrop(seed: 3);

  @override
  bool get animated => true;

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _art.paint(canvas, size, state.still ? 12 : state.time + 12);
}

// Heat glowing up from the foot of the window, and darker corners. Static.
class _Veil extends SkinLayer {
  const _Veil();

  static final LavaVeil _art = LavaVeil();

  // Two soft gradients: nothing is lost at half size.
  @override
  double get bakeScale => 0.5;

  // The corners darken only outside a circle round the middle and the glow
  // is the foot of the window: on a tall window the band between is clear.
  @override
  List<Rect>? bakeAreas(Size size) {
    final double clear = size.longestSide * 0.62 * 0.6;
    final double half = size.width / 2;
    if (clear <= half) return null;
    final double reach = math.sqrt(clear * clear - half * half) - 1;
    final double top = size.height / 2 - reach;
    final double foot = math.min(size.height / 2 + reach, size.height * 0.78);
    if (top <= 0 || foot <= top) return null;
    return <Rect>[
      Rect.fromLTRB(0, 0, size.width, top),
      Rect.fromLTRB(0, foot, size.width, size.height),
    ];
  }

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _art.paint(canvas, size, 0, intensity: 0.75);
}

class _Launch extends SkinOverlay {
  const _Launch();

  @override
  Duration get duration => const Duration(milliseconds: 1700);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final double fade = lavaSmoothstep(0.78, 1, t);
    if (fade > 0) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, 1 - fade),
      );
    }
    paintLavaLaunch(canvas, size, lavaClamp01(t / 0.8));
    if (fade > 0) canvas.restore();
  }
}

class _Cover extends SkinOverlay {
  const _Cover(this.from);

  // The tile picked, where the window starts to crack.
  final Offset? from;

  static final LavaThemeSwitch _art = LavaThemeSwitch(seed: 4);

  @override
  Duration get duration => const Duration(milliseconds: 2300);

  @override
  Duration get swapAfter =>
      Duration(milliseconds: (2300 * LavaThemeSwitch.swapAt).round());

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      _art.paintCover(canvas, size, t, from: from);
}

class _Eruption extends SkinOverlay {
  const _Eruption(this.where);

  final SkinOccasionContext where;

  @override
  Duration get duration => LavaEntrySaved.duration;

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      LavaEntrySaved.paint(
        canvas,
        LavaSkin._ventAt(where, size),
        LavaSkin._ventRadius(where),
        t,
      );
}

/// A place giving way to another: a molten seam sweeps across the window;
/// behind it the new place shows, still glowing near the seam; ahead of it
/// a crust still covers the window.
Widget lavaPlaceSwitch(
  BuildContext context,
  Animation<double> t,
  Widget child,
) => CustomPaint(foregroundPainter: _SeamPainter(t), child: child);

/// The same with the place being left: the seam sweeps it away, the new
/// place behind it glowing near the seam.
Widget lavaPlaceReveal(
  BuildContext context,
  Animation<double> t,
  Widget incoming,
  ui.Image outgoing,
) => CustomPaint(foregroundPainter: _SeamPainter(t, outgoing), child: incoming);

class _SeamPainter extends CustomPainter {
  _SeamPainter(this.t, [this.outgoing]) : super(repaint: t);

  final Animation<double> t;
  final ui.Image? outgoing;
  static final Paint _old = Paint()..filterQuality = FilterQuality.medium;
  static final Path _seam = Path();
  static final Path _ahead = Path();
  static final Paint _crust = Paint();
  static final Paint _heat = Paint()..blendMode = BlendMode.plus;

  @override
  void paint(Canvas canvas, Size size) {
    final double v = t.value;
    if (v >= 1 || v <= 0) return;
    final double w = size.width, h = size.height;
    const double margin = 30;
    final double sx = -margin + (w + 2 * margin) * lavaEaseInOut(v);
    double seamX(double y) =>
        sx +
        9 * (lavaNoise1(y / 26, 3) - 0.5) +
        3 * (lavaNoise1(y / 6, 4) - 0.5);
    _seam.reset();
    _ahead.reset();
    const int steps = 40;
    for (int s = 0; s <= steps; s++) {
      final double y = -2 + (h + 4) * s / steps;
      final double x = seamX(y);
      if (s == 0) {
        _seam.moveTo(x, y);
        _ahead.moveTo(x, y);
      } else {
        _seam.lineTo(x, y);
        _ahead.lineTo(x, y);
      }
    }
    _ahead
      ..lineTo(w + margin, h + 2)
      ..lineTo(w + margin, -2)
      ..close();
    final ui.Image? old = outgoing;
    if (old != null) {
      canvas.save();
      canvas.clipPath(_ahead);
      canvas.drawImageRect(
        old,
        Offset.zero & Size(old.width.toDouble(), old.height.toDouble()),
        Offset.zero & size,
        _old,
      );
      canvas.restore();
    } else {
      _crust
        ..shader = LavaTextures.crust
        ..color = const Color(0xF2FFFFFF);
      canvas.drawPath(_ahead, _crust);
    }
    _heat.shader =
        ui.Gradient.linear(Offset(sx, 0), Offset(sx - w * 0.4, 0), <Color>[
          LavaHeat.exact(0.55).withValues(alpha: 0.5),
          LavaHeat.exact(0.4).withValues(alpha: 0),
        ]);
    canvas.drawRect(Rect.fromLTRB(math.max(0, sx - w * 0.4), 0, sx, h), _heat);
    lavaStrokeGlow(canvas, _seam, 1.25, 2.4);
  }

  @override
  bool shouldRepaint(_SeamPainter old) =>
      old.t != t || !identical(old.outgoing, outgoing);
}

/// Pushed pages: the old page melts down off the window, and the new one,
/// arriving red-hot, shows wherever the old has run away, cooling in
/// patches. A pop melts the page leaving. Under reduce motion the new page
/// fades in. On iOS the edge swipe back still works as the app's own does.
class LavaPageTransitionsBuilder extends PageTransitionsBuilder {
  const LavaPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 620);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 480);

  @override
  Widget buildTransitions<T>(
    PageRoute<T>? route,
    BuildContext? context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final bool reduced =
        context != null && MediaQuery.disableAnimationsOf(context);
    if (context == null ||
        route == null ||
        Theme.of(context).platform != TargetPlatform.iOS ||
        route.fullscreenDialog) {
      return _LavaRoute(
        animation: animation,
        secondary: secondaryAnimation,
        reduced: reduced,
        child: child,
      );
    }
    final bool swiping = route.popGestureInProgress;
    return IgnorePointer(
      ignoring:
          reduced && !swiping && animation.status == AnimationStatus.reverse,
      child: CupertinoRouteTransitionMixin.buildPageTransitions<T>(
        route,
        context,
        swiping ? animation : kAlwaysCompleteAnimation,
        swiping && !reduced ? secondaryAnimation : kAlwaysDismissedAnimation,
        _LavaRoute(
          animation: swiping ? kAlwaysCompleteAnimation : animation,
          secondary: swiping ? kAlwaysDismissedAnimation : secondaryAnimation,
          reduced: reduced,
          child: child,
        ),
      ),
    );
  }
}

enum _Phase { none, coolIn, meltOut }

class _LavaRoute extends StatefulWidget {
  const _LavaRoute({
    required this.animation,
    required this.secondary,
    required this.reduced,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondary;
  final bool reduced;
  final Widget child;

  @override
  State<_LavaRoute> createState() => _LavaRouteState();
}

class _LavaRouteState extends State<_LavaRoute> {
  final SnapshotController _snap = SnapshotController();
  final _RoutePainter _painter = _RoutePainter();

  @override
  void initState() {
    super.initState();
    _listen(widget);
    _update();
  }

  @override
  void didUpdateWidget(_LavaRoute old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation ||
        old.secondary != widget.secondary) {
      _unlisten(old);
      _listen(widget);
    }
    _update();
  }

  @override
  void dispose() {
    _unlisten(widget);
    _snap.dispose();
    _painter.dispose();
    super.dispose();
  }

  void _listen(_LavaRoute w) {
    w.animation.addListener(_update);
    w.secondary.addListener(_update);
  }

  void _unlisten(_LavaRoute w) {
    w.animation.removeListener(_update);
    w.secondary.removeListener(_update);
  }

  void _update() {
    final Animation<double> a = widget.animation, s = widget.secondary;
    _Phase phase = _Phase.none;
    double t = 0;
    if (!widget.reduced) {
      if (a.status == AnimationStatus.forward && a.value < 1) {
        phase = _Phase.coolIn;
        t = a.value;
      } else if (a.status == AnimationStatus.reverse && a.value < 1) {
        phase = _Phase.meltOut;
        t = 1 - a.value;
      } else if (s.status == AnimationStatus.forward &&
          s.value > 0 &&
          s.value < 1) {
        phase = _Phase.meltOut;
        t = s.value;
      }
    }
    _snap.allowSnapshotting = phase != _Phase.none;
    _painter.set(phase, t);
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: widget.reduced ? widget.animation : kAlwaysCompleteAnimation,
    child: SnapshotWidget(
      controller: _snap,
      mode: SnapshotMode.permissive,
      painter: _painter,
      child: widget.child,
    ),
  );
}

class _RoutePainter extends SnapshotPainter {
  final LavaTransitions _art = LavaTransitions();
  _Phase _phase = _Phase.none;
  double _t = 0;

  void set(_Phase phase, double t) {
    if (phase == _phase && t == _t) return;
    _phase = phase;
    _t = t;
    notifyListeners();
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final Canvas canvas = context.canvas;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    switch (_phase) {
      case _Phase.coolIn:
        // Only above the page below as it falls away.
        _art.paintCoolAbove(canvas, size, image, _t, scale: pixelRatio);
      case _Phase.meltOut:
        _art.paintFallOut(canvas, size, image, _t, scale: pixelRatio);
      case _Phase.none:
        canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          Offset.zero & size,
          Paint()..filterQuality = FilterQuality.medium,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoutePainter old) => true;
}

// The undo bar's shape: a rounded slab whose edge is a glowing crack.
class _CrackedBar extends ShapeBorder {
  const _CrackedBar();

  static const double _radius = 16;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()
    ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(_radius)));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      paintLavaCrust(
        canvas,
        rect,
        radius: _radius,
        time: 3,
        seed: 17,
        heat: 0.7,
        style: LavaCrackStyle.rim,
        body: false,
      );

  @override
  ShapeBorder scale(double t) => this;
}
