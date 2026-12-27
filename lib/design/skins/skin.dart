import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/skins/figure_marks.dart';
import 'package:tracker/design/tokens.dart';

// What a theme is beyond its palette. Every hook has a default that does
// nothing, and Skin.none is what Paper and Ink use: with it no themed surface
// adds a widget, a painter or a ticker. README.md beside this file is the
// guide for writing one.

/// The surfaces a skin can dress. The first four are Material's buttons,
/// reached through the theme (Filled and Elevated, Outlined, Text, Icon);
/// the rest are the app's own components. A text or icon button keeps its
/// own Material, so the skin paints inside its shape (SkinSurface.clipped)
/// and nothing overhangs it.
enum SkinPart {
  filledButton,
  outlinedButton,
  textButton,
  iconButton,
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
  // One wedge of the Log fan: rect is that wedge's own bounds, shape its
  // outline, index and count which of how many, label what it logs.
  fanTile,
  // A theme's tile in Settings › Appearance (label: the theme's id); it is
  // dressed in the skin now on, not its own.
  themeTile,
  sheet,
  // A session's strip of phases (TrainStepStrip): the skin may paint under
  // and over it, keeping the phases' own hues.
  sessionStrip,
  // The Trends strip at the foot of Today: a card that opens into a sheet.
  strip,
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
    this.sinceShown = double.infinity,
    this.touch,
    this.clipped = false,
    this.still = false,
    this.time = 0,
    this.index,
    this.count,
    this.label,
    this.shape,
  });

  final SkinPart part;
  final Rect rect;
  final double radius;
  final DialPalette palette;
  final Set<WidgetState> states;
  // The body's colours: what the engine draws for a Material button, and
  // for an app component the fill it has drawn itself where it says (a
  // card's surface or its tint).
  final Color? fill;
  final Color? edge;
  final double edgeWidth;
  // The control's own, the same on every frame.
  final int seed;
  // Seconds since the last press began; infinity at rest. It runs for
  // Skin.pressSpan and never under reduce motion.
  final double sincePress;
  // Seconds since the control first appeared; it runs from 0 for
  // Skin.appearSpan(part), then is infinity, as it always is under reduce
  // motion.
  final double sinceShown;
  // Where that press landed, in the canvas's coordinates.
  final Offset? touch;
  // True where a clip ends at the shape, so nothing can overhang.
  final bool clipped;
  // Reduce motion is on.
  final bool still;
  // Seconds of ambient time, for a part the skin animates; 0 held still.
  final double time;
  // Which of a set this is and what it is called, where the component says
  // (a place button: its place's index and name).
  final int? index;
  // How many are in the set [index] counts within (the fan's wedges).
  final int? count;
  final String? label;
  // The component's own outline where it is not a rounded rectangle (a
  // wedge of the fan), in the canvas's coordinates; [rect] is its bounds.
  final Path? shape;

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

/// Where a moment happened, in global coordinates: the control that saved
/// the entry, the theme's tile and the point tapped. Either may be unknown.
@immutable
class SkinOccasionContext {
  const SkinOccasionContext({
    this.source,
    this.at,
    this.dial,
    this.logButton,
    this.placeBar,
  });

  static const SkinOccasionContext nowhere = SkinOccasionContext();

  final Rect? source;
  final Offset? at;
  // Where these are on screen at that moment; null when not mounted or in
  // a hidden place. The engine fills them in for every occasion.
  final Rect? dial;
  final Rect? logButton;
  final Rect? placeBar;

  /// Those of the dial, the Log button and the place bar that are showing.
  List<Rect> get anchors => <Rect>[?dial, ?logButton, ?placeBar];

  /// The point to start from: the tap, else the source's middle.
  Offset? get origin => at ?? source?.center;
}

/// The fixed things an occasion can aim at.
enum SkinAnchorKind {
  dial,
  logButton,
  placeBar,
  // The undo bar: not aimed at, but kept clear of particles and overlays.
  undoBar,
}

/// The undo bar (the app's one message bar) as a skin wants it; a null
/// shape keeps the app's rounded bar.
@immutable
class SkinBar {
  const SkinBar({required this.fill, required this.ink, this.shape});

  final Color fill;
  // Its words, its steps and Undo.
  final Color ink;
  final ShapeBorder? shape;
}

/// One habit's share of an hour's arc on the Day Dial.
typedef SkinArcShare = ({HabitMark mark, int count});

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

  /// Where the moment being marked happened; nowhere outside onOccasion.
  SkinOccasionContext get where;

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
/// the whole app. An [animated] one is repainted while it is on screen and
/// someone is using the app, at most [fps] times a second; under reduce
/// motion it is painted once with time 0. One that is not animated is drawn
/// once into an image, and that image is what each frame shows.
abstract class SkinLayer {
  const SkinLayer();

  bool get animated => false;

  /// The most an animated layer is repainted in a second, 1 to 60. Ask for
  /// what its fastest small thing needs: a slow drift looks the same at 12.
  int get fps => 20;

  /// True where [paintStatic] draws something.
  bool get hasStatic => false;

  /// The part of an animated layer that never moves (a sky, a horizon, a
  /// vignette), under [paint]. The engine draws it once into an image for
  /// each size, so its cost is paid once, not on every frame; state.time is
  /// always 0 here.
  void paintStatic(Canvas canvas, Size size, SkinLayerState state) {}

  /// The image's pixels to the screen's: 0.5 for something soft (a mist, a
  /// vignette), which loses nothing at half size and takes a quarter of the
  /// memory. A whole window at 3x is 12 MB.
  double get bakeScale => 1;

  /// Where in the window the still paint lies, when it is not all of it
  /// (frost in the corners, trees along the foot): only these rectangles
  /// are kept as images. It is [paintStatic] for an animated layer and
  /// [paint] for one that is not. Null is the whole window.
  List<Rect>? bakeAreas(Size size) => null;

  /// For an animated layer that is still for stretches (a creature that
  /// crosses now and then): how long from [time] until it next moves, zero
  /// while it is moving. The clock stops for it until then, and it is not
  /// repainted. Null, the default, is a layer that never rests.
  Duration? nextActiveIn(double time) => null;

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

/// How much a skin may spend: [saving] in Low Power Mode or while the device
/// is warm (ambient motion slower, resting after 3 s, half the particles),
/// [none] while it is hot (nothing ambient moves and no particle or overlay
/// plays; presses are kept).
enum SkinBudget { normal, saving, none }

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
    this.heaviest = FontWeight.w700,
    this.scale = 1,
    this.upperCaseLabels = false,
  });

  final String? text;
  final String? display;
  final String? mono;
  // The heaviest cut the faces named here have; heavier styles are set in
  // it. Red Hat Text and Mono stop at 700, Display at 900. It applies only
  // when a face is named.
  final FontWeight heaviest;
  // What the named faces are set at against the size asked for (a face
  // wider than Red Hat's set smaller to hold the same line); 1 keeps it.
  final double scale;

  bool get _swaps => text != null || display != null || mono != null;

  /// The heaviest weight to ask for under this type.
  FontWeight get ceiling => _swaps ? heaviest : FontWeight.w900;
  // Button labels and section labels in capitals.
  final bool upperCaseLabels;
}

typedef SkinPlaceSwitch =
    Widget Function(BuildContext context, Animation<double> t, Widget child);

/// As SkinPlaceSwitch, with a picture of the place being left, taken at the
/// moment of the switch (the whole area the places fill, at the screen's
/// pixel ratio). The engine disposes it when [t] completes.
typedef SkinPlaceReveal =
    Widget Function(
      BuildContext context,
      Animation<double> t,
      Widget incoming,
      ui.Image outgoing,
    );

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

  /// How long a part plays in when it first appears (vines growing, frost
  /// forming, a drawing drawing itself): SkinSurface.sinceShown runs from 0
  /// to this and the part repaints only for that long.
  Duration appearSpan(SkinPart part) => Duration.zero;

  /// Whether Material's own ink (the grey highlight and splash of whatever
  /// is pressed inside the part) stays on a part this skin dresses. By
  /// default a dressed part has none: the press is the skin's to show.
  bool keepsInk(SkinPart part) => false;

  /// Parts whose paintOver moves at rest (twinkling lights): they repaint
  /// with the ambient clock while on screen, SkinSurface.time running. Such
  /// a part's paint is on layers of its own, apart from the component.
  bool animates(SkinPart part) => false;

  /// The most a part in [animates] is repainted in a second at rest, and
  /// any part through a long press (a pressSpan of 1.5 s or more) once its
  /// first 400 ms are over; 1 to 60.
  int ambientFps(SkinPart part) => 20;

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

  /// The same with the outgoing place's picture, to reveal one place over
  /// the other; where given it is used in place of placeSwitch.
  SkinPlaceReveal? get placeReveal => null;

  Duration get placeSwitchDuration => const Duration(milliseconds: 260);

  SkinType get type => const SkinType();

  /// The corner radius a shape of [radius] takes under this skin. The
  /// default keeps the app's; a skin that squares everything returns 0.
  /// Components take theirs through skinRadius and the shapes in
  /// skin_shape.dart, so the identity here leaves Paper's tree untouched.
  double corner(double radius) => radius;

  /// A progress bar as the skin draws one, [value] 0 to 1 or null while
  /// unknown; null keeps the app's (SkinProgress).
  Widget? progress(
    BuildContext context,
    double? value, {
    Color? color,
    String? semanticsLabel,
  }) => null;

  /// A section's heading as the skin sets one, [text] as written and [style]
  /// the app's; null keeps the app's own. The caller keeps the header's
  /// semantics, so this need only draw.
  Widget? heading(BuildContext context, String text, TextStyle style) => null;

  /// The last word on the ThemeData appTheme builds for this skin's theme,
  /// for roles no palette colour fits (text selection, say) and theme
  /// extensions of the skin's own (a palette beyond DialPalette).
  ThemeData dress(ThemeData theme, DialPalette palette) => theme;

  /// The undo bar's colours and shape; null keeps the app's (text colour
  /// under ground colour). Particles and overlays are kept off it.
  SkinBar? undoBar(DialPalette palette) => null;

  // Moments.

  void onOccasion(SkinOccasion occasion, SkinFx fx) {}

  SkinOverlay? overlay(SkinOccasion occasion) => null;

  /// The overlay for a moment that happened at [where] (the theme's tile,
  /// the control that saved): override this to build one that starts there.
  SkinOverlay? overlayAt(SkinOccasion occasion, SkinOccasionContext where) =>
      overlay(occasion);

  // The Day Dial. Everything here is in the dial's own units, the centre at
  // the origin. Habit colours are not the skin's to change: a bead or an arc
  // the skin draws keeps its habit's hue (colors.habit(mark)).

  /// True while paintDial moves at rest: it is then repainted on the
  /// ambient clock while the dial is on screen and motion is allowed, [time]
  /// running.
  bool get animatesDial => false;

  /// The same for paintBead and paintHourArc, which share a layer with the
  /// app's own beads and their glows: true only if those two read [time].
  bool get animatesBeads => false;

  /// The most the dial's skin paint is repainted in a second; 1 to 60.
  int get dialFps => 20;

  /// Over the dial's face and under its beads. [disc] is the rim's circle.
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) {}

  /// One entry's bead, [radius] across its half, at [angle] round the dial
  /// (in canvas coordinates, not dial units). Return true if drawn; false
  /// leaves the app's round bead.
  bool paintBead(
    Canvas canvas,
    Offset centre,
    double angle,
    double radius,
    HabitMark mark,
    DialColors colors, {
    double time = 0,
    bool still = false,
  }) => false;

  /// An hour holding too many entries for beads: an arc from [start] over
  /// [sweep] radians at [trackRadius], [halfWidth] to each side, shared out
  /// among habits in [shares] (dial units, centre at the origin). Return
  /// true if drawn; false leaves the app's bands.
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
  }) => false;

  /// One frame of an exercise figure, [marks] in paint order within [size].
  /// Return true if drawn; false leaves the app's ink figure. It runs for
  /// every frame of a moving figure, so keep it to a few paths.
  bool paintFigure(Canvas canvas, Size size, List<FigureMark> marks) => false;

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
