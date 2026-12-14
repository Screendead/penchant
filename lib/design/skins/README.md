# Skins

A theme is a palette for each brightness it offers plus a **skin**: its custom chrome, particles, backdrop, veil,
transitions, faces and moments. `Skin` (`skin.dart`) is the whole API. Every hook has a default that does nothing;
`Skin.none` is what Paper and Ink use, and with it no themed surface adds a widget, a painter or a ticker.

## Where a theme lives

One file a theme: `themes/<id>.dart` holds its `PenchantTheme` (id, name, blurb, palettes, skin) and its `Skin`
subclass. Art (painters, particle kinds) goes in `lib/design/skin_art/<id>/` and is called from the hooks. The theme
is listed in `PenchantTheme.all` (`lib/design/themes.dart`). An id is stored on the device: never rename one.

- `themePalette(...)` builds a palette from the dozen colours that make a theme its own and takes the habit colours
  from Paper, so a habit keeps its hue. A dark-only theme gives `dark:` and no `light:` (and the other way round);
  Settings › Appearance then hides the light or dark choice.
- `test/contrast_test.dart` checks every palette a theme offers. Keep it green.
- Skin paint may use colour literals (this folder is under `lib/design/`); screens never do.

## The hooks

| Hook | Given | For |
| --- | --- | --- |
| `skins(part)` | a `SkinPart` | Which surfaces the skin dresses. A part it does not is left exactly as Paper draws it. |
| `paintUnder`, `paintBody`, `paintOver` | `Canvas`, `SkinSurface` | Behind an app component; a Material button's pill (default: the app's); over the control and its label. |
| `pressTransform` | `SkinSurface` | Moves the whole control while a press plays out. |
| `pressSpan` | | How long a press plays out. `SkinSurface.sincePress` runs 0 to this, then is infinity. |
| `animates(part)` | | Parts whose `paintOver` moves at rest; `SkinSurface.time` runs for them. |
| `appearSpan(part)` | | A part plays in once when it first appears: `SkinSurface.sinceShown` runs 0 to this, then is infinity (always, under reduce motion). It repaints only for that long. |
| `placeBarRoom` | | A band the place bar adds inside itself above its buttons (`top` only; the rail ignores it), for the skin to paint in. |
| `buttonRoom` | | Room a skinned Material button leaves round its pill for paint to overhang. |
| `onPress` | `SkinPress`, `SkinFx` | Throw particles when a skinned control is pressed. |
| `haptic(part)` | | The tap that goes with a press. |
| `physics`, `paintParticle` | `Canvas`, `SkinParticle`, palette | Gravity and wind; how each particle kind looks. |
| `backdrop`, `veil` | a `SkinLayer` | Behind the shell's places and card pages; over the whole app. |
| `SkinLayer.nextActiveIn(time)` | | For an animated layer that rests between bursts: how long until it next moves (zero while moving). The clock stops and nothing repaints until then. |
| `pageTransitions`, `placeSwitch`, `placeReveal` | | Pushed routes that take the theme's transition (`DialPageRoute`); one place of the shell giving way to another; the same with a picture of the place being left (`ui.Image`, disposed by the engine), to reveal one over the other. |
| `type` | a `SkinType` | Font families and capitals for labels; `heaviest` is the heaviest cut the named faces have (700 by default: Red Hat Text and Mono stop there), and heavier styles are set in it. |
| `undoBar(palette)` | | The undo bar's fill, ink and shape (`SkinBar`). Particles and overlays are clipped off the bar. |
| `keepsInk(part)` | | A dressed part has no Material ink of its own (highlight, splash): the press is the skin's. Return true to keep it. |
| `onOccasion`, `overlay`, `overlayAt` | `SkinOccasion`, `SkinFx` | App launch, this theme picked, an entry saved: particles, and a full-window `SkinOverlay`. `fx.where` (and `overlayAt`'s `SkinOccasionContext`) says where it happened, in global coordinates: `source` (the theme's tile; the control or sheet that saved) and `at` (the tap, when known); `origin` is whichever there is. `dial`, `logButton` and `placeBar` (together, `anchors`) are where those are showing. |
| `paintDial` | `Canvas`, the rim's circle, palette, `time`, `still` | Over the Day Dial's face, under its beads, in the dial's units. |
| `paintBead`, `paintHourArc` | centre, angle, radius, `HabitMark`, `DialColors`; start, sweep, track radius, half width, shares | Draw an entry's bead or a crowded hour's arc; return false to leave the app's. Above `paintDial`. Keep the habit's hue (`colors.habit(mark)`). |
| `animatesDial` | | The three dial hooks repaint on the ambient clock (`time`) while the dial is on screen and motion is allowed. |

**`SkinSurface`** is one control as a painter sees it: `part`, `rect` and `radius` (the drawn shape, in the canvas's
own coordinates), `states` (`pressed`, `disabled`, `selected`), `palette`, `fill` and `edge` (a Material button's
body colours), `seed` (each control's own, the same on every frame), `sincePress`, `touch` (where the
press landed), `time`, `still` (reduce motion), `clipped` (true where nothing can overhang), and where the component says, its
`index` and `label` (a place button) and the `fill` it drew itself (a card's surface or tint). A launch overlay ends at
the first touch.

**`SkinPress`** is a press in global coordinates: `part`, `rect`, `touch`, `palette`, `seed`.

**`SkinFx.emit`** throws one particle: `at`, `velocity`, `kind`, `size`, `life`, `rotation`, `spin`, `gravity` (a
multiple of the skin's), `drag`, `color`, `delay`. The engine moves it; `paintParticle` draws it from a
`SkinParticle` (`kind`, `seed`, `x`, `y`, `rotation`, `size`, `age`, `life`, `t`, `alpha`, `color`).

## Wiring art in

A painter that takes explicit inputs drops straight into a hook:

```dart
class LavaSkin extends Skin {
  const LavaSkin();

  @override
  bool skins(SkinPart part) =>
      part == SkinPart.trainFilled || part == SkinPart.filledButton;

  @override
  Duration get pressSpan => const Duration(milliseconds: 900);

  @override
  void paintOver(Canvas canvas, SkinSurface s) => paintCrust(
    canvas,
    s.rect,
    progress: s.sincePress.isInfinite ? 1 : s.sincePress / 0.9,
    seed: s.seed,
    palette: s.palette,
    pressed: s.pressed,
    touch: s.touch,
  );

  @override
  void onPress(SkinPress press, SkinFx fx) {
    for (int i = 0; i < 12; i++) {
      fx.emit(
        kind: ember,
        at: press.touch,
        velocity: Offset(fx.random.nextDouble() * 200 - 100, -220),
        size: 3,
        life: 1.4,
      );
    }
  }

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) =>
      paintEmber(canvas, Offset(p.x, p.y), p.size, p.t, p.seed, palette);

  @override
  SkinLayer get backdrop => const LavaFlow(); // extends SkinLayer
}
```

## How it reaches the screen

- **Text and icon buttons** take the skin through the theme too, but keep their own Material: the skin paints inside
  the button's shape (`clipped`) and answers its presses.
- **Material's modal sheets** take `SkinDecorShape` from the theme (`SkinPart.sheet`, paint over only). A sheet shown
  with a clear background over a frame of its own passes a plain `shape`.
- **Material buttons** (Filled, Elevated, Outlined) are dressed through the theme, with no call-site change. Material
  clips a button with a layer builder to its shape, so a dressed button's Material becomes a clear box, grown by
  `buttonRoom`, and the skin draws the pill inside it (`SkinButtonChrome`). The room comes from the theme's visual density, so it
  holds whatever `minimumSize` a call site asks for. A call site that sets its own `shape` keeps its Material, and the
  skin then paints inside that clip (`clipped`): only Sign in with Apple does, to keep Apple's look. A filled button in a colour of its own takes its
  style from `filledIn(context, fill:, ink:)`, since a `backgroundColor` at the call site would fill the whole box.

- **The app's own components** wrap themselves in `SkinChrome(part: ..., child: ...)`, which sits outside the
  component's clip, so paint overhangs with no change to layout: both `DialCard`s, `TrainCard` (cards answer a tap, not a drag, and not a press a dressed control inside them answered), Today's tally tiles, `CardRow`,
  `PillToggle`, Train chips, `CircleButton`, `TrainRoundButton`, `TrainButton`, the place bar and its buttons, the Log
  button and each wedge of its fan (`fanTile`: `rect` is that wedge's bounds, `shape` its outline, `index` of `count` and `label` say which), the Trends
  strip (`strip`) and the opened sheet with its tiles and cards, a session's phase strip (`sessionStrip`), Train's rows (`row`), a theme's tile in the picker (`themeTile`, dressed in the skin now on), `TrainSheet`. A new component joins by wrapping itself the same way.
- **One effect layer.** `SkinHost` sits in `MaterialApp.builder`. It owns the only ticker, made on first use: it runs
  while a particle is alive, an overlay plays or an animated layer is on screen, and stops otherwise. Particles are
  pooled (`SkinHost.capacity`); a full pool recycles its oldest.
- **The backdrop is under every page.** A skin with one has its page transitions wrapped (`SkinPageTransitions`): each
  route gets an opaque ground, the backdrop, then the page with its `Scaffold` and app bar made clear. It moves only
  for the route on top. A page that paints its own opaque ground hides it.

## Rules

- **Paper is untouched.** With `Skin.none` every wrapper returns its child. `test/skin_engine_test.dart` holds Paper to
  no scheduled frame, and Paper's Today renders byte for byte as before.
- **A press is a tap.** `onPress` runs once a touch has stayed put for a moment or lifted where it landed; a touch that turns into a scroll says nothing, and a press already begun is taken back (its particles fade). Cards and rows answer only the lift. What a press threw goes when a page comes over the control.
- **Nothing moves that should not.** A hidden place is inert (`TickerMode`), so its backdrop stops. Under reduce
  motion (`MediaQuery.disableAnimationsOf`) resting decoration stays and is painted with `still`; particles, press
  motion, overlays and animated layers do not run. In the background nothing ticks. The same test holds these.
- **Resting decoration is static paint.** It repaints on a press, never on a clock, unless the part is in `animates`.
  After a press it returns over `pressSpan`, then the control owns no running animation.
- **Cheap paint.** An animated layer is repainted at most thirty times a second inside its own repaint boundary.
  Prefer a few shapes to blurs; cache a path that does not change.
- **Habit colours are not the skin's.** `data1` to `data5` keep their hue, and no skin paints over a bead.
- **The choice is per device** (shared_preferences key `theme`); nothing about it is stored on the server.
- **Faces.** `SkinType` families reach every style of the type scale and every style written with `DialFonts.text`,
  `.display` or `.mono`, as well as the theme's own: `SkinHost` puts the theme's faces in use (`DialFonts.use`) and
  rebuilds what is on screen when they change, and `appTheme` builds each theme's styles in its own faces. A style
  must be read as a widget builds, never kept in a `static final` or a constant, or it will not follow. Sign in with
  Apple keeps the design system's face. `upperCaseLabels` reaches the labels that go through
  `skinLabel(context, text)`: section labels, `TrainButton`, Train chips and the place names. A Material button's
  label is its call site's `Text`; it follows only where the call site uses `skinLabel`.

## Looking at a theme

```bash
flutter test test/skin_render_test.dart --dart-define=RENDER_DIR=<dir> --dart-define=SKIN=<id>
```

writes `<dir>/<id>/`: Today, Training, Food, Coach, a Food tab, an open sheet, Settings › Appearance and one of every
dressed control, in each brightness the theme offers (the last two also at twice the text size), and three frame
sequences: `frames-press-*` (two buttons pressed, 60 a second), `frames-switch-*` (the theme picked from Paper, 60 a
second) and `frames-rest-*` (Today, 30 a second). To watch one:

```bash
ffmpeg -framerate 60 -i <dir>/<id>/frames-press-dark/%03d.png -pix_fmt yuv420p press.mp4
```

Then run it for real on a simulator against the emulators (`tools/run-emulated.sh`), pick the theme and press things.
