import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/dial_layout.dart';
import 'package:tracker/data/fan_layout.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/skin_art/neon/neon_backdrop.dart';
import 'package:tracker/design/skin_art/neon/neon_controls.dart';
import 'package:tracker/design/skin_art/neon/neon_occasions.dart';
import 'package:tracker/design/skin_art/neon/neon_palette.dart';
import 'package:tracker/design/skin_art/neon/neon_press.dart';
import 'package:tracker/design/skin_art/neon/neon_transitions.dart';
import 'package:tracker/design/skin_art/neon/neon_tube.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

// Neon wired into the engine. Every control is a tube: filled buttons are lit
// sign boxes (their label is the app's dark ink on the lit panel), the rest
// are pink or cyan outlines over dark glass. A press buzzes the tube (off, on,
// off, a flash), runs a chromatic streak round it and throws sparks; places
// are a sign whose unlit letters stutter now and then; the outrun night sits
// behind the places, scanlines over everything.

// Shared by every control: glows rasterised once, shapes and gradients kept.
final NeonChrome _chrome = NeonChrome();

const int _spark = 0;

class NeonSkin extends Skin {
  const NeonSkin();

  static const Set<SkinPart> _parts = <SkinPart>{
    SkinPart.filledButton,
    SkinPart.outlinedButton,
    SkinPart.trainFilled,
    SkinPart.trainOutline,
    SkinPart.trainQuiet,
    SkinPart.textButton,
    SkinPart.iconButton,
    SkinPart.card,
    SkinPart.tile,
    SkinPart.row,
    SkinPart.pill,
    SkinPart.chip,
    SkinPart.circleButton,
    SkinPart.placeBar,
    SkinPart.placeButton,
    SkinPart.logButton,
    SkinPart.sheet,
    SkinPart.strip,
    SkinPart.fanTile,
    SkinPart.themeTile,
    SkinPart.dial,
  };

  @override
  bool skins(SkinPart part) => _parts.contains(part);

  // A Material button is clipped to its box, so its tube's halo is drawn
  // tight enough to fade out inside this room.
  @override
  EdgeInsets get buttonRoom =>
      const EdgeInsets.symmetric(horizontal: 6, vertical: 6);

  @override
  Duration get pressSpan => const Duration(milliseconds: 900);

  // The sign's own tubes strike when they first appear: the bar and the Log
  // button at launch, a sheet as it opens. Cards and buttons scroll into
  // view too often to flicker every time.
  @override
  Duration appearSpan(SkinPart part) => switch (part) {
    SkinPart.placeBar ||
    SkinPart.placeButton ||
    SkinPart.logButton ||
    SkinPart.sheet => const Duration(milliseconds: 520),
    _ => Duration.zero,
  };

  // A tube striking: on, off, on, off, then on, each control a beat apart.
  static double _appear(SkinSurface s) {
    final double t = s.sinceShown;
    if (t.isInfinite) return 1;
    final double start = (s.seed % 5) * 0.04;
    final double k = (t - start) / 0.3;
    if (k <= 0) return 0;
    if (k >= 1) return 1;
    const List<double> steps = <double>[0.7, 0.05, 0.9, 0.15, 1];
    return steps[(k * steps.length).floor().clamp(0, steps.length - 1)];
  }

  // The unlit places stutter, and the Log button's glint runs round it.
  @override
  bool animates(SkinPart part) =>
      part == SkinPart.placeButton || part == SkinPart.logButton;

  @override
  SkinHaptic haptic(SkinPart part) => switch (part) {
    SkinPart.pill ||
    SkinPart.placeButton ||
    SkinPart.row => SkinHaptic.selection,
    _ => SkinHaptic.light,
  };

  @override
  SkinPhysics get physics => const SkinPhysics(gravity: NeonSpark.gravity);

  // The undo bar: dark glass in a cyan tube, its words in the text colour.
  @override
  SkinBar undoBar(DialPalette palette) => SkinBar(
    fill: palette.surface.withValues(alpha: 0.94),
    ink: palette.text,
    shape: const _TubeBar(),
  );

  @override
  SkinLayer get backdrop => const _Night();

  @override
  SkinLayer get veil => const _Scanlines();

  @override
  PageTransitionsBuilder get pageTransitions => const _VhsPages();

  @override
  SkinPlaceSwitch get placeSwitch =>
      (BuildContext context, Animation<double> t, Widget child) =>
          NeonScanTransition(progress: t, child: child);

  @override
  Duration get placeSwitchDuration =>
      Duration(milliseconds: (neonScanSeconds * 1000).round());

  // The tube each part is lit in, or null for none at rest.
  static NeonTubeInk? _ink(SkinSurface s) => switch (s.part) {
    SkinPart.filledButton || SkinPart.trainFilled => NeonTubeInk.pink,
    SkinPart.outlinedButton ||
    SkinPart.trainOutline ||
    SkinPart.circleButton => NeonTubeInk.cyan,
    SkinPart.card ||
    SkinPart.tile ||
    SkinPart.sheet ||
    SkinPart.strip => NeonTubeInk.dusk,
    SkinPart.pill || SkinPart.chip => s.selected ? NeonTubeInk.pink : null,
    SkinPart.placeButton => s.selected ? NeonTubeInk.pink : null,
    _ => null,
  };

  static bool _boxed(SkinPart part) =>
      part == SkinPart.filledButton || part == SkinPart.outlinedButton;

  // A card or a tile buzzes like a button when it is tapped; a sheet and the
  // bar are never pressed.
  static bool _pressable(SkinPart part) =>
      part != SkinPart.sheet && part != SkinPart.placeBar;

  // The tube's power: the press's buzz, held bright while the finger is
  // down, dark when disabled.
  static double _power(SkinSurface s) {
    if (s.disabled) return 0;
    final double p = neonPressPower(s.sincePress, reduceMotion: s.still);
    return (s.pressed && p >= 1 ? math.max(p, 1.4) : p) * _appear(s);
  }

  static NeonShape _shape(SkinSurface s) =>
      _chrome.rrect(s.rect.size, math.min(s.radius, s.rect.shortestSide / 2));

  // A Material button: a filled one is a lit sign box, an outlined one dark
  // glass.
  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    final RRect rr = s.rrect;
    if (s.part == SkinPart.filledButton) {
      final Color base = s.disabled
          ? s.palette.surface2
          : (s.fill ?? s.palette.accent);
      canvas.drawRRect(rr, Paint()..color = base);
      if (!s.disabled) {
        _panelSheen(canvas, rr);
      }
    } else {
      canvas.drawRRect(
        rr,
        Paint()..color = s.palette.bg.withValues(alpha: 0.85),
      );
      if (s.fill case final Color tint when tint.a > 0) {
        canvas.drawRRect(rr, Paint()..color = tint);
      }
    }
  }

  // The lit panel is brighter at its middle, as a box lit from inside is.
  static void _panelSheen(Canvas canvas, RRect rr) {
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const <Color>[
            Color(0x33FFFFFF),
            Color(0x00FFFFFF),
            Color(0x26120020),
          ],
        ).createShader(rr.outerRect),
    );
  }

  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    switch (s.part) {
      case SkinPart.trainFilled:
        // Train's filled button draws its own fill; this is the box's light
        // spilling round it.
        break;
      case SkinPart.trainOutline:
      case SkinPart.trainQuiet:
        canvas.drawRRect(
          s.rrect,
          Paint()..color = s.palette.bg.withValues(alpha: 0.85),
        );
      default:
        break;
    }
  }

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    switch (s.part) {
      case SkinPart.placeBar:
        _placeBar(canvas, s);
        return;
      case SkinPart.placeButton:
        _placeButton(canvas, s);
        return;
      case SkinPart.logButton:
        _logButton(canvas, s);
        return;
      case SkinPart.row:
        _rowPress(canvas, s);
        return;
      case SkinPart.fanTile:
        _fanTile(canvas, s);
        return;
      case SkinPart.themeTile:
        _themeTile(canvas, s);
        return;
      case SkinPart.trainQuiet:
      case SkinPart.textButton:
        _quiet(canvas, s);
        return;
      case SkinPart.iconButton:
        _iconRing(canvas, s);
        return;
      default:
        break;
    }
    final NeonTubeInk? ink = _ink(s);
    if (ink == null) return;
    final bool pressable = _pressable(s.part);
    final double power = pressable ? _power(s) : _appear(s);
    final double rest = switch (s.part) {
      SkinPart.card || SkinPart.tile => 0.62,
      SkinPart.sheet || SkinPart.strip => 0.9,
      _ => 1,
    };
    final NeonShape shape = s.part == SkinPart.sheet || s.part == SkinPart.strip
        ? _sheetEdge(s)
        : _shape(s);
    // A flicker's dark beat dims the whole control, its label included: the
    // sign goes out.
    if (pressable && power < 0.5 && !s.disabled) {
      canvas.drawRRect(
        s.rrect,
        Paint()..color = s.palette.bg.withValues(alpha: 0.55 * (1 - power * 2)),
      );
    }
    paintNeonTube(
      canvas,
      shape,
      s.rect.topLeft,
      ink,
      power * rest,
      cache: _chrome.glows,
      width: s.part == SkinPart.card || s.part == SkinPart.tile ? 1.5 : 2,
      bloom: pressable && !_boxed(s.part)
          ? neonPressBloom(s.sincePress, reduceMotion: s.still)
          : 1,
      glass: !s.clipped,
      spread: _boxed(s.part) ? 0.25 : 1,
    );
    if (pressable && s.sincePress.isFinite && !s.still) {
      final Offset touch = (s.touch ?? s.rect.center) - s.rect.topLeft;
      paintNeonStreak(
        canvas,
        shape,
        s.rect.topLeft,
        s.sincePress,
        shape.nearest(touch),
      );
    }
  }

  // A row has no tube of its own (its card has one); pressed, a cyan tube
  // strikes round it with the buzz and the streak.
  void _rowPress(Canvas canvas, SkinSurface s) {
    if (!s.pressed && !s.sincePress.isFinite) return;
    final double p = _power(s);
    final Rect r = s.rect.deflate(3);
    if (r.isEmpty) return;
    final NeonShape shape = _chrome.rrect(
      r.size,
      math.min(math.max(s.radius, 10), r.shortestSide / 2),
    );
    paintNeonTube(
      canvas,
      shape,
      r.topLeft,
      NeonTubeInk.cyan,
      // Held, it stays lit after the flicker; let go, it dies with the
      // flash.
      s.pressed ? (p >= 1 ? math.max(p, 1.2) : p) : math.max(0, (p - 1) * 2.2),
      cache: _chrome.glows,
      width: 1.5,
      glass: false,
    );
    if (s.sincePress.isFinite && !s.still) {
      paintNeonStreak(
        canvas,
        shape,
        r.topLeft,
        s.sincePress,
        shape.nearest((s.touch ?? r.center) - r.topLeft),
      );
    }
  }

  // The Log fan: the first wedge carries the fan's two rings, a pink tube
  // just outside the wedges and a cyan one just inside, so they light once
  // and grow with the fan. A pressed wedge flashes the outer ring over
  // itself and throws sparks. The wedges' fills are the habits' own.
  void _fanTile(Canvas canvas, SkinSurface s) {
    final Offset c = s.rect.center;
    // The wedge's box is the whole fan, outer radius plus 8, at its scale.
    final double scale = s.rect.width / 2 / (FanGeometry.outer + 8);
    if (s.index == 0) {
      for (final (double r, NeonTubeInk ink, double w, double power)
          in <(double, NeonTubeInk, double, double)>[
            ((FanGeometry.outer + 4) * scale, NeonTubeInk.pink, 2, 1),
            ((FanGeometry.inner - 4) * scale, NeonTubeInk.cyan, 1.4, 0.8),
          ]) {
        if (r <= 2) continue;
        paintNeonTube(
          canvas,
          _chrome.circle(r),
          c - Offset(r, r),
          ink,
          power * _appear(s),
          cache: _chrome.glows,
          width: w,
          glass: false,
        );
      }
    }
    final Offset? touch = s.touch;
    if (touch == null || (!s.pressed && !s.sincePress.isFinite)) return;
    final double p = _power(s);
    final double lit = s.pressed
        ? (p >= 1 ? math.max(p, 1.3) : p)
        : math.max(0, (p - 1) * 2.2);
    if (lit <= 0) return;
    final double a = (touch - c).direction;
    final double r = (FanGeometry.outer + 4) * scale;
    final Rect ring = Rect.fromCircle(center: c, radius: r);
    final Paint arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.plus;
    for (final (double w, Color color, double alpha)
        in <(double, Color, double)>[
          (12, NeonInk.pink, 0.22),
          (5, NeonInk.pink, 0.6),
          (1.6, NeonInk.white, 0.95),
        ]) {
      arc
        ..strokeWidth = w
        ..color = color.withValues(alpha: math.min(1, alpha * lit));
      canvas.drawArc(ring, a - 0.38, 0.76, false, arc);
    }
  }

  // A theme in the picker: a tube round its tile, lit pink for the theme
  // on and dim glass for the rest, which strikes when pressed.
  void _themeTile(Canvas canvas, SkinSurface s) {
    final double p = _power(s);
    final double power = s.selected
        ? p
        : s.pressed
        ? (p >= 1 ? math.max(p, 1.2) : p)
        : s.sincePress.isFinite
        ? 0.3 + math.max(0, (p - 1) * 2)
        : 0.3;
    final NeonShape shape = _shape(s);
    paintNeonTube(
      canvas,
      shape,
      s.rect.topLeft,
      s.selected ? NeonTubeInk.pink : NeonTubeInk.cyan,
      power,
      cache: _chrome.glows,
      width: s.selected ? 2 : 1.5,
    );
    if (s.sincePress.isFinite && !s.still) {
      paintNeonStreak(
        canvas,
        shape,
        s.rect.topLeft,
        s.sincePress,
        shape.nearest((s.touch ?? s.rect.center) - s.rect.topLeft),
      );
    }
  }

  // An icon button has no tube at rest; pressed, a cyan ring lights inside
  // its own shape, which clips it.
  void _iconRing(Canvas canvas, SkinSurface s) {
    final double power = _power(s);
    final double p = s.pressed && power >= 1 ? 1.2 : power - 1;
    if (p <= 0) return;
    final double r = s.rect.shortestSide / 2 - 4;
    if (r < 6) return;
    paintNeonTube(
      canvas,
      _chrome.circle(r),
      s.rect.center - Offset(r, r),
      NeonTubeInk.cyan,
      p,
      cache: _chrome.glows,
      width: 1.6,
      glass: false,
      spread: 0.25,
    );
  }

  // A quiet button has no tube; its underline lights while pressed. A text
  // button is clipped to its own shape, so its glow is kept tight.
  void _quiet(Canvas canvas, SkinSurface s) {
    final double power = _power(s);
    final double p = s.pressed && power >= 1 ? 1.2 : power - 1;
    if (p <= 0) return;
    final double w = math.min(s.rect.width - 16, 160);
    final NeonShape line = _chrome.shape(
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
      Offset(s.rect.center.dx - w / 2, s.rect.bottom - 6),
      NeonTubeInk.pink,
      p,
      cache: _chrome.glows,
      width: 1.6,
      glass: false,
      spread: s.clipped ? 0.25 : 1,
    );
  }

  NeonShape _sheetEdge(SkinSurface s) {
    final double w = s.rect.width;
    final double r = math.min(s.radius, 28);
    final double drop = r + 18;
    return _chrome.shape(
      ('sheetEdge', w, r),
      () => NeonShape.path(
        ('sheetEdge', w, r),
        Path()
          ..moveTo(0, drop)
          ..lineTo(0, r)
          ..arcToPoint(Offset(r, 0), radius: Radius.circular(r))
          ..lineTo(w - r, 0)
          ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
          ..lineTo(w, drop),
      ),
    );
  }

  // The bar: a long pink tube along its top.
  void _placeBar(Canvas canvas, SkinSurface s) {
    final double w = s.rect.width;
    final NeonShape edge = _chrome.shape(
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
      s.rect.topLeft,
      NeonTubeInk.pink,
      0.6 * _appear(s),
      cache: _chrome.glows,
      width: 1.2,
    );
  }

  // A place: lit in a pink pill when shown; otherwise a dim sign that now and
  // then stutters, dimmed by a veil of the bar's own dark over it.
  void _placeButton(Canvas canvas, SkinSurface s) {
    if (s.selected) {
      final Rect pill = s.rect.deflate(2);
      paintNeonTube(
        canvas,
        _chrome.rrect(pill.size, math.min(s.radius, pill.shortestSide / 2)),
        pill.topLeft,
        NeonTubeInk.pink,
        _power(s),
        cache: _chrome.glows,
        width: 1.6,
      );
      return;
    }
    final double sign = s.still
        ? 0.4
        : neonSignPower(s.seed % 7, false, s.time, seed: s.seed);
    // 0.4 is the resting dim; lower is the stutter's dark beat.
    final double dark = ((0.4 - sign) / 0.4).clamp(0.0, 1.0);
    final double bright = ((sign - 0.4) / 0.6).clamp(0.0, 1.0);
    if (dark > 0) {
      canvas.drawRRect(
        s.rrect,
        Paint()..color = s.palette.bg.withValues(alpha: 0.7 * dark),
      );
    }
    if (bright > 0) {
      canvas.drawRRect(
        s.rrect,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = NeonInk.pink.withValues(alpha: 0.12 * bright),
      );
    }
  }

  void _logButton(Canvas canvas, SkinSurface s) {
    final double r = s.rect.shortestSide / 2;
    final Offset c = s.rect.center;
    final double power = _power(s);
    // The app's lit disc stays; round it a pink tube and a cyan halo ring.
    paintNeonTube(
      canvas,
      _chrome.circle(r + 1),
      c - Offset(r + 1, r + 1),
      NeonTubeInk.pink,
      power,
      cache: _chrome.glows,
      width: 2.2,
      bloom: neonPressBloom(s.sincePress, reduceMotion: s.still),
    );
    final double outer = r + 7;
    paintNeonTube(
      canvas,
      _chrome.circle(outer),
      c - Offset(outer, outer),
      NeonTubeInk.cyan,
      power * 0.8,
      cache: _chrome.glows,
      width: 1.2,
    );
    if (power < 0.5) {
      canvas.drawCircle(
        c,
        r,
        Paint()..color = s.palette.bg.withValues(alpha: 0.6 * (1 - power * 2)),
      );
    }
    if (!s.still) {
      final double a = (s.time % 4) / 4 * 2 * math.pi - math.pi / 2;
      final Rect ring = Rect.fromCircle(center: c, radius: outer);
      final Paint glint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..blendMode = BlendMode.plus;
      for (int i = 0; i < 6; i++) {
        glint
          ..color = NeonInk.white.withValues(
            alpha: power.clamp(0.0, 1.0) * 0.7 * (1 - i / 6),
          )
          ..strokeWidth = 2 - i * 0.2;
        canvas.drawArc(ring, a - (i + 1) * 0.1, 0.1, false, glint);
      }
    }
    if (s.sincePress.isFinite && !s.still) {
      final NeonShape ring = _chrome.circle(r + 1);
      final Offset touch = (s.touch ?? c) - (c - Offset(r + 1, r + 1));
      paintNeonStreak(
        canvas,
        ring,
        c - Offset(r + 1, r + 1),
        s.sincePress,
        ring.nearest(touch),
      );
    }
  }

  @override
  Matrix4? pressTransform(SkinSurface s) {
    final double k = neonPressScale(s.sincePress, reduceMotion: s.still);
    if (k == 1) return null;
    final Offset c = s.rect.center;
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(k, k, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }

  @override
  void onPress(SkinPress press, SkinFx fx) {
    if (press.part == SkinPart.logButton) {
      _lastLog = press.rect;
    }
    // The tube buzzes twice: the engine's tap, then this one a beat later,
    // with the flicker's second strike.
    final SkinHaptic tap = haptic(press.part);
    if (tap != SkinHaptic.none && !fx.still) {
      Timer(const Duration(milliseconds: 65), () => fx.haptic(tap));
    }
    if (press.part == SkinPart.placeButton ||
        press.part == SkinPart.pill ||
        press.part == SkinPart.chip ||
        press.part == SkinPart.row) {
      return;
    }
    if (press.part == SkinPart.fanTile) {
      // From the outer ring over the touch, thrown outward.
      final Offset c = press.rect.center;
      final double r =
          (FanGeometry.outer + 4) *
          press.rect.width /
          2 /
          (FanGeometry.outer + 8);
      final Offset dir = Offset.fromDirection((press.touch - c).direction);
      final Offset at = c + dir * r;
      for (final NeonSpark spark in neonPressSparks(
        Rect.fromCenter(center: at - dir * 20, width: 40, height: 40),
        at,
        press.seed,
      )) {
        _emitSpark(fx, spark);
      }
      return;
    }
    for (final NeonSpark spark in neonPressSparks(
      press.rect,
      press.touch,
      press.seed,
    )) {
      _emitSpark(fx, spark);
    }
  }

  static void _emitSpark(SkinFx fx, NeonSpark spark) => fx.emit(
    kind: _spark,
    at: spark.origin,
    velocity: spark.velocity,
    rotation: spark.velocity.direction,
    size: 4.5,
    life: spark.life,
    drag: NeonSpark.drag,
    color: spark.color,
    delay: spark.delay,
  );

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    final double k = p.t;
    final double a = (1 - k) * (1 - k);
    final Offset at = Offset(p.x, p.y);
    // The trail shortens as drag slows the spark.
    final Offset back = Offset.fromDirection(p.rotation, -14 * (1 - k));
    canvas.drawLine(
      at + back,
      at,
      Paint()
        ..strokeCap = StrokeCap.round
        ..blendMode = BlendMode.plus
        ..strokeWidth = 1.6 * (1 - 0.5 * k)
        ..color = p.color.withValues(alpha: a),
    );
    paintNeonSprite(canvas, at, p.size * (1 - 0.4 * k), p.color, a);
  }

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    if (occasion != SkinOccasion.entrySaved) return;
    final (Offset from, Offset dial, double r) = _savedAnchors(
      fx.screen,
      fx.where,
    );
    for (final NeonSpark spark in neonSavedSparks(from, dial, r)) {
      _emitSpark(fx, spark);
    }
  }

  @override
  SkinOverlay? overlay(SkinOccasion occasion) =>
      overlayAt(occasion, SkinOccasionContext.nowhere);

  @override
  SkinOverlay? overlayAt(SkinOccasion occasion, SkinOccasionContext where) =>
      switch (occasion) {
        SkinOccasion.launch => const _Launch(),
        SkinOccasion.themeChosen => _Ignite(where.source),
        SkinOccasion.entrySaved => _Laser(where),
      };

  // A place switch with the place being left in hand: the scan line writes
  // the new place over the old.
  @override
  SkinPlaceReveal get placeReveal =>
      (
        BuildContext context,
        Animation<double> t,
        Widget incoming,
        ui.Image outgoing,
      ) => NeonScanReveal(progress: t, outgoing: outgoing, child: incoming);

  // A neon ring outside the face, hour ticks inside it, and a comet of
  // white light running round it every 6 s; under the beads, as every
  // skin's dial paint is. Held at the top under reduce motion.
  @override
  bool get animatesDial => true;

  @override
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) {
    final double r = disc.width / 2 + _ringOut;
    paintNeonDialRim(
      canvas,
      disc.center,
      r,
      chrome: _chrome,
      width: 2.4,
      t: time,
      reduceMotion: still,
    );
  }
}

// How far outside the dial's face its neon ring sits, in dial units.
const double _ringOut = 10;

// Where the Log button was last pressed: an entry saved is aimed from there.
Rect? _lastLog;

// The laser's ends: from the Log button (else where the entry was logged,
// else where the Log button was last pressed, else the bar's middle) to the
// Day Dial's neon ring. Where no dial is showing (an entry saved from Food
// or a session), the flare rings the point it came from instead.
(Offset, Offset, double) _savedAnchors(Size screen, SkinOccasionContext where) {
  final Offset from =
      where.logButton?.center ??
      where.origin ??
      _lastLog?.center ??
      Offset(screen.width / 2, screen.height - 64);
  final Rect? dial = where.dial;
  if (dial == null) {
    return (from, from, (where.logButton?.shortestSide ?? 48) / 2 + 6);
  }
  // The ring paintDial draws, in the dial's own units, scaled to its box.
  final double r =
      (DialFace.disc + _ringOut) * dial.shortestSide / DialFace.side;
  return (from, dial.center, r);
}

// The undo bar's shape: a rounded bar whose edge is a lit cyan tube.
class _TubeBar extends ShapeBorder {
  const _TubeBar();

  static const double _radius = 16;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(RRect.fromRectXY(rect, _radius, _radius));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    paintNeonTube(
      canvas,
      _chrome.rrect(rect.size, _radius),
      rect.topLeft,
      NeonTubeInk.cyan,
      1,
      cache: _chrome.glows,
      width: 1.6,
    );
  }
}

// Behind the places: the outrun night.
class _Night extends SkinLayer {
  const _Night();

  // The app's text crosses the sun as pages scroll, so it burns lower here
  // than in the launch's empty sky.
  static final NeonBackdrop _scene = NeonBackdrop(sunGlow: 0.55, sunSize: 0.32);

  @override
  bool get animated => true;

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _scene.paint(canvas, size, state.time, still: state.still);
}

// Over everything: scanlines and a vignette, recorded once a size; it never
// moves, so it keeps no clock running.
class _Scanlines extends SkinLayer {
  const _Scanlines();

  static final NeonVeil _veil = NeonVeil();

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _veil.paint(canvas, size, 0, still: true);
}

// Pushed pages: the VHS swipe. Under reduce motion, in a back swipe and for
// a full-screen dialog, the app's own transition.
class _VhsPages extends PageTransitionsBuilder {
  const _VhsPages();

  @override
  Duration get transitionDuration =>
      Duration(milliseconds: (neonVhsSeconds * 1000).round());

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
    final bool ios =
        context != null && Theme.of(context).platform == TargetPlatform.iOS;
    if (reduced || route == null || route.fullscreenDialog) {
      return DialPageTransitionsBuilder(
        backGesture: ios,
      ).buildTransitions(route, context, animation, secondaryAnimation, child);
    }
    final bool swiping = route.popGestureInProgress;
    final int seed = route.hashCode & 0xFF;
    final Widget tape = NeonVhsTransition(
      progress: swiping ? kAlwaysDismissedAnimation : secondaryAnimation,
      incoming: false,
      seed: seed,
      child: NeonVhsTransition(
        progress: swiping ? kAlwaysCompleteAnimation : animation,
        incoming: true,
        seed: seed,
        child: child,
      ),
    );
    if (!ios) return tape;
    // The back swipe follows the finger; the tree keeps one shape so the
    // page keeps its state when a swipe starts.
    return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
      route,
      context,
      swiping ? animation : kAlwaysCompleteAnimation,
      swiping ? secondaryAnimation : kAlwaysDismissedAnimation,
      tape,
    );
  }
}

// Launch: out of black the stars come up and the sun rises into place,
// flaring along the horizon; then the app under it stutters on like a sign.
class _Launch extends SkinOverlay {
  const _Launch();

  static final NeonBackdrop _scene = NeonBackdrop();

  @override
  Duration get duration =>
      Duration(milliseconds: (neonLaunchSeconds * 1000).round());

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final double cover = 1 - _stutterOn(t, 0.68, 0.94);
    if (cover <= 0) return;
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = Color.fromRGBO(0, 0, 0, cover),
    );
    _scene.paint(canvas, size, t * neonLaunchSeconds, state: neonLaunchSky(t));
    canvas.restore();
  }
}

// How far a sign has come on between from and to: on, off, on, off, then on
// for good, as a tube strikes.
double _stutterOn(double t, double from, double to) {
  final double k = (t - from) / (to - from);
  if (k <= 0) return 0;
  if (k >= 1) return 1;
  const List<double> steps = <double>[0.7, 0, 0.9, 0.1, 1, 1];
  return steps[(k * steps.length).floor().clamp(0, steps.length - 1)];
}

// The theme picked: the window goes dark and the theme changes under the
// dark. On the black the picked tile's outline strikes, then a NEON sign,
// letter by letter, each tube stuttering on; the screen comes back in bands
// from the top down, each striking like a tube, as the sign fades; last the
// floor, its grid rolling in from the horizon.
class _Ignite extends SkinOverlay {
  const _Ignite(this.tile);

  // The picked theme's tile, in window coordinates, when known.
  final Rect? tile;

  static const int _bands = 6;
  static const String _word = 'NEON';

  @override
  Duration get duration => const Duration(milliseconds: 3000);

  @override
  Duration get swapAfter => const Duration(milliseconds: 300);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final Paint dark = Paint()..color = NeonInk.skyTop;
    if (t < 0.09) {
      canvas.drawRect(
        Offset.zero & size,
        dark..color = NeonInk.skyTop.withValues(alpha: neonSmooth(0, 0.09, t)),
      );
      return;
    }
    // The floor's share of the window, under the horizon.
    final double floorTop = size.height * 0.86;
    final double bandH = floorTop / _bands;
    // How far the page has come back: the sign fades as it does.
    double revealed = 0;
    for (int i = 0; i < _bands; i++) {
      final double from = 0.56 + i * 0.045;
      final double on = _stutterOn(t, from, from + 0.08);
      revealed += on / _bands;
      if (on >= 1) continue;
      canvas.drawRect(
        Rect.fromLTWH(0, i * bandH, size.width, bandH + 0.5),
        dark..color = NeonInk.skyTop.withValues(alpha: 1 - on),
      );
      if (on > 0) {
        canvas.drawRect(
          Rect.fromLTWH(0, (i + 1) * bandH - 1, size.width, 2),
          Paint()
            ..blendMode = BlendMode.plus
            ..color = NeonInk.pink.withValues(alpha: on),
        );
      }
    }
    final double roll = Curves.easeOutCubic.transform(
      ((t - 0.74) / 0.26).clamp(0.0, 1.0),
    );
    final double top = floorTop + (size.height - floorTop) * roll;
    if (top < size.height) {
      canvas
        ..drawRect(
          Rect.fromLTRB(0, top, size.width, size.height),
          dark..color = NeonInk.skyTop,
        )
        ..drawRect(
          Rect.fromLTWH(0, top - 1, size.width, 2),
          Paint()
            ..blendMode = BlendMode.plus
            ..color = NeonInk.pink.withValues(alpha: t < 0.74 ? 0 : 0.9),
        );
    }
    final double fade = 1 - revealed;
    if (fade <= 0) return;
    final Rect? picked = tile;
    if (picked != null) {
      final double r = math.min(16, picked.shortestSide / 2);
      paintNeonTube(
        canvas,
        _chrome.rrect(picked.size, r),
        picked.topLeft,
        NeonTubeInk.pink,
        _stutterOn(t, 0.1, 0.2) * fade,
        cache: _chrome.glows,
        glass: false,
      );
    }
    _sign(canvas, size, t, fade);
  }

  // NEON in tube letters across the middle of the window, an underline
  // striking after them. Unlit, each letter is dim glass.
  void _sign(Canvas canvas, Size size, double t, double fade) {
    final double fontSize = math.min(size.width * 0.2, 120);
    final double gap = fontSize * 0.08;
    final List<TextPainter> lit = <TextPainter>[];
    double width = 0;
    for (int i = 0; i < _word.length; i++) {
      final double on = _stutterOn(t, 0.2 + i * 0.07, 0.3 + i * 0.07) * fade;
      final Color ink = i.isEven ? NeonInk.pink : NeonInk.cyan;
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: _word[i],
          style: TextStyle(
            fontFamily: DialFonts.display,
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.6
              ..strokeJoin = StrokeJoin.round
              ..color = Color.lerp(
                NeonInk.glass,
                Color.lerp(ink, NeonInk.white, 0.35),
                on,
              )!.withValues(alpha: math.max(0.6 * fade, on)),
            shadows: neonGlowShadows(ink, on * 1.4),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lit.add(tp);
      width += tp.width + (i == 0 ? 0 : gap);
    }
    double x = (size.width - width) / 2;
    final double h = lit.first.height;
    final double y = size.height * 0.42 - h / 2;
    for (final TextPainter tp in lit) {
      tp.paint(canvas, Offset(x, y));
      x += tp.width + gap;
      tp.dispose();
    }
    final double line = _stutterOn(t, 0.5, 0.56) * fade;
    final double w = width + fontSize * 0.3;
    paintNeonTube(
      canvas,
      _chrome.shape(
        ('signLine', w),
        () => NeonShape.path(
          ('signLine', w),
          Path()
            ..moveTo(0, 0)
            ..lineTo(w, 0),
        ),
      ),
      Offset((size.width - w) / 2, y + h + fontSize * 0.08),
      NeonTubeInk.cyan,
      line,
      cache: _chrome.glows,
      width: 2.4,
      glass: false,
    );
  }
}

// An entry saved: the Log button's laser to the dial's rim, which flares.
class _Laser extends SkinOverlay {
  const _Laser(this.where);

  final SkinOccasionContext where;

  @override
  Duration get duration =>
      Duration(milliseconds: (neonSavedSeconds * 1000).round());

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final (Offset from, Offset dial, double r) = _savedAnchors(size, where);
    paintNeonEntrySaved(canvas, size, t, from: from, dial: dial, dialRadius: r);
  }
}
