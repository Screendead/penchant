import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/page_transitions.dart';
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
  Duration get placeSwitchDuration => const Duration(milliseconds: 380);

  @override
  SkinType get type => const SkinType(upperCaseLabels: true);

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
        _retraceRound(canvas, s, ink);
      case SkinPart.card || SkinPart.tile:
        _fillet(canvas, s, ink, weight: 1);
      case SkinPart.sheet:
        _sheetHead(canvas, s, ink);
      case SkinPart.circleButton:
        _hole(canvas, s, ink);
      case SkinPart.placeBar:
        _titleBlock(canvas, s, ink);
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
    guide(0, Offset(r.left, r.top), Offset(0, r.top));
    guide(1, Offset(r.right, r.top), Offset(screen.width, r.top));
    guide(2, Offset(r.left, r.bottom), Offset(0, r.bottom));
    guide(3, Offset(r.right, r.bottom), Offset(screen.width, r.bottom));
    guide(4, Offset(r.left, r.top), Offset(r.left, 0));
    guide(5, Offset(r.left, r.bottom), Offset(r.left, screen.height));
    guide(6, Offset(r.right, r.top), Offset(r.right, 0));
    guide(7, Offset(r.right, r.bottom), Offset(r.right, screen.height));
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
      case SkinOccasion.themeChosen:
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
      case SkinOccasion.launch:
    }
  }

  @override
  SkinOverlay? overlay(SkinOccasion occasion) => switch (occasion) {
    SkinOccasion.launch => _LaunchOver(_today('.')),
    SkinOccasion.themeChosen => const _PlotterOver(),
    SkinOccasion.entrySaved => _StampOver(_stampDate()),
  };

  // The rim as a protractor, and its diameter dimensioned over the crown.
  @override
  void paintDial(Canvas canvas, Rect disc, DialPalette palette) {
    final BlueprintInk ink = _ink(palette);
    final double r = disc.width / 2;
    paintBlueprintProtractor(canvas, disc.center, r, ink);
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
// carried on thin through the corner it would have met, past it.
void _fillet(
  Canvas canvas,
  SkinSurface s,
  BlueprintInk ink, {
  required double weight,
}) {
  if (s.clipped) return;
  final Color col = s.disabled ? ink.hidden : ink.line;
  canvas.drawRRect(s.rrect, strokePaint(col.withValues(alpha: 0.9), weight));
  final Paint thin = strokePaint(
    ink.lineSoft.withValues(alpha: 0.75),
    Weight.hair,
  );
  final Rect r = s.rect;
  final double k = math.min(s.radius, r.shortestSide / 2);
  for (int i = 0; i < 4; i++) {
    final Offset a = corner(r, i), b = corner(r, i + 1);
    final Offset u = (b - a) / (b - a).distance;
    canvas.drawLine(a + u * k, a - u * overshoot(s.seed, i * 2), thin);
    canvas.drawLine(b - u * k, b + u * overshoot(s.seed, i * 2 + 1), thin);
  }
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

// A press on a rounded control: its outline traced again from the touch.
void _retraceRound(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  final double t = BlueprintSkin._retrace(s);
  if (t >= 1 || s.clipped) return;
  final Rect r = s.rect;
  // A pill's outline as its bounding box, run round and faded at the ends.
  paintBlueprintRetrace(
    canvas,
    r.deflate(0.5),
    BlueprintButtonKind.outlined,
    t,
    ink,
    touch: s.touch,
  );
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
  canvas.drawCircle(
    o,
    bore,
    strokePaint(ink.line.withValues(alpha: 0.75), Weight.hair),
  );
  canvas.drawCircle(o, rad, strokePaint(ink.line, Weight.outline));
  _overruns(canvas, o, bore + 1.5, bore + 8, ink);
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
  if (s.disabled) {
    dashedArc(canvas, o, rad, strokePaint(col, Weight.outline));
  } else {
    canvas.drawCircle(o, rad, strokePaint(col, Weight.outline));
  }
  _overruns(canvas, o, rad + 1.5, rad + 7, ink);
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
  final Paint heavy = strokePaint(ink.line, Weight.heavy);
  canvas.drawLine(Offset(r.left + k, r.top), Offset(r.right - k, r.top), heavy);
  final Paint thin = strokePaint(ink.lineSoft, Weight.hair);
  canvas.drawLine(
    Offset(r.left + k * 0.6, r.top + 4),
    Offset(r.right - k * 0.6, r.top + 4),
    thin,
  );
  final int zones = math.max(4, (r.width / 64).round());
  for (int i = 1; i < zones; i++) {
    final double x = r.left + r.width * i / zones;
    canvas.drawLine(Offset(x, r.top), Offset(x, r.top + 4), thin);
  }
  for (int i = 0; i < zones; i++) {
    if (i == zones ~/ 2 || i == zones ~/ 2 - 1) continue;
    label(
      canvas,
      String.fromCharCode(65 + i),
      ink.lineSoft,
      Offset(r.left + r.width * (i + 0.5) / zones, r.top + 10),
      size: 6.5,
    );
  }
}

// The place bar as a title block's row of cells: a heavy rule along its top
// and a rule between places, the Log button's cell set off on both sides.
void _titleBlock(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  final Rect r = s.rect;
  canvas.drawLine(
    Offset(r.left, r.top + Weight.heavy / 2),
    Offset(r.right, r.top + Weight.heavy / 2),
    strokePaint(ink.line, Weight.heavy),
  );
  // The bar's row is PlaceBar's: 6 pt in each side, the Log button's 76 pt
  // in the middle, 4 pt under its top.
  final BlueprintTitleCells cells = blueprintTitleCells(
    r,
    infoHeight: 4,
    rowHeight: 62,
  );
  final Paint thin = strokePaint(
    ink.lineSoft.withValues(alpha: 0.8),
    Weight.thin,
  );
  final double top = r.top + 8, bottom = cells.log.bottom - 4;
  for (int i = 1; i < cells.places.length; i++) {
    if (i == cells.places.length ~/ 2) continue;
    final double x = cells.places[i].left;
    canvas.drawLine(Offset(x, top), Offset(x, bottom), thin);
  }
  canvas.drawLine(
    Offset(cells.log.left, top),
    Offset(cells.log.left, bottom),
    thin,
  );
  canvas.drawLine(
    Offset(cells.log.right, top),
    Offset(cells.log.right, bottom),
    thin,
  );
}

// The place shown: its cell framed, a heavy rule along the frame's head.
void _sheetFrame(Canvas canvas, SkinSurface s, BlueprintInk ink) {
  final Rect f = s.rect.deflate(3);
  draftRect(
    canvas,
    f,
    ink.line,
    width: Weight.thin,
    overshootScale: 0.6,
    seed: s.seed,
  );
  canvas.drawLine(
    Offset(f.left + 10, f.top),
    Offset(f.right - 6, f.top),
    strokePaint(ink.line, Weight.heavy),
  );
}

// Behind every place: the drawing sheet, recorded once.
class _Sheet extends SkinLayer {
  const _Sheet();

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      paintBlueprintBackdrop(canvas, size, _ink(state.palette));
}

/// Pushed pages: the old page is erased back to clean paper in a few broad
/// strokes, then the new one is plotted in, band by band. A back gesture, a
/// fullscreen dialog's swipe and reduce motion keep the app's own.
class BlueprintPageTransitions extends PageTransitionsBuilder {
  const BlueprintPageTransitions();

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
    final bool ios =
        context != null && Theme.of(context).platform == TargetPlatform.iOS;
    final DialPageTransitionsBuilder app = DialPageTransitionsBuilder(
      backGesture: ios,
    );
    if (route == null ||
        context == null ||
        MediaQuery.disableAnimationsOf(context) ||
        route.popGestureInProgress) {
      return app.buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    final Widget drawn = _Plotted(animation: animation, child: child);
    if (!ios || route.fullscreenDialog) return drawn;
    // The edge drag stays: Cupertino's detector, held still at rest.
    return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
      route,
      context,
      kAlwaysCompleteAnimation,
      kAlwaysDismissedAnimation,
      drawn,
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
        if (f.erase >= 1 && f.incoming && f.draw >= 1) return child!;
        return Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            if (f.erase > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _Eraser(f.erase, p, ratio)),
                ),
              ),
            if (f.incoming)
              ClipPath(clipper: _BandsClipper(f.draw), child: child)
            else
              Offstage(child: child),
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

// The new page plotted in: bands down the page, each drawn left to right
// as the pen passes, the next starting as the last is half done.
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
      final double f = easeInOutCubic(span(t, from, from + 2 / (bands + 1)));
      if (f <= 0) break;
      path.addRect(Rect.fromLTWH(0, i * pitch, size.width * f, pitch + 0.5));
    }
    return path;
  }

  @override
  bool shouldReclip(_BandsClipper old) => old.t != t;
}

// A place switch: a T-square slides across, bringing the new place in behind
// its leading edge.
class _TSquare extends StatelessWidget {
  const _TSquare({required this.t, required this.child});

  final Animation<double> t;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final DialPalette p = SkinTheme.maybeOf(context)!.palette;
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (BuildContext context, Widget? child) {
        if (t.value >= 1) return child!;
        return CustomPaint(
          foregroundPainter: _TSquarePainter(t.value, p),
          child: ClipRect(clipper: _RevealClipper(t.value), child: child),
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
  _TSquarePainter(this.t, this.palette);

  final double t;
  final DialPalette palette;

  @override
  void paint(Canvas canvas, Size size) =>
      paintBlueprintTSquare(canvas, Offset.zero & size, t, _ink(palette));

  @override
  bool shouldRepaint(_TSquarePainter old) =>
      old.t != t || old.palette != palette;
}

// Launch: the sheet is laid down over the app, its grid draws in and its
// title block fills in, then it is erased away to the app beneath.
class _LaunchOver extends SkinOverlay {
  const _LaunchOver(this.date);

  final String date;

  @override
  Duration get duration => const Duration(milliseconds: 1700);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final BlueprintInk ink = _ink(palette);
    final double erase = easeInOutCubic(span(t, 0.68, 1));
    final Rect all = Offset.zero & size;
    canvas.saveLayer(all, Paint());
    paintBlueprintBackdrop(canvas, size, ink, draw: span(t, 0, 0.5));
    // A title block in the sheet's lower right, as on any drawing.
    final double w = math.min(300, size.width - 32);
    final Rect block = Rect.fromLTWH(
      size.width - w - 16,
      size.height * 0.62,
      w,
      64,
    );
    paintBlueprintTitleBlock(
      canvas,
      block,
      blueprintTitleCells(block, places: 2, logWidth: 0, infoHeight: 18),
      ink,
      BlueprintTitleData(date: date),
      fill: span(t, 0.18, 0.66),
    );
    final double title = span(t, 0.4, 0.66);
    if (title > 0) {
      final TextPainter tp = annotation(
        'PENCHANT',
        ink.line,
        size: 22,
        weight: FontWeight.w700,
        tracking: 0.3,
      );
      letter(
        canvas,
        tp,
        Offset(block.left + 12, block.top + 18 + (46 - tp.height) / 2),
        reveal: title,
      );
    }
    if (erase > 0) {
      paintBlueprintEraser(canvas, all, erase, ink, blend: BlendMode.clear);
    }
    canvas.restore();
  }
}

// A theme picked: the plotter lays a fresh sheet down over the window row by
// row, the theme changes under it, and the plotter then draws the new
// screen in, row by row, taking the sheet up behind it.
class _PlotterOver extends SkinOverlay {
  const _PlotterOver();

  @override
  Duration get duration => const Duration(milliseconds: 2000);

  @override
  Duration get swapAfter => const Duration(milliseconds: 1000);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final BlueprintInk ink = _ink(palette);
    final bool laying = t < 0.5;
    final double run = laying ? t / 0.5 : (t - 0.5) / 0.5;
    canvas.save();
    if (laying) {
      clipBlueprintPlotted(canvas, size, run);
    } else {
      clipBlueprintUnplotted(canvas, size, run);
    }
    canvas.drawPicture(blueprintBackdropPicture(size, ink));
    canvas.restore();
    paintBlueprintPlotter(canvas, size, run, ink);
  }
}

// An entry saved: the stamp thunks on above the Log button. Until the engine
// says where the button is, it lands where the phone's bar holds it.
class _StampOver extends SkinOverlay {
  const _StampOver(this.date);

  final String date;

  @override
  Duration get duration => const Duration(milliseconds: 1400);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final Rect log = Rect.fromCenter(
      center: Offset(size.width / 2, size.height - 72),
      width: 56,
      height: 56,
    );
    paintBlueprintStamp(canvas, log, t, _ink(palette), date: date);
  }
}
