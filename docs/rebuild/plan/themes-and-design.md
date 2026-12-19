# Themes and design (seam 5)

Owner of seam 5 in `README.md`: tokens, type, components, motion, accessibility, and Terminal and Neon in SwiftUI and
Metal. Every other section draws with what this page defines and never adds a second colour, face, card or chart
(debt-lessons rule 1). Evidence: `../keep-themes.md` (the two themes, measured from the code), `docs/architecture/design.md`,
`lib/design/tokens.json`, the stills in `../themes/`. Apple API availability below was read from Apple's documentation
on 2026-12-17; anything else marked "inferred" is Claude's reasoning.

**Nothing in this section leaves the device.** A theme choice is stored per device, as today (`keep-themes.md` 1); no
font, render or setting is fetched or sent. No model is called here.

## 1. What the person sees

- **Focused and intentional** (Jack, 2026-12-17; spine section 1). One purpose per screen, generous negative space,
  one primary action, and every multi-step task a full-window flow (section 4a). The browser prototype
  (`prototype/index.html`) is the reference for the shape in all three themes.
- **One look per theme, everywhere in the app.** Today, the Log chooser, History, Training, Food, Settings and every coach
  reply are drawn from one kit. A chart in a coach reply is the same view as the chart on Trends, in the same theme.
- **Terminal and Neon, at least as good as today.** Terminal stays a green CRT: square everywhere, bracketed commands
  that tear when pressed, glyph rain, a radar scope on the Day Dial, and the coach as a terminal session. Neon stays a
  synthwave sign: lit tubes, an outrun night with a rolling grid, a comet round the dial, sparks on a press. Both stay
  dark only.
- **A plain light theme** (Paper today) as the default, and the look of the Watch and widgets unless the person picks
  otherwise. These three are the only themes: Terminal, Neon and Paper (Jack, 2026-12-17; section 11).
- **The theme can be picked in Settings › Appearance or by asking the coach** ("switch to Neon"), through the same
  action (trends row 30). The switch-over moment plays as today.
- **It respects the person's settings**: larger text reflows instead of clipping, Reduce Motion stills every ambient
  effect while keeping the look, Dim Flashing Lights removes every flicker, Increase Contrast strengthens rims and
  quiet text, VoiceOver reads each thing once with its meaning, and colour is never the only signal.
- **It costs little battery.** Ambient motion runs only shortly after the person touches the app, slows and stops,
  and stops at once in Low Power Mode or when the phone is hot (section 8).

## 2. Tokens

**One source, generated Swift.** `tokens.json` stays the single file of colours, type, spacing, radii, sizes and
motion. A build step generates `Tokens.swift` from it; nothing hand-copies a value (today the widgets and the Watch
copy Paper's palette by hand, `ios/PenchantWidgets/Theme.swift:11-12`, `ios/PenchantWatch/WatchTheme.swift:3-5`; rule 1).
A test fails if any Swift file outside the design module holds a colour, font name or corner literal (today's
`test/theme_test.dart`, carried over). Each theme is a JSON block in the same file, not a code file, so the widget
and Watch targets read the same values.

```swift
struct Theme: Sendable, Identifiable {          // one per theme id; ids never renamed ("terminal", "neon", "paper")
    let id: String
    let schemes: [ColorScheme: Palette]           // Terminal and Neon: [.dark] only
    let type: TypeSet                             // faces and per-face adjustments
    let shape: ShapeRules                         // corner(radius) -> CGFloat; Terminal returns 0
    let skin: any Skin                            // chrome, backdrop, veil, moments; `NoSkin` for Paper
    let motion: MotionSet
}
struct Palette { let bg, surface, surface2, text, muted, line, outline, accent, onAccent,
                 danger, dangerContainer, spoke, clear, clearInk, scrim, wedgeInk: Color
                 let data: [HabitHue]             // 5: fill, ink, rim, glow
                 let train: [TrainHue]            // dusk, tide, leaf, sun, flare: fill, ink, wash
                 let mood: [MoodHue] }            // the seven families, from mood.md
```

`Theme` reaches views through one environment value; screens read roles, never a theme id. The one exception is the
`Skin` protocol (section 5), which is how Terminal's coach becomes a terminal session without a screen branching on
"is this Terminal" (today's `skinSquare` branches in `chat_page.dart`, `keep-themes.md` 4.10, are the pattern not to
copy).

**Colour roles.** The dozen palette colours and their meanings keep today's mapping (`keep-themes.md` 1, "Palette to
Material roles"), renamed from Material to plain roles: `bg`, `surface`, `surface2` grounds; `text`, `muted` ink;
`line` (decoration), `outline` (boundaries, 3:1); `accent`/`onAccent` (the one primary action); `danger` and its
container; `spoke`, `clear`/`clearInk`, `scrim`, `wedgeInk` for the dial and fan. Chrome is ink on paper; **no
chrome role ever takes a habit, Train or mood hue** (today's rule, `design.md`).

**Habit colours, fixed by creation order.** A habit's mark is a pure function of the full habit list, archived
included, oldest first, equal `createdAt` by id: slot `data1-5` by position mod 5, style filled for 1-5, ring for
6-10, dotted ring for 11-15, repeating (`design.md`, `habitMarks`). Computed on the device; nothing stored. One
function, `habitMark(for:in:)`, in the design module; a test greps for a second. The five hues keep their hue in every
theme (`data1..5` identical across Paper dark, Terminal and Neon, `keep-themes.md` 4.1, 5.1); only the ink and glow
vary. Terminal's `dataInk5` (`#5CA0FF`) differs from Neon's and Paper's (`#4D96FF`); keep each theme's own value, since
each passes its contrast pairs. Bead treatment as `tokens.json` `beadTreatment`: a rim in light, a glow in dark.

**Spacing, radii, sizes.** Unchanged values from `tokens.json`: space 4/8/12/16/20/24/32/40, gutter 20; radius card 24,
sheet 32, tile 18, pill and input capsule, icon tile 22; Log button 54, circle button 40, pill 52, chip 34, tally row
38, dial 320 units with its tracks. Spacing and control sizes scale with Dynamic Type through `@ScaledMetric` (iOS 14+,
watchOS 7+), capped where a layout would break (section 7). Radii go through `ShapeRules.corner`, so Terminal gets 0
everywhere by construction: this closes `design-drift/terminal-theme-keeps-round-shapes` (debt-lessons, "vanishes only
if every shape reads the theme"). A test renders every kit component under Terminal and fails on any non-zero corner.

## 3. Type

| Face | Use | Licence | Delivery |
| --- | --- | --- | --- |
| Red Hat Display (variable) | titles, numerals that are a screen's subject | SIL OFL 1.1, reserved name "Red Hat" (`assets/fonts/OFL.txt`; RedHatOfficial/RedHatFont) | bundled in the app, never fetched |
| Red Hat Text (variable) | everything else | same | same |
| Red Hat Mono (variable) | changing numbers, clocks, Terminal's fallback face | same | same |
| Comic Code Ligatures | Terminal, in every build Jack makes | commercial (Toshi Omagari, Tabular Type Foundry); Jack's own licence | copied from the Mac's font folder into each target at build time; never in the repository |

- The OFL lets the fonts ship inside the app if the licence travels with them; Settings › About lists it, as today
  (`lib/design/font_licence.dart`). Bundled through `UIAppFonts` in each target that draws text (app, widgets, Watch).
  Not modified, so the reserved name is not an issue.
- **The scale** (`keep-themes.md` 3) maps onto Dynamic Type text styles so every style grows with the person's size:
  `Font.custom(_:size:relativeTo:)` (iOS 14+, watchOS 7+). displayXL 34/900 → `.largeTitle`; displayL 26/900 →
  `.title`; displayM 17/700 → `.headline`; bodyL 16/500 → `.body`; body 15/400 → `.subheadline`; bodyS 13/400 →
  `.footnote`; label 15/600 → `.subheadline`; monoXL 40 → `.largeTitle`; monoL 22 → `.title2`; monoM 15 →
  `.subheadline`; monoS 10 and dialTime 11 → `.caption2`; dialNumeral 12 → `.caption2`. Tabular figures on every
  style, as today. The base sizes and weights are unchanged at the default size.
- **Caps.** Train numerals follow text size to 1.3× then hold and shrink to fit; a screen title to 1.5× (`design.md`,
  Numerals). The dial's own labels are inside a fixed geometry and do not grow; the dial's information is also in its
  accessible summary and in the tiles below it, which do grow (logging row 23).
- **Terminal's face.** One monospace face for every role, labels upper case, the private face set at 600/620 of the
  size so a line holds the same characters in either face, weights capped at 700 (`keep-themes.md` 4.2). Literal ASCII
  (`== TITLE ==`, `->`) is set with ligatures off.

**Terminal's face is Comic Code in every build Jack makes, all targets** (app, widgets, Watch; Jack, 2026-12-18:
"Terminal's font goes out to all builds. This is noncommercial, undistributed personal software and well within the
licence I paid for."). It stays out of the public repository: a build phase copies it from the Mac's font folder
into each target's bundle and registers it through `UIAppFonts`. CI builds and every committed render have no copy,
so they use Red Hat Mono, at the size ratio above, which is also what the renders in `../themes/` show.

## 4. The kit: components shared by the screens and the coach's cards

One of each, owned here. A screen or a coach card that needs something twice adds it to the kit, never beside it
(today's Train rule, `design.md`, made app-wide). The coach's message kit (`coach-kit-and-actions.md`) composes these;
it defines what a card says and does, this page defines how it looks.

| Component | What it is | Used by |
| --- | --- | --- |
| `Pane` | the card: surface, line rim, `card` radius; with a hue, its wash and no rim; never nested | every card on Today, every coach card |
| `FlowPage`, `FlowCover` | one page of a flow and the walk-through's cover (section 4a) | every flow; the walk-through |
| `NeedCard` | one Need in place: its sentence, one primary, a quiet "Not this one"; answers inside only with two or fewer | Today's Need slot, the coach's `needs` card |
| `StripLine` | one plain sentence and an arrow, tappable | the strip on Today, coach "fact" cards |
| `HabitBead`, `HabitPill`, `CountChips` | a habit's mark from `habitMark`; its name in its ink | dial, tiles, fan, food rows, coach cards |
| `HabitRow` | full-width: mark, name, the day's count, a visible +1 (Jack, 2026-12-17); flash on log; no spark or unit | Today, coach "today so far" card |
| `DayDial` | the 24-hour face: geometry from the shared layout function; skin paints over the face, under the beads | Today, a coach "your day" card (read-only) |
| `Chart` | line, bar, heatmap and range charts in Swift Charts, styled by the theme's `ChartLook` | Trends, habit pages, Patterns, coach chart cards |
| `ConfirmCard` | what will change (was → now), Confirm and Cancel, Undo after | every coach action that needs a yes |
| `ChangeRow` | a done change, was and now, Undo; Terminal shows `[ ok ]`/`[warn]`/`[fail]` | coach replies, the plan's "changed today" |
| `Button` (filled, outline, quiet), `RoundButton`, `LogButton` | one filled button a screen; 44 pt targets | everywhere |
| `Stepper`, `ChoiceChips`, `Scale`, `Meter`, `RangeBar`, `ZoneBar`, `Ring`, `StepStrip` | Train's kit, unchanged in meaning (`design.md`, One of each) | Training, the player, coach cards about sessions |
| `Notice` | a tile that states something and may offer one action; never stacked | failures, offline, refused changes |
| `EmptyArt` | the line drawing over its title, body and action | every empty place |
| `WorkingLine` | the coach's working state: status lines, elapsed time, Stop | coach thread (claude row 2: the full-screen growth is dropped) |
| `UndoBar` | one message, steps, Undo | after every action |
| `Bar` | the one custom bar in every theme: up to four tabs, the coach field and the Log button, its chrome from the `Skin`; no system tab bar or iOS 26 bottom accessory (spine 3a, decision 10) | every place (`today-and-needs.md`) |
| `Flow`, `Route` | the two ways to open something: a task is a flow, a place is a pushed page; a dialog only to confirm what cannot be undone; a system sheet only for system pickers and Share | navigation (`today-and-needs.md`) |

Every component reads colour, shape, type and motion from `Theme` and asks the `Skin` for chrome. A coach card is
the same component as the screen's; the card adds only a header line and, where it opens a place, the link.

**The skin hooks** (the Swift form of today's `Skin`, `design.md`, Skins), kept small:

```swift
protocol Skin: Sendable {
    func chrome(_ part: SkinPart, state: PressState, t: TimeInterval) -> AnyView?   // under/over a part
    func backdrop(t: TimeInterval) -> AnyView?                                      // behind every place
    func veil(t: TimeInterval) -> AnyView?                                          // over the app, not hit-testable
    func dialFace(t: TimeInterval, beads: [BeadPosition]) -> AnyView?               // over the face, under the beads
    func moment(_ m: SkinMoment, progress: Double) -> AnyView?                      // launch, theme chosen, entry saved
    func transcript(_ role: TranscriptRole) -> TranscriptStyle                      // the coach's thread
    var ambientRates: AmbientRates { get }                                          // fps per layer
}
```

Every hook takes time `t` and returns the same picture for the same `t` and seed; nothing keeps hidden state between
frames. That is today's property (`keep-themes.md` 2: "any frame can be drawn alone") and it is what makes frames
comparable (section 12).

**The coach's thread per theme.** Terminal keeps its terminal session (`keep-themes.md` 4.10): prompt lines, output
typed in at 6 ms a character clamped 240-1000 ms (at once under Reduce Motion), status lines, a `|/-\` spinner, a
command line with a block cursor, every action a bracketed word with a 44 pt target. Neon gets its own transcript
style for the first time: the person's lines in a cyan tube outline, the coach's on dark glass with a dusk rim, the
working state as a slowly pulsing tube, confirm buttons as lit sign boxes (Claude's design, answering
`keep-themes.md` open question 3: yes, every theme dresses the coach, since the coach is the front door). Paper uses
plain bubbles. All three draw the same cards from the kit; only `transcript` differs.

## 4a. Focused and intentional: the rules every screen follows

Jack's design direction (spine section 1), as rules a test or a reviewer can check. The prototype shows each.

- **One purpose per page.** A page answers one question or shows one thing. Detail lives one step away, never
  beside it. No tile grids, no stacked chips, no long sheets of controls.
- **One primary action at most**, and at most one quiet text secondary. A UI test walks every route in every theme
  and fails on a page with two filled buttons.
- **A flow** is any task of more than one step. It takes the whole window (no bar), one question or decision per
  page, with a quiet progress mark at the top (one short dash per page), Back at top left and a way to leave at top
  right. A page whose answer is a choice has no primary: tapping the answer advances. A page that needs a value
  (mood, amount) has one primary, disabled until the value exists. Leaving part-way writes nothing; the last
  required page's primary is the only write, and the place it lands on shows one `UndoBar` naming what happened, with
  Undo for 8 seconds. Three named exceptions: optional pages after that write (the habit flow's "What was going on?")
  are follow-ups that amend the record with their own Undo; the check-in writes the urge on its first page, because
  an answer counts only inside its window; and the walk-through is a chain of flows, each Need's page writing when it
  is answered. A Need that takes two inputs is two pages under one progress dash. Back is the flow's own, not system
  history.
- **No subtitles unless one is truly needed.** A screen's or a page's title stands alone (Jack, 2026-12-18: "Stop
  adding subtitles unless they're really needed! It's not cute! It's annoying!"). A lead line under a title is kept
  only when the page cannot be answered without it, such as the coach consent's one sentence on what Anthropic keeps.
  First run's pages are "What do you want to track?", "Add your habits" and "You're all set!", each alone.
- **Jack's copy rules** (2026-12-18, raised again after the plan page). No subtitles unless truly needed. No
  line that explains what the app does behind the scenes or reassures. No vague comparison. His rejected examples:
  "Each event links back to its recipe, for both of you."; "checked on this phone" ("means nothing to me as a
  user"); "14 calendar blocks, each linked to its recipe."; "3 vapes, on your usual." ("what does 'on your usual'
  mean?"). Write concrete numbers instead ("3 vapes. Usually 4 by now."), or nothing. A behind-the-scenes fact the
  person may need (what is sent, what is checked) goes on "What leaves the device" or behind a "Why?", never on the
  page doing the work.
- **Space and type.** A flow page sets its question in `displayXL` (34) at the top, a lead line in `bodyL` muted
  under it only under the rule above, its answer slot `space` 40 below, and its primary pinned at the foot above the keyboard; page
  margins 32, not the gutter. Choice rows are 60 pt tall with 10 between; at most six on a page, else a quiet "More"
  page. A large figure (a count, a stepper's value) is `monoXL` or larger. Empty space is kept, not filled: a page
  with one choice stays one choice tall.
- **Today and places follow the same rule**: one headline, one primary, then rows (`today-and-needs.md` section 1;
  Training's and Food's landing pages).
- **Coach cards**: one idea per card, one quiet "who answered · what was read" line, at most one ghost button and one
  text link (`coach-kit-and-actions.md` 5.2).
- **In each theme.** Terminal keeps its idioms in flows: zero corners, one mono face, `[ LABEL ]` buttons, `== LABEL ==`
  eyebrows, a `>` prompt before a question, a tmux-style tab row. Neon keeps the sans face, a pink primary, cyan
  outlines, a still backdrop and fine scanlines. Paper uses the current Paper light palette from `tokens.json`.
- **Backdrop art stays behind the action.** On a spacious page Neon's sun sat behind the primary button (prototype,
  `#dinners/6?theme=neon`). A skin's `backdrop` dims to at most 30% (inferred figure, tuned by eye on the phone) over
  the foot area where the primary sits, and over any choice row; the contrast test of section 6 runs with the
  backdrop drawn.

## 5. Motion and reduce motion

- **Tokens.** Durations and curves from `tokens.json` `motion` and `train.motion`, unchanged: placeSwitch 240 ms,
  fadeThrough 320, beadTravel 520, daySweep 600, reducedFade 150, Train's press 110 through complete 1600. Curves map to
  SwiftUI: travel = ease-in-out cubic, enter = ease-out cubic, exit = ease-in cubic, landing and sheet snap =
  `.spring(mass: 1, stiffness: 220, damping: 22)`. Haptics through `sensoryFeedback` (iOS 17+, watchOS 10+), mapped from
  `tokens.json` `haptics` (a new key), as tested on Jack's iPhone (2026-12-19, `build-order.md` M0 item 9): +1 log
  `.impact(weight: .medium)`; Undo `.impact(weight: .light)` (unfelt; `.decrease` was rated bad); Confirm `.success`;
  flow page turn `.selection`; Check this `.warning`; Error `.error`; Terminal press `.selection` twice 55 ms apart;
  Neon press `.impact(weight: .light)` twice 65 ms apart; Neon row press `.selection` twice 65 ms apart.
- **Reduce Motion** (`accessibilityReduceMotion`). One rule, as today: resting decoration stays and is drawn still;
  nothing travels, sweeps or springs; a change is one 150 ms fade. Per theme, today's tables carry over exactly
  (`keep-themes.md` 4.9 and 5.10): rain frozen at t 0 at opacity 0.7, glass static, beam held at two o'clock, cursor
  shown, no tear, scan or particles, coach output at once; Neon's power settles softly, places fixed at 0.4, comet held
  at the top, backdrop frozen with no shooting star. The in-app override stays (today a binding mixin,
  `lib/design/motion_binding.dart`); in Swift it sets the same environment value the system one does.
- **Dim Flashing Lights** (`accessibilityDimFlashingLights`, iOS 17+, watchOS 10+), new. With it on, everything that
  flashes or flickers is removed even if Reduce Motion is off: Terminal's dip and press tear, Neon's place stutter,
  tube flicker and flash above power 1. Motion that does not flash (rain, grid, comet) keeps running. Today nothing
  reads this setting (inferred from the absence of any such check in `lib/design/`).
- **Moments.** Launch, theme chosen and entry saved keep their timings (`keep-themes.md` 4.8, 5.9); a tap skips a
  launch; none blocks input longer than today.

## 6. Accessibility

- **Dynamic Type.** Every screen is built in SwiftUI stacks that reflow: past `.accessibility1` (about 1.3×, inferred
  mapping from Flutter's text scale), rows that sat side by side stack, chips wrap, an action word moves under its text
  (today's Train rule, app-wide). Each screen has a render at the largest accessibility size in the proof set
  (section 12); this is what stops the three Flutter overflow items from returning (debt-lessons, "Items that vanish":
  they return only if new screens are not tested at large text). Terminal's bar labels shorten `0:today*` → `0:today`
  → `0` until they fit, as today. Controls that cannot grow (the Log button, the tab bar) offer the Large Content
  Viewer (`accessibilityShowsLargeContentViewer`, iOS 15+).
- **VoiceOver.** The rule from Train's kit, app-wide: a thing that is one thing is read as one thing (a ring, a strip,
  a meter, a stepper as an adjustable value). The Day Dial keeps its screen-reader summary (logging row 23) and each
  bead is reachable as an element with habit, amount and time. Backdrops, veils, particles, glyph rain, the scope and
  the comet are hidden from accessibility. Terminal's decorative characters (`==`, brackets, `0x16` captions, `[ ok ]`)
  are read as their meaning ("section: Today", "done"), never as punctuation. Every coach card has a label that says
  what it is and what its action does.
- **Contrast.** Every pair in `docs/design-system/day-dial/project/contrast-pairs.json` (70 pairs: text 4.5:1, graphics,
  boundaries, focus and icons 3:1) is checked for every theme in every brightness it offers, by a Swift test computing
  WCAG 2 luminance from the generated tokens (today's `test/contrast_test.dart`, carried over; both themes pass today,
  `keep-themes.md` 6). Added to the set: Terminal's `dim` caption ink (5.82:1 on `bg`, computed) and `faint` (2.18:1,
  allowed only for disabled controls, which WCAG exempts), Neon's pink and cyan outlines. **New: contrast over the
  moving grounds.** The proof harness measures text against the worst frame of the backdrop and veil behind it (the
  rain's brightest head, Neon's sun at `sunGlow 0.55`, the vignette's edge), sampled at fixed `t`; any text pair under
  its floor fails (answers `keep-themes.md` open question 5).
- **Increase Contrast** (`colorSchemeContrast == .increased`): `line` takes `outline`'s value, `muted` moves 10% toward
  `text`, backdrops drop to half opacity. **Reduce Transparency**: Neon's glass and Terminal's outlined-button glass
  become opaque `bg`. **Differentiate Without Colour**: already met, since habits 6-15 differ by shape and Train's
  session states by shape as well as hue (`design.md`); a habit's name always sits beside its colour on cards.
- **Liquid Glass (iOS 26).** The bar is the design system's own `Bar` in every theme (spine 3a, decision 10); Paper's
  skin draws it in the system's glass material, and Paper uses the system's sheets as they come. Terminal and Neon draw
  their bar and sheet chrome over an opaque ground, because glass refracting the glyph rain or the sun would fail
  the contrast floors above (inferred). The app does not set `UIDesignRequiresCompatibility` (iOS 26), which Apple
  presents as a transition aid (inferred: not to be relied on for a new app).

## 7. Terminal and Neon in SwiftUI and Metal

Today neither theme uses a shader: every effect is Canvas paint, baked blurs and blend modes (`keep-themes.md` 2).
So "equal" is reachable with SwiftUI's `Canvas`, gradients, blend modes and `TimelineView` alone. Metal shaders,
through SwiftUI's `colorEffect`, `distortionEffect` and `layerEffect` and `Shader` used as a fill (a `ShapeStyle`),
are used where they make an effect better or cheaper, never where Canvas already matches. All three shader modifiers
and `ShaderLibrary` are iOS 17+ and **not available on watchOS** (Apple's availability lists name iOS, iPadOS, Mac
Catalyst, macOS, tvOS and visionOS only). `layerEffect` does not render views backed by UIKit (text fields, for
example): Apple's documentation says they show a placeholder. So no shader is ever applied to the whole app or to a
view holding a text field; full-window effects are separate, non-hit-testing overlay views, as today's veil is.

**Terminal.**

| Element | Today (`keep-themes.md`) | Swift | Why |
| --- | --- | --- | --- |
| Palette, ANSI sixteen, tube inks, Train hues | 4.1 | tokens | data |
| Square corners, pixel snap | 4.3 | `ShapeRules.corner = 0`; `.pixelSnapped` frames | rule 1 |
| Bracketed buttons, pane corners, cursor block, dotted underline | 4.3 | `Canvas` / `Path` in `chrome` | plain strokes |
| Glow text (red and blue offsets, blurred self) | 4.2 `TermType.glow` | three `.shadow`s on `Text`; or a `TextRenderer` (iOS 17+, watchOS 10+) drawing the copies | matches without a shader |
| Glyph rain | 4.4: ROM atlas, 15 fps | `Canvas` drawing pre-rendered glyph images (`context.resolveSymbol`), one draw per cell, inside `TimelineView(.animation(minimumInterval: 1/15))` | same method as today; a shader version is not needed |
| Glass: scanlines, vignette, sheen | 4.5, static | one `Rectangle().fill(ShaderLibrary.termGlass(...))` overlay | **shader: better.** Exact 3 pt pitch at device scale with no banding, and no baked image to cache per size |
| Refresh band, dip | 4.5, moving | same shader, `t` as an argument; idle between moves | one draw per frame for the whole veil |
| Radar scope, beam, bead rings | 4.6 | `Canvas` in `dialFace`; sweep with `AngularGradient` | plain geometry |
| Press: inversion, tear, colour guns | 4.8 | `layerEffect` on the pressed control only (slices offset, RGB split, inversion) | **shader: better.** Today it repaints slices of a picture; a shader samples the real control, so the tear shows its actual label. Controls with text fields are not torn (falls back to inversion) |
| Press particles, saved-entry bits | 4.8 | one `Canvas` particle layer, pooled, glyphs from the ROM | as today |
| Pushed page types in; place switch torn frame | 4.8 | page: mask reveal line by line in SwiftUI; switch: `layerEffect` on a snapshot for one 60 ms frame | short, on a picture |
| Progress `[#####-----]` | 4.3 | `Text` in Mono | literal |
| Charts | 4.7 | `ChartLook`: straight runs, square points, dashed `[1, 3]` grid | Swift Charts styling |
| Coach as terminal session | 4.10 | `transcript` hook | section 4 |

**Neon.**

| Element | Today | Swift | Why |
| --- | --- | --- | --- |
| Tube: glass, glow, flash, core, hot line | 5.3: glow rasterised per shape at 2×, 64-image cache | glass, core and hot line as strokes; the glow as a `layerEffect` (two-pass blur approximated in one shader) on the stroke layer, or `.blur` + `.blendMode(.plusLighter)` | **shader: cheaper.** Removes the 64-image cache and nine-slicing; any size draws exact. If the shader blur measures worse than SwiftUI's `.blur` on a device, use `.blur` (decided by measurement, section 8) |
| Parts at rest, power per part | 5.4 | `chrome` hook with `power` | data |
| Outrun night: sky, sun, mountains, floor | 5.5 | still parts in `Canvas`, drawn once per size into a cached image (`drawingGroup` or `ImageRenderer`) | static |
| Rolling grid, stars, shooting star | 5.5, 20 fps | `Canvas` in `TimelineView` at 20 fps | geometry |
| Sun stripes and haze | 5.5 | `Shader` fill | optional; Canvas matches |
| Veil: scanlines, vignette | 5.6, static | same shader as Terminal's glass with Neon's values | one shared veil shader |
| Dial ring, ticks, comet | 5.7 | `Canvas` in `dialFace`, ring as a tube | as today |
| Press: power curve, bloom pulse, chromatic streak, sparks | 5.9 | power and scale in SwiftUI animation; streak and sparks in the particle `Canvas` | geometry |
| Pushed page VHS swipe; place switch scan line | 5.9 | `distortionEffect` on the outgoing snapshot (band offsets), RGB fringe as a `layerEffect` | **shader: better.** Today slices pictures; a shader distorts per pixel |
| Theme chosen, launch, entry saved laser | 5.9 | overlays from `moment` | as today |

**Not carried over:** the painters present in code but never wired (`keep-themes.md` 5.11): Neon's chrome-gradient
headings, Neon's rolling veil band, Terminal's unused button, status line, radar rim and transitions. They never
shipped, so carrying them would ship design nobody approved (rule 5; answers `keep-themes.md` open question 2). Neon
keeps the Red Hat faces and the app's section labels, as today (answers open question 6 for headings: no change).
**Neon gets its own Train palette**, built from its tube inks so a zone colour reads on its glass (today it borrows
`TrainPalette.dark`); each hue must pass the Train contrast floors and stay apart from the habit hues by test.

## 8. Battery and heat

Every number in this section's budget is today's rule; none has been measured in Swift, so the costs below are
inferred until the device run in section 12 measures them.

- **One ambient clock.** All moving layers on screen read one `AmbientClock`, which drives a single `TimelineView`
  schedule at the fastest rate on screen (rain, glass and scope 15 fps; Neon backdrop 20 fps; effect layer capped at 60)
  and pauses it. It is paused when: 10 s after the last touch, press, place change or page arrival it drops to 8 fps,
  and at 30 s it stops, holding `t`; a flow, menu or dialog covers the place; the scene is not active;
  Reduce Motion is on (drawn once at `t` 0). Low Power Mode (`ProcessInfo.isLowPowerModeEnabled`) or thermal state
  `.fair`: at most 10 fps, rest after 3 s, half the particles. Thermal `.serious` or `.critical`: nothing ambient, no
  particles, no overlays; presses still play. These are `keep-themes.md` 3 kept exactly (answers its open question 4:
  keep them; measure before relaxing).
- **Cost, inferred.** At rest after 30 s both themes draw nothing per frame, so idle cost matches Paper. While moving,
  the veil shader is one full-screen fragment pass per frame at 15 fps; the rain is about 64 columns × 14 glyphs of
  image draws. Both should sit well under a frame budget on an iPhone of the iOS 26 range, but the 60 Hz cap matters
  on ProMotion screens: `TimelineView` with a minimum interval keeps it at the theme's own rate.
- **Measured, not guessed.** The device run records, for each theme, a 60 s Instruments trace of Today in motion
  and at rest (CPU, GPU, energy impact) against Paper. A theme whose moving energy impact exceeds "Low" in Xcode's
  gauge, or whose rest is not equal to Paper's, is not done (rule 10).

## 9. The Watch, widgets, the Lock Screen and Live Activities

The first build includes the Watch (decision 5). `watch-and-system.md` owns those surfaces; this page owns their look.

- **No shaders anywhere here.** Shader effects are not available on watchOS (section 7). Widgets and Live Activities
  are rendered by the system from archived view snapshots (inferred: whether a shader effect survives that archive is
  not documented and is not relied on). So these surfaces use colours, gradients, shapes and type only.
- **What carries over per theme.** The palette, the faces, Terminal's square corners and bracket marks, Neon's tube
  colours as plain strokes with a static glow (a gradient, not a blur), habit beads in their five hues. No backdrop,
  rain, grid, comet or moving veil. A Watch screen may run the dial's scope or comet only while the wrist is raised and
  the app is in front (`isLuminanceReduced` false, watchOS 8+), at the theme's rate, with the same pause rules; in
  Always On it draws the still frame.
- **Rendering modes.** On the Lock Screen and in tinted or clear Home Screen styles the system draws widgets in
  `vibrant` (desaturated) or `accented` (two groups recoloured) mode (`widgetRenderingMode`, iOS 16+, watchOS 9+). Every
  widget designs for `fullColor`, `accented` and `vibrant`: in the latter two, habit hues are lost, so the habit's
  **shape** (filled, ring, dotted ring) and its name carry it; bead and count go in the accent group
  (`widgetAccentable`); images use `widgetAccentedRenderingMode` (iOS 18+, watchOS 11+). Terminal and Neon in those
  modes reduce to their shapes and type; that is accepted.
- **Which theme they follow.** Today widgets and the Watch are always Paper (`keep-watch-and-widgets.md`, Theme).
  Claude's design: they follow the theme chosen on the phone, sent to the extension and the Watch as the theme id
  through the app group and the Watch connection (an id, no journal content).

Decided on the lean (Jack, 2026-12-18): the Watch, widgets and Lock Screen follow the theme in colour, type and
shape, with no animation.

## 10. Light or dark

Terminal and Neon are dark only and hide the light/dark choice; the choice (Match system, Light, Dark) shows only for
themes that have both (trends row 32, Keep). Paper has both.

## 11. Three themes

Today there are ten: Paper (default), Midwinter, Terminal, Deep Freeze, Lava, Abyss, Neon, Bloom, Blueprint, Ink
(`design.md`). The rebuild has three (Jack, 2026-12-17: "Terminal, Neon and one light theme"): **Terminal, Neon and
Paper**, Paper in light and dark with `NoSkin`, the default for someone who never opens Appearance. Midwinter, Deep
Freeze, Lava, Abyss, Bloom, Blueprint and Ink are not built: no palette, skin or proof row, and trends row 33's
decorations go with them. A stored theme id the build does not know opens in Paper, as today, so a device that had
picked a dropped theme keeps working and says nothing. A later theme would be one JSON palette, a `Skin` and its row in
the proof set; the kit needs no change.

## 12. Proving a theme equal or better

"Equal" is judged by eye, side by side, at the same moment, at the same size; then measured where a number exists.

Before M3, two coach replies per theme (a receipt with Undo, and a chart answer) are mocked in motion for Jack's eye,
showing each theme's reply voice (`coach-kit-and-actions.md` 5.3).

1. **Reference set, from today's app.** `../themes/` holds two resting stills of Today, in Red Hat Mono (the private
   face was absent). Before Swift work on a theme starts, the Flutter harness generates the full reference set into
   `docs/rebuild/themes/<id>/` (`test/theme_reference_test.dart`; `../themes/README.md` says how to run it):
   every place and dressed control at rest; press sequences, the pushed-page and place-switch transitions and the three
   moments as frame sequences at fixed times; the coach thread in Terminal; each at 390×844 and pixel ratio 2, with
   the fixed scene of Wednesday 15:30 and five habits. One run with the private face present, kept out of the public
   repo (renders of the licensed face are viewed locally and never committed).
2. **Same scene in Swift.** The Swift app gets a render scene with the same habits, entries and clock, and a fixed
   `t` and seed for every skin hook (section 4), so frame N in Swift is comparable with frame N in Flutter.
3. **How Swift frames are captured.** `ImageRenderer` does not draw views backed by UIKit (Apple's documentation), and
   whether it draws shader effects is not documented, so it is not the proof path. Frames come from UI tests on the
   Simulator taking `XCUIScreen` screenshots of the real composited screen, with a launch argument that freezes the
   ambient clock at each requested `t` (inferred to capture everything the screen shows, since it is the system's
   own compositor).
4. **Side by side.** A script lays each Flutter frame beside its Swift frame on one contact sheet per theme, shown
   to Jack as a page, with a difference image under each pair. A pixel difference is a guide, not a gate: fonts
   render differently across engines (inferred). The gate is Jack's eye (CONSTITUTION.md): a theme is equal when
   he says it is.
5. **Better, where claimed.** Each row marked "better" in section 7 gets a pair showing it (the tear on the real
   label, the exact scanline pitch, glow at a size the cache never held).
6. **Numbers that must hold.** All contrast pairs (section 6) including over moving grounds; every component at the
   largest accessibility size with nothing clipped; zero non-zero corners under Terminal; no frame scheduled at rest
   after 30 s (a test reads the clock's state); energy at rest equal to Paper's (section 8).
7. **On the device.** Done means a recorded run of each theme, on the iPhone and Watch Simulators until a phone
   switches and on Jack's iPhone and Watch after (`build-order.md` section 4); shader cost at rest waits for a device: Today at rest and moving,
   a press, a place switch, the coach thread, Reduce Motion, Dim Flashing Lights and the largest text (rule 10).

## 13. Feature-map rows and debt rules

| Row | Verdict | How this page honours it |
| --- | --- | --- |
| Trends 30, Terminal and Neon | Keep | Sections 7, 12; every corner square by construction; the coach can switch theme through the theme action |
| Trends 31, the other eight themes | Jack | Section 11, marked |
| Trends 32, light or dark | Keep | Section 10 |
| Trends 33, decorations and switch-overs | Improve | Only Terminal's and Neon's are rebuilt, including the coach's typewriter reveal; the rest go with their themes |
| Logging 23, the Day Dial | Improve | Kept as a kit component; "colour means habits only", the screen-reader summary and the reduce-motion fade kept. The overlapping time labels are a layout fix owned by `today-and-needs.md` |
| Logging 43, tile flash | Keep | `HabitRow` flash in the habit's colour; a fade under Reduce Motion |
| Claude 2, the working screen | Merge | `WorkingLine` in the thread; the full-screen growth and its animation are not built |
| Mood 6, petals on the dial | Improve | Mood hues come from `Palette.mood`, kept apart from habit hues by test |

No verdict in scope is overruled.

Debt-lessons rules met here: **1** (one source of truth: tokens generated from one file, one `habitMark`, one chart,
one card, a literal-scanning test); **5** (no placeholder: the unwired painters are not carried, no theme ships
without its whole proof row); **6** (copy that contradicts state: the Appearance page says "dark only" for themes that
are); **10** (built but never seen: section 12 step 7). The Flutter-only accessibility items vanish only because every
screen is rendered at the largest size (section 6).

## Seams I assumed

- **`coach-kit-and-actions.md`**: `setting.set` with the `theme` key (theme id; checks: id known; undo: previous id)
  usable from Settings and the coach. The message kit composes cards from this page's components and adds none of its own look.
  Every card type has a fixed-data scene the proof harness can render.
- **`today-and-needs.md`**: owns navigation, the bar's contents and the Day Dial's layout (including the label
  overlap fix); asks this page's `Skin` for the bar's and sheets' chrome. In every theme the bar is the design
  system's `Bar`, not the system's tab bar (section 6; spine 3a, decision 10).
- **`watch-and-system.md`**: owns the widget, complication, Live Activity and Watch views; reads the generated tokens
  and the theme id from the app group; designs every widget for full-colour, accented and vibrant modes.
- **`data-sync-and-sealing.md`**: the theme choice is a per-device preference, never synced and never sealed (no
  journal content).
- **`logging-and-inputs.md`** (mood logging): supplies the mood families and their vocabulary ids; this page
  holds their colours per theme and the test that keeps them apart from habit hues.
- **`build-order.md`**: a build step generates `Tokens.swift` from `tokens.json`; the Flutter reference set is
  generated before each theme's milestone; the contrast, corner, literal and large-text tests run in CI; the device
  run is a `needs-mac` step.
- **App lock** (`docs/architecture/design.md` holds it today) is owned by whichever section takes Settings and
  security controls; its cover screen uses this kit.

## Questions for Jack

None open. Decided on 2026-12-18 (Jack): Comic Code in every build he makes; the Watch, widgets and Lock Screen
follow the theme.
