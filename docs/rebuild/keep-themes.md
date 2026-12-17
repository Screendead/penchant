# Keep: the Terminal and Neon themes

An inventory of the two themes as the code draws them today, detailed enough to rebuild them in SwiftUI or Metal.
Every fact cites `path:line`. Where a doc and the code disagree, the code wins and the note says so. "Inferred"
marks a reading of the code that nothing states outright. All paths are repo-relative.

## 1. How a theme reaches the screen

- A theme is a `PenchantTheme`: an id, a name, a blurb, a palette for each brightness it offers, Train's palette and
  a `Skin` (`lib/design/themes.dart:20-59`). The picker lists them in `PenchantTheme.all`
  (`lib/design/themes.dart:79-90`).
- The choice is per device. It is stored in shared_preferences under the key `theme`
  (`lib/providers/appearance_provider.dart:88-89`). Light, dark or system is a separate key, `appearance`
  (`lib/providers/appearance_provider.dart:14`). Nothing about the theme is stored on the server
  (`lib/design/skins/README.md`, Rules).
- An unknown id falls back to Paper (`lib/design/themes.dart:93-94`). Ids must never be renamed
  (`lib/design/themes.dart:33`). The ids are `terminal` (`lib/design/skins/themes/terminal.dart:9`) and `neon`
  (`lib/design/skins/themes/neon.dart:9`).
- Both themes are dark only. They give `dark:` and no `light:`. `resolve` then always returns dark, whatever the
  system asks for (`lib/design/themes.dart:51-57`), and Settings › Appearance hides the light/dark choice
  (`lib/design/skins/README.md`).
- `appTheme(brightness, theme)` builds the `ThemeData` from the palette and the skin (`lib/design/app_theme.dart:97-124`).
  `main.dart` passes it as both `theme` and `darkTheme` (`lib/main.dart:334-335`). The skin's own `dress` hook has
  the last word on the `ThemeData` (`lib/design/skins/skin.dart`, `dress`).
- Widgets reach the skin with `Skin.of(context)`, read from the `SkinTheme` extension
  (`lib/design/skins/skin.dart:393-394`, `:605-621`). `skinSquare(context)` is true under a skin that squares
  every corner, which in practice means Terminal. Screens branch on it for Terminal-only layouts (section 4.10).
- One `SkinHost` in `MaterialApp.builder` owns the effects: particles, overlays and the ambient clock
  (`lib/design/skins/README.md`, "How it reaches the screen").

### Palette to Material roles (shared by every theme)

`dialColorScheme` maps the dozen palette colours onto `ColorScheme` (`lib/design/app_theme.dart:16-46`):
primary = `accent`, onPrimary = `onAccent`, surface = `bg`, onSurface = `text`, onSurfaceVariant = `muted`,
secondary and tertiary = `muted`, surfaceContainerLow/Lowest/Container = `surface`, surfaceContainerHigh/Highest =
`surface2`, error = `danger`, errorContainer = `dangerContainer`, outline = `outline`, outlineVariant = `line`. The
habit colours, spokes, clear-day wash, scrim and wedge ink live in `DialColors`, a `ThemeExtension`
(`lib/design/dial_theme.dart:7-67`).

## 2. What these themes are not

- **No shaders.** No `.frag` files exist and no code uses `FragmentProgram` (searched `lib/`, `pubspec.yaml`). All
  effects are Canvas paint: rects, paths, gradients, `MaskFilter.blur` baked once into images, and blend modes
  (`plus`, `difference`, `modulate`).
- **No CRT curvature.** Terminal's "curved tube" is only a radial vignette and a sheen (`lib/design/skin_art/terminal/crt_veil.dart:116-146`).
  Nothing is warped.
- **Flicker is small.** Terminal's only screen-wide flicker is a dip: black at alpha 0.045 for 0.14 s
  (`lib/design/skin_art/terminal/crt_veil.dart:66-69`). Neon's flicker is per control (tube power steps), never
  screen-wide.
- **No noise texture.** Randomness is integer hashes: `termHash` (`lib/design/skin_art/terminal/crt_veil.dart:8-14`)
  and `neonHash` (`lib/design/skin_art/neon/neon_tube.dart`, end of file). Every frame is a pure function of time
  and a seed, so any frame can be drawn alone.

## 3. Shared rules the skins obey (engine)

These come from the engine. A rebuild must keep them, or the themes will drain battery or ignore accessibility.

| Rule | Value | Source |
| --- | --- | --- |
| Ambient motion after the last touch, press, place change or page arriving | own rate for 10 s, then 8 fps until 30 s, then stop (time is held, resumes where it left off) | `lib/design/skins/README.md`, Rules |
| Behind a sheet, menu, dialog or the open Log fan | backdrop, animated chrome and dial hold still | same |
| Low Power Mode or thermal "fair" | ambient at most 10 fps, rest after 3 s, every other particle dropped | same; `lib/design/skins/skin_host.dart:160`, `:618-619` |
| Thermal "serious"/"critical" | nothing ambient moves, no particles, no overlays; presses still play | same; `lib/design/skins/skin_host.dart:161` |
| Effect layer cap | 60 repaints a second, whatever the display rate | README |
| Ambient clock | a timer at the fastest rate on screen, not a vsync ticker | README |
| Still paint | baked once per size into an image; at least 3 sizes cached | README |
| Habit colours | `data1..5` keep their hue in every theme; no skin paints over a bead | README; `lib/design/themes.dart:13-19` |

**Reduce motion.** It comes from the system or an in-app override. A binding mixin makes it reach every
`AnimationController` (`lib/design/motion_binding.dart:8-13`). Under it, resting decoration stays and is painted
`still`. Particles, press motion, overlays and animated layers do not run (`lib/design/skins/skin_host.dart:292-298`,
`:617`, `:742`). An animated layer is drawn once at time 0 over its baked still paint (README). The skin's place
transition is skipped, and the app's 150 ms fade plays instead (`lib/homepage.dart:115-119`, `:228-230`;
`lib/design/tokens.dart:527`).

### Type scale both themes start from

Defined in `lib/design/tokens.dart:366-476`. Sizes and line heights are in points.

| Style | Face | Weight | Size / line | Tracking |
| --- | --- | --- | --- | --- |
| displayXL | Display | 900 | 34 / 40 | -0.5 |
| displayL | Display | 900 | 26 / 32 | -0.3 |
| displayM | Display | 700 | 17 / 22 | 0 |
| dialNumeral | Display | 700 | 12 / 12 | 0.6 |
| bodyL | Text | 500 | 16 / 22 | 0 |
| body | Text | 400 | 15 / 21 | 0 |
| bodyS | Text | 400 | 13 / 18 | 0 |
| label | Text | 600 | 15 / 20 | 0 |
| monoXL | Mono | 500 | 40 / 44 | 0 |
| monoL | Mono | 500 | 22 / 26 | 0 |
| monoM | Mono | 500 | 15 / 20 | 0 |
| monoS | Mono | 500 | 10 / 12 | 0 |
| dialTime | Mono | 500 | 11 / 11 | 0 |

The bundled faces are Red Hat Display, Text and Mono, all variable TTFs under the OFL (`pubspec.yaml:125-134`,
`assets/fonts/`, `lib/design/font_licence.dart:7-17`). Motion tokens are in `DialMotion`
(`lib/design/tokens.dart:509-536`). For example, placeSwitch is 240 ms, fadeThrough 320 ms and reducedFade 150 ms.

## 4. Terminal

"Green phosphor on black" (`lib/design/skins/themes/terminal.dart:11`). It is a CRT. Controls are bracketed
commands that invert and tear when pressed and throw characters. Cards are panes, the bar is a tmux status line,
the dial is a radar scope, glyph rain falls behind everything, and the glass has scanlines and a rolling refresh
band (`lib/design/skin_art/terminal/terminal_skin.dart:22-25`).

### 4.1 Colour tokens (dark only)

`terminalDark` (`lib/design/skin_art/terminal/terminal_palette.dart:10-56`):

| Token | Hex (ARGB) | Note |
| --- | --- | --- |
| bg | `#FF020704` | the tube |
| surface | `#FF051009` | |
| surface2 | `#FF0A1C11` | |
| text | `#FF3CFF70` | phosphor |
| muted | `#FF9AA39D` | ANSI bright black |
| line | `#2633FF66` | |
| outline | `#9933FF66` | |
| accent | `#FF33FF66` | |
| onAccent | `#FF020704` | |
| danger | `#FFFF5F57` | ANSI red |
| dangerContainer | `#FF2B0C0A` | |
| data 1-5 | `#FFB347 #FF7A59 #E95963 #A973E9 #4D96FF` | Paper dark's habit hues |
| dataInk 1-5 | `#FFB347 #FF7A59 #F0737C #B48AF0 #5CA0FF` | data5 ink differs from Paper/Neon (`#4D96FF`) |
| dataRim 1-5 | data hues at alpha 0 | |
| dataGlow 1-5 | data hues at alpha `0x66` | |
| spoke | `#9933FF66` | |
| clear / clearInk | `#FF072414` / `#FFA6FFC0` | |
| scrim | `#C7010402` | |
| wedgeInk | `#FF120F0C` | |

**ANSI sixteen** (`TermAnsi`, a `ThemeExtension` that only Terminal carries;
`lib/design/skin_art/terminal/terminal_palette.dart:96-176`):

| SGR | Normal | Bright |
| --- | --- | --- |
| black | `#1A1F1B` | `#9AA39D` |
| red | `#FF5F57` | `#FF8A80` |
| green | `#33FF66` | `#7DFF9C` |
| yellow | `#E5C843` | `#FFF07A` |
| blue | `#5C9CFF` | `#8AB8FF` |
| magenta | `#D670D6` | `#FF8AFF` |
| cyan | `#3FD8D8` | `#8AF5F5` |
| white | `#C8CCC9` | `#F2F5F3` |

Each has a named meaning: prompt = green, error = red, warning = yellow, link = cyan, selection = blue,
secondary = bright black, highlight = magenta, bold = bright green (`:161-169`).

**Tube inks** (`TermInk`, `:182-210`): tube `#020704`, pane `#041009`, hot `#D9FFE4`, bright `#7DFF9C`, phosphor
`#33FF66`, dim `#1C9E44`, faint `#0E5226`, glitch red `#FF3B5C`, glitch blue `#2E8CFF`, danger `#FF6A5E`.

**Train hues** (`terminalTrain`, `:61-88`). Each is fill / ink / wash. On every fill the ink is `#020704`.

| Hue | Fill | Ink | Wash |
| --- | --- | --- | --- |
| dusk | `#5C9CFF` | `#8AB8FF` | `#0B1A2E` |
| tide | `#3FD8D8` | `#3FD8D8` | `#082424` |
| leaf | `#33FF66` | `#3CFF70` | `#082612` |
| sun | `#E5C843` | `#E5C843` | `#26200A` |
| flare | `#D670D6` | `#FF8AFF` | `#26102A` |

**Material overrides** (`dress`, `lib/design/skin_art/terminal/terminal_skin.dart:139-202`):

- No ink splash.
- highlight = selection blue at α 0.35, hover at α 0.18, focus at α 0.35.
- Text selection is blue at α 0.45, with blue handles.
- Every Material shape is square.
- Dialogs, menus and popups are boxes with a 1 pt `outline` border.
- The tooltip is `surface2` with an `outline` border.
- The sheet drag handle is 32×2.

### 4.2 Type

- **One monospace face everywhere** (text, display and mono), with labels in upper case
  (`lib/design/skin_art/terminal/terminal_skin.dart:106-112`).
- **The face** is a licensed private face, "Comic Code Ligatures", when a build carries it in `assets/private_fonts/`
  (git-ignored). Otherwise it is Red Hat Mono (`lib/design/private_fonts.dart:9-46`; `assets/private_fonts/README.md`).
- **Scale.** The private face is set at 600/620, so a line holds the same characters in either face
  (`lib/design/skin_art/terminal/terminal_palette.dart:219-221`).
- **Weight ceiling.** The skin keeps `SkinType`'s default heaviest weight of 700 (`lib/design/skins/skin.dart:350`).
  So displayXL and displayL (900) are set at 700 (inferred from `DialFonts.weight`, `lib/design/tokens.dart:300-301`).
- **Glow** (`TermType.glow`, `lib/design/skin_art/terminal/terminal_palette.dart:223-254`). Tabular figures, three
  shadows:
  - red `#FF3B5C` at α 0.22·bloom, offset (-0.6, 0);
  - blue `#2E8CFF` at α 0.22·bloom, offset (+0.6, 0);
  - the text colour at α 0.55·bloom, blur `0.45 × size`.
- **Command style** (`TermType.command`, `:257-268`): weight 600, tracking `0.14 × size`, line height 1.
- **Section headings** print as `== TITLE ==`. The rules are in ANSI blue at weight 500; the title is upper-case bright
  white at 700. The closing rule is dropped above 1.3× text size (`lib/design/skin_art/terminal/term_idioms.dart:12-47`).
- **Literal text.** Bars and idioms are ASCII set with `termLiteral` font features, so ligatures cannot join `==` or
  `->` (`lib/design/skin_art/terminal/term_box.dart:15-17`).

### 4.3 Shapes and chrome

- **Corners.** Every corner is 0 (`corner(radius) => 0`, `lib/design/skin_art/terminal/terminal_skin.dart:116`).
  Rects are pixel-snapped outward (`termSnap`, `lib/design/skin_art/terminal/term_text.dart:79-84`).
- **Dressed parts.** Filled, outlined, Train filled and outline buttons, card, tile, circle button, place bar and
  buttons, Log button, sheet, pill, chip, text and icon buttons, strip, row, fan tile, theme tile, and the dial
  (`:38-59`).
- **Buttons are bracketed commands** (`_brackets`, `:578-625`). Each bracket stands 3 pt outside the box.
  - Serifs are `min(10, w/6)` long; strokes are 2 pt on filled and 1.5 pt on outlined.
  - A glow copy at α 0.16 is grown 1.5 pt, except when disabled. Disabled colour is `faint`.
  - A filled button is a solid `accent` (or its own fill) block (`:253-263`). An outlined one is `bg` at α 0.85,
    so the rain does not cross the label.
  - `buttonRoom` is 3 pt each side (`:69`).
- **Cursor.** The primary button's cursor blinks: on for the first half of each second (`termCursorOn`,
  `lib/design/skin_art/terminal/chrome.dart:11`), so the part repaints at 4 fps (`terminal_skin.dart:80`). The block
  is `h = min(16, 0.4 × height)` tall and `0.6 h` wide, 10 pt in from the right, in `onAccent` (`:297-309`).
- **Panes** (cards, tiles) (`paintTermPane`, `lib/design/skin_art/terminal/chrome.dart:336-432`):
  - border: 1 pt phosphor at α 0.42 (+0.3 when focused), with an outer 3 pt stroke at α 0.05 (+0.05);
  - corners: 7 pt legs at 2 pt in full phosphor;
  - cards carry a hex coordinate caption `0xNN` in 9.5 pt `dim` (`terminal_skin.dart:314-322`);
  - title captions are 11 pt command style in `hot`.
  - On first appearance a pane traces its frame in 240 ms (ease-out), with a 6×10 hot head (`:84-87`, `:404-430`).
- **Sheet and strip** (`paintTermSheet`, `chrome.dart:641`): a double top rule and single side rules.
- **Place bar** (`:936-949`, `:447-500`):
  - a 1 pt top rule at α 0.55 and a 3 pt band at α 0.07;
  - each place is a tmux window, `0:today*`, set at `11.5 × textScale` (textScale clamped 1-1.3);
  - the current window is weight 700 in tube black on a phosphor block; the others are phosphor at bloom 0.6;
  - a 24·scale band at phosphor α 0.13 runs across;
  - labels shorten to `1:train`, then `1`, until they fit.
- **Log button** (`paintTermLogBlock`, `chrome.dart:519-554`):
  - a square phosphor block with glow squares at +6 (α 0.07) and +3 (α 0.12);
  - 1 pt tube-black scanlines every 3 pt at α 0.18 across it;
  - a plus cut out of it (arm `0.24 × side`, 4 pt thick);
  - 2 pt `bright` brackets 4 pt out, serif `0.2 × side`.
- **Icon and circle buttons** are `[ ]` brackets of 1.5 pt with 5 pt serifs (`terminal_skin.dart:503-524`).
- **Text buttons** have a 1×2 pt dotted underline at phosphor α 0.55, 7 pt above the bottom (`:355-367`).
- **Selected pill or place** is inverted with a phosphor `difference` blend (`:572-576`).
- **Undo bar** is a square `accent` block with `onAccent` text (`:95-99`).
- **Log fan wedges** have a 1.2 pt phosphor outline at α 0.75 over the habit's fill (`:533-556`).
- **Progress** renders as `[#####-----]` characters. An indeterminate bar sweeps a short run of `#`, held still under
  reduce motion (`lib/design/skin_art/terminal/term_box.dart:140-160`).

### 4.4 Backdrop: glyph rain (`_Rain`, `terminal_skin.dart:1044-1069`; `glyph_rain.dart`)

- **Ground, baked at half scale** (`glyph_rain.dart:89-106`). A fill in `tube`, then a radial gradient centred at
  (0.5 w, 0.38 h) with radius `0.7 × longest side`: phosphor α 0.075 at 0, α 0.02 at 0.5, α 0 at 1.
- **Columns** (`:62-82`). There are `round(width / 30)` of them, clamped 3-64. Positions are evenly spread with
  ±30% jitter, snapped to whole points. Each column has a random depth `d` in 0-1:
  - cell height `9 + 6d` pt, row pitch `1.5 × cell`;
  - trail of 5-14 glyphs;
  - speed `2.5 + 6d × (0.6..1.2)` rows/s.
- **Drops** (`:141-167`):
  - Heads step a whole cell at a time. A column's cycle is `rows + trail + 12 + 0..30` rows, so it rests off screen
    between drops.
  - The head is drawn in `bright` at α `peak × 2.2`, where `peak = (0.12 + 0.2d) × opacity`.
  - The tail is phosphor at α `peak × (1 - k/(trail+1))^1.4`.
  - Glyphs are 62% katakana and 38% hex. Each cell rewrites its glyph 1.5-4.5 times a second.
- **Glyphs come from a character ROM** (`lib/design/skin_art/terminal/glyph_rom.dart`), not a font: 5×7 dot glyphs
  for 0-9, A-F and 22 katakana.
  - The atlas uses 6 px dots (5×5 px rounded squares, radius 1.5) with a 7 px pad.
  - A white α 0.55 halo blurred at σ 3.2 sits under each dot.
  - It is drawn once, then all glyphs go out in one `drawRawAtlas` tinted with `modulate` (`:64-117`).
- **Rate.** 15 fps; the rain, glass and scope share one rate (`terminal_skin.dart:1041`).
- **Reduce motion.** The rain is drawn at time 0, at opacity 0.7 (`:1067-1068`).

### 4.5 Veil: the glass (`_Glass`, `terminal_skin.dart:1073-1103`; `crt_veil.dart`)

- **Scanlines, static** (`crt_veil.dart:21-38`). The pitch is 3 pt. Within each pitch, 0-58% is clear, 62-100% is
  black at α 0.17, with a ramp between. The gradient repeats.
- **Vignette, static** (`:119-136`). A radial gradient from the centre, radius `diagonal / 2`:
  - clear at 0 and 0.55;
  - `#2E000000` at 0.8;
  - `#99000000` at 1.
- **Sheen, static** (`:137-145`). Linear from top-left to (0.6 w, 0.35 h), white α `0x0D` fading to 0.
- **Refresh band, moving** (`:21-27`, `:41-52`, `:79-86`, `:150-170`).
  - One starts every 7 s and takes 2.4 s to fall. Its leading edge runs from -0.15 to 1.15 of the height. It is
    0.18 h tall.
  - Gradient stops: phosphor α 0 at 0, phosphor α 0.025 at 0.7, hot α 0.06 at 0.93, `#14000000` at 0.96, clear at 1.
  - A 0.8 pt hot line at α 0.06 sits at 93% of the band.
- **Dip, moving** (`:66-96`). Time is cut into beats of 1/2.3 s. A beat dips when `termHash(beat, 11) > 0.93`. A dip
  is black at α 0.045 for the first 0.14 s of the beat. About 7% of beats dip, roughly 10 a minute (inferred from
  the threshold).
- **Idle between moves.** The layer reports `nextActiveIn`, so the clock sleeps between band and dip
  (`terminal_skin.dart:1091-1095`).
- **Reduce motion.** Static glass only (`:1097-1102`).

### 4.6 Day Dial in Terminal

The app draws the base dial in every theme.

- **Geometry** (`lib/data/dial_layout.dart:6-26`). The dial is 320 units square. The disc radius is 124, the hub 44.
  Bead tracks are at 100, 116, 84 and 68. Beads are 5-14 units.
- **Base paint.** Face, spokes in `spoke`, numerals in `dialNumeral` (`lib/widgets/day_dial.dart:1091-1107`); the
  hand in `primary` and `onSurface` (`:1110-1119`); the meal and session rim in `onSurface` (`:1121-1129`); beads
  in the habit colours.
- **Skin overlay.** The skin paints over the face and under the beads, in dial units (`:1684-1707`). Terminal draws a
  **radar scope** there (`terminal_skin.dart:951-1036`):
  - range rings at 0.36 r and 0.68 r, as 1.2 pt squares every 5 pt at phosphor α 0.22;
  - a dotted crosshair in the same dots;
  - a sweep wedge trailing 0.42π anticlockwise behind the beam: sweep gradient α 0 → 0.05 (at 0.6) → 0.3;
  - a beam glow, 5 pt at phosphor α 0.18, under a 1.4 pt `hot` line at α 0.9.
- **Beam timing.** The beam turns once a minute from the top (`_sweepPeriod = 60`, `:908-914`). It repaints at 15 fps
  (`:862`).
- **Beam hits.** When the beam crosses a bead, a square ring in the habit's colour opens round it. The side is
  `2r + 4 + 16u`, the stroke 1.2 pt, the alpha `0.8 × (1-u)`, over 1.4 s. The bead itself stays the app's
  (`:873-905`).
- **Reduce motion.** The beam holds at -30° from +x, a two o'clock position (`:912-913`), and there are no rings.
- **Elsewhere on Today.** Under `skinSquare`, habit pips are squares (`lib/widgets/bead_painter.dart:252`). The Log
  fan draws straight edges (`lib/widgets/log_fan.dart:458`, `:644`, `:780`).

### 4.7 Charts in Terminal

- Charts go through `chartLook(context)` (`lib/widgets/chart_look.dart:9-37`). It gives straight runs instead of
  curves, square caps, square points (`FlDotSquarePainter`, size `2 × radius`) and grid lines dashed `[1, 3]`.
- Colours stay the palette's. The trend line is the habit ink at 3 pt with an area wash. Axes are `monoS` in
  `muted`; grid in `line` (`lib/trends/trends_chart.dart:391-394`, `:480`, `:630-643`).

### 4.8 Motion and timing

| Event | What plays | Timing | Source |
| --- | --- | --- | --- |
| Press, controls | inverted (difference) for the first 45 ms, then a tear | press span 300 ms (`terminal_skin.dart:72`) | `chrome.dart:16`; `press.dart:28-47` |
| Tear | full for frames 3-6 at 60 fps; 0.45 on odd frames 7-10; 0.3 on 12-13; 0.15 on 16 | see left | `press.dart:28-47` |
| Tear slices | bands `2 + hash × 0.3h` tall, 45% shown inverted, thrown `(k-0.75)·36·amount` pt | | `terminal_skin.dart:672-693` |
| Colour guns | 2 pt red and blue strips at ±3·amount, α 0.55·amount, `plus` | | `:695-703` |
| Whole control | jumps `(hash-0.5)·6·amount` pt, rounded | | `:708-719` |
| Press, panes and rows | refresh scan: 1.5 pt hot frame at α 0.7; 12 pt band at α 0.12; 2 pt hot line at α 0.6; ease-in down the pane | 220 ms | `:633-661` |
| Press particles | count: 8 (small parts), 12 (panes), else `perimeter/12` clamped 14-36; 45% binary, 25% hex, 30% katakana; speed 60 or 110 + 0..300 pt/s; size 8-14; life 0.4-0.95 s; drag 3.4; gravity 90 | | `:722-781`, `:102` |
| Particle look | hot for the first 0.08 s, then phosphor at α `(1-u)^1.2`; flickers off a frame at a time after 55% of life; rewrites its glyph every 4-7 frames | | `:786-817` |
| Haptic | selection tick, then a second at +55 ms | | `:90`, `:728-732` |
| Pushed page | types itself in line by line (18 pt lines) behind a hot block cursor `0.55·18 × 14` with a 3 pt glow at α 0.25; iOS back swipe kept | first 180 ms of the route | `:1105-1229` |
| Place switch | old picture until 34%; one torn frame (5 shifted bands, 4 inverted bars, red wash α 0.1) until 67%; then the new place | 60 ms | `:214-225`, `:1258-1319` |
| Launch | boot log types 7 lines in 0.8 s, then a scan wipe; a tap skips to the wipe | 960 ms | `occasions.dart:11-31` |
| Theme chosen | picture collapses to a white line and dot (0-20%), dark, the new theme swaps at 560 ms, opens from a green line (60-78%) with an over-bright phosphor wash | 1300 ms | `terminal_skin.dart:1335-1392`; `occasions.dart:213-218` |
| Entry saved | `> entry committed <hash> [ ok ]` written into the status line either side of the Log button (or a strip at the foot with no bar), plus 14 bits sprayed up | 1700 ms | `terminal_skin.dart:820-852`, `:1399-1427`; `occasions.dart:342-345`, `:442-445` |

### 4.9 Reduce motion in Terminal

| Element | Under reduce motion | Source |
| --- | --- | --- |
| Glyph rain | frozen at time 0, opacity 0.7 | `terminal_skin.dart:1067-1068` |
| Glass | static only; no band or dip | `:1097-1102` |
| Dial scope | beam held at two o'clock; no bead rings | `:871`, `:886-888` |
| Cursor | always shown, no blink | `:297` |
| Press | no inversion, tear, scan or particles | `:630`, `:546` |
| Page transition | 150 ms fade | `:1117-1128` |
| Place switch | the app's 150 ms fade | `lib/homepage.dart:115-119` |
| Overlays | do not run | `lib/design/skins/skin_host.dart:742` |
| Coach output | appears at once instead of typing | `lib/design/skin_art/terminal/term_session.dart:653-662` |

### 4.10 Terminal-only screens (via `skinSquare`)

The coach's conversation becomes a terminal session (`lib/design/skin_art/terminal/term_session.dart`; branches in
`lib/train/coach/chat_page.dart`, for example `:900`, `:948`, `:1187`, `:2255`, `:2682`, and in
`lib/train/coach/voice/voice_widgets.dart:34`). In it:

- The person's words are prompt lines (`TermPromptLine`, `:83`).
- The coach's words are typed-in output at 6 ms a character, clamped to 240-1000 ms (`:658`).
- Status lines read `[ ok ]`, `[warn]` and `[fail]` (`TermStatus`, `:258`; `lib/train/ui/train_change.dart:103`).
- The thinking state is a `|/-\` spinner stepping every 100 ms.
- Every action is a bracketed word (`TermAction`, `:206`).
- `TermColors` falls back to the `ColorScheme` off Terminal (`:24-40`).

Other `skinSquare` branches: `lib/insights_page.dart:2049`, `lib/train/ui/train_heart_chart.dart`,
`lib/train/ui/train_card.dart`, `lib/train/food/clock/eating_clock_page.dart`, `lib/mood/mood_wheel.dart`. This
matters for the coach-first rebuild: the conversational surface already has a full themed variant.

## 5. Neon

"Synthwave after dark" (`lib/design/skins/themes/neon.dart:11`). Every control is a tube. Filled buttons are lit sign
boxes. The rest are pink or cyan outlines over dark glass. A press buzzes the tube, runs a chromatic streak round it
and throws sparks. The places are a sign whose unlit letters stutter. The outrun night sits behind, with scanlines
over everything (`lib/design/skin_art/neon/neon_skin.dart:19-24`).

### 5.1 Colour tokens (dark only)

`NeonPalette.dark` (`lib/design/skin_art/neon/neon_palette.dart:12-58`):

| Token | Hex (ARGB) |
| --- | --- |
| bg | `#FF0B0614` |
| surface | `#FF130B20` |
| surface2 | `#FF1D1230` |
| text | `#FFF7EEFF` |
| muted | `#FFB9A8D4` |
| line | `#24F7EEFF` |
| outline | `#CC40E0FF` |
| accent | `#FFFF2BD6` |
| onAccent | `#FF12051C` |
| danger | `#FFFF8A8F` |
| dangerContainer | `#FF3A1428` |
| data 1-5 | `#FFB347 #FF7A59 #E95963 #A973E9 #4D96FF` |
| dataInk 1-5 | `#FFB347 #FF7A59 #F0737C #B48AF0 #4D96FF` |
| dataRim 1-5 | data hues at α 0 |
| dataGlow 1-5 | data hues at α `0x59` |
| spoke | `#80F7EEFF` |
| clear / clearInk | `#FF0C2230` / `#FF7FE9FF` |
| scrim | `#B3050210` |
| wedgeInk | `#FF120F0C` |

The tube colours were chosen to sit apart from the coral, violet and blue habit hues, so a lit outline never reads as
a habit (`:7-10`).

**Art inks** (`NeonInk`, `:62-93`):

| Group | Colours |
| --- | --- |
| Tubes | pink `#FF2BD6`, cyan `#19E6FF`, violet `#7B4DFF`, white `#FFFFFF`, unlit glass `#2C1F42` |
| Sky | top `#040109`, mid `#120729`, low `#3B0C55`, haze `#FF3FA4`, star `#FFF2FF` |
| Sun | top `#FFE65C`, mid `#FF9A3C`, low `#FF2B8A` |
| Ground | mountain `#0C0520`, near mountain `#07020F`, floor `#07020E`, grid `#FF2BD6` |
| Chrome heading (unused, 5.10) | `#59B8FF #F4FDFF #2B0E47 #6A2490 #FF8BDF` at stops 0, 0.47, 0.5, 0.6, 1 |

**Train hues.** Neon passes no `trainDark`, so it uses `TrainPalette.dark` (`lib/design/themes.dart:29`;
`lib/design/tokens.dart:614-639`):

| Hue | Fill | Ink | Wash |
| --- | --- | --- | --- |
| dusk | `#9D97FF` | `#ABA6FF` | `#242245` |
| tide | `#2CCFC0` | `#2CCFC0` | `#10302D` |
| leaf | `#4FD675` | `#4FD675` | `#15301D` |
| sun | `#FFD23F` | `#FFD23F` | `#33290A` |
| flare | `#FF62B4` | `#FF7ABF` | `#3D1A2C` |

The ink on every fill is `#151412`.

### 5.2 Type

- Neon overrides neither `type` nor `heading` (none in `neon_skin.dart`). It keeps the Red Hat faces, the scale in
  section 3, mixed case and the app's section labels. The Neon PNG shows this.
- The only Neon lettering is the theme-chosen overlay's `NEON` sign (5.8):
  - `DialFonts.display` at weight 800, size `min(0.2 × width, 120)`;
  - drawn as a 2.6 pt stroke lerped from unlit glass to the tube colour lightened 35% towards white;
  - with `neonGlowShadows`: blur 5 at α `0.8·p` and blur 14 at α `0.45·p` (`neon_skin.dart:1002-1030`;
    `neon_controls.dart:237-249`).

### 5.3 The tube (`paintNeonTube`, `lib/design/skin_art/neon/neon_tube.dart:293` onward)

Every lit outline uses this one primitive. **Power** is a single number: 0 is off (glass only), 1 is lit, and above
1 is a flash, up to about 2 (`:17-18`).

**Layers, bottom to top:**

1. **Glass**, unless turned off. A stroke of width `w + 1.2` in `#2C1F42` at α `0.9 - 0.5·lit`.
2. **Glow image**, drawn with `plus` at α `lit × 0.85`. It is rasterised once per shape, ink and width at a pixel
   ratio of 2. The cache holds 64 images (`:164-165`). The image is two blurred strokes (`:220-235`):
   - a halo: stroke `3w`, ink at α 0.5, σ `(5 + 2w) × spread`;
   - a bloom: stroke `1.8w`, ink at α 0.95, σ `1 + 0.8w`.
   - The glow reaches `1.5w + 2.6σ + 2` past the path (`:140-145`).
   - A rounded rect in one colour is nine-sliced. A gradient rect is snapped up to 24 pt steps and stretched (`:155-159`).
3. **Flash**, when power > 1. Two extra glow draws: one inflated `4·flash·spread` at α `min(1, 1.3·flash)`, one
   inflated `14·flash·spread` at α `min(1, 0.7·flash)`.
4. **Core.** A stroke of width `w` in the ink lerped 18% towards white (or the gradient), at α `lit`.
5. **Hot centre line.** White at α `0.85 × smoothstep(0.45, 1, power)`, width `w × (0.38 + 0.4·min(1, flash))`.

**Inks** (`:30-32`): pink, cyan, and dusk, a diagonal gradient from pink to cyan. The dial ring uses a sweep of
pink → violet → cyan → pink at stops 0, 0.35, 0.7, 1 (`:34-50`).

### 5.4 Parts at rest (`neon_skin.dart`)

| Part | Tube | Width | Rest power | Notes |
| --- | --- | --- | --- | --- |
| Filled button | pink | 2 | 1 | lit panel: fill `accent` (or own) with sheen `#33FFFFFF → 0 → #26120020` top to bottom (`:178-214`); halo `spread` 0.25 to stay inside `buttonRoom` 6 pt (`:64`, `:299`) |
| Outlined, Train outline, circle button | cyan | 2 | 1 | glass `bg` at α 0.85 (`:189-195`, `:223-228`) |
| Card, tile | dusk | 1.5 | 0.62 | a press flashes as bright as a button (`:269-292`) |
| Sheet, strip | dusk | 2 | 0.9 | top edge only, bending down `r + 18` at the corners, r ≤ 28 (`:464-481`) |
| Pill, chip, place (selected) | pink | 1.6-2 | 1 | none when unselected (`:151-152`, `:508-520`) |
| Unselected place | none | | 0.4 | stutters (5.6) |
| Place bar | pink line along the top | 1.2 | 0.6 | `:484-504` |
| Log button | pink ring at r+1, w 2.2; cyan ring at r+7, w 1.2, power ×0.8 | | 1 | a white glint (6 arcs of 0.1 rad, α `0.7(1 - i/6)`) circles the outer ring every 4 s (`:544-591`) |
| Row | none at rest | | | pressed: a cyan tube 1.5 pt, 3 pt inside (`:315-345`) |
| Log fan wedge | pale pink `#FFB3EE` | 1.6 | 0.9 | outline only; the fill is the habit's (`:350-380`) |
| Theme tile | pink if current, else cyan | 2 / 1.5 | 1 / 0.3 | `:384-412` |
| Text button, quiet | none at rest | | | pressed: pink underline up to 160 pt, 6 pt above the bottom (`:437-462`) |
| Icon button | none at rest | | | pressed: cyan ring `r - 4`, w 1.6 (`:416-433`) |
| Undo bar | cyan, radius 16 | 1.6 | 1 | fill `surface` at α 0.94, text in `text` (`:117-121`, `:765-796`) |

Corners keep the app's radii; Neon does not override `corner`.

### 5.5 Backdrop: the outrun night (`_Night`, `neon_skin.dart:799-825`; `neon_backdrop.dart`)

The scene is built per size (3 sizes kept). Behind the app it uses `sunGlow 0.55` and `sunSize 0.32`, so text
crossing the sun still reads. The launch uses 1 and 0.36 (`neon_skin.dart:802-804`; `neon_backdrop.dart:86-91`).

- **Horizon** at `0.86 × height` (`neon_backdrop.dart:87`).
- **Sky.** A linear gradient from skyTop to skyMid (0.55) to skyLow (1) down to the horizon. A haze band covers the
  `0.22 h` above the horizon, from haze α 0 → 0.16 (0.7) → 0.38 (`:241-262`).
- **Sun.**
  - Radius `min(width × sunSize, 0.2 h)`, clamped 60-230 pt; centre `0.3 r` above the horizon (`:132-133`, `:263`).
  - A glow disc of radius `2.1 r`: sunMid α `0.32·glow` at 0.42, sunLow α `0.14·glow` at 0.62, 0 at 1.
  - Body gradient: sunTop (0.05) → sunMid (0.5) → sunLow (1), from `-r` to `+0.6 r`.
  - Horizontal gaps are cut from `0.42 r` above the centre down. The first gap is `0.012 r`, the first stripe `0.13 r`.
    Each gap is ×1.45 the last, each stripe ×0.86 (`:264-305`).
- **Mountains.** Two wireframe ranges.
  - Far: height `min(0.13 h, 0.13 w)`, `max(3, w/120)` peaks, fill mountain, violet wire at α 0.5.
  - Near: 0.55× the height, `max(2, w/190)` peaks, fill nearMountain, cyan wire at α 0.75.
  - Each ridge is a 4 pt stroke at α `0.25·wire` under a 1.1 pt stroke (`:306-330`, `:500-518`).
- **Floor.**
  - Gradient `#2A0838` → floor (0.35) → floor.
  - Converging grid lines spaced `max(36, w/10)`, each a 4 pt glow (grid α 0 → 0.08 → 0.2) under a 1.2 pt core
    (grid α 0 → 0.55 → grid lerped 25% to white).
  - The horizon is a 16 pt haze glow (α 0 → 0.55 → 0) with a 1 pt `#FFB0E6` line (`:347-413`).
- **Moving parts, at 20 fps** (`neonBackdropFps`, `:47`):
  - **Grid rows** roll one row per 1.6 s (`:43`). Row depth is `d = 0.62 + (k - phase) × 0.42`, at
    `y = hy + fh × 0.62 / d`. Rows fade out by spacing (`smoothstep(2.5, 9, gap)`). Each row is a glow
    `2 + 5·near` pt at α 0.2 under a core `0.6 + 1.1·near` pt, lerped to white by `0.25·near`, at α 0.9, both `plus`
    (`:552-604`).
  - **Stars.** Three groups of `w·hy/9000` (clamped 8-60) points, denser high up. Each group twinkles at
    `0.6 + 0.4 sin(t(0.9 + 0.55g) + 2.1g)`, with point size `1.2 + 0.6g` (`:520-550`).
  - **Shooting star.** In about half of each 9 s window, a 0.7 s streak of 6 segments crosses at α `sin(πp)`
    (`:606-650`).
- **Baking.** Only `stillArea`, from the top of the sun glow or haze down, is baked. The plain sky above is a live
  gradient rect (`neon_skin.dart:816`; `neon_backdrop.dart:137-141`, `:166-175`).
- **Reduce motion.** Time is held at 0 and there is no shooting star (`neon_backdrop.dart:166-187`).

### 5.6 Veil (`_Scanlines`, `neon_skin.dart:829-837`; `NeonVeil.paintStill`, `neon_backdrop.dart:672-690`)

- **Scanlines.** 1 pt black at α `0x12` (about 7%) every 3 pt.
- **Vignette.** Radial, radius `0.75 × longest side`: clear at 0.55, `#59000000` at 1.
- **Static.** The veil never moves, so it keeps no clock and is held as an image.

### 5.7 Day Dial in Neon

The base dial is as in 4.6. Neon's overlay is `paintNeonDialRim` (`neon_controls.dart:541-626`, called from
`neon_skin.dart:717-735`):

- **The ring** sits at disc radius + 10, that is 134 of 320 units (`neon_skin.dart:739`). It is a tube 2.4 wide in
  the pink → violet → cyan sweep, at power 1.
- **24 hour ticks** inside the ring, in cyan:
  - major ticks (every 6 hours): α 0.75, 1.8 wide, running from `r - 15` to `r - 7`;
  - minor ticks: α 0.32, 1.1 wide, from `r - 11` to `r - 7`.
- **A comet** circles the ring every 6 s. It is 14 arcs of 0.09 rad spaced 0.085 rad, lerped from white to cyan, at
  α `0.85(1 - k)²`, width `2.4 × (1.5 - k)`. A sprite of radius `4.5 × 2.4` sits at its head.
- **Rate.** 15 fps (`neon_skin.dart:715`).
- **Reduce motion.** The comet holds at the top (`neon_controls.dart:603-605`).
- **Beads and hour arcs** are the app's own; Neon overrides neither `paintBead` nor `paintHourArc`.

### 5.8 Charts in Neon

Charts are the app's own look: curved lines, round points, solid grid lines, all in palette colours
(`lib/widgets/chart_look.dart:37`; `skinSquare` is false). Neon adds no chart chrome (inferred: no Neon reference in
`lib/trends`, `lib/insights`, `lib/ask` or the Train charts).

### 5.9 Motion and timing

| Event | What plays | Timing | Source |
| --- | --- | --- | --- |
| Press power | 0-35 ms 0.06; 35-65 ms 0.85; 65-105 ms 0.12; then `1 + 0.9 e^(-6.5(t - 0.105))` | settles by 0.9 s (`pressSpan` 900 ms) | `neon_press.dart:22-39`; `neon_skin.dart:68` |
| Held | power at least 1.4 while the finger is down (rows and tiles 1.2) | | `neon_skin.dart:166-170` |
| Dark beat | while power < 0.5, the control is veiled `bg` at α `0.55(1 - 2·power)` | | `:279-284` |
| Bloom pulse | scale `1 + 0.16 sin(πk)(1 - k)`, k over 0.55 s from 0.105 s | | `neon_press.dart:42-49` |
| Scale dip | `1 - 0.03 sin(πt/0.3)` | 0.3 s | `:51-56` |
| Chromatic streak | two heads run from the touch point round the outline until they meet; travel `1 - (1-k)²`; tail ≤ 16% of the length, 4 segments; RGB `#FF1E3C #2BFF7A #3A5BFF` offset ±(1.6, 0.6); fades over k 0.6-1; white tip sprite radius 7 | 0.36 s from 0.105 s | `:78-150` |
| Sparks | 10-14 from the tube point nearest the touch, fanned ±0.55π outward; 160-460 pt/s; delay 0.105 + 0-0.04 s; life 0.25-0.55 s; pink, cyan and white in turn; drag 5; gravity 260; size 4.5; trail `14(1-k)` pt | not on place, pill, chip or row presses | `:200-232`; `neon_skin.dart:617-671` |
| Haptic | light (selection for pill, place and row), then again at +65 ms | | `neon_skin.dart:105-110`, `:621-626` |
| Appear | bar, places, Log button and sheet strike: power steps 0.7, 0.05, 0.9, 0.15, 1 over 0.3 s, staggered `(seed % 5) × 40 ms` | span 520 ms | `:74-92` |
| Unlit place stutter | in each 7 s window, 42% chance of a 0.48 s stutter in 80 ms beats `0.06 0.7 0 0.55 0.1 0.85` (rest 0.4); dark beats veil the place, bright ones add pink α `0.12·bright` | 15 fps | `neon_controls.dart:282-300`; `neon_skin.dart:508-542`, `:102` |
| Pushed page | VHS swipe: ragged edge of 6-40 pt bands jittering ±30 pt; 3 slipped bands ±26 pt; RGB fringe of red `#FF2040` and cyan at ±5 pt; 14 white tape-noise dashes; the outgoing page drifts 14% left and darkens to α 0.6 | 0.42 s, ease in-out cubic | `neon_transitions.dart:22-222`; `neon_skin.dart:841-889` |
| Place switch | a scan line writes the new place top-down, `y = h(0.7k + 0.3(0.5 - 0.5 cos πk))`; a 14 pt sliver above the line slips up to 7 pt; a beam on top | 0.3 s | `neon_transitions.dart:25`, `:225-330`; `neon_skin.dart:133-139`, `:700-706` |
| Launch | stars and sun rise out of black, the grid rolls in, a horizon glint; then the app stutters on like a sign (from 68% to 94%) | 2.2 s | `neon_occasions.dart:23`, `:33-43`; `neon_skin.dart:893-923` |
| Theme chosen | dark in 0.27 s; the theme swaps at 300 ms; `NEON` strikes letter by letter (pink and cyan alternating), then an underline; the screen returns in 6 bands top-down, each striking, then the floor rolls in from the horizon | 3.0 s | `neon_skin.dart:930-1063` |
| Entry saved | a laser from the Log button to the nearest point on the dial ring (fires at 6%, hits at 36%), the ring flares, sparks fly; with no dial, the flare rings the source | 0.95 s | `neon_occasions.dart:24`, `:111-232`; `neon_skin.dart:744-762`, `:1066-1080` |

### 5.10 Reduce motion in Neon

| Element | Under reduce motion | Source |
| --- | --- | --- |
| Press power | a soft settle `1 + 0.5(1 - smoothstep(0, 0.3, t))`; no flicker, bloom pulse, scale dip, streak or sparks | `neon_press.dart:26-28`; `neon_skin.dart:301`, `:624` |
| Unlit places | fixed at 0.4 | `neon_skin.dart:522-524` |
| Log glint | none | `:576` |
| Dial comet | held at the top | `neon_controls.dart:603-605` |
| Backdrop | frozen at time 0, no shooting star | `neon_backdrop.dart:166-187` |
| Page transition | the app's own (`DialPageTransitionsBuilder`) | `neon_skin.dart:860-864` |
| Place switch | the app's 150 ms fade | `lib/homepage.dart:115-119` |
| Overlays | do not run | `lib/design/skins/skin_host.dart:742` |

### 5.11 Present in code, not wired into either skin

The skins call none of these, and no screen does either. Only their own files and tests under `test/skin_art/`
reference them (checked with `grep -rlw` over `lib/` and `test/`). A rebuild should not treat them as shipped look.

- **Neon:** `paintNeonButton`, `paintNeonCard`, `paintNeonPlaceBar`, `paintNeonLogButton`, `paintNeonSheet`,
  `NeonChromeText` and `neonChromeShader` (the chrome-gradient headings), `neonSwitchPower`, `neonLaunchPower`
  (`lib/design/skin_art/neon/neon_controls.dart`, `neon_occasions.dart`), and `NeonVeil.paint`'s rolling band every
  8 s (`neon_backdrop.dart:692-710`; the skin calls only `paintStill`, `neon_skin.dart:835-836`).
- **Terminal:** `paintTermButton`, `paintTermStatusLine`, `paintTermLogButton`, `paintPixelRing`
  (`lib/design/skin_art/terminal/chrome.dart`), `TermBurst` and `paintTermGlitch` (`press.dart`), all of
  `transitions.dart` (`TermTransitions`, `paintTermTypeIn`, `paintTermPlaceSwitch`, `paintTermTypedLine`), and all of
  `radar_rim.dart` (`TermRadar`, `TermBlip`). They are exported through `terminal_art.dart`.

## 6. Accessibility contrast

- **The test.** `test/contrast_test.dart` paints every pair listed in
  `docs/design-system/day-dial/project/contrast-pairs.json` with each theme's palette. That is 70 pairs:
  30 text pairs at 4.5:1, 25 graphic at 3:1, 7 boundary at 3:1, 3 focus at 3:1, 1 icon at 3:1, and 4 decoration
  with no minimum. Both themes pass. It was run once for this inventory:
  `flutter test test/contrast_test.dart --plain-name Terminal` and `--plain-name Neon`, each "All tests passed".
- **Ratios below are computed** by a script for this file (WCAG 2 relative luminance). They are not output from the
  repo's test. Alpha colours were composited over the named ground.

| Pair | Terminal | Neon |
| --- | --- | --- |
| text on bg / surface / surface2 | 15.2 / 14.5 / 13.25 | 17.74 / 16.99 / 15.77 |
| muted on bg / surface / surface2 | 7.83 / 7.47 / 6.82 | 9.15 / 8.77 / 8.14 |
| accent on bg / surface | 15.11 / 14.42 | 6.25 / 5.99 |
| onAccent on accent | 15.11 | 6.17 |
| danger on surface / on dangerContainer | 6.48 / 6.06 | 8.47 / 7.08 |
| clearInk on clear | 13.91 | 11.66 |
| outline on surface | 5.65 | 7.97 |
| spoke on surface | 5.65 | 4.87 |
| line on surface (decoration) | 1.39 | 1.42 |
| dataInk 1-5 on surface | 10.87, 7.54, 6.87, 7.22, 7.31 | 10.75, 7.46, 6.79, 7.15, 6.50 |

**Terminal ANSI colours on `bg`** (computed): red 6.79, yellow 12.25, blue 7.4, magenta 6.91, cyan 11.62, white 12.5,
bright black 7.83. This matches the claim of at least 4.5:1 on the palette's grounds
(`lib/design/skin_art/terminal/terminal_palette.dart:91`).

**Not covered by the test:**

- `TermInk.dim` `#1C9E44`: 5.82:1 on `bg`, computed. It is used for 9.5 pt pane captions.
- `TermInk.faint` `#0E5226`: 2.18:1 on `bg`, computed. It is used only for disabled brackets.
- Neon's pink tube as an outline: 6.25:1 on `bg`. Cyan `#19E6FF`: 13.14:1.
- Text over the moving backdrops. Terminal's rain peaks at α `(0.12 + 0.2d) × 2.2` for heads. Neon's sun is turned
  down to `sunGlow 0.55` behind text for this reason (`neon_skin.dart:802-804`). Neither is measured.
- The veils' darkening (Terminal scanlines α 0.17, vignette up to α 0.6; Neon scanlines about 7%, vignette up to
  α 0.35), which lowers effective contrast towards the edges (inferred).

## 7. Renders of Today

**`test/today_render_test.dart` cannot render these themes as it stands.**

- It builds `MaterialApp(theme: appTheme(Brightness.light), darkTheme: appTheme(Brightness.dark))` with no theme
  argument and no `SkinHost` (`test/today_render_test.dart:253-259`). So it always renders Paper.
- It does not read the `THEME` define that `test/render_theme.dart:8-13` offers to other render tests.

The change it would need (described only; not made):

- import `render_theme.dart`;
- pass `renderTheme` to both `appTheme` calls;
- add `builder: renderSkinned` to the `MaterialApp`;
- override `savedThemeProvider` with `renderTheme`, so the app opens in the theme rather than cross-fading from Paper
  (as `test/skin_render_test.dart:575-578` does);
- then read only the `-dark` stills, since both themes are dark only.

**`test/skin_render_test.dart` renders Today in either theme as is.** It was run once for each, filtered to the
Today shot:

```bash
flutter test test/skin_render_test.dart --plain-name "Terminal, Today" --dart-define=RENDER_DIR=<dir> --dart-define=SKIN=terminal
flutter test test/skin_render_test.dart --plain-name "Neon, Today" --dart-define=RENDER_DIR=<dir> --dart-define=SKIN=neon
```

Both passed. The scene is a fixed Wednesday at 15:30 with five sample habits and sample entries
(`test/skin_render_test.dart:77-111`), at 390×844 and pixel ratio 2.

- Terminal: `docs/rebuild/themes/terminal/today-dark.png`
- Neon: `docs/rebuild/themes/neon/today-dark.png`

What the stills show and do not show:

- Each is one frame at rest, so the rain, beam, comet, stutter and press effects appear frozen.
- The Terminal still is set in **Red Hat Mono**, not the private face, because this worktree has no file in
  `assets/private_fonts/`. Device builds that carry the face look different.
- The full harness without `--plain-name` also writes press, theme-switch and at-rest frame sequences (60 or 30 fps)
  and every dressed control (`test/skin_render_test.dart:834-921`; `lib/design/skins/README.md`, "Looking at a
  theme"). Those were not run here.

## 8. Where docs and code disagree

- **The render define.** `docs/architecture/design.md:81-82` says the render tests take `THEME`. Only some do (via
  `test/render_theme.dart`). `skin_render_test.dart` takes `SKIN` (`:197`), and `today_render_test.dart` takes
  neither. `tools/render-theme.sh:26-27` passes all three defines, which covers this.
- **Neon is barely documented.** `docs/architecture/design.md` describes Terminal in a full paragraph (`:61-82`) but
  Neon only in the theme list (`:18-21`).
- **The Neon veil.** `NeonVeil`'s doc comment promises a band rolling every 8 s (`neon_backdrop.dart:665-667`). The
  skin draws only the static part (`neon_skin.dart:827-836`), whose comment correctly says it never moves.
- **The `paintTermLogBlock` comment** opens with a stale sentence about "a disc rasterised in phosphor cells". The
  code draws a square block (`lib/design/skin_art/terminal/chrome.dart:514-518`).
- **A duplicated comment.** "Entry saved: the commit line at the foot of the window." sits above a fuller comment on
  the status-line behaviour (`terminal_skin.dart:1394-1398`).

## Open questions for the plan

1. Does Terminal keep the licensed private face? The repo cannot carry it (`assets/private_fonts/README.md`). A Swift
   app would need the same "where present" loading, a licence for bundling, or a different face.
2. Should the unwired painters (5.11) count as intended design to carry over, or be dropped as debt? They include
   Neon's chrome headings and a Terminal radar variant.
3. Should the coach-as-terminal-session idiom (4.10) be the model for how every theme dresses the conversational
   surface, given the coach becomes the main way into the app? Today only Terminal has one.
4. Should the battery and thermal budgets, and the 10 s / 30 s ambient rule (section 3), be kept as they are? In Metal
   the costs differ: blurs are cheap in a shader and the baked-image strategy may be unnecessary.
5. Should contrast over the moving backdrops and veils be measured? The current test checks flat grounds only.
6. Should Neon get its own heading style and its own Train palette, as Terminal has (`terminalTrain`)? Today
   it borrows `TrainPalette.dark`.
