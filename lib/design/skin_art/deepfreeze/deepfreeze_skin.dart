import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

import 'ice_backdrop.dart';
import 'ice_bloom.dart';
import 'ice_chrome.dart';
import 'ice_crack.dart';
import 'ice_dial_rim.dart';
import 'ice_kit.dart';
import 'ice_slab.dart';
import 'ice_transitions.dart';

// Deep Freeze. Buttons, cards, tiles, the round buttons and the sheet are
// slabs of ice: a refracted edge, a caustic along the foot, and frost grown
// in a band inside the edge, clear of the content. Icicles hang under the
// buttons and the Log gem and drip now and then. A press cracks the ice from
// the finger, shatters it into falling shards and lets the frost creep back.
// Diamond dust drifts behind every place, with an aurora by night; frost
// breathes along the window's edges; pages freeze over and thaw; picking the
// theme freezes the window and shatters it; a saved entry blooms a crystal.

// Particle kinds.
const int _shard = 0;
const int _dust = 1;
const int _star = 2;

class DeepFreezeSkin extends Skin {
  const DeepFreezeSkin();

  static const Set<SkinPart> _parts = <SkinPart>{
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
    SkinPart.chip,
    SkinPart.textButton,
    SkinPart.iconButton,
    SkinPart.trainQuiet,
    SkinPart.row,
    SkinPart.strip,
    SkinPart.fanTile,
    SkinPart.themeTile,
    SkinPart.dial,
  };

  // Parts that crack when pressed: everything pressable but the places.
  static const Set<SkinPart> _cracks = <SkinPart>{
    SkinPart.trainQuiet,
    SkinPart.strip,
    SkinPart.themeTile,
    SkinPart.textButton,
    SkinPart.iconButton,
    SkinPart.row,
    SkinPart.chip,
    SkinPart.pill,
    SkinPart.filledButton,
    SkinPart.outlinedButton,
    SkinPart.trainFilled,
    SkinPart.trainOutline,
    SkinPart.card,
    SkinPart.tile,
    SkinPart.circleButton,
    SkinPart.logButton,
  };

  @override
  bool skins(SkinPart part) => _parts.contains(part);

  // Room under the pill for icicles.
  @override
  EdgeInsets get buttonRoom => const EdgeInsets.fromLTRB(3, 2, 3, 12);

  @override
  Duration get pressSpan => const Duration(milliseconds: 1050);

  // Frost grows in along each slab's edge when it first appears.
  @override
  Duration appearSpan(SkinPart part) => switch (part) {
    SkinPart.placeButton ||
    SkinPart.pill ||
    SkinPart.chip ||
    SkinPart.textButton ||
    SkinPart.iconButton ||
    SkinPart.trainQuiet ||
    SkinPart.row ||
    SkinPart.fanTile ||
    SkinPart.dial => Duration.zero,
    _ => const Duration(milliseconds: _appearMs),
  };

  static const int _appearMs = 750;

  @override
  bool animates(SkinPart part) =>
      part == SkinPart.placeBar || part == SkinPart.logButton;

  // The backdrop's rate, so the bar's shimmer and the gem's drip add no
  // frame of their own.
  @override
  int ambientFps(SkinPart part) => _IceGround.rate;

  @override
  SkinHaptic haptic(SkinPart part) => switch (part) {
    SkinPart.placeButton ||
    SkinPart.pill ||
    SkinPart.chip ||
    SkinPart.textButton ||
    SkinPart.iconButton ||
    SkinPart.trainQuiet => SkinHaptic.selection,
    SkinPart.fanTile => SkinHaptic.medium,
    // The ice cracks: a sharp tap.
    _ => SkinHaptic.heavy,
  };

  @override
  SkinPhysics get physics => const SkinPhysics(gravity: 1100);

  @override
  SkinLayer get backdrop => const _IceGround();

  @override
  SkinLayer get veil => const _IceBreath();

  @override
  PageTransitionsBuilder get pageTransitions => const _FrostPages();

  @override
  Duration get placeSwitchDuration => const Duration(milliseconds: 520);

  // As a page: frost closes over the place being left, then the place
  // arriving thaws in.
  @override
  SkinPlaceReveal get placeReveal =>
      (
        BuildContext context,
        Animation<double> t,
        Widget incoming,
        ui.Image outgoing,
      ) => _FrostPane(t: t, outgoing: outgoing, child: incoming);

  // Shapes.

  static IceSlabStyle _style(SkinSurface s) => switch (s.part) {
    SkinPart.filledButton || SkinPart.trainFilled => IceSlabStyle.filled,
    SkinPart.outlinedButton || SkinPart.trainOutline => IceSlabStyle.outlined,
    SkinPart.circleButton => IceSlabStyle.coin,
    SkinPart.placeBar => IceSlabStyle.bar,
    SkinPart.sheet || SkinPart.strip => IceSlabStyle.sheet,
    _ => IceSlabStyle.card,
  };

  static bool _round(SkinSurface s) =>
      s.radius >= s.rect.shortestSide / 2 - 1 &&
      s.rect.width < s.rect.height * 1.2;

  // A filled button in a colour of its own (a destructive one) keeps its
  // colour: it gets the ice's edge and frost, not glacier blue.
  static bool _ownFill(SkinSurface s) {
    final Color? f = s.fill;
    if (f == null || s.disabled) return false;
    final Color a = s.palette.accent;
    return (f.r - a.r).abs() + (f.g - a.g).abs() + (f.b - a.b).abs() > 0.35;
  }

  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    // Text and icon buttons carry nothing at rest; under the finger a patch
    // of frost forms behind the label, inside the button's own shape.
    if (s.part == SkinPart.textButton ||
        s.part == SkinPart.iconButton ||
        s.part == SkinPart.trainQuiet) {
      if (s.pressed || (s.sincePress < 0.35 && !s.still)) {
        _Ice.control(
          s,
          IceSlabStyle.quiet,
        ).paint(canvas, _Ice.tones(s.palette), pressed: true);
      }
      return;
    }
    if (s.clipped) return;
    final IceTones t = _Ice.tones(s.palette);
    switch (s.part) {
      case SkinPart.card || SkinPart.tile || SkinPart.sheet when t.dark:
        // A cold glow round the slab by night.
        final Paint p = Paint()..color = iceAlpha(t.glow, 0.035);
        for (int i = 1; i <= 3; i++) {
          canvas.drawRRect(s.rrect.inflate(i * 2.2), p);
        }
      case SkinPart.trainFilled ||
          SkinPart.trainOutline ||
          SkinPart.circleButton:
        _Ice.control(s, _style(s)).icicles?.paint(canvas, t, growth: _frost(s));
      case SkinPart.logButton when _round(s):
        _Ice.gem(s).icicles.paint(canvas, t, growth: _frost(s));
      default:
    }
  }

  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    if (s.clipped || _ownFill(s)) {
      Skin.paintPlainBody(canvas, s);
      if (!s.clipped) {
        _Ice.control(
          s,
          IceSlabStyle.filled,
        ).paint(canvas, _Ice.tones(s.palette), dress: true, frost: _frost(s));
      }
      return;
    }
    _Ice.control(s, _style(s)).paint(
      canvas,
      _Ice.tones(s.palette),
      pressed: s.pressed,
      disabled: s.disabled,
      frost: _frost(s),
    );
  }

  static double _frost(SkinSurface s) {
    if (s.still) return 1;
    final double pressed = s.sincePress.isInfinite
        ? 1
        : IcePress.frostAt(s.sincePress);
    final double shown = s.sinceShown.isInfinite
        ? 1
        : iceClamp01(s.sinceShown / (_appearMs / 1000));
    return math.min(pressed, shown);
  }

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    // Text and icon buttons are clipped to their own shape: the crack fits.
    final bool bare =
        s.part == SkinPart.textButton || s.part == SkinPart.iconButton;
    if (s.clipped && !bare) return;
    final IceTones t = _Ice.tones(s.palette);
    final double seconds = s.still ? 0 : s.time;
    switch (s.part) {
      case SkinPart.placeButton || SkinPart.dial:
        return;
      case SkinPart.fanTile:
        final Path? wedge = s.shape;
        if (wedge == null) return;
        // Each wedge a cut piece of ice: a bright edge on its outline, and
        // under the finger the crack web, clipped to this wedge alone.
        canvas.save();
        canvas.clipPath(wedge);
        canvas.drawPath(
          wedge,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 1.2
            ..color = iceAlpha(t.edgeLight, t.dark ? 0.55 : 0.9),
        );
        if (!s.still && s.sincePress.isFinite && s.touch != null) {
          _Ice.press(s).paintOnControl(canvas, t, s.sincePress);
        }
        canvas.restore();
        return;
      case SkinPart.themeTile when s.selected:
        // The chosen theme sits in a ring of ice light.
        _Ice.control(s, IceSlabStyle.card).paint(canvas, t, dress: true);
        final Paint ring = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = iceAlpha(t.dark ? t.glow : t.palette.accent, 0.9);
        canvas.drawRRect(s.rrect.inflate(2.5), ring);
      case SkinPart.logButton when _round(s):
        final IceLogGem gem = _Ice.gem(s);
        gem.paintOverlay(canvas, t, pressed: s.pressed);
        if (!s.still && s.time > 0) {
          final double? sh = iceShimmerPhase(seconds, s.seed, period: 6);
          if (sh != null) {
            paintIceShimmer(canvas, s.rrect, t, sh, strength: 0.6);
          }
          final drip = gem.icicles.dripAt(seconds, period: 13);
          if (drip != null) gem.icicles.paintDrip(canvas, t, drip);
        }
      case SkinPart.filledButton ||
          SkinPart.outlinedButton ||
          SkinPart.textButton ||
          SkinPart.iconButton ||
          SkinPart.trainQuiet ||
          SkinPart.row:
        // Nothing at rest over the label; only the press.
        break;
      default:
        final IceControl k = _Ice.control(s, _style(s));
        k.paint(
          canvas,
          t,
          pressed: s.pressed,
          disabled: s.disabled,
          frost: _frost(s),
          dress: true,
          icicles: false,
        );
        if (s.part == SkinPart.placeBar && s.time > 0 && !s.still) {
          final double? sh = iceShimmerPhase(seconds, s.seed, period: 9);
          if (sh != null) {
            paintIceShimmer(canvas, s.rrect, t, sh, strength: 0.45);
          }
        }
    }
    if (_cracks.contains(s.part) &&
        !s.still &&
        s.sincePress.isFinite &&
        s.touch != null) {
      _Ice.press(s).paintOnControl(canvas, t, s.sincePress);
    }
  }

  // The undo bar as a bar of ice: deep glacier by day, pale ice by night,
  // with a bright cut edge.
  @override
  SkinBar undoBar(DialPalette palette) {
    final bool dark = palette.brightness == Brightness.dark;
    return SkinBar(
      fill: dark ? const Color(0xFFD6F0FD) : const Color(0xFF0F3550),
      ink: dark ? const Color(0xFF06101A) : const Color(0xFFF2F8FC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DialRadius.tile),
        side: BorderSide(
          color: dark ? const Color(0xFFFFFFFF) : const Color(0x997FC4E6),
        ),
      ),
    );
  }

  @override
  Matrix4? pressTransform(SkinSurface s) {
    if (!_cracks.contains(s.part)) return null;
    final Offset o = IcePress.joltAt(s.sincePress);
    if (o == Offset.zero) return null;
    return Matrix4.translationValues(o.dx, o.dy, 0);
  }

  @override
  void onPress(SkinPress press, SkinFx fx) {
    final math.Random r = fx.random;
    if (press.part == SkinPart.fanTile) {
      final IceTones t = _Ice.tones(press.palette);
      for (int i = 0; i < 9; i++) {
        final double a = r.nextDouble() * math.pi * 2;
        final double v = 60 + r.nextDouble() * 110;
        fx.emit(
          kind: i < 6 ? _shard : _dust,
          at: press.touch,
          velocity: Offset(math.cos(a) * v, math.sin(a) * v - 60),
          size: i < 6 ? 5 + r.nextDouble() * 6 : 1.6,
          life: 0.6,
          spin: r.nextDouble() * 10 - 5,
          color: t.shard,
          drag: 0.6,
        );
      }
      return;
    }
    if (!_cracks.contains(press.part)) {
      // A pinch of ice dust where the finger lands.
      for (int i = 0; i < 7; i++) {
        final double a = r.nextDouble() * math.pi * 2;
        fx.emit(
          kind: _dust,
          at: press.touch,
          velocity: Offset(math.cos(a), math.sin(a) - 0.6) * 70,
          size: i < 2 ? 5 : 1.6,
          life: 0.6,
          gravity: 0.3,
          drag: 2,
        );
      }
      return;
    }
    final IceTones t = _Ice.tones(press.palette);
    final bool deep =
        press.part == SkinPart.filledButton ||
        press.part == SkinPart.trainFilled ||
        press.part == SkinPart.logButton;
    final Color fill = deep
        ? iceAlpha(Color.lerp(t.deepBottom, t.deepTop, 0.4)!, 0.62)
        : t.shard;
    final IceFracture f = IceFracture(
      bounds: RRect.fromRectAndRadius(
        press.rect,
        Radius.circular(math.min(press.rect.shortestSide / 2, 22)),
      ),
      touch: press.touch,
      seed: press.seed,
      rays: (7 + press.rect.width / 60).round().clamp(8, 13),
      rings: (press.rect.longestSide / 45).round().clamp(4, 7),
    );
    for (final IceShard shard in f.shards) {
      fx.emit(
        kind: _shard,
        at: shard.origin,
        velocity: Offset(shard.vx, shard.vy),
        size: shard.size,
        life: 0.7,
        rotation: r.nextDouble() * 0.4 - 0.2,
        spin: shard.spin,
        color: fill,
        delay: IcePress.shatterAt + shard.delay,
      );
    }
    // By day sparks would read as marks on the page: dust only.
    final bool night = press.palette.brightness == Brightness.dark;
    for (int i = 0; i < 14; i++) {
      final double a = r.nextDouble() * math.pi * 2;
      final double v = 40 + r.nextDouble() * 100;
      fx.emit(
        kind: night && i < 3 ? _star : _dust,
        at: press.touch,
        velocity: Offset(math.cos(a) * v, math.sin(a) * v - 40),
        size: i < 3 ? 4 + r.nextDouble() * 3 : 1.4 + r.nextDouble(),
        life: 0.5 + r.nextDouble() * 0.3,
        gravity: 0.5,
        drag: 1.5,
        delay: 0.03,
      );
    }
  }

  static final Paint _pp = Paint()..isAntiAlias = true;

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    final IceTones t = _Ice.tones(palette);
    final double a = p.alpha;
    switch (p.kind) {
      case _shard:
        final double tumble = math.cos(p.age * (4 + p.seed % 7) + p.seed);
        final double lit = math
            .pow(math.max(0, math.sin(p.age * (4 + p.seed % 7) + p.seed)), 8)
            .toDouble();
        final double shrink = 1 - 0.4 * p.t;
        final double s = p.size * 0.55 * shrink;
        canvas
          ..save()
          ..translate(p.x, p.y)
          ..rotate(p.rotation)
          ..scale(s, s * (0.25 + 0.75 * tumble.abs()));
        final Path shape = _Ice.shard(p.seed);
        _pp
          ..style = PaintingStyle.fill
          ..blendMode = BlendMode.srcOver
          ..color = iceAlpha(p.color, a);
        canvas.drawPath(shape, _pp);
        _pp
          ..style = PaintingStyle.stroke
          ..strokeWidth = (0.9 + 0.6 * lit) / s
          ..color = t.dark
              ? iceAlpha(t.glint, a * (0.5 + 0.5 * lit))
              : iceAlpha(Color.lerp(t.crackShade, t.glint, lit)!, a * 0.9);
        canvas.drawPath(shape, _pp);
        canvas.restore();
        if (lit > 0.8 && p.size > 6) {
          _pp
            ..style = PaintingStyle.fill
            ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver
            ..color = iceAlpha(t.glint, (lit - 0.8) / 0.2 * a);
          paintIceStar(canvas, Offset(p.x, p.y), 3 + p.size * 0.3, _pp);
        }
      case _star:
        final double tw = math.sin(p.t * math.pi);
        _pp
          ..style = PaintingStyle.fill
          ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver
          ..color = t.dark
              ? iceAlpha(t.glint, tw)
              : iceAlpha(t.dustShade, tw * 1.4);
        paintIceStar(canvas, Offset(p.x, p.y), p.size * (0.5 + 0.5 * tw), _pp);
      default:
        _pp
          ..style = PaintingStyle.fill
          ..blendMode = BlendMode.srcOver
          ..color = iceAlpha(t.dark ? t.glint : t.dustShade, a);
        canvas.drawCircle(Offset(p.x, p.y), p.size / 2, _pp);
    }
  }

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    // Ready the frost pane now, off the UI thread, so the first transition
    // does not wait on it.
    if (occasion != SkinOccasion.entrySaved && !fx.screen.isEmpty) {
      _Ice.prepare(fx.screen, fx.palette);
    }
  }

  @override
  SkinOverlay? overlay(SkinOccasion occasion) =>
      overlayAt(occasion, SkinOccasionContext.nowhere);

  // The freeze spreads from the tapped theme; the crystal blooms from the
  // control that saved the entry.
  @override
  SkinOverlay? overlayAt(SkinOccasion occasion, SkinOccasionContext where) =>
      switch (occasion) {
        SkinOccasion.launch => _Thaw(where.dial?.center),
        SkinOccasion.themeChosen => _FreezeOver(where.origin),
        // From the control that saved, not the point logged on the dial.
        SkinOccasion.entrySaved => _Bloom(
          where.source?.center ?? where.logButton?.center ?? where.at,
        ),
      };

  @override
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) => _Ice.rim(disc).paint(canvas, _Ice.tones(palette));
}

// What the skin keeps between frames: geometry and pictures built once per
// shape, never per frame. Bounded, so a long session cannot grow it.
abstract final class _Ice {
  static final Map<DialPalette, IceTones> _tones = <DialPalette, IceTones>{};
  static final Map<int, IceControl> _controls = <int, IceControl>{};
  static final Map<int, IceLogGem> _gems = <int, IceLogGem>{};
  static final Map<int, IcePress> _presses = <int, IcePress>{};
  static final Map<int, IceDialRim> _rims = <int, IceDialRim>{};
  static final Map<Size, FrostSheet> _sheets = <Size, FrostSheet>{};
  static final Map<Size, IceBackdrop> _grounds = <Size, IceBackdrop>{};
  static final Map<int, IceVeil> _veils = <int, IceVeil>{};
  static final Map<int, IceBloom> _blooms = <int, IceBloom>{};
  static final List<Path> _shards = _makeShards();

  static IceTones tones(DialPalette p) => _tones[p] ??= IceTones.of(p);

  static void _bound<K, V>(Map<K, V> m, int max, void Function(V) drop) {
    if (m.length < max) return;
    final K first = m.keys.first;
    drop(m.remove(first) as V);
  }

  static IceControl control(SkinSurface s, IceSlabStyle style) {
    final int key = Object.hash(style, s.rect, s.radius, s.seed);
    final IceControl? hit = _controls[key];
    if (hit != null) return hit;
    _bound(_controls, 160, (IceControl c) => c.dispose());
    return _controls[key] = IceControl(
      RRect.fromRectAndRadius(s.rect, Radius.circular(s.radius)),
      style: style,
      seed: s.seed,
      // A tally tile keeps only 6 pt above and below its words.
      band: s.part == SkinPart.tile ? 5 : null,
    );
  }

  static IceLogGem gem(SkinSurface s) {
    final int key = Object.hash(s.rect, s.seed);
    final IceLogGem? hit = _gems[key];
    if (hit != null) return hit;
    _bound(_gems, 8, (IceLogGem g) => g.dispose());
    return _gems[key] = IceLogGem(
      center: s.rect.center,
      radius: s.rect.shortestSide / 2,
      seed: s.seed,
    );
  }

  static IcePress press(SkinSurface s) {
    final int key = Object.hash(s.rect, s.touch, s.seed);
    final IcePress? hit = _presses[key];
    if (hit != null) return hit;
    _bound(_presses, 6, (IcePress _) {});
    final bool deep =
        s.part == SkinPart.filledButton ||
        s.part == SkinPart.trainFilled ||
        s.part == SkinPart.logButton;
    return _presses[key] = IcePress(
      bounds: s.rrect,
      touch: s.touch!,
      seed: s.seed,
      deep: deep,
    );
  }

  static IceDialRim rim(Rect disc) {
    final int key = Object.hash(disc.center, disc.width);
    final IceDialRim? hit = _rims[key];
    if (hit != null) return hit;
    _bound(_rims, 4, (IceDialRim r) => r.dispose());
    return _rims[key] = IceDialRim(
      center: disc.center,
      radius: disc.width / 2,
      width: math.max(8, disc.width * 0.045),
    );
  }

  static FrostSheet sheet(Size size) {
    final FrostSheet? hit = _sheets[size];
    if (hit != null) return hit;
    // A transition in flight may still hold the one dropped; it is left to
    // the collector rather than disposed under it.
    _bound(_sheets, 3, (FrostSheet _) {});
    return _sheets[size] = FrostSheet(size);
  }

  static void prepare(Size size, DialPalette palette) {
    final FrostSheet s = sheet(size);
    final double ratio = math.min(
      2,
      ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 2,
    );
    s.rasterizeLater(tones(palette), ratio);
  }

  static IceBackdrop ground(Size size) {
    final IceBackdrop? hit = _grounds[size];
    if (hit != null) return hit;
    _bound(_grounds, 3, (IceBackdrop _) {});
    return _grounds[size] = IceBackdrop(size);
  }

  static IceVeil veil(Size size, EdgeInsets padding) {
    final int key = Object.hash(size, padding);
    final IceVeil? hit = _veils[key];
    if (hit != null) return hit;
    _bound(_veils, 3, (IceVeil v) => v.dispose());
    return _veils[key] = IceVeil(size, padding: padding);
  }

  static IceBloom bloom(Size size, Offset? from) {
    final Offset c = from ?? Offset(size.width / 2, size.height * 0.74);
    final int key = Object.hash(size, c);
    final IceBloom? hit = _blooms[key];
    if (hit != null) return hit;
    _bound(_blooms, 4, (IceBloom _) {});
    return _blooms[key] = IceBloom(
      center: c,
      radius: math.min(size.width * 0.2, 84),
    );
  }

  // Two dozen angular pieces round their own centre, a unit across.
  static List<Path> _makeShards() {
    final IceRng r = IceRng(41);
    return <Path>[
      for (int i = 0; i < 24; i++)
        () {
          final int n = 3 + (r.next() * 3).floor();
          final double a0 = r.range(0, math.pi * 2);
          return Path()..addPolygon(<Offset>[
            for (int k = 0; k < n; k++)
              () {
                final double a = a0 + (k + r.signed() * 0.3) * math.pi * 2 / n;
                final double d = r.range(0.55, 1);
                return Offset(math.cos(a) * d, math.sin(a) * d * 0.8);
              }(),
          ], true);
        }(),
    ];
  }

  static Path shard(int seed) => _shards[seed % _shards.length];
}

class _IceGround extends SkinLayer {
  const _IceGround();

  // The aurora's folds turn at under a radian a second and the dust drifts
  // a few points a second.
  static const int rate = 15;

  @override
  bool get animated => true;

  @override
  int get fps => rate;

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) => _Ice.ground(
    size,
  ).paint(canvas, _Ice.tones(state.palette), state.still ? 0 : state.time);
}

class _IceBreath extends SkinLayer {
  const _IceBreath();

  // Frost and its pale edge keep to the window's rim (IceVeil): 7 pt down
  // each side with 6 more of fading, the status bar's strip and the home
  // indicator's. The safe area is not known here, so the strips are as deep
  // as any device's.
  @override
  List<Rect>? bakeAreas(Size size) {
    const double top = 72, bottom = 46, side = 15;
    if (size.height < top + bottom + 40 || size.width < side * 2 + 40) {
      return null;
    }
    return <Rect>[
      Rect.fromLTRB(0, 0, size.width, top),
      Rect.fromLTRB(0, size.height - bottom, size.width, size.height),
      Rect.fromLTRB(0, top, side, size.height - bottom),
      Rect.fromLTRB(size.width - side, top, size.width, size.height - bottom),
    ];
  }

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _Ice.veil(size, state.padding).paint(canvas, _Ice.tones(state.palette));
}

// Launch: the window opens frosted over and clears from the middle.
class _Thaw extends SkinOverlay {
  const _Thaw(this.centre);

  // The Day Dial's centre when it shows; else the window's middle.
  final Offset? centre;

  @override
  Duration get duration => const Duration(milliseconds: 1200);

  static final Map<int, IceLaunch> _runs = <int, IceLaunch>{};

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    if (_runs.length > 4) _runs.clear();
    final IceLaunch run = _runs[Object.hash(size, centre)] ??= IceLaunch(
      _Ice.sheet(size),
      centre: centre,
    );
    run.paint(canvas, _Ice.tones(palette), t);
  }
}

// Theme picked: frost spreads over the window, cracks and falls away in
// shards; the theme takes over under the full frost.
class _FreezeOver extends SkinOverlay {
  const _FreezeOver(this.tap);

  // Global; null is the lower middle of the window.
  final Offset? tap;

  static final Map<int, IceThemeSwitch> _runs = <int, IceThemeSwitch>{};

  @override
  Duration get duration => const Duration(milliseconds: 1700);

  @override
  Duration get swapAfter =>
      Duration(milliseconds: (IceThemeSwitch.frozen * 1700).round() + 20);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final Offset from = tap ?? Offset(size.width / 2, size.height * 0.62);
    if (_runs.length > 4) _runs.clear();
    final IceThemeSwitch run = _runs[Object.hash(size, from)] ??=
        IceThemeSwitch(_Ice.sheet(size), tap: from);
    run.paint(canvas, _Ice.tones(palette), t);
  }
}

// Entry saved: a crystal blooms up from the foot of the window, where the
// sheet's Save button was.
class _Bloom extends SkinOverlay {
  const _Bloom(this.from);

  // Global; null is the foot of the window.
  final Offset? from;

  @override
  Duration get duration => const Duration(milliseconds: 1500);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      _Ice.bloom(size, from).paint(canvas, _Ice.tones(palette), t);
}

// Pages: frost closes in over the page being left, and the page arriving
// thaws clear. The back swipe keeps the app's own slide.
class _FrostPages extends PageTransitionsBuilder {
  const _FrostPages();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 540);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 540);

  @override
  Widget buildTransitions<T>(
    PageRoute<T>? route,
    BuildContext? context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final DialPageTransitionsBuilder app = DialPageTransitionsBuilder(
      backGesture:
          context != null && Theme.of(context).platform == TargetPlatform.iOS,
    );
    final bool reduced =
        context != null && MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      return app.buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    final bool swiping = route?.popGestureInProgress ?? false;
    // The tree keeps one shape whether or not a swipe is under way.
    return _FrostRoute(
      animation: animation,
      frozen: !swiping,
      child: app.buildTransitions(
        route,
        context,
        swiping ? animation : kAlwaysCompleteAnimation,
        swiping ? secondaryAnimation : kAlwaysDismissedAnimation,
        child,
      ),
    );
  }
}

class _FrostRoute extends StatelessWidget {
  const _FrostRoute({
    required this.animation,
    required this.frozen,
    required this.child,
  });

  final Animation<double> animation;
  final bool frozen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final DialPalette palette =
        SkinTheme.maybeOf(context)?.palette ??
        DialPalette.of(Theme.of(context).brightness);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (BuildContext context, Widget? child) {
        final double p = animation.value;
        final bool moving = frozen && p > 0 && p < 1;
        return CustomPaint(
          foregroundPainter: moving ? _FrostPainter(p, palette) : null,
          child: Opacity(
            opacity: !moving || IcePageTransition.showsNew(p) ? 1 : 0,
            child: child,
          ),
        );
      },
    );
  }
}

class _FrostPainter extends CustomPainter {
  _FrostPainter(this.p, this.palette);

  final double p;
  final DialPalette palette;

  static final Map<Size, IcePageTransition> _runs = <Size, IcePageTransition>{};

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _Ice.prepare(size, palette);
    final IcePageTransition run = _runs[size] ??= IcePageTransition(
      _Ice.sheet(size),
    );
    run.paint(canvas, _Ice.tones(palette), p);
  }

  @override
  bool shouldRepaint(_FrostPainter old) => old.p != p || old.palette != palette;
}

// A place switch: the place being left freezes over; the new one thaws.
class _FrostPane extends StatelessWidget {
  const _FrostPane({
    required this.t,
    required this.outgoing,
    required this.child,
  });

  final Animation<double> t;
  final ui.Image outgoing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final DialPalette palette =
        SkinTheme.maybeOf(context)?.palette ??
        DialPalette.of(Theme.of(context).brightness);
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (BuildContext context, Widget? child) => CustomPaint(
        foregroundPainter: t.value > 0 && t.value < 1
            ? _PanePainter(t.value, palette, outgoing)
            : null,
        child: child,
      ),
    );
  }
}

class _PanePainter extends CustomPainter {
  _PanePainter(this.p, this.palette, this.outgoing);

  final double p;
  final DialPalette palette;
  final ui.Image outgoing;

  static final Map<Size, IcePageTransition> _runs = <Size, IcePageTransition>{};

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _Ice.prepare(size, palette);
    final IcePageTransition run = _runs[size] ??= IcePageTransition(
      _Ice.sheet(size),
      seed: 29,
    );
    // Frost closes in from the edges over the place being left; the place
    // arriving is uncovered only under full frost, then thaws clear.
    if (!IcePageTransition.showsNew(p)) {
      canvas.drawImageRect(
        outgoing,
        Rect.fromLTWH(
          0,
          0,
          outgoing.width.toDouble(),
          outgoing.height.toDouble(),
        ),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    run.paint(canvas, _Ice.tones(palette), p);
  }

  @override
  bool shouldRepaint(_PanePainter old) =>
      old.p != p || old.palette != palette || old.outgoing != outgoing;
}
