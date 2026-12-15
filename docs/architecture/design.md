# Design: tokens, fonts, habit colours, report, app lock

UI direction: Day Dial (`r6-ui-direction`). Its mock-up and Flutter notes are in
`docs/pitch/mockups/ui-overhaul/day-dial/` on `master` (`index.html`, `tokens.json`, `notes.md`, the stills; landed
per `r10-pitch-branches` C; the source branch is to be archived as the tag `archive/design/ui-overhaul-day-dial`).
`lib/design/tokens.json` is the source of truth (it began as the mock-up's export; that copy is outdated);
`tokens.dart` mirrors it (light and dark colours, type scale, spacing, radii, sizes, motion durations and curves), and
`test/design_tokens_test.dart` fails on drift. `appTheme(Brightness, [PenchantTheme])` (`lib/design/app_theme.dart`) builds both
`ThemeData`s; `MaterialApp` takes `themeMode` from `appearanceProvider` (the startup screen in `lib/bootstrap.dart`
follows the system). Chrome is ink on paper (paper on ink in dark): `primary` and the selection roles are ink; no
`ColorScheme` role takes a habit colour, since the five icon hues mean habits only. Two `ThemeExtension`s,
`DialColors.of(context)` and `DialType.of(context)`, supply what `ColorScheme` lacks: habit colours `data` and their
text colours `dataInk`, `spoke`, `clear`/`clearInk` (the clear day), `scrim`, `wedgeInk`, the bead treatment; and the
display and Mono styles. Both fall back to the ambient brightness's tokens when a test's bare `ThemeData` lacks them.
Screens take colours from the theme, never literals (`test/theme_test.dart` checks `lib/` outside `lib/design/`).

**Themes** (`lib/design/themes.dart`, `lib/design/skins/`). A theme is a palette for each brightness it offers and a
skin. `PenchantTheme.all` lists Paper (the system's palette, the default), Midwinter, Terminal, Deep Freeze, Lava,
Abyss, Neon, Bloom, Blueprint and Ink; all but Paper and Ink live whole in `lib/design/skins/themes/<id>.dart`
(`themePalette` fills a palette from a dozen colours and takes the habit colours from Paper, so a habit keeps its hue
in every theme). Terminal, Lava, Abyss and Neon are dark only and Bloom light only (`brightnesses`): `appTheme` then
builds the one palette whatever is asked for, and Settings › Appearance replaces the light or dark choice with a line
saying so. Settings › Appearance picks one (`themeChoiceProvider`, shared_preferences key `theme`, this device only;
an id the build does not know is Paper); `startApp` reads it before `runApp` (`savedThemeProvider`) so the app opens
in it, and `MaterialApp` cross-fades a change over `DialMotion.fadeThrough`. `test/contrast_test.dart`, `theme_test.dart`
and `design_tokens_test.dart` loop every theme in the brightnesses it offers. The iOS widgets and the Watch copy
Paper's palette in Swift and stay Paper.

**Skins** (`lib/design/skins/`; `README.md` there is the guide for writing one and lists every hook). `Skin` is a set
of hooks, each doing nothing by default, carried to every surface by the `SkinTheme` extension; Paper and Ink use
`Skin.none`, under which no wrapper adds a widget, a painter or a ticker.
- **Chrome.** A skin paints under and over a surface (`SkinPart`), moves it while a press plays out, plays it in once
  when it appears, and throws particles when it is pressed. Material's Filled, Elevated and Outlined buttons are
  dressed through the theme (`SkinButtonChrome` from `ButtonStyle.backgroundBuilder`: the Material becomes a clear box
  with room round the pill, since Material clips a button with a layer builder to its shape; the room comes from the
  visual density); text and icon buttons keep their Material and are painted inside it; Material's modal sheets take
  `SkinDecorShape`. The app's own components wrap themselves in `SkinChrome`, outside their own clip: both
  `DialCard`s, `TrainCard`, Today's tally tiles, session card and Trends strip, `CardRow`, `PillToggle`, Train chips,
  `CircleButton`, `TrainRoundButton`, `TrainButton`, the place bar and its buttons, the Log button, `TrainSheet`.
  A filled button in a colour of its own takes its style from `filledIn`. The Day Dial asks the skin to paint over
  its face and lets it draw a bead or an hour's arc.
- **The window.** A backdrop under every page (the theme's page transitions are wrapped so each route has an opaque
  ground, the backdrop, then the page with its `Scaffold` made clear), a veil over the whole app, page and
  place-switch transitions, a band of its own in the place bar, a haptic a press.
- **Type.** `SkinType` families: `SkinHost` puts the theme's faces in use (`DialFonts.use`), so the type scale and
  every style written with `DialFonts.text`, `.display` or `.mono` follow, and rebuilds the screen when they change;
  `appTheme` builds each theme's styles in its own faces. A style is read as a widget builds, never kept in a constant.
  Capitals for labels go through `skinLabel`.
- **Moments** (`SkinOccasion`): launch, this theme picked, an entry saved (habits, food, weigh-ins, sessions), each
  told where it happened and where the dial, the Log button and the bar are. Picking a theme with a switch-over
  (`SkinHostState.switchTheme`) changes the theme, and with it the veil, once the overlay has covered the window.
- **One effect layer.** `SkinHost`, in `MaterialApp.builder` inside the app lock: pooled particles, the veil, the
  moment's overlay, and the only skin ticker, which exists from first use and runs only while a particle is alive, an
  overlay plays or something animated is on screen. Nothing moves in a hidden place or a covered route, under reduce
  motion (resting decoration stays) or in the background; `test/skin_engine_test.dart` holds that, that Paper
  schedules no frame, and that a press still reaches the control under it.

`test/skin_render_test.dart` draws every theme's screens and its press, push, switch-over and at-rest frames
(`--dart-define=SKIN=<id>`).

**Terminal** (`lib/design/skins/themes/terminal.dart`, art in `lib/design/skin_art/terminal/`): a CRT, square
everywhere (`Skin.corner` is 0: every shape the theme and the shared components draw through `skin_shape.dart`), in
a terminal's sixteen ANSI colours. `TermAnsi` is a `ThemeExtension` only Terminal's theme carries (`TermAnsi.of`,
null elsewhere): green is the text and the prompt, bright black secondary text (`muted`), red errors (`danger`), blue
text selection; `warning` (yellow), `link` (cyan) and `highlight` (magenta) are there for screens to use. Train's
five hues are blue, cyan, green, yellow and magenta (`terminalTrain`); habit colours stay Paper's. Dialogs, menus and
tooltips are single-line boxes, circle buttons brackets, the Log button a block, progress bars `[#####-----]`
(`TermProgressBar`, through `SkinProgress`); `TermBox`, `termBar` and `termBracket` (`term_box.dart`) are the idioms
for a screen that draws itself as a terminal, with `TermHeading` (`term_idioms.dart`). Section
labels (`SectionLabel`, `CardSectionLabel`, `TrainSectionLabel`) print as `== TITLE ==` through the `Skin.heading`
hook; `StrokeIcon` prints its arrows, plus, minus and close as typed characters in the icon's box; a habit's pip is a
block; charts go through `chartLook(context)` (`lib/widgets/chart_look.dart`: straight runs, square points, dotted
grid lines); a press is held in reverse video, with no ink splash. A `SkinChrome` with no radius (a pill or circle)
reports 0 under a skin with no curves. The coach's conversation is a terminal session under it
(`term_session.dart`, branched on `skinSquare` in `chat_page.dart` and the voice widgets): the person's words are
prompt lines (`21:14 $ ...`), the coach's are plain output with Markdown set as a terminal sets it (`TermOutput`,
typed in over at most a second when it arrives, at once under reduce motion), what it did are status lines
(`[ ok ]`, `[warn]`, `[fail]`, with was and now as `-` and `+`; `TrainChangeRow` draws this under Terminal everywhere),
the thinking state a `|/-\` spinner on a timer, the composer a command line with a block cursor, every action a
bracketed word with a 44 pt target. Its face is the licensed Comic Code Ligatures where the build carries it, else
Red Hat Mono (below). `tools/render-theme.sh <dir> terminal` renders the app's screens under it (the render tests
take `THEME`).

**Midwinter** (`lib/design/skins/midwinter/`): pine, cranberry and gold. Snow lies in drifts on buttons, chips, cards,
tiles, the bar (in a band of the bar's own, so nothing is under it), the Log button, sheets and the dial's crown (`snow_cap.dart`, from a rectangle, a radius and a seed); a press
rocks the control, the drift breaks into clumps and flakes that fall off the window, and it settles back over five
seconds. Snow falls at three depths behind every place over a line of pines, fairy lights twinkle along the bar,
frost grows in from the window's corners, a saved entry brings a flurry, and picking the theme slides a slab of snow
over the window.

Private faces (`lib/design/private_fonts.dart`): a licensed face the public repository must never carry goes in
`assets/private_fonts/`, git-ignored but for its README and declared as an asset folder, so a build with it empty
works. `tools/private-fonts.sh` copies Terminal's six cuts from the Mac's font folder there (the device install
scripts run it); `startApp` loads every `.otf` and `.ttf` it finds under one family before the first frame
(`PrivateFonts.load`, which never throws), each cut's weight and slant read from the file. Terminal uses it where
loaded (`TermType.family`), set at 600/620 of the size (`TermType.scale`) since its cells are 620 units wide to Red
Hat Mono's 600; ligatures stay on. CI has none, so its renders are in Red Hat Mono; `loadRenderFonts` loads whatever
the checkout has. A file once built stays in `build/unit_test_assets/` until removed there.

Fonts: Red Hat Display (titles), Text (everything else) and Mono (changing numbers), variable fonts bundled with their
OFL in `assets/fonts/`, so nothing is fetched at runtime; `FontWeight` drives `wght`. `main()` registers the OFL
(`registerFontLicence`, `lib/design/font_licence.dart`) so the licence page under Settings > About lists it with the
packages'. Every theme style sets tabular figures. Widget tests render in the test font unless they load the assets
(`theme_test.dart` does).

A habit's colour is its creation order, oldest first, archived included (equal `createdAt`s by id):
`habitMarks(vices)` (`lib/design/habit_mark.dart`) maps each vice id to a `HabitMark`: `slot` picks `data1`-`data5`;
`style` is filled for habits 1-5, a ring for 6-10, a dotted ring for 11-15, then repeats. Pass `viceListProvider`'s
full list, not the unarchived one, or archiving recolours later habits. Computed on device; stores nothing.

**Mood colours** (`lib/design/mood_palette.dart`, `MoodColors`; `mood.md`). The seven mood families' fill, ink and
wash, worked out from each theme's palette to the contrast floors, and kept apart from every habit colour by test.

**Habits named beside food.** `CountChips` (`lib/train/food/ui/count_chips.dart`) is the one way a food, a meal or a
coach's row names the habits it counts as: the bead, then "1 Junk food" in the habit's text colour; a habit that is gone
is left out. Chosen among, habits are pills with their bead and an ink rim. Nothing else on those screens takes a habit
colour, and nothing there comments on what was had.

**The bar** (`lib/widgets/undo_bar.dart`). One message, at most one quieter line of what went with it, then steps on the
same change, each closing the bar, and Undo at the end; past 1.3 times the text size Undo goes under the words with the
steps.

**Report** (`lib/report/`, round 24 "A one-page report for a doctor or partner"). Settings > Make a report
(`ReportOptionsPage`, `/settings/report`) picks habits (none by default), 1, 3, 6 or 12 calendar months ending today
(`reportWindow`), and Include notes (off: no entry notes, day notes or free-text tags). Make report reads the journal
through `Account.fetchData`, the export's server read, so offline it fails. `buildReport`
(`report_data.dart`) is the only place options are applied: a document `fetchData` could not open still holds
`sealed`, so its entries and habits are counted (`lockedEntries`, `lockedHabits`) and left out; the PDF builder sees
only `ReportData`. Totals are Trends' arithmetic: `bucketTotals` per day over the window, `bucketTotals` and
`bucketUnits` per week from the week holding its first day (the region's first weekday, short end weeks labelled),
`hourProfile` (its last 90 days, which the page says). Nothing from Health is read. `report_pdf.dart` lays it out with
the pure-Dart `pdf` package: A4, or Letter in `letterRegions`; black on white, except each day of the month grids, shaded green to white to red by
`dayScores` (standard deviations from the mean of the period's days with use, full at 2; under 5 such days, all
white) and near-black with none logged; a month grid per calendar month,
three to a row; one `MultiPage` per habit, so one habit over three months is one page (`test/report_test.dart`);
no author in the metadata. `pdf` reads only a variable font's default instance, so it embeds static cuts in
`assets/fonts/pdf/`, made by `tools/pdf-fonts.py` (fontTools). `ReportPreviewPage` shows the pages through
`printing`'s `Printing.raster` (system PDF rendering, a plugin with a `Package.swift`), says the shared file is
outside the encryption for good, then writes the PDF to `penchant-report/` in the temporary directory and shares
that path; leaving the page deletes the folder (macOS answers when a service is chosen, before it reads the file).
`ReportOutput` (`reportOutputProvider`) holds raster, write, share and discard for tests to fake.
`test/report_render_test.dart` writes sample PDFs, their pages through poppler's `pdftoppm`, and both screens.

**App lock** (`lib/app_lock/`, off by default; built for a pitch, `r2-applock`). Settings > App lock turns on only
after one successful Face ID, Touch ID or passcode check; the choice is per device in shared_preferences (`appLock`),
read by `startApp` before `runApp` (`appLockSavedProvider`, false in tests) so a locked journal never flashes.
`AppLockGate`, in `MaterialApp.builder` above the menu bar, the rejected-writes banner and `RecoveryKeyGate`, keeps
the app mounted but covered (no semantics, focus, pointer or tickers) while locked or obscured. It locks at launch and on a return after `AppLock.grace` (1 minute) hidden or paused; inactive alone
(the system's own auth sheet) starts no clock. On iOS inactive obscures with a plain cover for the app switcher; the
Mac does not (it turns inactive on every focus change). The lock screen asks once by itself, then waits for its button.
A device with no passcode left opens and turns the lock off. The macOS Log menu drops its habits while covered. Native
side: `DeviceAuth` (LocalAuthentication's device-owner policy) in `ios/Runner/AppDelegate.swift` and
`macos/Runner/MainFlutterWindow.swift`, channel `com.screendead.penchant/device_auth`; no plugin.

## Train

Train is one product inside Penchant: the same paper and ink, the same three Red Hat families and the same tokens
file, plus a palette, a numeral face, a motion table and a kit of components that only Train uses. Everything below
is in `tokens.json` under `train` (mirrored by `TrainPalette`, `TrainTypeScale` and `TrainMotion` in `tokens.dart`,
checked by the Train group of `test/design_tokens_test.dart`), reaches widgets through the `TrainColors` theme
extension (`lib/design/train_theme.dart`, added by `appTheme`), and is drawn by the kit in `lib/train/ui/`
(`train_ui.dart` exports it all). A Train screen is built from the kit; a screen that needs something twice adds it to
the kit, never beside it. Every Train 2 screen is drawn as a still by `test/train_design_render_test.dart`
(`flutter test test/train_design_render_test.dart --dart-define=RENDER_DIR=<dir>`: light and dark at 390x844, the
dense screens at twice the text size, Today and the player on a 1280x800 window; mock screens and invented data in
`test/train_design/`), and the real screens are built to those pictures.

**Palette.** Five hues, cool to hot: `dusk` (violet), `tide` (teal), `leaf` (green), `sun` (amber), `flare` (pink).
None is a habit colour (`data1`-`data5` mean habits only; a test checks no hex is shared), and no `ColorScheme` role
takes one. Each hue is a `TrainHue` of three tones: `fill` for marks, arcs, bars and filled buttons (3:1 on background
and surface; `onFill` on it is 4.5:1), `ink` for text and icons (4.5:1 on background, surface, surface2 and its own
wash), `wash` for grounds (the player's stage, a tinted card or tile). A colour means one thing everywhere:

| Meaning | Hue | From |
| --- | --- | --- |
| Heart-rate zones 1 to 5 | dusk, tide, leaf, sun, flare | `TrainColors.zone(n)`; `trainZoneOf(fraction of HRmax)` |
| Warm-up, work, rest, cool-down | sun, flare, tide, dusk | `TrainColors.phase(TrainPhase)` |
| Start, live, selected, the coach | flare | `TrainColors.accent` |
| Done, on target, standing | leaf | `TrainColors.done` |
| Refused, over the ceiling, delete | the app's `error` | `ColorScheme.error` |

The scale is one temperature: the easy end of a session and the low zones are cool, the hard end hot, so a strip, a
graph's shading and a zone tag agree without a legend. A session kind has no colour of its own (its strip shows what
it is made of). A figure's working limbs take the hue of the phase it is shown in.

**Food** (`lib/train/food/ui/`) is `sun` throughout, as the meal guide is. Over a reference intake or the protein band
a bar is simply full: nothing turns red and no line comments on it. `error` is only on deleting. A refused correction is
a plain `TrainNotice` above Save. Wide, the day's meals sit beside its nutrients, trends beside the list of nutrients,
and saved foods beside the one chosen. `test/train_food_render_test.dart` draws every state.

**Empty places** (`InkEmpty` in `lib/design/ink_art.dart`; `TrainEmpty` in `lib/train/ui/train_card.dart` adds
Train's outline button). A screen or tab with nothing in it shows a line drawing of its subject above its title, body
and action, centred on the page ground (not a notice): Food's day, Meals, Kitchen, Spend, Shopping (no plan, nothing
left, all in), Saved foods and the food sheet's list, Children, Progress with no sessions, Weight, Body photos,
Rewards, Household before one is made, Habits with none, a habit's history and a deleted habit with no entries, Search
notes with no notes, and the coach's empty view (its own layout). Insights' "What it costs" box with no finding
carries the chart drawing inside its `NotYetBox`. Failures, offline banners and notices on a page with content keep
`TrainNotice`. The drawings are `InkArt`: SVG paths (M L H V A C Z only, what `parseSvgPath` reads) on a 96-unit grid
in the glyphs' language (round caps and joins, a 2.25-unit stroke), ink with details in muted ink, over one closed
shape filled with the place's hue wash, offset like a second print pass; never a habit's colour. Parsed once.
`InkArtView` draws the strokes on in order over `DialMotion.daySweep` the first time each drawing is on screen in a
run (a place mounted hidden waits until shown); after that, and under reduce motion, it is complete at once. It is
excluded from semantics. At large text the drawing shrinks (112 to 84 pt, the coach's 96 to 72, the Insights box's 80
to 64). `test/empty_states_render_test.dart` draws every empty screen, a contact sheet of the drawings and a 30 fps
frame sequence of one.

**Numerals.** A number that is the subject of a screen (a countdown, a load, a heart rate, a stat) is a `TrainNumeral`:
Red Hat Display Black with tabular figures at 88, 52 or 30 pt, its unit beside it in the Text face. A clock or a count
that changes in a row stays Mono; a value with its unit in a row or caption ("12.5 kg") is the Text face in bold,
since Mono sets a full cell around the point. Numerals follow the text size to 1.3 times and then hold, and shrink to
fit their box, so none is clipped; a screen's title (`TrainTitle`, Display Black at 34 pt) follows it to 1.5 times,
so one long word still fits a phone. All other Train text scales in full and rows wrap. Past 1.3 times, what sat
side by side stacks: a row of stats becomes a column, even chips wrap as pills, an inbox row's action word moves
under its text, and the zone bar's key wraps. Section labels and eyebrows are Text 700 at 12 pt, tracked, upper case.

**Motion.** Every state change in the player moves; elsewhere motion marks an answer given or a thing earned. Each
duration is a `TrainMotion` token. Under reduce motion (`trainStill(context)`, which is
`MediaQuery.disableAnimationsOf`) a change is one 150 ms fade (`trainDuration`), a loop holds still, and nothing
needs motion to be understood.

| What | Token, ms | Curve | With reduce motion |
| --- | --- | --- | --- |
| A button pressed dips to 97 % | `press` 110 | enter | no dip |
| A chip or a place in the bar chosen: its fill crosses in | `chipSelect` 160 | enter | 150 ms fade |
| The stepper's value: the old one leaves the way it was pushed, the new one follows, with a selection click | `stepperSnap` 200 | enter in, exit out | swaps in place |
| An inbox row answered: it folds away and the rows below close up | `inboxResolve` 260 | travel | removed with a fade |
| A step changes: the stage's wash and the ring cross to the new phase's hue, the strip's marker moves, the title fades through | `stepChange` 420 | travel | 150 ms fade |
| A set confirmed: its arc fills; a meter moves to a new value | `setDone` 480 | enter | fills at once |
| A target reached (the last set, a range held): one halo leaves the ring | `targetReached` 700 | enter | none |
| The last three seconds of a timed step: the numeral swells once a second | `lastThree` 1000 | enter | none (the count and the sound remain) |
| A rest: the disc inside the ring breathes, in and out | `restBreath` 5000, loop | a sine, in and out | holds at its resting size |
| Live data (heart rate, waiting on the coach): the dot throws a ring | `liveDot` 1400, loop | enter | a still dot |
| A stat first shown: it counts up to its value | `countUp` 900 | enter | shows the value |
| A graph first shown: the line draws from the left | `graphDraw` 700 | travel | drawn whole |
| A session finished: the burst, then the stats count up | `complete` 1600 | enter out, falling | the shapes lie where they land |

A timed sweep (the ring through a timed step, a rest) is linear and moves every frame. The kit's `TrainLoop` and
`TrainOnce` run these and take a fixed `t` so a still can show any moment.

**Structure.** Training lives in the app's places (`today-and-trends.md`, The shell): its session card on Today,
Training's Plan (the week, the programme, changing either) and Progress (standing, trends, medals, history), Food, and Coach (what waits on
the person, then the conversation). `TrainScaffold` is the frame of the places but Today inside the shell: the name, the gear and the
content. Wide, `TrainColumns` sets a page's main and side columns beside each other (3:2, content to 1040 pt), and the
gear is gone: the rail's foot opens Settings instead. The gear opens the app's one Settings page
(`today-and-trends.md`), whose Training section lists in place Kit and loads, Schedule, Units, Watch, During a session, About you,
Programme; the coach's page is its own section. Everything that waits on the person (a morning check, an owed session, a promise made to the coach, a finished
Watch workout, the intake) is a row of one inbox card at the top of Coach, its count on the bar; there is no other card,
banner or sheet for them. On Today pink is the Start button and the coach's mark, nothing else. Four ways to leave a place:

- a **route** (`TrainRoute`, full screen, content to 640 pt) for a thing with its own content or more than one
  decision: a session's page, the player, the debrief, settings, the loads editor. A task to finish or leave closes
  with a cross; the rest go back.
- a **sheet** (`TrainSheet`) for one quick answer that returns to where you were: fixing a set, moving a session,
  the morning check.
- the **photo viewer** (`PhotoViewer`), over the whole screen in the dark palette whatever the app's, with its words and
  buttons beside the photo, never on it.
- a **dialog** only to confirm what cannot be undone (ending a session early, deleting one).

The player is a route with no bar: the phase's wash fills its stage (the whole screen behind the header, the strip
and the ring), the heart rate sits on the stage's lower edge, the step's detail is on paper below, and the action is
pinned. On a wide window the stage and the detail sit side by side. A breach covers the whole screen in the wash of
the zone the heart rate is in, or the danger tone when the ceiling ended the session.

**One of each.**

| Thing | The one | Its rule |
| --- | --- | --- |
| Ring | `TrainRing` | Arcs with gaps; a sweep for time, an arc a set, an arc a move. Nothing else in Train is a ring. |
| Session shape | `TrainStepStrip` | Segments by share of time in phase hues; with progress, what is done is solid. |
| Session state | `TrainSessionMark` | Rest, planned, today, done, partial, skipped, owed: told apart by shape as well as hue. |
| Card | `TrainCard` | Surface with a line rim, radius `DialRadius.card`; with a hue, that hue's wash and no rim. Cards do not nest. |
| Notice | `TrainNotice` | A tile that states something and may offer one action; never a card, never stacked. |
| Inbox row | `TrainInboxRow` in `TrainRows` | A round mark, what it is, a line of detail, the one action's word. Without the word, a settings row. |
| Button | `TrainButton`, `TrainRoundButton` | One filled button a screen (60 pt, the phase's hue in the player, flare for Start, else ink); outline for the second; quiet for the rest. |
| Stepper | `TrainSnapStepper` | Steps through a list of values and can show nothing else; drag, tap or the two buttons; compact inside a row. |
| Choice | `TrainChoiceChips`, `TrainScale` | Named answers as pills (one or many is the caller's rule); a one-to-five level as numbered discs. |
| Number and title | `TrainNumeral`, `TrainCountUp`, `TrainStat`, `TrainStatRow`, `TrainTitle` | The numeral rule above; stats side by side at one height; one title a screen. |
| Tag | `TrainTag` | A small word on a hue's wash; `TrainTag.zone` for "Z3". |
| Measure | `TrainMeter`, `TrainRangeBar`, `TrainZoneBar` | Progress toward something; a value against its range and ceiling; time in each zone. |
| Sequence | `TrainMoveSequence`, `trainMoveArcs` | The moves of one timed step: the ring's arcs and the list under it. |
| Live | `TrainLiveDot`, `TrainBreath` | Data arriving now; a rest. |
| Celebration | `TrainBurst` | Once, when a session ends. Medals keep their own award moment. |
| Icons | `TrainGlyph` through `TrainIcon` | 24-unit stroke glyphs beside `DialGlyph`; no Material icons. |
| Load picture | `TrainLoadGlyph` | A handle with its plates, in the loads editor. |

Kit widgets take every colour from the theme (no hue is passed as a literal; `test/theme_test.dart` covers the
folder), read out as one thing to a screen reader where they are one thing (the ring, the strip, a meter, a stepper
as a slider), and keep 44 pt targets (a smaller round button is hit over 44 pt); the one exception is a dense chip
inside a row, 36 pt high.
