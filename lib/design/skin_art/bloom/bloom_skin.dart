import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/dial_layout.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/skin_art/bloom/backdrop.dart';
import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';
import 'package:tracker/design/skin_art/bloom/chrome.dart';
import 'package:tracker/design/skin_art/bloom/flower.dart';
import 'package:tracker/design/skin_art/bloom/occasions.dart';
import 'package:tracker/design/skin_art/bloom/petals.dart';
import 'package:tracker/design/skin_art/bloom/transitions.dart';
import 'package:tracker/design/skin_art/bloom/vine.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

// Bloom: a garden that grows. Vines with small leaves run along cards,
// tiles, sheets and the place bar; every button carries a bud that blooms
// when pressed and scatters petals that flutter down; the dial wears a
// wreath; behind it all, dappled light and now and then a butterfly. Pages
// are swept in by leaves, places open like a blossom, launch sprouts a
// seedling, picking the theme grows a hedge that parts.

// Particle kinds.
const int _petal = 0;
const int _leaf = 1;

const BloomInks _ink = BloomInks.garden;

// The petals' fall: gentle gravity against heavy drag, so they float.
const double _gravity = 260;
const double _petalGravity = 130 / _gravity;

class BloomSkin extends Skin {
  const BloomSkin();

  static const Set<SkinPart> _budded = <SkinPart>{
    SkinPart.filledButton,
    SkinPart.outlinedButton,
    SkinPart.trainFilled,
    SkinPart.trainOutline,
    SkinPart.circleButton,
    SkinPart.logButton,
  };

  // Parts with no bud and no vine that still answer a press: a blush of
  // light opens from the finger and a few petals fall from it.
  static const Set<SkinPart> _pressedOnly = <SkinPart>{
    SkinPart.row,
    SkinPart.chip,
    SkinPart.pill,
  };

  // Every part pressed this way, the vined ones included.
  static bool _blushes(SkinPart part) =>
      _pressedOnly.contains(part) ||
      part == SkinPart.fanTile ||
      part == SkinPart.themeTile ||
      part == SkinPart.card ||
      part == SkinPart.tile ||
      part == SkinPart.sheet ||
      part == SkinPart.strip ||
      part == SkinPart.themeTile;

  static const Set<SkinPart> _vined = <SkinPart>{
    SkinPart.card,
    SkinPart.tile,
    SkinPart.sheet,
    SkinPart.strip,
    SkinPart.placeBar,
  };

  @override
  bool skins(SkinPart part) =>
      _budded.contains(part) ||
      _vined.contains(part) ||
      part == SkinPart.placeButton ||
      part == SkinPart.textButton ||
      part == SkinPart.iconButton ||
      _pressedOnly.contains(part) ||
      part == SkinPart.dial;

  // The bud perches on a button's trailing shoulder and blooms to about
  // twice its size.
  @override
  EdgeInsets get buttonRoom => const EdgeInsets.fromLTRB(10, 13, 10, 2);

  @override
  Duration get pressSpan => BloomPress.duration;

  // Vines grow in the first time a screen shows them each day.
  @override
  Duration appearSpan(SkinPart part) =>
      _vined.contains(part) ? _growFor : Duration.zero;

  static const Duration _growFor = Duration(milliseconds: 1100);

  @override
  SkinHaptic haptic(SkinPart part) =>
      part == SkinPart.placeButton ? SkinHaptic.selection : SkinHaptic.light;

  @override
  SkinPhysics get physics => const SkinPhysics(gravity: _gravity, wind: 5);

  // The undo bar: deep leaf green with cream words, its corners rounded
  // like a leaf's.
  @override
  SkinBar undoBar(DialPalette palette) => SkinBar(
    fill: palette.accent,
    ink: palette.onAccent,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.only(
        topLeft: Radius.circular(22),
        bottomRight: Radius.circular(22),
        topRight: Radius.circular(8),
        bottomLeft: Radius.circular(8),
      ),
    ),
  );

  @override
  SkinLayer get backdrop => const _Garden();

  @override
  SkinLayer get veil => const _Visitor();

  @override
  PageTransitionsBuilder get pageTransitions => const _LeafSweep();

  @override
  SkinPlaceReveal get placeReveal =>
      (
        BuildContext context,
        Animation<double> t,
        Widget incoming,
        ui.Image outgoing,
      ) => _PlaceBloom(t: t, outgoing: outgoing, child: incoming);

  @override
  Duration get placeSwitchDuration => BloomPlaceBloom.duration;

  // Chrome.

  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    if (s.part == SkinPart.logButton && !s.clipped) {
      _rest(canvas, s, 'rosette', (Canvas c, Rect r) {
        paintLogRosette(c, r.center, r.shortestSide / 2, s.palette, _ink);
      });
    }
  }

  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    final BloomButtonKind kind = s.part == SkinPart.filledButton
        ? BloomButtonKind.filled
        : BloomButtonKind.outlined;
    final bool resting = !s.pressed && s.sincePress.isInfinite;
    void body(Canvas c, Rect r) => paintBloomButton(
      c,
      r,
      kind,
      s.palette,
      _ink,
      press: s.pressed ? 1 : 0,
      disabled: s.disabled,
      touch: s.touch,
      bud: false,
    );
    if (resting && s.fill == null || resting && s.fill == s.palette.accent) {
      _rest(canvas, s, 'body${kind.index}${s.disabled}', body);
    } else {
      body(canvas, s.rect);
    }
  }

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    if (_blushes(s.part) || s.part == SkinPart.fanTile) {
      _paintBlush(canvas, s);
    }
    if (s.part == SkinPart.themeTile) {
      _paintThemeTile(canvas, s);
      return;
    }
    if (_vined.contains(s.part)) {
      canvas
        ..save()
        ..translate(s.rect.left, s.rect.top);
      _vineFor(s).paint(canvas, _growth(s), _ink);
      canvas.restore();
      return;
    }
    if (s.part == SkinPart.textButton) {
      _paintTextSprig(canvas, s);
      return;
    }
    if (s.part == SkinPart.iconButton) {
      // Inside its own shape, behind nothing it can spare: only a press
      // shows, as a blush of light under the finger.
      if (s.pressed && !s.still) {
        final Offset at = s.touch ?? s.rect.center;
        final double rad = s.rect.longestSide * 0.7;
        canvas.drawCircle(
          at,
          rad,
          Paint()
            ..shader = ui.Gradient.radial(at, rad, <Color>[
              _ink.blush.withValues(alpha: 0.7),
              _ink.blush.withValues(alpha: 0),
            ]),
        );
      }
      return;
    }
    if (!_budded.contains(s.part)) return;
    if (s.clipped && s.part != SkinPart.circleButton) return;

    final _Bud b = _budOf(s.part, s.rect);
    final double t = s.sincePress.isInfinite
        ? 0
        : (s.sincePress / (BloomPress.duration.inMilliseconds / 1000));
    if (t <= 0 || t >= 1 || s.still) {
      _rest(canvas, s, 'bud${s.disabled}', (Canvas c, Rect r) {
        final _Bud rb = _budOf(s.part, r);
        paintButtonBud(c, rb.from, rb.at, rb.radius, _ink, 0, s.disabled);
      });
    } else {
      paintButtonBud(canvas, b.from, b.at, b.radius, _ink, t, s.disabled);
    }
  }

  // A soft dip and spring back as the bud opens.
  @override
  Matrix4? pressTransform(SkinSurface s) {
    final double t = s.sincePress;
    if (t > 0.36 ||
        s.part == SkinPart.filledButton ||
        s.part == SkinPart.outlinedButton) {
      return null;
    }
    final double k = math.sin(math.pi * (t / 0.36)) * math.exp(-t * 4);
    final double scale = 1 - 0.04 * k;
    final Offset c = s.rect.center;
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }

  // Presses and particles.

  @override
  void onPress(SkinPress press, SkinFx fx) {
    final math.Random r = fx.random;
    if (press.part == SkinPart.textButton) {
      // The sprig's small bud lets go of three petals.
      final Rect r = press.rect;
      final Offset bud = Offset(
        r.center.dx + math.min(26, r.width * 0.22),
        r.bottom - 8,
      );
      for (int i = 0; i < 4; i++) {
        fx.emit(
          kind: _petal,
          at: bud,
          velocity: Offset(
            -50 + fx.random.nextDouble() * 120,
            -70 - fx.random.nextDouble() * 50,
          ),
          size: 7 + fx.random.nextDouble() * 3,
          life: 2,
          rotation: fx.random.nextDouble() * 6.28,
          spin: fx.random.nextDouble() * 4 - 2,
          gravity: _petalGravity,
          drag: 3.2,
          delay: 0.12,
        );
      }
      return;
    }
    if (_blushes(press.part) || press.part == SkinPart.fanTile) {
      for (final BloomPetal p in BloomPetals.burst(
        bud: press.touch,
        budRadius: _pressFlower * BloomPress.swell(BloomPress.detach),
        axis: -math.pi / 2,
        touch: press.touch + const Offset(0, 12),
        seed: press.seed + r.nextInt(1 << 20),
        extra: 4,
      )) {
        fx.emit(
          kind: _petal,
          at: p.origin,
          velocity: p.velocity * 0.8 + const Offset(0, 20),
          size: p.size,
          life: p.life,
          rotation: p.angle,
          spin: p.spin * 0.35,
          gravity: _petalGravity,
          drag: p.drag,
          delay:
              BloomPress.detach * BloomPress.duration.inMilliseconds / 1000 +
              p.delay,
        );
      }
      return;
    }
    if (press.part == SkinPart.placeButton ||
        press.part == SkinPart.iconButton) {
      // A couple of leaves jump from under the finger.
      for (int i = 0; i < 3; i++) {
        fx.emit(
          kind: _leaf,
          at: press.touch + Offset(r.nextDouble() * 12 - 6, -8),
          velocity: Offset(
            r.nextDouble() * 120 - 60,
            -110 - r.nextDouble() * 60,
          ),
          size: 9 + r.nextDouble() * 4,
          life: 1.5,
          rotation: r.nextDouble() * 6.28,
          spin: r.nextDouble() * 4 - 2,
          gravity: _petalGravity * 1.6,
          drag: 2.6,
        );
      }
      return;
    }
    if (!_budded.contains(press.part)) return;
    final _Bud b = _budOf(press.part, press.rect);
    final double axis = math.atan2(b.at.dy - b.from.dy, b.at.dx - b.from.dx);
    for (final BloomPetal p in BloomPetals.burst(
      bud: b.at,
      budRadius: b.radius * BloomPress.swell(BloomPress.detach),
      axis: axis,
      touch: press.touch,
      seed: press.seed + r.nextInt(1 << 20),
      extra: press.part == SkinPart.circleButton ? 10 : 12,
    )) {
      // Near the top of the window petals are thrown down, not up into the
      // status bar.
      final Offset v = press.rect.top < 140
          ? Offset(p.velocity.dx, p.velocity.dy.abs() * 0.6 + 30)
          : p.velocity + const Offset(0, 25);
      fx.emit(
        kind: _petal,
        at: p.origin,
        velocity: v,
        size: p.size,
        life: p.life,
        rotation: p.angle,
        spin: p.spin * 0.35,
        gravity: _petalGravity,
        drag: p.drag,
        delay:
            BloomPress.detach * BloomPress.duration.inMilliseconds / 1000 +
            p.delay,
      );
    }
  }

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    if (p.age < 0) return;
    final int seed = p.seed;
    final double a = p.age;
    // Sway, rock and tumble come in as drag takes the throw out of it.
    final double settle = 1 - math.exp(-2.6 * a);
    final double swayRate = bloomRange(seed, 1, 2.6, 4.2);
    final double phase = bloomRange(seed, 2, 0, 6.28);
    final double sway =
        bloomRange(seed, 3, 7, 16) * settle * math.sin(swayRate * a + phase);
    final double rock = 0.45 * settle * math.cos(swayRate * a + phase);
    final double flip = math.cos(
      bloomRange(seed, 4, 0, 6.28) + bloomRange(seed, 5, 3.5, 7.5) * a,
    );
    final double grow = 0.55 + 0.45 * easeOutCubic(a / 0.18);
    paintFlake(
      canvas,
      p.kind == _leaf ? BloomFlake.leaf : BloomFlake.petal,
      Offset(p.x + sway, p.y),
      p.rotation + rock,
      p.size * grow,
      flip,
      bloomRand(seed, 6),
      p.alpha * clamp01(a / 0.05),
      _ink,
    );
  }

  // Moments.

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    switch (occasion) {
      case SkinOccasion.themeChosen:
        // As the hedge parts, petals shaken from it drift down.
        _shower(fx, 26, from: 1.1, over: 0.6);
      case SkinOccasion.entrySaved:
        final Offset? bud = _savedBud(fx.where);
        if (bud == null) {
          _shower(fx, 9, from: 0, over: 0.5);
          break;
        }
        // One petal lets go of the flower that blooms there and drifts down.
        final double r = BloomMetrics.logBud * 2.7;
        final BloomPetal p = BloomPetals.drift(
          from: bud + polar(-math.pi / 2 + BloomSaved.fallen * 1.257, r * 0.55),
          size: r * 1.05,
          seed: fx.random.nextInt(1 << 20),
        );
        fx.emit(
          kind: _petal,
          at: p.origin,
          velocity: p.velocity,
          size: p.size,
          life: p.life + 1.2,
          rotation: p.angle,
          spin: p.spin * 0.5,
          gravity: p.gravity / _gravity,
          drag: p.drag,
          delay: BloomSaved.letGo * BloomSaved.duration.inMilliseconds / 1000,
        );
      case SkinOccasion.launch:
        break;
    }
  }

  static void _shower(
    SkinFx fx,
    int count, {
    double from = 0,
    double over = 1,
  }) {
    final math.Random r = fx.random;
    final Size screen = fx.screen;
    for (int i = 0; i < count; i++) {
      fx.emit(
        kind: r.nextDouble() < 0.3 ? _leaf : _petal,
        at: Offset(screen.width * r.nextDouble(), -16 - r.nextDouble() * 40),
        velocity: Offset(r.nextDouble() * 40 - 20, 20 + r.nextDouble() * 30),
        size: 10 + r.nextDouble() * 6,
        life: 6,
        rotation: r.nextDouble() * 6.28,
        spin: r.nextDouble() * 2 - 1,
        gravity: _petalGravity * 1.4,
        drag: 1.4,
        delay: from + r.nextDouble() * over,
      );
    }
  }

  @override
  SkinOverlay? overlayAt(SkinOccasion occasion, SkinOccasionContext where) =>
      switch (occasion) {
        SkinOccasion.launch => const _Seedling(),
        SkinOccasion.themeChosen => _Hedge(where.origin),
        SkinOccasion.entrySaved => switch (_savedBud(where)) {
          final Offset bud => _SavedBloom(bud),
          null => null,
        },
      };

  // Where an entry-saved flower opens: on the Log button's bud when the Log
  // button saved it, else on the saving control's trailing shoulder.
  static Offset? _savedBud(SkinOccasionContext where) {
    // The brief's moment is on the Log button: there whenever it shows.
    final Rect? source = where.logButton ?? where.source;
    if (source == null) return where.at;
    final bool round =
        identical(source, where.logButton) ||
        (source.width - source.height).abs() < 4;
    return _budOf(
      round ? SkinPart.logButton : SkinPart.filledButton,
      source,
    ).at;
  }

  // The Day Dial: a wreath of leaves round the rim, outside it, under the
  // hour numerals.
  @override
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) {
    final double scale = disc.width / 2 / DialFace.disc;
    canvas
      ..save()
      ..translate(disc.center.dx, disc.center.dy)
      ..scale(scale);
    _wreath.paint(canvas, 1, _ink);
    canvas.restore();
  }

  // Each entry a petal in its habit's own colour, the round bead's area.
  @override
  bool paintBead(
    Canvas canvas,
    Offset centre,
    double angle,
    double radius,
    HabitMark mark,
    DialColors colors, {
    double time = 0,
    bool still = false,
  }) {
    paintPetalBead(
      canvas,
      centre,
      angle,
      radius,
      colors.habit(mark),
      colors.habitInk(mark).withValues(alpha: 0.85),
      BloomPalette.light.surface,
      style: mark.style.index,
    );
    return true;
  }

  // A busy hour as one long petal, split into each habit's share.
  @override
  bool paintHourArc(
    Canvas canvas,
    double start,
    double sweep,
    double trackRadius,
    double halfWidth,
    List<SkinArcShare> shares,
    DialColors colors, {
    double time = 0,
    bool still = false,
  }) {
    paintPetalArc(
      canvas,
      Offset.zero,
      trackRadius,
      start,
      sweep,
      halfWidth,
      <(int, Color, Color)>[
        for (final SkinArcShare s in shares)
          (
            s.count,
            colors.habit(s.mark),
            colors.habitInk(s.mark).withValues(alpha: 0.85),
          ),
      ],
    );
    return true;
  }
}

final BloomVine _wreath = BloomVine.wreath(
  Offset.zero,
  BloomMetrics.wreathRadius,
  seed: 6,
  leafSize: 10,
);

// A text button's sprig: a short wavy stem under its label with two leaves
// and a bud at the trailing end, all inside the button. Pressed, a blush of
// light opens from the finger behind nothing it hides, and the bud opens.
// A large tap area that only looks like a text button (a whole panel)
// gets the blush and no sprig.
void _paintTextSprig(Canvas canvas, SkinSurface s) {
  final Rect r = s.rect;
  _paintBlush(canvas, s, flower: false);
  if (r.height < 30 || r.height > 60 || r.width > 260) return;
  final double t = s.sincePress.isInfinite || s.still
      ? 0
      : s.sincePress / (BloomPress.duration.inMilliseconds / 1000);
  final double half = math.min(26, r.width * 0.22);
  final double y = r.bottom - math.min(8, r.height * 0.18);
  final Offset from = Offset(r.center.dx - half, y + 1);
  final Offset to = Offset(r.center.dx + half, y);
  if (s.disabled) return;
  void sprig(Canvas c, Offset a, Offset b) {
    final Path stem = Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(
        a.dx + (b.dx - a.dx) * 0.33,
        a.dy + 2.2,
        a.dx + (b.dx - a.dx) * 0.66,
        a.dy - 2.2,
        b.dx,
        b.dy,
      );
    c.drawPath(
      stem,
      BloomPaints.stroke
        ..strokeWidth = 1.1
        ..color = _ink.stem.withValues(alpha: 0.8),
    );
    paintLeaf(
      c,
      Offset.lerp(a, b, 0.3)!,
      -2.5,
      6,
      lit: _ink.sage,
      shaded: _ink.sageDeep,
    );
    paintLeaf(
      c,
      Offset.lerp(a, b, 0.6)!,
      -0.6,
      6,
      lit: _ink.leafLight,
      shaded: _ink.leaf,
      flip: true,
    );
  }

  if (t <= 0 || t >= 1) {
    _rest(canvas, s, 'sprig', (Canvas c, Rect local) {
      final double ly = local.bottom - math.min(8, local.height * 0.18);
      final Offset a = Offset(local.center.dx - half, ly + 1);
      final Offset b = Offset(local.center.dx + half, ly);
      sprig(c, a, b);
      paintBlossom(c, b, 3.6, 0, -0.5, _ink);
    });
    return;
  }
  sprig(canvas, from, to);
  if (t >= 0.5) {
    paintBlossom(
      canvas,
      to,
      3.6 * easeOutBack(BloomPress.newGrow(t)),
      0,
      -0.5,
      _ink,
    );
    return;
  }
  paintBlossom(
    canvas,
    to,
    3.6 * BloomPress.swell(t),
    BloomPress.open(t),
    -0.5,
    _ink,
    petals: BloomPress.petals(t),
    centre: BloomPress.centre(t),
  );
}

// A press on a card, row, chip, tile or fan wedge: a blush of rose light opens from the
// finger inside the shape and fades after release.
void _paintBlush(Canvas canvas, SkinSurface s, {bool flower = true}) {
  if (s.still) return;
  final double since = s.sincePress;
  final double held = s.pressed ? 1 : 0;
  final double after = since.isInfinite
      ? 0
      : 1 -
            smooth(
              interval(since, 0.15, BloomPress.duration.inMilliseconds / 1000),
            );
  final double k = math.max(held, after);
  if (k <= 0) return;
  final Offset at = s.touch ?? s.rect.center;
  final double grow = since.isInfinite ? 1 : easeOutCubic(since / 0.35);
  final double rad = s.rect.longestSide * (0.25 + 0.6 * grow);
  canvas.save();
  // A Log fan wedge brings its own outline.
  if (s.shape case final Path shape) {
    canvas.clipPath(shape);
  } else {
    canvas.clipRRect(s.rrect);
  }
  canvas.drawCircle(
    at,
    rad,
    Paint()
      ..shader = ui.Gradient.radial(
        at,
        rad,
        <Color>[
          _ink.blush.withValues(alpha: 0.55 * k),
          _ink.blush.withValues(alpha: 0.25 * k),
          _ink.blush.withValues(alpha: 0),
        ],
        <double>[0, 0.6, 1],
      ),
  );
  // The signature press: a flower opens where the finger landed and lets
  // its petals go (thrown by onPress).
  if (flower && !since.isInfinite && since < 0.5 && s.touch != null) {
    final double t = since / (BloomPress.duration.inMilliseconds / 1000);
    paintBlossom(
      canvas,
      s.touch!,
      _pressFlower * BloomPress.swell(t),
      BloomPress.open(t),
      -math.pi / 2,
      _ink,
      petals: BloomPress.petals(t),
      centre: BloomPress.centre(t),
      sepals: 1 - smooth(interval(t, 0.3, 0.5)),
    );
  }
  canvas.restore();
}

// A theme tile in Appearance: the chosen one wears a vine along its top
// edge; Bloom's own tile carries a small open blossom on its corner.
void _paintThemeTile(Canvas canvas, SkinSurface s) {
  final Rect r = s.rect;
  if (s.selected) {
    canvas
      ..save()
      ..translate(r.left, r.top);
    final String key = 'theme|${r.width.round()}|${r.height.round()}';
    final BloomVine v = _vines[key] ??= BloomVine.tile(
      RRect.fromRectAndRadius(Offset.zero & r.size, Radius.circular(s.radius)),
      seed: 2,
    );
    v.paint(canvas, 1, _ink);
    canvas.restore();
  }
  if (s.label == 'bloom') {
    paintBlossom(
      canvas,
      Offset(r.right - 6, r.top + 6),
      7,
      1,
      -math.pi / 4,
      _ink,
    );
  }
}

// The flower a press opens on a card, row or chip: its petal length.
const double _pressFlower = 7;

// How far a control's vine has grown. A shape grows in once a day: the
// first time it shows, it and anything of the same shape shown with it grow
// together; seen again that day, it is already grown.
final Map<String, DateTime> _grownToday = <String, DateTime>{};

double _growth(SkinSurface s) {
  if (s.sinceShown.isInfinite) return 1;
  final DateTime now = DateTime.now();
  final String key =
      '${s.part.index}|${s.rect.width.round()}|${s.rect.height.round()}';
  final DateTime? first = _grownToday[key];
  if (first != null &&
      DateUtils.isSameDay(first, now) &&
      now.difference(first) > const Duration(seconds: 2)) {
    return 1;
  }
  if (first == null || !DateUtils.isSameDay(first, now)) {
    _grownToday[key] = now;
  }
  return clamp01(
    s.sinceShown / (BloomSkin._growFor.inMilliseconds / 1000) * 1.05,
  );
}

// Where a control's bud sits, in the same coordinates as [r].
typedef _Bud = ({Offset from, Offset at, double radius});

_Bud _budOf(SkinPart part, Rect r) {
  switch (part) {
    case SkinPart.logButton:
      final Offset c = r.center;
      final double rad = math.min(r.shortestSide / 2, DialSize.logButton / 2);
      return (
        from: c + polar(-math.pi / 3.1, rad - 1),
        at: c + polar(-math.pi / 4.2, rad + 9),
        radius: BloomMetrics.logBud,
      );
    case SkinPart.circleButton:
      final ({Offset from, Offset bud, double radius}) b = bloomButtonBud(
        r,
        BloomButtonKind.circle,
      );
      return (from: b.from, at: b.bud, radius: b.radius);
    default:
      // Low on the trailing shoulder, so the open flower stays inside the
      // room a Material button leaves.
      final double h = r.height;
      return (
        from: Offset(r.right - h * 0.42, r.top + 2),
        at: Offset(r.right - h * 0.14, r.top - 1),
        radius: 6.5,
      );
  }
}

// Resting chrome is recorded once and replayed. Keyed by what shapes it, so
// a control drawn again at the same size reuses its picture.
final LinkedHashMap<String, ui.Picture> _pictures =
    LinkedHashMap<String, ui.Picture>();

void _rest(
  Canvas canvas,
  SkinSurface s,
  String what,
  void Function(Canvas c, Rect r) paint,
) {
  final Rect r = s.rect;
  final String key =
      '${s.part.index}|$what|${r.width.toStringAsFixed(1)}|'
      '${r.height.toStringAsFixed(1)}|${s.radius.toStringAsFixed(1)}|'
      '${s.palette.accent.toARGB32()}';
  ui.Picture? pic = _pictures.remove(key);
  if (pic == null) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    paint(Canvas(rec), Offset.zero & r.size);
    pic = rec.endRecording();
    if (_pictures.length >= 96) {
      _pictures.remove(_pictures.keys.first)?.dispose();
    }
  }
  _pictures[key] = pic;
  canvas
    ..save()
    ..translate(r.left, r.top)
    ..drawPicture(pic)
    ..restore();
}

// Vines are laid out once per shape and seed, in the control's own
// coordinates, and kept as pictures.
final LinkedHashMap<String, BloomVine> _vines =
    LinkedHashMap<String, BloomVine>();

BloomVine _vineFor(SkinSurface s) {
  final Rect r = s.rect;
  final int seed = s.seed % 997;
  final String key =
      '${s.part.index}|${r.width.round()}|${r.height.round()}|'
      '${s.radius.round()}|$seed';
  BloomVine? v = _vines.remove(key);
  if (v == null) {
    final Rect local = Offset.zero & r.size;
    v = switch (s.part) {
      SkinPart.placeBar when r.width >= r.height => BloomVine.bar(
        local,
        seed: seed,
        logCentre: Offset(local.center.dx, local.top + 30),
        logHalo: DialSize.logButton / 2 + BloomMetrics.logRosette,
      ),
      SkinPart.placeBar => BloomVine.card(
        RRect.fromRectAndRadius(local, Radius.zero),
        seed: seed,
        corner: 1,
      ),
      // The Trends strip, like a sheet: a vine along its top edge only.
      SkinPart.sheet ||
      SkinPart.strip => BloomVine.sheet(local, s.radius, seed: seed),
      SkinPart.tile => BloomVine.tile(
        RRect.fromRectAndRadius(local, Radius.circular(s.radius)),
        seed: seed,
      ),
      _ => BloomVine.card(
        RRect.fromRectAndRadius(local, Radius.circular(s.radius)),
        seed: seed,
        // From a top corner: a vine along a card's foot runs into the
        // card below.
        corner: seed % 2,
      ),
    };
    if (_vines.length >= 64) {
      _vines.remove(_vines.keys.first)?.dispose();
    }
  }
  _vines[key] = v;
  return v;
}

final BloomBackdrop _garden = BloomBackdrop();

// The ground: cream paper in dappled light.
class _Garden extends SkinLayer {
  const _Garden();

  @override
  bool get animated => true;

  // The light drifts a point or so a frame at this rate, and is blurred.
  @override
  int get fps => 10;

  @override
  bool get hasStatic => true;

  // Soft but for the fibres, which were always drawn at a third of an
  // iPhone's pixels and stretched.
  @override
  double get bakeScale => 0.5;

  @override
  void paintStatic(Canvas canvas, Size size, SkinLayerState state) =>
      _garden.paintStill(canvas, size, state.palette.bg);

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _garden.paintMoving(canvas, size, state.still ? 0 : state.time);
}

// Over the whole app, now and then: a butterfly crossing the window, over
// the cards it would otherwise be hidden behind. Nothing else.
class _Visitor extends SkinLayer {
  const _Visitor();

  static const int _seed = 3;

  @override
  bool get animated => true;

  @override
  Duration? nextActiveIn(double time) => BloomButterfly.untilNext(time, _seed);

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) {
    if (state.still) return;
    final ButterflyPose? b = BloomButterfly.at(state.time, size, _seed);
    if (b != null) BloomButterfly.paint(canvas, b, _ink);
  }
}

// Launch: a seedling sprouts and blooms on the paper, then the app comes up
// through it.
class _Seedling extends SkinOverlay {
  const _Seedling();

  @override
  Duration get duration => BloomLaunch.duration;

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final double out = 1 - BloomLaunch.reveal(t);
    if (out <= 0) return;
    final Rect all = Offset.zero & size;
    canvas.saveLayer(all, Paint()..color = Color.fromRGBO(0, 0, 0, out));
    _garden.paint(canvas, size, t * 2, palette.bg);
    canvas.restore();
    BloomLaunch.paint(canvas, size, t, palette, _ink);
  }
}

// The theme picked: vines grow over the window into a hedge, the theme
// changes behind it, and it parts like curtains.
class _Hedge extends SkinOverlay {
  const _Hedge(this.origin);

  // Where the theme was picked; the window's middle when unknown.
  final Offset? origin;

  static BloomThemeSwitch? _switch;

  @override
  Duration get duration => BloomThemeSwitch.duration;

  @override
  Duration get swapAfter => Duration(
    milliseconds:
        (BloomThemeSwitch.duration.inMilliseconds *
                (BloomThemeSwitch.grown + 0.02))
            .round(),
  );

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final Offset from = origin ?? Offset(size.width / 2, size.height * 0.45);
    BloomThemeSwitch? sw = _switch;
    if (sw == null || sw.size != size || sw.origin != from) {
      sw?.dispose();
      sw = _switch = BloomThemeSwitch(size, from);
    }
    sw.paint(canvas, t, _ink);
  }
}

// An entry saved: a flower opens wide where the bud was, puffs pollen and
// folds back to a bud. The petal that falls is a particle (onOccasion).
class _SavedBloom extends SkinOverlay {
  const _SavedBloom(this.bud);

  final Offset bud;

  @override
  Duration get duration => BloomSaved.duration;

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      BloomSaved.paintFlower(canvas, bud, t, _ink);
}

// Pushed pages: a drift of leaves sweeps across and the new page is behind
// it. The app's own builder still runs round it, for iOS's swipe back.
class _LeafSweep extends PageTransitionsBuilder {
  const _LeafSweep();

  @override
  Duration get transitionDuration => BloomLeafWipe.duration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final bool plain =
        MediaQuery.disableAnimationsOf(context) ||
        route.popGestureInProgress ||
        route.fullscreenDialog;
    final DialPageTransitionsBuilder app = DialPageTransitionsBuilder(
      backGesture: Theme.of(context).platform == TargetPlatform.iOS,
    );
    if (plain) {
      return app.buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    // The sweep clips outside the app's builder: its fade fills the whole
    // page with the canvas colour, which would hide the page underneath.
    return _Sweep(
      t: animation,
      child: app.buildTransitions(
        route,
        context,
        kAlwaysCompleteAnimation,
        kAlwaysDismissedAnimation,
        child,
      ),
    );
  }
}

class _Sweep extends StatefulWidget {
  const _Sweep({required this.t, required this.child});

  final Animation<double> t;
  final Widget child;

  @override
  State<_Sweep> createState() => _SweepState();
}

class _SweepState extends State<_Sweep> {
  BloomLeafWipe? _wipe;

  BloomLeafWipe _for(Size size) {
    final BloomLeafWipe? w = _wipe;
    if (w != null && w.size == size) return w;
    return _wipe = BloomLeafWipe(size);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      final BloomLeafWipe wipe = _for(box.biggest);
      return AnimatedBuilder(
        animation: widget.t,
        child: widget.child,
        builder: (BuildContext context, Widget? child) {
          final double t = widget.t.value;
          if (t >= 1) return child!;
          return CustomPaint(
            foregroundPainter: _WipeLeaves(wipe, t),
            child: ClipPath(clipper: _WipeClip(wipe, t), child: child),
          );
        },
      );
    },
  );
}

class _WipeClip extends CustomClipper<Path> {
  _WipeClip(this.wipe, this.t);

  final BloomLeafWipe wipe;
  final double t;

  @override
  Path getClip(Size size) => wipe.revealed(t);

  @override
  bool shouldReclip(_WipeClip old) => old.t != t || old.wipe != wipe;
}

class _WipeLeaves extends CustomPainter {
  _WipeLeaves(this.wipe, this.t);

  final BloomLeafWipe wipe;
  final double t;

  @override
  void paint(Canvas canvas, Size size) => wipe.paint(canvas, t, _ink);

  @override
  bool shouldRepaint(_WipeLeaves old) => old.t != t || old.wipe != wipe;
}

// A place opening like a blossom from the foot of the screen, where the
// place bar is.
class _PlaceBloom extends StatefulWidget {
  const _PlaceBloom({
    required this.t,
    required this.outgoing,
    required this.child,
  });

  final Animation<double> t;
  final ui.Image outgoing;
  final Widget child;

  @override
  State<_PlaceBloom> createState() => _PlaceBloomState();
}

class _PlaceBloomState extends State<_PlaceBloom> {
  BloomPlaceBloom? _bloom;

  BloomPlaceBloom _for(Size size) {
    final BloomPlaceBloom? b = _bloom;
    if (b != null && b.size == size) return b;
    return _bloom = BloomPlaceBloom(size, Offset(size.width / 2, size.height));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      final BloomPlaceBloom bloom = _for(box.biggest);
      return AnimatedBuilder(
        animation: widget.t,
        child: widget.child,
        builder: (BuildContext context, Widget? child) {
          final double t = widget.t.value;
          if (t >= 1) return child!;
          return CustomPaint(
            painter: _Outgoing(widget.outgoing, bloom, t),
            foregroundPainter: _BloomEdge(bloom, t),
            child: ClipPath(clipper: _BloomClip(bloom, t), child: child),
          );
        },
      );
    },
  );
}

class _BloomClip extends CustomClipper<Path> {
  _BloomClip(this.bloom, this.t);

  final BloomPlaceBloom bloom;
  final double t;

  @override
  Path getClip(Size size) => bloom.revealed(t);

  @override
  bool shouldReclip(_BloomClip old) => old.t != t || old.bloom != bloom;
}

class _BloomEdge extends CustomPainter {
  _BloomEdge(this.bloom, this.t);

  final BloomPlaceBloom bloom;
  final double t;

  @override
  void paint(Canvas canvas, Size size) => bloom.paint(canvas, t, _ink);

  @override
  bool shouldRepaint(_BloomEdge old) => old.t != t || old.bloom != bloom;
}

// The place being left, as it was, under the opening blossom.
// Only outside the opening: the incoming place is see-through where it has
// no content, and the old one must not show through it.
class _Outgoing extends CustomPainter {
  _Outgoing(this.image, this.bloom, this.t);

  final ui.Image image;
  final BloomPlaceBloom bloom;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect((Offset.zero & size).inflate(4096))
          ..addPath(bloom.revealed(t), Offset.zero),
      )
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Outgoing old) =>
      !identical(old.image, image) || old.t != t;
}
