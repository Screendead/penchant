import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';

// What a theme is beyond its palette. Every hook has a default that does
// nothing, and Skin.none is what Paper and Ink use: with it no themed surface
// adds a widget, a painter or a ticker. README.md beside this file is the
// guide for writing one.

/// The surfaces a skin can dress. The first two are Material's buttons
/// (Filled and Elevated, Outlined), reached through the theme; the rest are
/// the app's own components.
enum SkinPart {
  filledButton,
  outlinedButton,
  // TrainButton, by kind.
  trainFilled,
  trainOutline,
  trainQuiet,
  card,
  // A tally tile on Today.
  tile,
  row,
  pill,
  // A Train chip (the Food tabs, Plan and Progress, named answers).
  chip,
  circleButton,
  placeBar,
  placeButton,
  logButton,
  sheet,
  dial,
}

enum SkinHaptic { none, selection, light, medium, heavy }

/// Moments a skin may mark.
enum SkinOccasion { launch, themeChosen, entrySaved }

/// One control as a skin's painters see it. [rect] is the drawn shape in the
/// canvas's own coordinates; paint may leave it unless [clipped].
@immutable
class SkinSurface {
  const SkinSurface({
    required this.part,
    required this.rect,
    required this.radius,
    required this.palette,
    this.states = const <WidgetState>{},
    this.fill,
    this.edge,
    this.edgeWidth = 1,
    this.seed = 0,
    this.sincePress = double.infinity,
    this.touch,
    this.clipped = false,
    this.still = false,
    this.time = 0,
  });

  final SkinPart part;
  final Rect rect;
  final double radius;
  final DialPalette palette;
  final Set<WidgetState> states;
  // The body's colours where the engine draws it (Material buttons).
  final Color? fill;
  final Color? edge;
  final double edgeWidth;
  // The control's own, the same on every frame.
  final int seed;
  // Seconds since the last press began; infinity at rest. It runs for
  // Skin.pressSpan and never under reduce motion.
  final double sincePress;
  // Where that press landed, in the canvas's coordinates.
  final Offset? touch;
  // True where a clip ends at the shape, so nothing can overhang.
  final bool clipped;
  // Reduce motion is on.
  final bool still;
  // Seconds of ambient time, for a part the skin animates; 0 held still.
  final double time;

  RRect get rrect => RRect.fromRectAndRadius(rect, Radius.circular(radius));
  bool get pressed => states.contains(WidgetState.pressed);
  bool get disabled => states.contains(WidgetState.disabled);
  bool get selected => states.contains(WidgetState.selected);
}

/// A press on a skinned control, in global coordinates.
@immutable
class SkinPress {
  const SkinPress({
    required this.part,
    required this.rect,
    required this.touch,
    required this.palette,
    required this.seed,
  });

  final SkinPart part;
  final Rect rect;
  final Offset touch;
  final DialPalette palette;
  final int seed;
}

/// One live particle, as the engine hands it to Skin.paintParticle. The
/// object is reused between particles: read it, never keep it.
class SkinParticle {
  int kind = 0;
  int seed = 0;
  double x = 0;
  double y = 0;
  double rotation = 0;
  double size = 0;
  double age = 0;
  double life = 1;
  Color color = const Color(0xFFFFFFFF);

  /// 0 when born, 1 as it dies.
  double get t => (age / life).clamp(0, 1);

  /// 1 for most of its life, fading over the last quarter.
  double get alpha => ((1 - t) * 4).clamp(0, 1);
}

/// How the engine moves particles: points per second squared down, and a
/// steady sideways push. Each particle scales gravity and sets its own drag.
@immutable
class SkinPhysics {
  const SkinPhysics({this.gravity = 900, this.wind = 0});

  final double gravity;
  final double wind;
}

/// What a skin can do when something happens: throw particles, tap the
/// haptic engine. Under reduce motion emit does nothing.
abstract class SkinFx {
  /// The whole window, in the coordinates particles live in.
  Size get screen;
  DialPalette get palette;
  bool get still;
  math.Random get random;

  void emit({
    required Offset at,
    Offset velocity = Offset.zero,
    int kind = 0,
    double size = 4,
    double life = 2,
    double rotation = 0,
    double spin = 0,
    double gravity = 1,
    double drag = 0,
    Color? color,
    // Seconds before it appears and starts to move.
    double delay = 0,
  });

  void haptic(SkinHaptic haptic);
}

/// A full-window layer: the ground behind the shell's places, or a veil over
/// the whole app. An [animated] one is repainted while it is on screen, at
/// most thirty times a second; under reduce motion it is painted once with
/// time 0.
abstract class SkinLayer {
  const SkinLayer();

  bool get animated => false;

  void paint(Canvas canvas, Size size, SkinLayerState state);
}

@immutable
class SkinLayerState {
  const SkinLayerState({
    required this.time,
    required this.palette,
    required this.still,
    required this.padding,
  });

  // Seconds the layer has been running.
  final double time;
  final DialPalette palette;
  final bool still;
  // The window's safe area.
  final EdgeInsets padding;
}

/// A layer over the whole window for a moment: a boot sequence, the
/// switch-over when a theme is picked. It takes no touches.
abstract class SkinOverlay {
  const SkinOverlay();

  Duration get duration;

  /// When a theme picked under this overlay takes over: once the overlay
  /// has covered the window.
  Duration get swapAfter => Duration.zero;

  /// [t] runs 0 to 1 over [duration].
  void paint(Canvas canvas, Size size, double t, DialPalette palette);
}

/// Faces and letter-case. A null family keeps the app's. The swap reaches
/// every style taken from the theme (Theme.of(context).textTheme, DialType);
/// README.md says what does not follow yet.
@immutable
class SkinType {
  const SkinType({
    this.text,
    this.display,
    this.mono,
    this.upperCaseLabels = false,
  });

  final String? text;
  final String? display;
  final String? mono;
  // Button labels and section labels in capitals.
  final bool upperCaseLabels;
}

typedef SkinPlaceSwitch =
    Widget Function(BuildContext context, Animation<double> t, Widget child);

abstract class Skin {
  const Skin();

  static const Skin none = _NoSkin();

  static Skin of(BuildContext context) =>
      Theme.of(context).extension<SkinTheme>()?.skin ?? none;

  // Chrome.

  /// Which parts this skin dresses. A part it does not is left exactly as
  /// Paper draws it.
  bool skins(SkinPart part) => false;

  /// Room a skinned Material button leaves round its drawn pill, so paint can
  /// overhang: the button's box grows by this and the pill keeps its size.
  /// At most 16 pt top and bottom together, and the same left as right.
  EdgeInsets get buttonRoom => EdgeInsets.zero;

  /// Room the place bar adds inside itself, above its buttons (only `top`
  /// is used; the rail ignores it): a band the skin paints in, so that what
  /// it lays along the bar never lies over the place's content.
  EdgeInsets get placeBarRoom => EdgeInsets.zero;

  /// Behind an app component's own body (a ground, a glow).
  void paintUnder(Canvas canvas, SkinSurface s) {}

  /// A Material button's body. The default is the app's pill.
  void paintBody(Canvas canvas, SkinSurface s) => paintPlainBody(canvas, s);

  /// Over the control and its label: the resting decoration, and whatever a
  /// press does to it (see SkinSurface.sincePress).
  void paintOver(Canvas canvas, SkinSurface s) {}

  /// Moves the whole control while a press plays out; null leaves it be.
  Matrix4? pressTransform(SkinSurface s) => null;

  /// How long a press plays out: SkinSurface.sincePress runs from 0 to this.
  Duration get pressSpan => Duration.zero;

  /// Parts whose paintOver moves at rest (twinkling lights): they repaint
  /// with the ambient clock while on screen, SkinSurface.time running.
  bool animates(SkinPart part) => false;

  // Presses and particles.

  void onPress(SkinPress press, SkinFx fx) {}

  SkinHaptic haptic(SkinPart part) => SkinHaptic.none;

  SkinPhysics get physics => const SkinPhysics();

  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    canvas.drawCircle(
      Offset(p.x, p.y),
      p.size / 2,
      Paint()..color = p.color.withValues(alpha: p.color.a * p.alpha),
    );
  }

  // The window.

  /// Behind the shell's places and the card pages.
  SkinLayer? get backdrop => null;

  /// Over the whole app, above every route.
  SkinLayer? get veil => null;

  /// Pushed routes; null keeps the app's.
  PageTransitionsBuilder? get pageTransitions => null;

  /// One place of the shell giving way to another; null switches at once.
  SkinPlaceSwitch? get placeSwitch => null;

  Duration get placeSwitchDuration => const Duration(milliseconds: 260);

  SkinType get type => const SkinType();

  // Moments.

  void onOccasion(SkinOccasion occasion, SkinFx fx) {}

  SkinOverlay? overlay(SkinOccasion occasion) => null;

  // The Day Dial.

  /// Over the dial's face and under its beads. [disc] is the rim's circle.
  /// Habit colours are not the skin's to change.
  void paintDial(Canvas canvas, Rect disc, DialPalette palette) {}

  /// The app's own pill, for skins that only add to it.
  static void paintPlainBody(Canvas canvas, SkinSurface s) {
    final RRect shape = s.rrect;
    if (s.fill case final Color fill when fill.a > 0) {
      canvas.drawRRect(shape, Paint()..color = fill);
    }
    if (s.edge case final Color edge when edge.a > 0) {
      canvas.drawRRect(
        shape.deflate(s.edgeWidth / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.edgeWidth
          ..color = edge,
      );
    }
  }
}

class _NoSkin extends Skin {
  const _NoSkin();
}

/// Carries the theme's skin and palette to every themed surface.
@immutable
class SkinTheme extends ThemeExtension<SkinTheme> {
  const SkinTheme({required this.skin, required this.palette});

  final Skin skin;
  final DialPalette palette;

  static SkinTheme? maybeOf(BuildContext context) =>
      Theme.of(context).extension<SkinTheme>();

  @override
  SkinTheme copyWith({Skin? skin, DialPalette? palette}) =>
      SkinTheme(skin: skin ?? this.skin, palette: palette ?? this.palette);

  // A skin is code, so it cannot blend: it swaps at the middle of the
  // theme's cross-fade.
  @override
  SkinTheme lerp(SkinTheme? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
