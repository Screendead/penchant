# Mood: the record, the vocabulary, the palette, the preview switch

Built in stages behind a preview switch. This file covers what is built: the record, vocabulary, palette and switch;
the wheel and where moods show; prompts; notes; the coach's share; the Insights streams family (stage 2); and Apple
Health. The designs and the stage 2 and 3 contracts are in `docs/design/mood/`.

**The switch.** Settings › Preview › Mood (`lib/mood/mood_preview_settings.dart`), off by default, this device only
(`moodPreviewProvider`, `lib/mood/mood_preview.dart`, shared_preferences `preview.mood`; kept across sign-out like the
theme). Every mood surface watches it and is absent while it is off; it reads false until shared_preferences answer, so a
consumer watches it rather than reading it once at launch. It hides surfaces only: export, backup, restore,
account deletion and the server's orphan sweep cover `moods` whatever it says, and the coach's mood share (The coach,
below) keeps sending while it is off.

**The record** (`lib/data/mood.dart`). Collection `moods`, born sealed (`bornSealedCollections`, `moodContentFields`):
plaintext `ownerID` and `createdAt` (the device clock when logged, so an offline log still matches the window query;
for an unanswered prompt, when it came) and `sealed`, a field envelope. The server cannot tell a log from a missed
prompt. Inside, `kind` is `log` or `unanswered` (absent reads as a log; a kind this build does not know reads as locked
and is never resealed).
- A log (`MoodLog`): `feelings`, up to two, each `family` (always), `strength` 1 to 5 (from a touch's distance from
  the centre; absent for a pick by keyboard or screen reader), `word` (a flat vocabulary id) and `touch`
  (`{x, y}`, where the finger lifted as a fraction of the wheel's radius, y up, three places); `cantSay` (then no
  feelings); `span` `now` or `today` (Apple Health's momentary emotion and daily mood) with `day` (`yyyy-MM-dd`) for
  `today`, since an evening log after midnight describes the day before; `about`, up to 12 of `work`, `people`,
  `body`, `food`, `sleep`, `training` and `habit:<vice id>`; `via` (`wheel`, `entrySheet`, `checkIn`); `prompted`, with
  `promptKind` (`entry`, `checkIn`), `promptedAt` (epoch ms) and `odds` (0 to 1, the chance the prompt was shown then)
  when asked. The enums also name `via` `coachAsked` and `sayItLater` and `promptKind` `coach`, reserved: nothing in
  the app or server writes them, and Insights and the history only read them (`streams_from.dart`, `mood_marks.dart`); `activity`, the habit entry it was made
  from; `vocab`, the vocabulary version; `zone`; `note`, what was going on in the person's own words (absent when
  none; Notes, below).
- An unanswered prompt (`MoodMiss`): `promptKind`, `promptedAt`, `odds`, `zone`.
- One document per prompt: a prompt's id is drawn when it is scheduled (`TrackerWrites.newMoodID`), and its log or its
  silence is written at that id, the silence only once it can no longer be answered.
- Parsers never throw, and a reseal here loses nothing a later build stored: ids stay strings, so a family or word
  this build does not know survives; unknown keys, and a `span`, `via` or `promptKind` value this build cannot name,
  are kept (`MoodContent.rest`, `MoodFeeling.rest`) and written back over its own; feelings past two are kept as
  stored until the feelings are changed here. Every stored name is pinned by `test/mood/mood_record_test.dart`.
- Rules (`firestore.rules`, `moods`): owner only; on create exactly `sealed`, `ownerID`, `createdAt`; an update changes
  `sealed` alone (a word, about tags or a second feeling added after the lift saved it); delete is Undo. Tests in
  `tests/firestore-rules/rules.test.js`.
- Writes: `TrackerWrites.recordMood`, `updateMood` (the whole envelope again; pass the log as read so its zone and
  unknown keys survive), `deleteMood`, `recordUnansweredMoodPrompt`, each settled through `rejectedWritesProvider` by
  the caller; faked in `test/fake_writes.dart`.
- Reads (`lib/providers/mood_provider.dart`): one query shape, `ownerID` and a `createdAt` window newest first (index
  `moods`: `ownerID` asc, `createdAt` desc; firebase.google.com/docs/firestore/query-data/index-overview).
  `moodRecordsProvider(window)` every document, `moodsProvider(window)` the logs by `createdAt`,
  `dayMoodsProvider(day)` a local day's logs (by `Mood.dayKeyOf`: the query reaches into the next morning for a "today
  overall" log written after midnight; anything placing logs on days, petals or history, goes by `dayKeyOf`),
  `moodDayWindow(day)`, `moodLogsOf`, `moodsOfDay`.
- Backup and restore carry it like check-ins; restore renames the entry id and `habit:` tags inside the envelope as it
  renames entries and habits (`_Renames.mood`, `test/restore_test.dart`). The export adds `penchant-moods-<date>.csv`
  (ids as stored, the feelings in words) and a `moods` array.

**The vocabulary.** `docs/design/mood/vocabulary.json` is the source: 7 families, 118 words, hand-set pleasantness and
energy, and the habit entry sheet's old Feeling tags mapped onto it. `tools/mood-vocabulary.py` writes
`lib/mood/vocabulary.dart` (checked in; `--check` says whether it is stale); `lib/mood/mood_vocabulary.dart` looks ids
up and reads an old `feeling/<tag>` trigger as `(family, word)` (`moodOfFeelingTag`). `test/mood/vocabulary_test.dart`
pins every family and word id forever (a literal list: add, never remove), checks the Dart against the JSON and that
every Feeling tag maps onto it. Change a label freely; never an id.

**Display** (`lib/mood/mood_display.dart`): `moodFeelingDisplay` (family and word labels, strength in words, the
family's colours), `moodLogDisplay(context, log)`, `describeMoodLog` ("Anxious, very and Tired", or "Can’t say").

**The palette** (`lib/design/mood_palette.dart`, `MoodColors.of(context)`). Each family has a hue and a soft chroma in
OKLCH from the prototype's tints; each theme's colours are worked out from its own palette, moving only lightness (and
chroma where sRGB cannot hold it) until the floors hold: `fill` 3:1 on bg, surface and surface2 (dots, marks, the
touched band), `ink` 4.5:1 on those and on `wash` (the family as text), `wash` the wedge's ground with the palette's
text at 4.5:1. A new theme needs nothing here. `test/mood/mood_palette_test.dart` holds every theme in every
brightness to those floors, keeps every fill and ink at least 0.06 in OKLab from every habit colour and ink (habit
colours mean habits only), and the families 0.03 apart.

**The wheel** (`lib/mood/mood_sheet.dart`, `lib/mood/mood_wheel.dart`; the prototype is `proto-e.html`). Opened from a
Mood wedge in the Log fan while the switch is on, or by `showMoodSheet(context, opening:)`: `MoodOpening()` for the
person's own log, `MoodOpening.prompted(moodID:, prompt: MoodPrompt(kind:, at:, odds:), via:)` for a prompt (the log
lands at the prompt's id), `MoodOpening.forEntry(activityID:, viceID:, at:)` from a habit entry (linked, about its habit, and written at the
entry's time `at` rather than when the finger lifts).
It returns `(id, log)`; `log` is null when nothing was left saved, so a prompt's caller writes the miss at `id`.
- Seven wedges, one a family in vocabulary order clockwise from 12 o'clock (the first straddles the top), never
  re-laid-out. Geometry is pure in `lib/data/mood_wheel_layout.dart` (`MoodWheelShape`), the prototype's proportions on
  its 300-unit box: rim 148, hub 39, five strength bands between, 14 of slop past the rim. One touch is claimed on
  landing (`_WheelTouch`), so the sheet never scrolls under it; lifting on the wedges picks the family by angle and the
  strength by distance, lifting in the hub or past the slop cancels. `touch` stores where it lifted. Under a skin with
  no curves (`skinSquare`, Terminal) the wheel is a heptagon and strength runs along each wedge's middle. Each wedge is
  dressed as the skin dresses a Log fan wedge (`SkinPart.fanTile`, label `mood`); colours are `MoodColors` only.
- Keyboard and screen reader: each wedge is a button picking its family with no strength and no touch.
- The rules of a change are pure in `MoodCapture` (`lib/mood/mood_capture.dart`): a pick corrects the active feeling
  unless "+ Mixed" is armed (then it adds a second; two at most), a correction in the same family keeps its word, "Can't
  say" clears the feelings, every change can be undone back to the empty sheet.
- Lifting saves: the first answer writes the log (`recordMood`, the device's zone stamped then and kept), each later
  change reseals it (`updateMood`), undoing back to nothing deletes it. About tags and "Today overall" wait for an
  answer. Done only closes; the sheet has no drag-to-close and no tap-outside close, and a back gesture or Escape is
  Done. "Today overall" stores `day` as `lateDayOf` (before 05:00 it is the day before, as a late use is).
- The header holds the title, or the last change and Undo in its place; it, the controls and the feelings row keep one
  height at a given text size, so the wheel never moves as a log fills in. Text is held to 2x in the sheet, 1.5x in
  the header, 1.3x on the wedges; the hub's two words do not scale (the header and the feelings row say the same).
- About tags stop at `maxMoodAbout`.
- Word chips (`lib/mood/mood_words.dart`): the person's three most-used words in the active family over the last 90
  days (`moodWordUsesProvider(openID)`, one `moodsProvider` window fixed for the day, leaving out the log the sheet
  has open so a pick never reorders its own chips), ties in vocabulary order, then the
  current word if it is not among them, then "All <family> words". With no history only the last shows. The word
  sheet has a row per everyday word, finer words as chips on it, rows ordered by use of the row's words.
- Tests: `test/mood/mood_wheel_test.dart` (touch to record, undo, mixed, can't say, chips, keyboard, what is written,
  the fan's slots); renders in `test/mood/mood_wheel_render_test.dart`, which fails on overflow at the largest text.

**Where moods show** (stage 1, part 3; every surface here is absent while the switch is off, and nothing is queried
then: Today watches `dayMoodsProvider` only through `moodsShownOn`).
- **Petals on the Day Dial** (`lib/mood/mood_dial.dart`, geometry in `lib/data/mood_petals.dart`). A log about now,
  made on the day shown, is a `RimMark.mood`: one petal per feeling outside the rim at the minute logged, in the
  family's `fill` (never a habit colour), its length by strength (`MoodPetal.lengths`; none: the middle), "can't say" a
  hollow petal in ink. Petals start at 130, clear of the meals' and sessions' halos, and stop at 147, or at 140 within
  0.2 rad of a numeral so 00, 06, 12 and 18 stay whole. Neighbours move apart along the rim only as far as they need,
  the circle cut at its widest gap so 23:59 and 00:00 are neighbours (`layoutPetals`). They pop in with the sweep,
  fade under reduce motion, are each a `Semantics` button ("Felt anxious, quite at 09:10") and take the dial's tap like
  any mark; a tap opens `MoodLogSheet`. A log about the day overall has no minute, and one written after midnight
  about the day before would sit at the wrong end of it, so neither is a petal: both read in the line under the dial.
- **The line under the dial** (`MoodDayLine`): the day's last three logs as time, petal and words ("Overall" for the
  day), "+n" for more, or "How you’ve felt" with none; it opens the history on that day. Hidden with the switch.
- **The mood history** (`lib/mood/mood_history_page.dart`, `/mood`; from the line and from a row on Insights' last card): the
  last 30 days from `moodRecordsProvider` (reaching one day past today, placed by `dayKeyOf`). A week strip (petals per
  day; a tap brings that day's list into view), a pleasantness-by-energy map (each feeling at its word's hand-set
  place, else its family's, jittered by its id; the last 7 days full colour, older ones faded; unknown ids and "can't
  say" have no place), plain counts before habits (`moodsBeforeHabits`, `lib/mood/mood_counts.dart`: for each habit,
  the logs about now named in the two hours up to one of its entries or linked to one, each log once per habit, read from the
  same 30 days of entries through `viceActivityRangeProvider`; no claim that one led to the other, and nothing leaves
  the device), then each day's logs. A row opens `MoodLogSheet`: each feeling's word (the family's middle-ring words,
  More for the rest) and strength, what it was about (the fixed tags and the habits, an archived habit's tag kept),
  Save (`updateMood` on the log as read, `copyWith`; a strength changed here drops the touch, which would now say
  otherwise) and Delete with Undo (`deleteMoodWithUndo`: Undo is `recordMood` at the same id and `createdAt`). Writes go through `lib/mood/mood_writes.dart`, settled through
  `rejectedWritesProvider`; a missing key or an oversized log says so in the bar.
- **The habit entry sheet** (`lib/mood/entry_mood.dart`, through `AmountFields`). With the switch on, the trigger
  pickers (the sheet's, the editor's and What was going on?'s tags panel) offer no Feeling area and no Feeling chips;
  the tree keeps the node, since stored entries, Trends' trigger bars, Insights, the note reader and the export read
  it. An old entry's Feeling tags show under "How you felt" as the words they map to (`moodOfFeelingTag`), with no
  remove, and are written back as stored whatever else changes. "How did you feel?" opens the wheel as
  `MoodOpening.forEntry` (linked by `activity`, about the habit), which writes as the finger lifts, stamped with the
  entry's time as the sheet shows it, so its petal sits by the entry's bead; the field shows the linked log
  (`entryMoodProvider`: the day before the entry to the day after; an entry later moved further loses sight of its
  log and offers the wheel again), a feeling taken
  off updates or deletes it, and Change feelings opens `MoodLogSheet` on it, since the wheel starts empty. A new
  entry's sheet takes the logs the wheel wrote back out if the entry is never recorded, and Undo log takes them too;
  deleting an entry later leaves its feelings, which stay true. The sheet opens the wheel through
  `moodSheetOpenerProvider` (`lib/mood/mood_wheel_seam.dart`), which tests replace.
- **Placeholder views** (`lib/mood/mood_view_placeholders.dart`): under the history's Journal row, "More views" lists
  Calendar, Before and after, Your notes and Month in review, each opening a "Coming in a later build" screen that
  says what it will show (Your notes links to the Journal). Replace a screen with the real view; the "before each
  habit" section stays.

**Prompts** (`lib/mood/mood_prompts.dart`, settings `lib/mood/mood_prompt_settings.dart`). Under Preview's Mood switch
while it is on: "At habit logs" every time, about 1 in 3 (drawn afresh at each log, `drawEntryPrompt`) or never
(`moodAtEntriesProvider`, default about 1 in 3), and "Check-ins" off, once a day, a few a day (3) or every waking hour,
which is the random check-ins' own pace (`CheckInFrequency`, `urges-and-check-ins.md`), so a mood prompt is the
wheel after the urge question is answered and no new notification exists. Turning Mood on offers check-ins when they
are off (`offerCheckIns`). Beside them an estimate of when findings could show: prompts a week (logs in the last 7
days at the entry odds, plus check-ins), 60% answered, against 150 answered, never under 6 weeks
(`moodFindingsEstimate`); a guess, and labelled one.
- The app's root sets `moodWheelOpenerProvider` to `openPromptedMoodWheel` (`lib/mood/mood_wheel_seam.dart`: the
  wheel opened `MoodOpening.prompted` at the prompt's id, an entry's about its habit and linked to it); it is null in
  tests that set none, and `moodPromptsActiveProvider` (Mood on and a wheel to open) gates every prompt. An entry
  recorded with feelings from its own sheet is not prompted again.
- Odds: an entry prompt stores 1 or 1/3; a check-in's mood prompt stores the chance its minute was the one drawn in
  its block of the window (prompts a day over the window's minutes), since the draw is uniform within each block.
- The ledger (`MoodPromptLedger`, shared_preferences `moodPrompts.ledger`, this device, forgotten at sign-out) holds
  each prompt asked or due and not yet settled: kind, its own mood id, when asked, until when it can be answered, odds
  and, for a check-in, the check-in's id. A check-in's mood id is drawn when the check-in is drawn (`CheckIns.syncMood`
  keeps the ledger matched to the check-ins waiting, and to Mood turning on or off), never in the notification's
  payload; it can be answered until the end of its day (late answers count, as the check-in's do; the log keeps its own
  time), or until the check-ins are withdrawn. An entry's is answerable only while its wheel is open.
- Flow: a log made in the app (`logOne`, the amount sheet) calls `askMoodAfterLog`; a check-in's answer calls
  `askMoodAfterCheckIn`. Either sets `pendingMoodPromptProvider`; Today opens the wheel once signed in with a key
  (`openPendingMoodPrompt`), passes the request (`MoodPromptRequest.asked` stamps `prompted`, `promptKind`, `promptedAt`, `odds`, `via`,
  `activity`), and closes the prompt when the wheel closes.
- Silences: Today sweeps at open, when the key loads and on each resume (`sweepMoodPrompts`). A prompt past answering
  whose wheel is not open is written as unanswered at its id unless something is already there. That is read by the
  one query the rules allow, `ownerID` and `createdAt` from the earliest due prompt (`TrackerWrites.moodIDsSince`,
  server then cache), since a get of a missing document is denied; when neither answers they wait. Nothing touches
  Firebase while nothing is due, and the query runs outside the ledger's lock. Tests:
  `test/mood/mood_prompts_test.dart`.

**Notes** (Jack, 2026-12-16: "a free-text input to record what was going on/an explanation for later? like a
journal?"). A log may carry `note`, the person's own words, optional and never asked for.
- Stored inside the log's envelope like every other field (`moodContentFields`); the `moods` rules allow only
  `sealed`, `ownerID` and `createdAt`, so a note cannot be written in plaintext and no rules change was needed. The
  sheets cap it at `maxMoodNoteLength` (2,000 units, a day note's) and `moodNoteError` refuses one whose log would
  pass `maxSealedJsonBytes` (multi-byte text) before any write; a full plain-text note fits beside the largest log.
  Stored trimmed (`moodNoteOf`); a blank or mistyped value reads as none; a longer one from a later build is kept
  whole. It moves the envelope up a padding bucket, so a log with a long note is larger on the server than one without.
- On the wheel (`MoodSheet`) it is the last section, "A note? Optional" (`MoodNoteField`,
  `lib/mood/mood_note_field.dart`), under the wheel so the wheel never moves and the one-touch log is unchanged. It
  waits for an answer as the about tags do: typed first, it goes with the first lift ("Saved once you touch the
  wheel"). After that it is written when typing pauses (800 ms), when the field is left and at Done, never per
  keystroke. The sheet's scroll view sits above the keyboard's inset. `MoodLogSheet` edits it under "What it was
  about"; Save takes a note-only change.
- The mood history's rows show its first three lines; a Journal row under the week opens `MoodJournalPage`
  (`lib/mood/mood_journal_page.dart`): every log with a note, newest first by the day it counts on, each with its time,
  feelings, tags and the whole note; a search box matches every word typed against the note, the feelings in words
  and the tags, on the device (`moodJournalMatches`). It reads 90 days and "Show earlier" adds 90 each time.
- Where it goes: the export's moods CSV (last column, `note`) and JSON, backup and restore (the envelope whole), and a
  Full debug bundle, which carries everything opened as it does day notes (State bundles hold counts only). Nowhere
  else: not the coach (even under "Share my mood"), Health's State of Mind, Ask, the Analyst, the letter, weekly
  words, Crashlytics or the Watch, and never in `describeMoodLog` or `moodLogDetail`, which name a log in bars,
  semantics and the export's feelings column. Pinned in `test/mood/mood_note_test.dart`, `test/sealed_test.dart`
  (sealed on create and update) and `test/restore_test.dart`; renders in `test/mood/mood_note_render_test.dart`.

**The coach** (`docs/fitness/coach-contract.md`, "What is sent"; `train11`). "Share my mood and what drives it" in
Coach's settings (`coachState.seesMood`, `moodWords`, `coachMoodWords` 1), off by default and shown while the preview
is on or while it is on (`coachState` is per account, so a device without the preview can still turn it off). Its words name exactly what goes: for each of the last 14 days with a
log, the count, mean pleasantness and energy (`lib/mood/mood_point.dart`: a feeling's word's coordinates, else its
family's; a mixed log the mean of both), up to three vocabulary ids and the share prompted (`coachMoodDays`,
`lib/train/coach/coach_mood.dart`). Never times, about tags, touches, linked entries, odds or misses. Words 2 will add
what drives it, asked again before it goes. The share does not check the preview switch: once on, it keeps sending while the preview is
off (`lib/train/coach/shares.dart`).

**Insights: the streams family** (stage 2; the contract, with every comparison, is `docs/design/mood/stage-2.md`).
While the switch is on, Insights compares mood, food, training, weight, urges and check-ins with each habit, both
ways, in a false-discovery family of their own.
- The engine side is `lib/insights/links/`. `InsightStreams` (`link_streams.dart`) is what it reads: plain records
  made by `streams_from.dart` from the logs, meals, sessions, weigh-ins, urges and check-ins that
  `insightStreamsProvider` (`lib/providers/insights_streams_provider.dart`) reads once per open, with a `get` and no
  listener, over 400 days, by query shapes the app already makes; null, with nothing read, while the switch is off.
  A mood moment carries pleasantness and energy from the vocabulary and how it came to be made (`MoodSource`), never
  a word; a food item carries figures and which habits it was also logged as, never a name.
- A comparison is a `LinkTest` in its piece's list (`mood_links.dart`, `body_links.dart`, `urge_links.dart`), which
  `linkTests` (`link_family.dart`) spreads in; it returns `Link`s, data only. `streamsReport` runs them after the
  page's family is judged and `judgeLinks` puts them through one Benjamini-Hochberg step of their own, then each
  link's floor. The result is `InsightsReport.streams`; the page's `findings`, its other lists and its
  `findingCutoff` never hold a link, and `test/insights/links/streams_off_test.dart` holds the page's family to the
  byte with and without the streams family.
- The day's mood for a day-level comparison is `moodDays`: the mean of that day's logs asked for after a random
  check-in and answered within an hour of the moment drawn (`moodAtDrawnMoment`). A log made on an entry's sheet
  exists only because the habit was used then, and one the person started, or a prompt answered hours late, comes
  at a moment they chose, so none of those joins it. Each log counts less what the person's logs usually are at its
  time of day (`drawnMoods`), so a day whose answers came late in it is not a day of less energy for that.
- The wheel and Health's State of Mind stay two series: `moodValence` stays in the page's family (it never holds a
  log Penchant wrote), the streams family tests the wheel alone, and a card says in one line when the page's finding
  for the same habit agrees or runs the other way (`LinkTest.echoes`, `linkEchoLine`).
- Nothing but the Insights page (`lib/widgets/link_cards.dart`: a section after What sets it off, and a page of what
  is not shown and why) and the trace reads `InsightsReport.streams`. The coach's findings share, the weekly review
  and its words, experiments, Ask, the Analyst and the letter do not, and `test/insights/links/link_leaks_test.dart`
  fails when a file of theirs names it.
- **Without Health values** (`insightsRunsOnJournalAlone`, `lib/providers/insights_provider.dart`): with the switch
  on, an iPhone where Health is not connected, not available or empty runs the engine on the journal alone; a locked
  phone, a failed read and the Mac are as before. The page's comparisons that rest on Health are left out and listed
  with what they need (`StreamsReport.unavailable`); such a report is not kept in the sealed `last-report` file.
- The report's format is 9 (`insightsViewFormat`); a Full debug bundle's engine inputs are format 2 and carry the
  streams as times and figures (`diagnostics.md`).
- `test/insights/links/link_family_null_test.dart` runs every registered comparison together on made-up people with
  no link (`synthetic_person.dart`) and holds the share shown any card to one in ten: run it when a comparison is
  added, and fix the comparison, never the bound.
- The eighteen comparisons are built (2026-12-16; listed in `insights.md`, specified in the contract's section 5).
  Mood is worded in sizes against the person's own spread ("a little", "noticeably", "much"), never a number; only
  `mood.at.entry` reads a log made on an entry's sheet, and its words never say the feeling came first; no
  comparison reads a log the person started, one the coach asked for, one about the whole day, or a check-in
  answered more than an hour after it was drawn.
- **`mood.at.entry` is hidden for now** (Jack, 2026-12-16; `hiddenLinkTests`, `link_family.dart`): it still runs and
  counts in the family's false-discovery step, so every other comparison's line is unchanged, but `StreamsView` puts
  it on the page neither as a card nor among what is not shown; only the trace and the codec carry it, and nothing
  else reads the streams. It returns once the model corrects for prompts left unanswered.
  `test/insights/links/link_hidden_test.dart` fails if it can show.

**Apple Health** (`lib/mood/state_of_mind.dart`, `state_of_mind_sync.dart`, `mood_health_settings.dart`). Settings ›
Preview › "Write moods to Apple Health", under Mood while it is on, iPhone on iOS 18+ only (`stateOfMindAvailable`),
off by default, per device and user in shared_preferences `healthStateOfMind.<uid>`; nothing is written while the
preview is off. Turning it on asks Health for
State of Mind write access alone (`requestMoodWrite`); a refusal leaves it off and says where to change it. Off asks
once whether to remove what was written (`deleteMoods`, own samples only). Each log becomes one `HKStateOfMind`:
valence the log's pleasantness; `today` a daily mood placed on the day it describes (23:59 when written after it),
`now` a momentary emotion at its time; labels from `stateOfMindLabels` (each id's nearest of Apple's 38, Claude's
mapping; ids with no fair match write none); no associations. Energy, strength, the word, about tags, habits and the
note never go. Sync identifier `penchant.mood.<id>`, version the device
clock in ms. `stateOfMindSyncProvider` (kept by `MyApp`) keeps the last 7 days' logs in step while the app runs: new
and edited logs are written, a log gone from the window (Undo) or turned "can't say" is removed; memory only, so each
launch rewrites the window once. A log deleted while the app is closed, or older than the window, keeps its sample.
`HealthDays.moodWrite` refuses malformed arguments (`tools/health-days.test.sh`), and the mood read skips Penchant's
own samples (`insights.md`).
