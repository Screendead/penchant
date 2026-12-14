import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/blueprint/backdrop.dart';
import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/chrome.dart';
import 'package:tracker/design/skin_art/blueprint/occasions.dart';
import 'package:tracker/design/skin_art/blueprint/pen.dart';
import 'package:tracker/design/skin_art/blueprint/press.dart';
import 'package:tracker/design/skin_art/blueprint/protractor.dart';
import 'package:tracker/design/skin_art/blueprint/title_block.dart';
import 'package:tracker/design/skin_art/blueprint/transitions.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_scaffold.dart' show TrainPlace;

// Blueprint wired to the engine's hooks. Material buttons are drafted whole
// (a block in oblique projection, a box with overrunning corners); the app's
// own rounded components keep their shape and are drafted as a draftsman
// draws a fillet: the outline round, the straight edges carried on as thin
// construction lines through the corner they would have met at.

// Particle kinds. A guide runs from (x, y) along `rotation` for `size`; a
// crosshair's reading ends at (size, rotation), in window coordinates.
const int _guide = 0;
const int _corner = 1;
const int _crosshair = 2;

BlueprintInk _ink(DialPalette p) => BlueprintInk.of(p.brightness);

class BlueprintSkin extends Skin {
  const BlueprintSkin();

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
    SkinPart.dial,
    SkinPart.chip,
    SkinPart.pill,
    SkinPart.textButton,
    SkinPart.iconButton,
    SkinPart.strip,
    SkinPart.fanTile,
    SkinPart.themeTile,
  };

  @override
  bool skins(SkinPart part) => _parts.contains(part);

  // Corner overruns reach 6.5 pt past a corner; a filled block's side runs 5
  // pt down and right of its face.
  @override
  EdgeInsets get buttonRoom => const EdgeInsets.fromLTRB(7, 7, 7, 9);

  // The press's particles live 0.8 s; the outline's retrace takes 0.28 s.
  @override
  Duration get pressSpan => const Duration(milliseconds: 800);

  // Everything is drafted as it first appears; the bar's title block is
  // lettered in field by field, which is the launch.
  @override
  Duration appearSpan(SkinPart part) => switch (part) {
    SkinPart.placeBar => const Duration(milliseconds: 1400),
    SkinPart.dial || SkinPart.chip => Duration.zero,
    _ => const Duration(milliseconds: 450),
  };

  static double drawn(SkinSurface s) {
    final double t = s.sinceShown;
    if (t.isInfinite) return 1;
    final double span = s.part == SkinPart.placeBar ? 1.4 : 0.45;
    return clamp01(t / span);
  }

  // The undo bar as a drafted note: a box with overrunning corners and NOTE
  // lettered into its top edge.
  @override
  SkinBar undoBar(DialPalette palette) => SkinBar(
    fill: palette.surface,
    ink: palette.text,
    shape: _NoteBorder(_ink(palette)),
  );

  // The title block's fields, over the bar's row.
  @override
  EdgeInsets get placeBarRoom => const EdgeInsets.only(top: 15);

  @override
  SkinHaptic haptic(SkinPart part) => SkinHaptic.selection;

  // Construction lines hang where they are drawn.
  @override
  SkinPhysics get physics => const SkinPhysics(gravity: 0);

  @override
  SkinLayer get backdrop => const _Sheet();

  @override
  PageTransitionsBuilder get pageTransitions =>
      const BlueprintPageTransitions();

  @override
  SkinPlaceSwitch get placeSwitch =>
      (BuildContext context, Animation<double> t, Widget child) =>
          _TSquare(t: t, child: child);

  @override
  SkinPlaceReveal get placeReveal =>
      (
        BuildContext context,
        Animation<double> t,
        Widget incoming,
        ui.Image outgoing,
      ) => _TSquare(t: t, outgoing: outgoing, child: incoming);

  @override
  Duration get placeSwitchDuration => const Duration(milliseconds: 380);

  /// How far down a control is: in at once, out over a beat after a tap.
  static double depth(SkinSurface s) {
    final double t = s.sincePress;
    if (t.isInfinite) return s.pressed ? 1 : 0;
    final double down = easeOutCubic(clamp01(t / 0.06));
    return s.pressed ? down : down * (1 - span(t, 0.12, 0.26));
  }

  static double _retrace(SkinSurface s) =>
      s.sincePress.isInfinite || s.still ? 1 : s.sincePress / 0.28;

  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    final BlueprintInk ink = _ink(s.palette);
    switch (s.part) {
      case SkinPart.trainFilled:
        if (!s.disabled) {
          _roundSide(canvas, s, ink, blueprintFilledDepth * (1 - depth(s)));
        }
      case SkinPart.logButton:
        _bore(canvas, s, ink);
      // Inside their own shapes, under the word or glyph: a leader closed by
      // ticks, crop marks; held, hatched.
      case SkinPart.textButton:
        paintBlueprintButton(
          canvas,
          s.rect,
          BlueprintButtonKind.text,
          ink,
          press: depth(s),
          disabled: s.disabled,
          draw: drawn(s),
        );
      case SkinPart.iconButton:
        paintBlueprintButton(
          canvas,
          s.rect,
          BlueprintButtonKind.icon,
          ink,
          press: depth(s),
          disabled: s.disabled,
          draw: drawn(s),
        );
      default:
    }
  }

  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    final BlueprintInk ink = _ink(s.palette);
    final double p = depth(s);
    switch (s.part) {
      case SkinPart.filledButton:
        if (s.disabled) {
          if (s.fill case final Color fill when fill.a > 0) {
            canvas.drawRect(s.rect, fillPaint(fill));
          }
          draftRect(canvas, s.rect, ink.hidden, dashes: true);
          return;
        }
        // The face is at the rect; pressTransform carries it, and its label,
        // down into its own depth.
        paintBlueprintBlock(
          canvas,
          s.rect,
          ink,
          depth: blueprintFilledDepth * (1 - p),
          fill: s.fill,
          seed: s.seed,
          draw: drawn(s),
          wipe: false,
        );
      case SkinPart.outlinedButton:
        if (s.fill case final Color fill when fill.a > 0) {
          canvas.drawRect(s.rect, fillPaint(fill));
        }
        paintBlueprintButton(
          canvas,
          s.rect,
          BlueprintButtonKind.outlined,
          ink,
          press: p,
          disabled: s.disabled,
          seed: s.seed,
          draw: drawn(s),
        );
      default:
        Skin.paintPlainBody(canvas, s);
    }
  }

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    final BlueprintInk ink = _ink(s.palette);
    switch (s.part) {
      case SkinPart.filledButton:
        paintBlueprintRetrace(
          canvas,
          s.rect,
          BlueprintButtonKind.outlined,
          _retrace(s),
          ink,
          touch: s.touch,
        );
      case SkinPart.outlinedButton:
        paintBlueprintRetrace(
          canvas,
          s.rect,
          BlueprintButtonKind.outlined,
          _retrace(s),
          ink,
          touch: s.touch,
        );
      case SkinPart.trainFilled || SkinPart.trainOutline:
        _fillet(canvas, s, ink, weight: Weight.outline);
        if (s.part == SkinPart.trainFilled && !s.disabled) {
          _innerRule(canvas, s);
        }
        _retraceRound(canvas, s, ink);
      case SkinPart.card:
        // Today's session card (tile-round) is the hero: its top edge is a
        // dimension line. Other cards are details, lettered as such.
        final bool hero = s.radius == DialRadius.tile;
        _gridOver(canvas, s, ink);
        _fillet(
          canvas,
          s,
          ink,
          weight: 1,
          dimension: hero ? 'W ${s.rect.width.round()}' : null,
          caption: hero
              ? null
              : 'DET. ${String.fromCharCode(65 + s.seed % 26)}',
        );
        _retraceRound(canvas, s, ink);
      case SkinPart.tile:
        _gridOver(canvas, s, ink);
        _fillet(canvas, s, ink, weight: 1);
        _retraceRound(canvas, s, ink);
      case SkinPart.chip || SkinPart.pill:
        _fillet(canvas, s, ink, weight: s.selected ? 1 : Weight.thin);
        if (s.selected) _innerRule(canvas, s);
        _retraceRound(canvas, s, ink);
      case SkinPart.textButton:
        paintBlueprintRetrace(
          canvas,
          s.rect,
          BlueprintButtonKind.text,
          _retrace(s),
          ink,
          touch: s.touch,
        );
      case SkinPart.sheet || SkinPart.strip:
        _gridOver(canvas, s, ink);
        _sheetHead(canvas, s, ink);
        if (s.part == SkinPart.strip) _retraceRound(canvas, s, ink);
      case SkinPart.fanTile:
        _sector(canvas, s, ink);
      case SkinPart.themeTile:
        _drawingSheet(canvas, s, ink);
      case SkinPart.circleButton:
        _hole(canvas, s, ink);
      case SkinPart.placeBar:
        // The fields fill placeBarRoom; the row is PlaceBar's: 6 pt in each
        // side, the Log button's 76 pt in the middle, 4 pt under the fields.
        paintBlueprintTitleBlock(
          canvas,
          s.rect,
          blueprintTitleCells(s.rect, infoHeight: 15, rowHeight: 64),
          ink,
          BlueprintTitleData(date: _today('.')),
          fill: drawn(s),
          ground: false,
          sheets: false,
        );
      case SkinPart.placeButton:
        if (s.selected) _sheetFrame(canvas, s, ink);
      default:
    }
  }

  // A pressed control sinks: a block into its own depth, anything else a
  // point down and right, as a pen leans on it.
  @override
  Matrix4? pressTransform(SkinSurface s) {
    final double p = depth(s);
    if (p <= 0) return null;
    final double d = switch (s.part) {
      SkinPart.filledButton || SkinPart.trainFilled => blueprintFilledDepth,
      SkinPart.placeButton || SkinPart.logButton => 0,
      _ => 1,
    };
    if (d == 0) return null;
    return Matrix4.translationValues(d * p, d * p, 0);
  }

  @override
  void onPress(SkinPress press, SkinFx fx) {
    final Rect r = press.rect;
    final Size screen = fx.screen;
    final bool round =
        press.part == SkinPart.circleButton || press.part == SkinPart.logButton;
    double d(int i) => 0.035 * hash01(press.seed, i);
    // In the bar the guides would cross the title block and the page: a
    // place or the Log button marks its corners and nothing more.
    final bool inBar =
        press.part == SkinPart.placeButton || press.part == SkinPart.logButton;
    void guide(int i, Offset from, Offset to) => fx.emit(
      kind: _guide,
      at: from,
      rotation: math.atan2(to.dy - from.dy, to.dx - from.dx),
      size: (to - from).distance,
      life: blueprintPressLife,
      gravity: 0,
      delay: d(i),
    );
    // Each edge's line carried on both ways to the window's edge.
    if (!inBar) {
      guide(0, Offset(r.left, r.top), Offset(0, r.top));
      guide(1, Offset(r.right, r.top), Offset(screen.width, r.top));
      guide(2, Offset(r.left, r.bottom), Offset(0, r.bottom));
      guide(3, Offset(r.right, r.bottom), Offset(screen.width, r.bottom));
      guide(4, Offset(r.left, r.top), Offset(r.left, 0));
      guide(5, Offset(r.left, r.bottom), Offset(r.left, screen.height));
      guide(6, Offset(r.right, r.top), Offset(r.right, 0));
      guide(7, Offset(r.right, r.bottom), Offset(r.right, screen.height));
    }
    for (int i = 0; i < 4; i++) {
      final Offset at = round
          ? switch (i) {
              0 => r.topCenter,
              1 => r.centerRight,
              2 => r.bottomCenter,
              _ => r.centerLeft,
            }
          : corner(r, i);
      fx.emit(
        kind: _corner,
        at: at,
        life: blueprintPressLife,
        gravity: 0,
        delay: 0.02 * i,
      );
    }
    if (inBar) return;
    // The touch's reading, in the margin on the top guide.
    fx.emit(
      kind: _crosshair,
      at: press.touch,
      size: screen.width - 20,
      rotation: r.top - 7,
      life: blueprintPressLife,
      gravity: 0,
    );
  }

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    final BlueprintInk ink = _ink(palette);
    final Offset at = Offset(p.x, p.y);
    switch (p.kind) {
      case _guide:
        paintBlueprintGuide(
          canvas,
          at,
          at + Offset(math.cos(p.rotation), math.sin(p.rotation)) * p.size,
          p.age,
          ink,
        );
      case _corner:
        paintBlueprintCorner(canvas, at, p.age, ink);
      case _crosshair:
        paintBlueprintCrosshair(
          canvas,
          at,
          Offset(p.size, p.rotation),
          'X ${p.x.round()}  Y ${p.y.round()}',
          p.age,
          ink,
        );
    }
  }

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    switch (occasion) {
      case SkinOccasion.entrySaved:
        fx.haptic(SkinHaptic.medium);
      case SkinOccasion.themeChosen || SkinOccasion.launch:
        // The eraser's paper is rastered now, not on the first page pushed.
        blueprintPaperShader(
          fx.screen,
          _ink(fx.palette),
          WidgetsBinding
                  .instance
                  .platformDispatcher
                  .implicitView
                  ?.devicePixelRatio ??
              2,
        );
    }
  }

  @override
  SkinOverlay? overlayAt(SkinOccasion occasion, SkinOccasionContext where) =>
      switch (occasion) {
        SkinOccasion.launch => null,
        SkinOccasion.themeChosen => _PlotterOver(_today('.')),
        SkinOccasion.entrySaved => _StampOver(
          _stampDate(),
          where.logButton ??
              (where.at != null
                  ? Rect.fromCenter(center: where.at!, width: 56, height: 56)
                  : where.source),
        ),
      };

  // The rim as a protractor graduated in the day's hours, so it agrees
  // with the dial's own 00, 06, 12 and 18.
  @override
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) {
    final BlueprintInk ink = _ink(palette);
    final double r = disc.width / 2;
    paintBlueprintProtractor(
      canvas,
      disc.center,
      r,
      ink,
      quarters: false,
      hours: true,
    );
  }
}

String _today(String sep) {
  final DateTime d = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}$sep${two(d.month)}$sep${two(d.year % 100)}';
}

String _stampDate() {
  const List<String> months = <String>[
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];
  final DateTime d = DateTime.now();
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

// The app's rounded shape, drafted: its outline round, and each straight edge
// carried on thin through the corner it would have met, past it. As it
// first appears the pen runs round the outline, then flicks the corners out.
// A [caption] is lettered into a break in the top edge near its left; a
// [dimension] makes the top edge a dimension line, lettered in its middle.
void _fillet(
  Canvas canvas,
  SkinSurface s,
  BlueprintInk ink, {
  required double weight,
  String? caption,
  String? dimension,
}) {
  if (s.clipped) return;
  final double d = BlueprintSkin.drawn(s);
  final Rect r = s.rect;
  final double k = math.min(s.radius, r.shortestSide / 2);
  final String? text = dimension ?? caption;
  final TextPainter? tp = text == null
      ? null
      : annotation(text, ink.lineSoft, size: 7);
  final double letter = span(d, 0.6, 1);
  canvas.save();
  Rect? gap;
  if (tp != null) {
    // A dimension is lettered right of middle, clear of the construction
    // lines that tiles above carry down past their corners.
    final double x = dimension != null
        ? r.left + r.width * 0.72 - tp.width / 2
        : r.left + k + 6;
    gap = Rect.fromLTRB(x - 4, r.top - 4, x + tp.width + 4, r.top + 4);
    canvas.clipRect(gap, clipOp: ui.ClipOp.difference);
  }
  final Color col = s.disabled ? ink.hidden : ink.line;
  final Paint outline = strokePaint(col.withValues(alpha: 0.9), weight);
  final double run = span(d, 0, 0.8);
  if (run >= 1) {
    canvas.drawRRect(s.rrect, outline);
  } else if (run > 0) {
    // Only while it plays in: the outline as far as the pen has got.
    final ui.PathMetric m = (Path()..addRRect(s.rrect)).computeMetrics().first;
    canvas.drawPath(m.extractPath(0, m.length * run), outline);
  }
  canvas.restore();
  if (tp != null && gap != null && letter > 0) {
    label(
      canvas,
      text!,
      ink.lineSoft,
      Offset(gap.center.dx, r.top),
      opacity: letter,
      size: 7,
    );
    if (dimension != null) {
      // Arrows at the ends of the edge's straight run, ticks at its corners.
      final Color a = ink.lineSoft.withValues(alpha: letter);
      arrowhead(
        canvas,
        Offset(r.left + k, r.top),
        const Offset(-1, 0),
        a,
        length: 5,
        width: 1.6,
      );
      arrowhead(
        canvas,
        Offset(r.right - k, r.top),
        const Offset(1, 0),
        a,
        length: 5,
        width: 1.6,
      );
      final Paint t = strokePaint(a, Weight.thin);
      canvas.drawLine(Offset(r.left, r.top - 5), Offset(r.left, r.top + 3), t);
      canvas.drawLine(
        Offset(r.right, r.top - 5),
        Offset(r.right, r.top + 3),
        t,
      );
    }
  }
  final double ext = span(d, 0.7, 1);
  if (ext <= 0) return;
  final Paint thin = strokePaint(ink.lineSoft, Weight.thin);
  for (int i = 0; i < 4; i++) {
    final Offset a = corner(r, i), b = corner(r, i + 1);
    final Offset u = (b - a) / (b - a).distance;
    line(canvas, a + u * k, a - u * overshoot(s.seed, i * 2), thin, ext);
    line(canvas, b - u * k, b + u * overshoot(s.seed, i * 2 + 1), thin, ext);
  }
}

// The paper's grid carried across a card or a sheet, faintly, so it reads
// as a part of the drawing rather than a panel laid on it.
void _gridOver(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  if (s.clipped) return;
  final Rect r = s.rect;
  canvas.save();
  canvas.clipRRect(s.rrect);
  final Paint minor = strokePaint(
    ink.gridMinor.withValues(alpha: ink.gridMinor.a * 0.5),
    Weight.hair,
  );
  final Paint major = strokePaint(
    ink.gridMajor.withValues(alpha: ink.gridMajor.a * 0.5),
    Weight.hair,
  );
  const double step = blueprintGridMinor;
  int i = 0;
  for (double x = r.left + step; x < r.right; x += step, i++) {
    canvas.drawLine(
      Offset(x, r.top),
      Offset(x, r.bottom),
      (i + 1) % blueprintGridMajorEvery == 0 ? major : minor,
    );
  }
  i = 0;
  for (double y = r.top + step; y < r.bottom; y += step, i++) {
    canvas.drawLine(
      Offset(r.left, y),
      Offset(r.right, y),
      (i + 1) % blueprintGridMajorEvery == 0 ? major : minor,
    );
  }
  canvas.restore();
}

// A filled shape drawn as a double line: a fine rule inside its edge in the
// colour that reads on its fill.
void _innerRule(Canvas canvas, SkinSurface s) {
  if (s.clipped) return;
  canvas.drawRRect(
    s.rrect.deflate(3.5),
    strokePaint(s.palette.onAccent.withValues(alpha: 0.6), Weight.hair),
  );
}

// A filled pill's oblique side, hatched, under it.
void _roundSide(Canvas canvas, SkinSurface s, BlueprintInk ink, double d) {
  if (d < 0.3 || s.clipped) return;
  final RRect face = s.rrect;
  final Path side = Path.combine(
    PathOperation.difference,
    Path()..addRRect(face.shift(Offset(d, d))),
    Path()..addRRect(face),
  );
  canvas.save();
  canvas.clipPath(side);
  hatch(canvas, face.outerRect.inflate(d + 1), ink.hatch, spacing: 2.6);
  canvas.restore();
  canvas.drawPath(side, strokePaint(ink.line, Weight.thin));
}

// A press on a rounded control: its outline traced again from under the
// finger, two cyan pen tips running round it to meet on the far side.
void _retraceRound(Canvas canvas, SkinSurface s, BlueprintInk ink) =>
    _retracePath(canvas, Path()..addRRect(s.rrect), s, ink);

void _retracePath(
  Canvas canvas,
  Path outline,
  SkinSurface s,
  BlueprintInk ink,
) {
  final double t = BlueprintSkin._retrace(s);
  final Offset? touch = s.touch;
  if (t >= 1 || t <= 0 || s.clipped || touch == null) return;
  // Only while a press plays out: the outline measured, and the point on it
  // nearest the touch found by sampling.
  final ui.PathMetric m = outline.computeMetrics().first;
  final double len = m.length;
  double s0 = 0, best = double.infinity;
  for (int i = 0; i < 64; i++) {
    final double at = len * i / 64;
    final double d =
        (m.getTangentForOffset(at)!.position - touch).distanceSquared;
    if (d < best) {
      best = d;
      s0 = at;
    }
  }
  final double reach = len / 2 * easeInOutCubic(t);
  final double fade = 1 - span(t, 0.8, 1);
  final Paint pen = strokePaint(
    ink.construction.withValues(alpha: fade),
    Weight.heavy,
    cap: StrokeCap.round,
  );
  void run(double from, double to) {
    if (from < 0) {
      canvas.drawPath(m.extractPath(len + from, len), pen);
      canvas.drawPath(m.extractPath(0, to), pen);
    } else if (to > len) {
      canvas.drawPath(m.extractPath(from, len), pen);
      canvas.drawPath(m.extractPath(0, to - len), pen);
    } else {
      canvas.drawPath(m.extractPath(from, to), pen);
    }
  }

  run(s0, s0 + reach);
  run(s0 - reach, s0);
  final Paint nib = fillPaint(ink.nib.withValues(alpha: fade));
  for (final double at in <double>[(s0 + reach) % len, (s0 - reach) % len]) {
    canvas.drawCircle(m.getTangentForOffset(at)!.position, 1.7, nib);
  }
}

// The Log button: a counterbore round the disc, centre lines overrunning it,
// and its section hatched while it is held.
void _bore(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  final Offset o = s.rect.center;
  final double rad = s.rect.shortestSide / 2;
  final double bore = rad + 4;
  final double p = BlueprintSkin.depth(s);
  if (p > 0) {
    final Path ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: o, radius: bore))
      ..addOval(Rect.fromCircle(center: o, radius: rad));
    canvas.save();
    canvas.clipPath(ring);
    hatch(
      canvas,
      Rect.fromCircle(center: o, radius: bore),
      ink.hatch.withValues(alpha: ink.hatch.a * p),
      spacing: 2.4,
    );
    canvas.restore();
  }
  final double d = BlueprintSkin.drawn(s);
  canvas.drawArc(
    Rect.fromCircle(center: o, radius: bore),
    math.pi / 2,
    2 * math.pi * d,
    false,
    strokePaint(ink.line.withValues(alpha: 0.75), Weight.hair),
  );
  canvas.drawArc(
    Rect.fromCircle(center: o, radius: rad),
    -math.pi / 2,
    2 * math.pi * d,
    false,
    strokePaint(ink.line, Weight.outline),
  );
  if (d >= 1) _overruns(canvas, o, bore + 1.5, bore + 8, ink);
}

void _overruns(
  Canvas canvas,
  Offset o,
  double from,
  double to,
  BlueprintInk ink,
) {
  final Paint p = strokePaint(ink.lineSoft, Weight.hair);
  canvas.drawLine(o.translate(from, 0), o.translate(to, 0), p);
  canvas.drawLine(o.translate(-from, 0), o.translate(-to, 0), p);
  canvas.drawLine(o.translate(0, from), o.translate(0, to), p);
  canvas.drawLine(o.translate(0, -from), o.translate(0, -to), p);
}

// A round button as a drilled hole: its circle, and centre lines past it.
void _hole(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  final Offset o = s.rect.center;
  final double rad = s.rect.shortestSide / 2 - 2;
  final Color col = s.disabled ? ink.hidden : ink.line;
  final double d = BlueprintSkin.drawn(s);
  if (s.disabled) {
    dashedArc(canvas, o, rad, strokePaint(col, Weight.outline), reveal: d);
  } else {
    canvas.drawArc(
      Rect.fromCircle(center: o, radius: rad),
      -math.pi / 2,
      2 * math.pi * d,
      false,
      strokePaint(col, Weight.outline),
    );
  }
  if (d >= 1) _overruns(canvas, o, rad + 1.5, rad + 7, ink);
  final double t = BlueprintSkin._retrace(s);
  if (t < 1 && s.touch != null) {
    paintBlueprintRetrace(
      canvas,
      Rect.fromCircle(center: o, radius: rad + 1.5),
      BlueprintButtonKind.circle,
      t,
      ink,
      touch: s.touch,
    );
  }
}

// A sheet's head: a heavy rule with a fine one under it, and zone letters.
void _sheetHead(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  final Rect r = s.rect;
  final double k = s.radius;
  // The middle is left to the sheet's own grab handle.
  final double gapL = r.center.dx - 34, gapR = r.center.dx + 34;
  final Paint heavy = strokePaint(ink.line, Weight.heavy);
  canvas.drawLine(Offset(r.left + k, r.top), Offset(gapL, r.top), heavy);
  canvas.drawLine(Offset(gapR, r.top), Offset(r.right - k, r.top), heavy);
  final Paint thin = strokePaint(ink.lineSoft, Weight.hair);
  canvas.drawLine(
    Offset(r.left + k * 0.6, r.top + 4),
    Offset(gapL, r.top + 4),
    thin,
  );
  canvas.drawLine(
    Offset(gapR, r.top + 4),
    Offset(r.right - k * 0.6, r.top + 4),
    thin,
  );
  final int zones = math.max(4, (r.width / 64).round());
  for (int i = 1; i < zones; i++) {
    final double x = r.left + r.width * i / zones;
    if (x > gapL && x < gapR) continue;
    canvas.drawLine(Offset(x, r.top), Offset(x, r.top + 4), thin);
  }
  for (int i = 0; i < zones; i++) {
    final double x = r.left + r.width * (i + 0.5) / zones;
    if (x > gapL - 8 && x < gapR + 8) continue;
    label(
      canvas,
      String.fromCharCode(65 + i),
      ink.lineSoft,
      Offset(x, r.top + 10),
      size: 6.5,
    );
  }
}

// The place shown: its cell framed, a heavy rule along the frame's head
// broken for the sheet it is (SHEET 2/4).
void _sheetFrame(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  final Rect f = s.rect.deflate(3);
  final int? index = s.index;
  final String? caption = index == null
      ? null
      : 'SHEET ${index + 1}/${TrainPlace.values.length}';
  double gapFrom = f.right, gapTo = f.right;
  if (caption != null) {
    final double w = annotation(caption, ink.line, size: 5.5).width;
    gapFrom = f.center.dx - w / 2 - 3;
    gapTo = f.center.dx + w / 2 + 3;
  }
  canvas.save();
  canvas.clipRect(
    Rect.fromLTRB(gapFrom, f.top - 3, gapTo, f.top + 3),
    clipOp: ui.ClipOp.difference,
  );
  draftRect(
    canvas,
    f,
    ink.line,
    width: Weight.thin,
    overshootScale: 0.6,
    seed: s.seed,
  );
  canvas.drawLine(
    Offset(f.left + 6, f.top),
    Offset(f.right - 6, f.top),
    strokePaint(ink.line, Weight.heavy),
  );
  canvas.restore();
  if (caption != null) {
    label(
      canvas,
      caption,
      ink.line,
      Offset(f.center.dx, f.top),
      size: 5.5,
      weight: FontWeight.w600,
    );
  }
}

// Behind every place: the drawing sheet, recorded once.
class _Sheet extends SkinLayer {
  const _Sheet();

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      paintBlueprintBackdrop(canvas, size, _ink(state.palette));
}

/// Pushed pages: the old page is erased back to clean paper in a few broad
/// strokes, then the new one is plotted in, band by band. On iOS the edge
/// drag goes back as the app's does (Cupertino's detector, held still at
/// rest, driven only while a swipe moves it); under reduce motion the page
/// fades in. The tree keeps one shape throughout, so a page's state survives.
class BlueprintPageTransitions extends PageTransitionsBuilder {
  const BlueprintPageTransitions();

  static const Curve _reduced = Interval(0, 150 / 520);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 520);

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
    final bool swiping = route?.popGestureInProgress ?? false;
    final Widget drawn = FadeTransition(
      opacity: reduced && !swiping
          ? CurvedAnimation(parent: animation, curve: _reduced)
          : kAlwaysCompleteAnimation,
      child: _Plotted(
        animation: reduced || swiping ? kAlwaysCompleteAnimation : animation,
        child: child,
      ),
    );
    if (route == null ||
        context == null ||
        route.fullscreenDialog ||
        Theme.of(context).platform != TargetPlatform.iOS) {
      return drawn;
    }
    return IgnorePointer(
      ignoring:
          reduced && !swiping && animation.status == AnimationStatus.reverse,
      child: CupertinoRouteTransitionMixin.buildPageTransitions<T>(
        route,
        context,
        swiping ? animation : kAlwaysCompleteAnimation,
        swiping && !reduced ? secondaryAnimation : kAlwaysDismissedAnimation,
        drawn,
      ),
    );
  }
}

class _Plotted extends StatelessWidget {
  const _Plotted({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final DialPalette p = SkinTheme.maybeOf(context)!.palette;
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (BuildContext context, Widget? child) {
        final BlueprintPageFrame f = blueprintPageFrame(animation.value);
        final bool done = f.incoming && f.draw >= 1;
        return Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _Eraser(done ? 0 : f.erase, p, ratio),
                ),
              ),
            ),
            ClipPath(
              clipper: _BandsClipper(f.incoming ? f.draw : 0),
              clipBehavior: done ? Clip.none : Clip.hardEdge,
              child: child,
            ),
          ],
        );
      },
    );
  }
}

class _Eraser extends CustomPainter {
  _Eraser(this.erase, this.palette, this.ratio);

  final double erase;
  final DialPalette palette;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    final BlueprintInk ink = _ink(palette);
    paintBlueprintEraser(
      canvas,
      Offset.zero & size,
      erase,
      ink,
      paper: blueprintPaperShader(size, ink, ratio),
    );
  }

  @override
  bool shouldRepaint(_Eraser old) =>
      old.erase != erase || old.palette != palette;
}

// The new page plotted in: bands down the page, each traced left to right as
// scan lines a little behind one another, the next band starting as the
// last is half done.
class _BandsClipper extends CustomClipper<Path> {
  _BandsClipper(this.t);

  final double t;

  @override
  Path getClip(Size size) {
    const int bands = 6;
    final double pitch = size.height / bands;
    final Path path = Path();
    for (int i = 0; i < bands; i++) {
      final double from = i / (bands + 1);
      final double f = span(t, from, from + 2 / (bands + 1));
      if (f <= 0) break;
      addScanRow(
        path,
        Rect.fromLTWH(0, i * pitch, size.width, pitch),
        easeInOutCubic(f),
        lines: 9,
      );
    }
    return path;
  }

  @override
  bool shouldReclip(_BandsClipper old) => old.t != t;
}

// A place switch: a T-square slides across, bringing the new place in behind
// its leading edge, the place being left (where its picture is given) still
// showing ahead of it.
class _TSquare extends StatelessWidget {
  const _TSquare({required this.t, required this.child, this.outgoing});

  final Animation<double> t;
  final Widget child;
  final ui.Image? outgoing;

  @override
  Widget build(BuildContext context) {
    final DialPalette p = SkinTheme.maybeOf(context)!.palette;
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (BuildContext context, Widget? child) {
        final bool done = t.value >= 1;
        return CustomPaint(
          foregroundPainter: _TSquarePainter(
            t.value,
            p,
            done ? null : outgoing,
            ratio,
          ),
          child: ClipRect(
            clipper: _RevealClipper(t.value),
            clipBehavior: done ? Clip.none : Clip.hardEdge,
            child: child,
          ),
        );
      },
    );
  }
}

class _RevealClipper extends CustomClipper<Rect> {
  _RevealClipper(this.t);

  final double t;

  @override
  Rect getClip(Size size) => blueprintPlaceSwitchReveal(Offset.zero & size, t);

  @override
  bool shouldReclip(_RevealClipper old) => old.t != t;
}

class _TSquarePainter extends CustomPainter {
  _TSquarePainter(this.t, this.palette, this.outgoing, this.ratio);

  final double t;
  final DialPalette palette;
  final ui.Image? outgoing;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect all = Offset.zero & size;
    if (outgoing case final ui.Image old) {
      final Rect shown = blueprintPlaceSwitchReveal(all, t);
      final Rect ahead = Rect.fromLTRB(shown.right, 0, size.width, size.height);
      if (!ahead.isEmpty) {
        canvas.save();
        canvas.clipRect(ahead);
        canvas.drawImageRect(
          old,
          Rect.fromLTWH(0, 0, old.width.toDouble(), old.height.toDouble()),
          Rect.fromLTWH(0, 0, old.width / ratio, old.height / ratio),
          Paint()..filterQuality = FilterQuality.medium,
        );
        canvas.restore();
      }
    }
    paintBlueprintTSquare(canvas, all, t, _ink(palette));
  }

  @override
  bool shouldRepaint(_TSquarePainter old) =>
      old.t != t || old.palette != palette || old.outgoing != outgoing;
}

// A theme picked: the plotter lays a fresh drawing sheet (border, zones, title
// block) over the window row by row, the theme changes under it, and the
// plotter then draws the new screen in, row by row, taking the sheet up.
class _PlotterOver extends SkinOverlay {
  const _PlotterOver(this.date);

  final String date;

  @override
  Duration get duration => const Duration(milliseconds: 1600);

  // The sheet is down and the theme changes under it at 0.3.
  @override
  Duration get swapAfter => const Duration(milliseconds: 480);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final BlueprintInk ink = _ink(palette);
    final bool laying = t < 0.3;
    final double run = laying ? t / 0.3 : (t - 0.3) / 0.7;
    canvas.save();
    if (laying) {
      clipBlueprintPlotted(canvas, size, run);
    } else {
      clipBlueprintUnplotted(canvas, size, run);
    }
    canvas.drawPicture(blueprintCoverSheet(size, ink, date));
    canvas.restore();
    paintBlueprintPlotter(canvas, size, run, ink);
  }
}

// An entry saved: the stamp thunks on above the Log button, else where the
// entry was logged or what saved it; with none of them showing, where the
// phone's bar holds the button.
class _StampOver extends SkinOverlay {
  const _StampOver(this.date, this.on);

  final String date;
  final Rect? on;

  @override
  Duration get duration => const Duration(milliseconds: 1400);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final Rect log =
        on ??
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height - 72),
          width: 56,
          height: 56,
        );
    paintBlueprintStamp(canvas, log, t, _ink(palette), date: date);
  }
}

// One wedge of the Log fan, drafted: its own outline ruled in, drawn round
// as it first appears, and traced again from the touch when it is pressed.
// Its fill (a habit's colour) is the app's and is left alone.
void _sector(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  final Path? shape = s.shape;
  if (shape == null || s.clipped) return;
  final double d = BlueprintSkin.drawn(s);
  final Paint edge = strokePaint(ink.line, Weight.outline);
  if (d >= 1) {
    canvas.drawPath(shape, edge);
  } else if (d > 0) {
    for (final ui.PathMetric m in shape.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * d), edge);
    }
  }
  _retracePath(canvas, shape, s, ink);
}

// A theme's tile as a drawing sheet: a ruled border inside its edge, zone
// ticks, and the theme lettered as the drawing's number in its head. The
// tile is the arriving theme's own ground, so the ink is chosen against it.
void _drawingSheet(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  if (s.clipped) return;
  final Color ground = s.fill ?? s.palette.surface;
  final bool lightGround = ground.computeLuminance() > 0.4;
  final Color line = lightGround
      ? const Color(0xFF22262B)
      : const Color(0xFFF2F6FB);
  final Rect r = s.rect;
  final double k = math.min(s.radius, r.shortestSide / 2);
  final Rect inner = r.deflate(6);
  final Paint thin = strokePaint(line.withValues(alpha: 0.55), Weight.hair);
  canvas.drawRect(inner, thin);
  for (int i = 1; i < 4; i++) {
    final double x = inner.left + inner.width * i / 4;
    canvas.drawLine(Offset(x, inner.top), Offset(x, inner.top + 3), thin);
    canvas.drawLine(Offset(x, inner.bottom), Offset(x, inner.bottom - 3), thin);
  }
  final String name = 'DWG ${(s.label ?? '').toUpperCase()}';
  final TextPainter tp = annotation(
    name,
    line.withValues(alpha: 0.8),
    size: 5.5,
  );
  final double x = r.left + k + 4;
  canvas.save();
  canvas.clipRect(
    Rect.fromLTRB(x - 3, r.top - 4, x + tp.width + 3, r.top + 4),
    clipOp: ui.ClipOp.difference,
  );
  canvas.drawRRect(
    s.rrect,
    strokePaint(line, s.selected ? Weight.heavy : Weight.thin),
  );
  canvas.restore();
  // The name sits on the tile's ground, so it carries a patch of it.
  final Rect patch = Rect.fromLTWH(
    x - 2,
    r.top - tp.height / 2,
    tp.width + 4,
    tp.height,
  );
  canvas.drawRect(patch, fillPaint(ground));
  tp.paint(canvas, Offset(x, r.top - tp.height / 2));
  if (s.selected) {
    final Paint mark = strokePaint(line, Weight.thin);
    for (int i = 0; i < 4; i++) {
      final Offset a = corner(r, i), b = corner(r, i + 1);
      final Offset u = (b - a) / (b - a).distance;
      canvas.drawLine(a + u * k, a - u * overshoot(s.seed, i * 2), mark);
      canvas.drawLine(b - u * k, b + u * overshoot(s.seed, i * 2 + 1), mark);
    }
  }
}

// The undo bar's outline: a drafted note with NOTE in a break of its top
// edge.
class _NoteBorder extends ShapeBorder {
  const _NoteBorder(this.ink);

  final BlueprintInk ink;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  ShapeBorder scale(double t) => this;

  // The bar clips to its rect, so the drafting is drawn inside it: a frame
  // 4 pt in whose corners overrun into the margin.
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final Rect frame = rect.deflate(4);
    final TextPainter tp = annotation('NOTE', ink.lineSoft, size: 6.5);
    final double x = frame.left + 12;
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(x - 4, frame.top - 4, x + tp.width + 4, frame.top + 4),
      clipOp: ui.ClipOp.difference,
    );
    draftRect(canvas, frame, ink.line, width: 1, seed: 7, overshootScale: 0.5);
    canvas.restore();
    tp.paint(canvas, Offset(x, frame.top - tp.height / 2));
  }

  @override
  bool operator ==(Object other) => other is _NoteBorder && other.ink == ink;

  @override
  int get hashCode => ink.hashCode;
}
