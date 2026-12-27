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
| `animates(part)` | | Parts whose `paintOver` moves at rest; `SkinSurface.time` runs for them. Such a part's paint is on layers of its own, so its frames record nothing else. |
| `ambientFps(part)` | | The most such a part repaints in a second (20), and any part through a long press (1.5 s or more) after its first 400 ms. `ambientFps(part) => part == SkinPart.placeBar ? 8 : 15;` |
| `appearSpan(part)` | | A part plays in once when it first appears: `SkinSurface.sinceShown` runs 0 to this, then is infinity (always, under reduce motion). It repaints only for that long. |
| `placeBarRoom` | | A band the place bar adds inside itself above its buttons (`top` only; the rail ignores it), for the skin to paint in. |
| `buttonRoom` | | Room a skinned Material button leaves round its pill for paint to overhang. |
| `onPress` | `SkinPress`, `SkinFx` | Throw particles when a skinned control is pressed. |
| `haptic(part)` | | The tap that goes with a press. |
| `physics`, `paintParticle` | `Canvas`, `SkinParticle`, palette | Gravity and wind; how each particle kind looks. |
| `backdrop`, `veil` | a `SkinLayer` | Behind the shell's places and card pages; over the whole app. |
| `SkinLayer.fps` | | The most an animated layer repaints in a second (20). Ask for what its fastest small thing needs. `int get fps => 12;` |
| `SkinLayer.paintStatic`, `hasStatic` | `Canvas`, `Size`, `SkinLayerState` (time 0) | The part of an animated layer that never moves, under `paint`; the engine draws it once into an image. Override both. `bool get hasStatic => true;` |
| `SkinLayer.bakeScale` | | The image's pixels to the screen's (1). `double get bakeScale => 0.5;` for anything soft. |
| `SkinLayer.bakeAreas(size)` | | Where the still paint lies when it is not the whole window; only those rectangles are kept. `[Rect.fromLTRB(0, size.height - 104, size.width, size.height)]` |
| `SkinLayer.nextActiveIn(time)` | | For an animated layer that rests between bursts: how long until it next moves (zero while moving). The clock stops and nothing repaints until then. |
| `pageTransitions`, `placeSwitch`, `placeReveal` | | Pushed routes that take the theme's transition (`DialPageRoute`); one place of the shell giving way to another; the same with a picture of the place being left (`ui.Image`, disposed by the engine), to reveal one over the other. |
| `type` | a `SkinType` | Font families and capitals for labels; `heaviest` is the heaviest cut the named faces have (700 by default: Red Hat Text and Mono stop there), and heavier styles are set in it; `scale` sets a face wider than Red Hat's smaller (`SkinHost` multiplies the text scaler by it), so a line holds what it held. |
| `corner(radius)` | | The radius a shape of `radius` takes; the app's by default, 0 to square everything. Components take theirs through `skin_shape.dart`: `skinRadius(context, r)`, `skinCorner`, `skinSquare`, and on a `Skin`, `radius`, `top`, `pill`, `circle`, `rounded` and `disc` (`BoxShape`). Under a skin that keeps the app's corners each returns the very shape the app had. `SkinChrome` passes its `radius` through it. |
| `heading(context, text, style)` | | A section's heading in the skin's idiom (null keeps the app's). The three section labels ask it; the caller keeps the header semantics. |
| `progress(context, value)` | | A progress bar in the skin's idiom (null keeps the app's). A bar joins by wrapping itself in `SkinProgress(value:, child: <the app's bar>)`. |
| `dress(theme, palette)` | `ThemeData` | The last word on the theme `appTheme` built: Material shapes it does not set, roles no palette colour fits (text selection), the skin's own `ThemeExtension`s. |
| `undoBar(palette)` | | The undo bar's fill, ink and shape (`SkinBar`). Particles and overlays are clipped off the bar. |
| `keepsInk(part)` | | A dressed part has no Material ink of its own (highlight, splash): the press is the skin's. Return true to keep it. |
| `onOccasion`, `overlay`, `overlayAt` | `SkinOccasion`, `SkinFx` | App launch, this theme picked, an entry saved: particles, and a full-window `SkinOverlay`. `fx.where` (and `overlayAt`'s `SkinOccasionContext`) says where it happened, in global coordinates: `source` (the theme's tile; the control or sheet that saved) and `at` (the tap, when known); `origin` is whichever there is. `dial`, `logButton` and `placeBar` (together, `anchors`) are where those are showing. |
| `paintDial` | `Canvas`, the rim's circle, palette, `time`, `still` | Over the Day Dial's face, under its beads, in the dial's units. |
| `paintBead`, `paintHourArc` | centre, angle, radius, `HabitMark`, `DialColors`; start, sweep, track radius, half width, shares | Draw an entry's bead or a crowded hour's arc; return false to leave the app's. Above `paintDial`. Keep the habit's hue (`colors.habit(mark)`). |
| `animatesDial` | | `paintDial` repaints on the ambient clock (`time`) while the dial is on screen and motion is allowed. |
| `animatesBeads` | | The same for `paintBead` and `paintHourArc`, false by default: they share a layer with the app's own beads and their glows, so say true only if those two read `time`. `bool get animatesBeads => true;` |
| `paintFigure` | `Canvas`, `Size`, `List<FigureMark>` | Draws one frame of an exercise figure from its marks (limbs, the working ones `hot`, what it holds, its traced path); return false to keep the app's ink figure. Thirty frames a second in the session player and on Training. |
| `dialFps` | | The most the dial's skin paint repaints in a second (20). |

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

- **Shapes.** A component draws its corners with `skinRadius(context, r)` (or a `Skin.of(context)` shape), never
  `BorderRadius.circular` or a `StadiumBorder`, so a skin with square corners squares it. Under Paper nothing changes.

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
  while a particle is alive or an overlay plays, and stops otherwise. Particles are pooled (`SkinHost.capacity`); a full
  pool recycles its oldest. The effect layer repaints at most 60 times a second whatever the display's rate.
- **The ambient clock is a timer, not a ticker.** A ticker draws a frame at every refresh of the display (120 a second
  on a ProMotion iPhone) whether or not anything paints. What moves at rest is stepped by a timer at the fastest rate
  anything on screen asks for (`SkinLayer.fps`, `ambientFps`, `dialFps`), and each thing repaints at its own.
- **The backdrop is under every page, once.** A skin with one has its page transitions wrapped
  (`SkinPageTransitions`): each route gets an opaque ground, the backdrop, then the page with its `Scaffold` and app bar
  made clear. It moves only for the route on top. A page that paints its own opaque ground hides it. Under a skin with
  a `placeReveal` the shell's places stand on a ground and backdrop of their own, the size of the places (above the
  bar), so the picture the reveal is given is whole; the route's backdrop, all of it then hidden, is not mounted.
- **Still paint is an image.** A layer that is not animated, and an animated layer's `paintStatic`, is drawn once for
  each size into an image the host keeps (`SkinBake`), and that image is what each frame shows. Under reduce motion an
  animated layer's `paint` is drawn at time 0 over its baked `paintStatic`.

## Rules

- **Paper is untouched.** With `Skin.none` every wrapper returns its child. `test/skin_engine_test.dart` holds Paper to
  no scheduled frame, and Paper's Today renders byte for byte as before.
- **A press is a tap.** `onPress` runs once a touch has stayed put for a moment or lifted where it landed; a touch that turns into a scroll says nothing, and a press already begun is taken back (its particles fade). Cards and rows answer only the lift. What a press threw goes when a page comes over the control.
- **Nothing moves that should not.** A hidden place is inert (`TickerMode`), so its backdrop stops. Under reduce
  motion (`MediaQuery.disableAnimationsOf`) resting decoration stays and is painted with `still`; particles, press
  motion, overlays and animated layers do not run. In the background nothing ticks. The same test holds these.
- **Ambient motion is for someone using the app.** It runs at its own rate for 10 s after the last touch, press, place
  change or page arriving, at 8 frames a second until 30 s, then stops; time is held while stopped, so it picks up
  where it left off. Behind a sheet, a menu, a dialog or the open Log fan (a route that is not the current one) the
  backdrop, animated chrome and the dial hold still. Never assume a layer's `time` keeps pace with the wall clock.
- **The device's budget** (`SkinHost.budget`, from `lib/providers/power_provider.dart`). In Low Power Mode or on a warm
  device (thermal state fair): ambient motion at 10 frames a second at most, resting 3 s after the last touch, and
  every other particle dropped. On a hot one (serious or critical): nothing ambient moves and no particle or overlay
  plays (`SkinFx.still` is true); presses still play.
- **A layer is painted at more than one size.** Two routes in a push, a body the keyboard resizes and a split view all
  show one layer at different sizes in the same frame. Anything a layer prepares (a picture, an image, a path) is keyed
  by size with room for at least three, and is never rebuilt inside `paint` because the size differs from last time:
  a cache of one re-bakes on every paint. Prefer `paintStatic`, which the engine keeps by size. The two-sizes column of
  `test/skin_perf_test.dart` is the check.
- **Resting decoration is static paint.** It repaints on a press, never on a clock, unless the part is in `animates`.
  After a press it returns over `pressSpan`, then the control owns no running animation.
- **Cheap paint.** An animated layer is repainted at most `fps` times a second (20 unless it says otherwise) inside
  its own repaint boundary, and every frame of it is drawn in full by the GPU: put what does not move in `paintStatic`.
  Prefer a few shapes to blurs; cache a path that does not change. A press repaints at up to 60 a second; one of
  1.5 s or more does so for its first 400 ms and at `ambientFps(part)` after that, so a long `pressSpan` is a slow
  settle, not a fast one.
- **Budgets a test holds.** `test/skin_budget_test.dart` holds every theme on Today to its frame rates at rest, to no
  frame beyond Paper's once idle, behind a sheet and on a hot device, and to one mounted backdrop.
- **Habit colours are not the skin's.** `data1` to `data5` keep their hue, and no skin paints over a bead.
- **The choice is per device** (shared_preferences key `theme`); nothing about it is stored on the server.
- **Faces.** `SkinType` families reach every style of the type scale and every style written with `DialFonts.text`,
  `.display` or `.mono`, as well as the theme's own: `SkinHost` puts the theme's faces in use (`DialFonts.use`) and
  rebuilds what is on screen when they change, and `appTheme` builds each theme's styles in its own faces. A style
  must be read as a widget builds, never kept in a `static final` or a constant, or it will not follow. Sign in with
  Apple keeps the design system's face. `upperCaseLabels` reaches the labels that go through
  `skinLabel(context, text)`: section labels, `TrainButton`, Train chips and the place names. A Material button's
  label is its call site's `Text`; it follows only where the call site uses `skinLabel`.

## Adopting the frame budget (themes written before it)

- `animatesDial` no longer repaints beads: a theme whose `paintBead` or `paintHourArc` reads `time` adds
  `bool get animatesBeads => true;`.
- A layer that baked its own images or pictures per size drops them for `paintStatic` (and `bakeScale`, `bakeAreas`).
- Every animated layer and part says its rate (`fps`, `ambientFps`, `dialFps`) if 20 is not right for it.
- A layer that is still for stretches says so with `nextActiveIn`.

## Looking at a theme

```bash
flutter test test/skin_render_test.dart --dart-define=RENDER_DIR=<dir> --dart-define=SKIN=<id>
```

writes `<dir>/<id>/`: Today, Training, Food, Coach, a Food tab, an open sheet, Settings › Appearance and one of every
dressed control, in each brightness the theme offers (the last two also at twice the text size), and three frame
sequences: `frames-press-*` (two buttons pressed, 60 a second), `frames-switch-*` (the theme picked from Paper, 60 a
second) and `frames-rest-*` (Today, 30 a second; the theme's own layers change at their own rates). To watch one:

```bash
ffmpeg -framerate 60 -i <dir>/<id>/frames-press-dark/%03d.png -pix_fmt yuv420p press.mp4
```

Then run it for real on a simulator against the emulators (`tools/run-emulated.sh`), pick the theme and press things.
