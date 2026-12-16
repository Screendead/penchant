# Navigation, Today, Trends, the split view, reduce motion, note search and Your year

**Navigation.** `main.dart` gates on `userProvider`: a user → `Homepage`, an error → `AuthStateFailure`, no event yet
→ `AuthStateLoading` (so a restored session never shows sign-in first), a null user → `Authenticate`. `generateRoute`
maps path segments to a page through `routePage`, a pattern `switch` (`/vices/:viceID/edit`,
`/vices/:viceID/activities[/:activityID]`, ...); anything else is `NotFound`. Only the vice forms (add or edit) open as
fullscreen dialogs; an entry's route opens its editor as the amount sheet (`ViceActivityEditorPage.route`, a
`ModalBottomSheetRoute`), so deep links and bead taps both reach it by name. On a user change `MyApp` pops every pushed route, since swapping `home` alone
leaves the old session's pages on the stack.

**The shell** (Jack, 2026-12-10, round 26 design B; places reframed in round 28 so food and the training plan are each
one tap away). `Homepage` holds the app's four places, `TrainPlace`, in this order: Today, Training, Food and Coach, with
the one Log button. Training (`TrainingPlace`, `lib/train/home/training_place.dart`) is the plan and the progress against
it, two views under one name (`TrainingTabs`, `trainingViewProvider`, reset with the person), each built when first shown
and then kept mounted offstage and inert as the places are; `/train/plan` and `/train/progress` open it on one, and
`TrainActions.go` opens it on the plan. Food is `FoodPage` given the shell: the same page as before, framed by
`TrainScaffold`, its tab and day held by `foodViewProvider` so that `FoodPage.open(context, ref, day:)` (Today's line,
an older build's meal mark) shows the place on that day; `/train/food` hands over to it. It shows and edits and adds
nothing: logging stays with the Log button and the coach. Under its day comes "Eating to match" (`EatingPage`) once
Train is set up. A coming view of Food (the coach's meal plan, the kitchen) is a `FoodTab` with its arm in
`FoodPage.build`; the chips' even row holds three tabs on a 320 pt phone, so with more they need `even: false`,
which wraps. Four places keep the bar's slots as wide as before, which is what lets
it read on a 320 pt iPhone and at the largest text. `TrainScaffold.tabs` puts a place's views at the top of its scroll.
Below `trainWideFrom` (840 pt) they are a bar with Log in its middle, between Training and Food
(`PlaceBar`, `lib/widgets/place_bar.dart`); from there a rail down the left (`PlaceRail`) with the Penchant menu over
the places, Log under them and Settings at the foot: icons with their names at 80 pt wide, without them on a phone on
its side, and in full at 196 pt from a 1100 pt window. **Settings** has one way in: below 840 pt the gear
(`SettingsGear`, `SettingsGear.openKey`) at the right of every place's top bar, Today's (`TodayHeader`) included, since
the bar's slots are full; from 840 pt the rail's foot, which is on every place, and the top-bar gears go. The Penchant menu
has neither Settings nor Habits: what it keeps is Insights, Search, Chapters (while Settings › Preview › Chapters is on),
Ask and Letter (each while on) and the sync line.
`Settings` (`lib/settings.dart`, `/settings`) is one page of sections, each row opening a page
or acting in place: Account; Habits (your habits, Reminder, Calendar tag suggestions on a Mac); Training, its pages
listed in place (`trainingSettingsRows`: Kit and loads, Schedule, Units, Watch, During a session, About you, Programme,
Start the programme again; `/train/settings` opens Settings); Food (`foodSettingsRows` in `lib/settings_food_rows.dart`, hidden while
empty: Settings > Household joins there); Claude (Coach, `TrainCoachSettingsPage`, and Claude in your journal,
`ClaudeSettingsPage`, `/settings/claude`); Privacy and data (export, report, backup, recovery key, sealing); App (App
lock, Appearance, Reduce motion, About); Sign out. Account holds sign-in, profile and delete; export, backup and the
recovery key are only under Privacy and data.
Links elsewhere go straight to the section: the coach's "Coach settings" to Coach, Today's "Your days" to Schedule.
`test/one_settings_render_test.dart` renders it and two sections, and fails on an overflow at 320 pt and 3.1x text.
The place shown is ink on `surface2`, since Train's pink belongs
to training. `trainPlaceProvider` holds the place and resets with the person. A place is built when first shown and then
stays mounted offstage with its state and scroll, its tickers off and its focus excluded, so anything in one that must
wait for the screen checks `TickerMode` as well as `ModalRoute.isCurrent` (the coach's voice and photo drops do). Today
is mounted from the start, since it answers notices. A switch (`PlaceMotion`, `lib/widgets/place_switch.dart`) lasts
`DialMotion.placeSwitch` (240 ms): the place left stays painted under the new one, with its tickers, focus, pointer
and semantics already off, then goes offstage; the new one has all four from the first frame. It fades through (out by
35%, then in rising 8 pt). A theme with its own place transition (every skinned theme: `SkinPlaceTransition`) plays that
instead and this one stands down, except under reduce motion, where skins play none. Under reduce motion the new place
fades in over the old in 150 ms and nothing moves. The bar's and
the rail's pill is one shape that slides between the two slots (`_PillTrack`, measured from the slots at the switch),
under reduce motion two pills that fade. `test/place_switch_test.dart` holds the inert old place;
`test/place_switch_render_test.dart` writes stills and frame sequences. `/train`, `/train/plan`, `/train/progress`, `/train/food` and `/train/coach` are
`TrainPage`, which draws nothing, hands its place to the shell and takes itself off the stack; code that goes to a place
calls `showPlace` (`lib/train/home/train_place.dart`), which closes the pages over the shell but never a session under
way. `TrainPage.isHome` is true of the shell's own route alone. `TrainHost` (`lib/train/home/train_host.dart`) answers
what training asks of the shell. Logs from the button, the keys (`HabitKeys`: Cmd-1 to Cmd-9 on any place) and the Mac's
Log menu go through `TodayLogTarget`, which Today registers on; a bead flies only while its dial is in sight.

**Today.** `ViceTracker` is Today, top to bottom: the menu and the day picker in one row that stays; the Day Dial; the
day's line; while Mood is on, the day's feelings (`MoodDayLine`, `mood.md`); a tally row per unarchived habit (`TallyRow`); the day's note; on today, in a household of two, Tonight; the
session card; and Trends' strip. A tile
shows the day's total and logs nothing (Jack, 2026-12-11, round 27 call 1B: one way to log, the Log button, plus the
coach): a tap opens the habit's entries (`/vices/:viceID/activities`), each opening the one editor; a long press (a
secondary click on the Mac) offers Urge and, on an iPhone, Night out. A past
day shows its own figures, meals and sessions. With no habit the hub keeps to the time and one tile offers to add one;
with Train never set up the session card is one quiet line into Training. `DayLine` (`lib/train/home/day_line.dart`) is the
energy, protein and caffeine the day's meals give, opens the Food place on that day, and is not there when nothing is
logged. `TodaySession` (`training.md`) is the card. Training and the food log reach Today through `trainHomeProvider` and
`foodDayProvider`; without the journal key both say nothing.

**Tonight** (`lib/household/ui/tonight_card.dart`, `lib/household/tonight.dart`) is the household plan's dinner today
(none only the children eat), the same card on both members' phones: the time and dish (a tap opens the recipe), who
said they'll cook it (`PlannedMeal.cooks`, by the other member's chosen name from their summary) or who made it and
when (`made`), the children's portions, and up to three kitchen items whose use-by falls within two days (a tap opens
the kitchen). Nothing outside an open household of two, on another day, with no dinner planned, or while the plan or
kitchen loads. Its one action writes who cooks ("I’ll cook", "Not me", "Leave it to" the other member), with Undo:
`setCooks`, one transaction on the sealed plan that changes only that meal's `cook` and writes nothing when the meal
is already cooked, gone or unchanged. A transaction never queues, so offline the button is off and the card says it
needs a connection; a failed save says so in a snackbar. Nothing new is stored or leaves the device. Marking it cooked
stays with the coach's `cooked` tool, which also takes the meal's uses off the kitchen.

`DayDial` (`lib/widgets/day_dial.dart`) is a 24-hour face with a bead per entry at its local wall-clock time. On its rim,
in ink because colour means habits, `RimMark`s: a dot for each timed meal holding something with no bead of its own
(`mealMarks`; a tap opens the meal's one editor, `changeMealFood`, or the Food place on its day for one an older build logged), and an arc for each session at its time and length, hollow until it is done (`sessionMarks`), filling in
when it is. While Mood is on, outside the rim, a petal per feeling of each mood log in its family's colour (`RimMark.mood`, `mood.md`). A session's arc is drawn at least 12 minutes long and stops at midnight; dots move apart only as far as
they need to be told apart, and one eaten during a session is cut out of its arc. Each mark is a `Semantics` button, a
tap goes to whichever bead or mark is nearest within 44 pt, and marks pop in with the sweep as beads do. The beads of one
meal item's entries at one minute (`DialEntry.event`, from `eventBookProvider`) stack outward at one angle, touching, and move as
one (`stackTracks`); the innermost carries the time. Dial geometry is pure functions in
`lib/data/dial_layout.dart`: angle from the wall-clock minute (a DST day's 15:00 sits at 15); bead radius
7.5·√(quantity ÷ typical) clamped to 5–14, typical being the habit's stored typical (Server side, `server.md`) or else the median
of its entries that day; a habit's later entries in one hour step out to the other tracks; neighbours on a track move
apart along the arc, never off it. The dial's side follows the window, never the space a keyboard leaves
(`ViceTracker.dialSide`).

The Log fan (`LogButton`, `lib/widgets/log_fan.dart`; geometry in `lib/data/fan_layout.dart`) is the app's one way to log,
beside the coach. It has up to eight wedges: the habits, More when they do not fit, Workout in ink while Train is set up
(`trainHomeProvider` has a value), Weight in ink once a training profile exists (`showWeighInSheet`, `food-and-kitchen.md`
Weigh-ins), Mood in ink while the Mood preview switch is on (`showMoodSheet`, `mood.md`), then Food in ink, which opens
`showFoodSheet`; Say it is the hub, about now or, under its own switch, earlier
days (`claude-features.md`). Under a skin with no curves (`skinSquare`, Terminal) the wedges' inner edges are chords and
the hub is the fan's polygon on their inner corners, so its side is their line; hub and wedges each take taps only
inside the shape they paint (`wedgePath(straight:)`). Weight takes a wedge rather than a place in a sheet: a wedge is one tap, and the eight still
leave five for habits beside Workout and Food (four and More past that). With Mood on as well, three habits and More. Workout opens `WorkoutSheet`
(`lib/train/home/workout_sheet.dart`), which offers what Train's home already does (`TrainActions`): each of today's
sessions still to do, to start or mark done without the player; an owed one to make up; the movement snack while the
plan has snacks; and, with nothing planned today and the coach usable, "Log a workout done", which opens the coach ready
to type. With nothing to offer it goes to Training's plan. A hold on Log, on a habit's wedge or on More, and the urge sheet's "had
one", all open the amount sheet through `TodayLogTarget.hold`, which Today registers. Over a button at the foot of the
screen the fan opens above, beside one in the rail (`fanPlace`). With no habit, no Workout and no Weight wedge, Log opens
the food sheet at once. The Watch, the widgets, Control Centre, the menu bar, Siri and the daily notification's "Log
something" stay: each is the same button on another device.

Face, hand and beads are `CustomPainter`s; each bead is also a `Semantics` button opening its entry's editor,
and a pointer tap goes to the nearest bead within 44 pt. Above 48 entries a day (`DialFace.mergeAbove`), each hour
with more than one becomes one `HourArc` on the first track, split by habit in proportion to entry count and labelled
with its count. `layoutBeads` holds arcs still and pushes the hour's lone beads clear (a bead wider than the gap
between two arcs overlaps both). Tapping an arc opens the entry nearest the tapped time; to a screen reader it is one
button naming the hour and each habit's total that opens the hour's latest entry, with one custom action per entry.
The dial is one `Semantics` node labelled `DayDial.summary` (day, each total, first and last entry times). Motion
follows `DialMotion`: a day change contracts the beads, then a hand sweeps round and each bead springs in as it
passes; a logged bead flies in from the `+` or wedge via `beadArrivalsProvider`; an edited one travels round the rim to its
new time, starting on the first frame the dial draws (the editor sheet leaves it ticking, so behind the sheet); a pending bead's dashed rim turns
until it syncs; under `MediaQuery.disableAnimations` all of it is a 150 ms fade, so
widget tests of pending entries cannot `pumpAndSettle` with animations on. The hand and hub clock show the minute: a
one-shot timer to each minute's turn moves them, none runs while `TickerMode` is off (a place or page over Today), and
an app resume reads the clock at once, since iOS holds timers while the app sleeps. The day change itself comes from
`todayProvider`, not this timer (`test/day_dial_clock_test.dart` counts both). Day navigation is `DayPicker`
(`lib/widgets/day_picker.dart`): arrows, a sideways swipe on the dial, and the date pill's `CalendarSheet`; no oldest
day, no future one. Habits list oldest first everywhere, the order colours are given in, so Today reads
`viceListProvider` as well as the unarchived list and tests override both (`habitOverrides`, `test/fakes.dart`).

Trends is a strip at the end of Today (`TrendsStrip`, `lib/trends/`): the chosen habit's sparkline under the sheet's
handle. A tap, or a pull up once the page is at its end, puts `TrendsSheet` over Today, a `DraggableScrollableSheet` that
rises from where the strip is and is taken away once it is back there. It shows that habit over 7, 30 or 90
days or a year, by day or by week (counted back from today, range rounded down to whole weeks: `r4-weekly` B, so 30
days shows 28 and no week is short), a moving average (stepper up to 30 buckets, starting at 7 days or 4 weeks), the
range's total, average and peak, when in the day it happens, and an average week as a weekday-by-hour grid
(`weekdayHours`: each weekday averaged over how often it falls in the window). That arithmetic and the chart's axis
scale and label spacing are pure functions in `lib/data/usage_series.dart` and `lib/data/chart_scale.dart`. Chips list
habits in use oldest first, then archived ones marked "· archived", so the default is never archived. Compare, after
them, adds a row of chips to draw up to `TrendsSheet.maxCompared` (3) other habits over the chosen one: thin lines of
their totals under the same average, on one count axis whatever their units, named in the chart's summary, readout and
legend, kept in page storage with the habit. A priced habit adds a Count/Spend switch that charts its totals times
its price, axis and readouts in its currency, with no compared lines (their units and prices differ); a habit with a
strength adds Units (`TrendsView`; the chart takes a `TrendsScale`, money or strength), likewise without compared lines
or the line. On iOS a Health
chip, once on, watches `healthStateProvider` (never before, as it reads Health) and offers each Health measure with
values in the range and a numeric `metricCopy` (not mood); the one picked is a dashed line under the habit's, each
bucket the mean of its days (`bucketHealth`, `lib/data/trend_breakdowns.dart`; a gap where Health has none; sleep on
the day the night ended), scaled to its own low and high, named in the summary, readout and legend; only its id is
kept. What set it off (`TriggerBars`, `lib/trends/trigger_bars.dart`) splits each bucket's tagged entries by
top-level trigger area (`triggerShares`: an entry in several areas counts an equal part to each, free text as Own
words; with more than four areas, the three heaviest plus Other), sharing the chart's cursor, adjust and arrow keys. It reads the range through the graph query alone, one per habit drawn
(hour profile, week and stats come from the same entries), builds its panel only once it leaves the strip, and a tap on a day point opens that day's dial, read-only tallies and any urges noted that day in the sheet (`TrendsDay`). The chart is one
`Semantics` node labelled `TrendsChart.summary`, valued with the cursor's readout; arrow keys and a screen reader's
adjust move the cursor, Enter or activate opens its day. fl_chart paints titles outside the widget tree, so tests read
them from the chart's data. The open sheet covers Today, which takes no focus and is not read out; the bar stays.

**The habit's line on the chart** (`HabitLine`, `lib/data/habit_line.dart`; sealed `lineAmount` and `linePeriod`,
`data-model.md`). A habit's own line is an amount a day or over 7 days; a missing or out-of-range half reads as no line.
`TrendsSheet` draws it only on the count view (not Spend or Units) and only when the chart's buckets match its period:
a day line on the by-day chart, a week line on the by-week chart; otherwise a note says which view shows it
(`lineElsewhere`). It is a dashed horizontal line labelled "your line N" (`TrendsChart._lineMark`); the axis grows to
hold it. The "Over your line" tile takes the peak tile's place and counts buckets whose total is over the amount
(`TrendsChart.overLine`, strictly greater), and the chart's summary says the same. Nothing changes colour or alerts.

Beside the rail, from `ViceTracker.splitWidth` (760 pt, so any window of 840 pt but a small phone on its side), the same
`ViceTracker` state lays out a split view: Today's column (`ViceTracker.splitColumnWidth`) beside `TrendsSheet.pane`, the
panel always open with no strip or Close, whose day points move Today's dial via its day picker instead of opening
`TrendsDay` (and announce `TrendsSheet.shownOnDial`, since a screen reader's focus stays on the chart). Strip, sheet and
pane share one `PageStorage` entry: a resize across the split keeps day and habit (the chart's cursor resets). Left and Right
step Today's day (`_stepDay`, from state, so presses within one frame each count) via a `CallbackShortcuts` around the
whole split view, or around Today alone under the sheet; the chart's own `Focus` takes them first. The Mac window
opens at 1200×780 (`r8-mac-window` B) to show the split view, minimum 390×600, frame saved as `MainWindow`
(`macos/Runner/MainFlutterWindow.swift`). On Quit the app delegate hides every window at once; Dart answers the exit request once every write
is acknowledged or after 3 s (`lib/writes/quit_when_synced.dart`), and the process exits half a second after that
rather than wait out Flutter's and Firebase's shutdown (it took seconds). Widget tests run at 800×600 (phone layout); `test/trends_sheet_test.dart`
resizes the view to 1200 pt to reach the split. The e2e suite follows whichever layout it gets
(`splitLayout`, `integration_test/support.dart`).

Reduce motion (Settings: Follow system / Reduce / Full, `reduceMotionProvider`) reaches widgets through
`ReduceMotionScope` (`MaterialApp.builder`, overriding `MediaQuery.disableAnimations`) and the framework through
`PenchantBinding` (`lib/design/motion_binding.dart`, made first in `main()`), whose `MotionOverride` resolves
`SemanticsBinding.disableAnimations`, which every default `AnimationController` (sheets, dialogs, implicit animations)
scales its duration by; the scope sets it on build.

The shell's `PageStorage` bucket keeps Today's day and the Trends selection across rebuilds. Both read
the current day from `todayProvider`; Today follows it unless the user picked another day, and a log (always now)
returns a past day to today. Entry times go through `EntryTimeField` (`lib/widgets/time_dial.dart`) in the amount
sheet and the editor: a mini `TimeDial` (the day's other entries faded, a knob snapping to 5 minutes, clamped to now on
today; a slider to a screen reader, arrow and page keys) over an `EntryTimeController`, whose null time follows the clock
so an untouched new entry is logged at the moment of saving, to the second. The day under the dial opens the
`CalendarSheet` to move the entry to another day.

**What's still in you** (`lib/body_load/`, a Settings › Preview switch, off by default; `preview.inYourSystem` and the
bedtime `preview.inYourSystem.bed` in shared_preferences, kept across sign-out). While it is on, today's dial gets
`DayDial.underlay`, a `BodyLoadBand`: for each unarchived habit with a strength, a translucent band in its colour inside
the rim, on its own scale per habit: caffeine from radius 119 inward, at most 17 units, and alcohol in its own lane
from 101 inward, at most 14, under the beads, so the two never overlap (`bandLayoutProvider`; `BandLayout.shared` puts
both in the caffeine lane, kept for the render test's comparison), the fast clearer's extent stronger, the slow
one's lighter beyond it, the middle as a line, and the hours still to come at half strength. It sweeps in from 00 over
1.4 s, or fades in 150 ms under reduce motion; it takes no taps and says nothing to a screen reader, so with the switch
off the dial is unchanged. `BodyLoadLines` under `DayLine` gives one line per habit with some still in you, opening a
sheet with the 24 hours around now. `lib/body_load/body_load.dart` is pure arithmetic: caffeine by the Bateman function
(absorption 4 an hour, half-lives 3, 5 and 7 hours), alcohol as one pool absorbed over 40 minutes and cleared at 10, 8
and 6 g an hour; an entry's mg or grams come from its own strength else the habit's (8 g a UK unit, as Trends counts),
and entries with none count nothing and are counted in the line. It reads Today's own day query, for today and
yesterday, and only while the switch is on and a habit has a strength; nothing is stored or sent.

**Note search** (`lib/notes/note_search_page.dart`, `/search`, from the Penchant menu and the Mac's Edit > Find,
Cmd-F, which `MyApp` hands `AppMenuBar` while someone is signed in and the app is not covered). It searches entry
notes, day notes and saved follow-up answers on the device, from the whole-journal read and `allDayNotesProvider`;
locked items are skipped and counted. Word search (`lib/notes/note_search.dart`, pure) folds case and diacritics
(`FoldedText` keeps each folded unit's span of the original for highlights), drops English stop words unless the
query is nothing else, lets a word of three letters or more match words it begins, and ranks every word (or the
query as written) above some words (more of them first), recent first within each; the page shows the first 100
(`NoteSearchPage.shownLimit`); results group by day and open
the entry editor or day note sheet by their routes. Meaning search (`lib/notes/note_meaning.dart`) asks
`ios/Runner/SentenceEmbeddingChannel.swift` (both Runners) for Apple's `NLEmbedding.sentenceEmbedding` in the
device's first language, embeds notes lazily in batches of 64, keeps the vectors in memory for the signed-in uid,
and adds notes matching no word from cosine 0.40, below every word match under "Close in meaning". It is off by
default behind a per-device switch on the page (`noteSearchMeaning`), shown only where the embedding exists.
`tools/note-search-trial.swift` measures both searches on made-up notes; keep its rules in step.

**Your year** (`lib/year/`, `lib/providers/year_provider.dart`). A row at the foot of Insights, beside Last week, from
December 1 to January 15 (`reviewYearFor`: this year through December, last year until the 15th) opens `YearPage`
(`/insights/year`): a swipeable run of cards, each one dial of the year in the Day Dial's grammar (January at the top,
months as spokes, quarters heavier, each day a stroke in from the rim scaled to the habit's 95th-percentile day, a
hand tip where a running year has reached). A cover with one ring per habit (oldest outermost), a card per habit
logged on at least `habitFloorDays` days (busiest and quietest month by daily average over that month's days in the
span, counted only with `monthFloorDays` of them), Training (the plan's sessions logged done, snacks excluded, from
`everySessionLogProvider`) and Weigh-ins (the year's first and latest, the rest as an ink line) when there is enough to
draw; no card is zero-filled. `buildYearSummary` is a pure fold; the journal comes from the same
`viceActivityRangeProvider(insightsRange(today))` key Insights reads, so opening it costs no second read. A journal
begun mid-year says "Since <day>"; nothing is stored or sent. The dial draws round once over 1.6 s when its card first
shows; under reduce motion it fades in over 150 ms (`AnimationBehavior.preserve`).
