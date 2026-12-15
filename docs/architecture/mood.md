# Mood: the record, the vocabulary, the palette, the preview switch

Round 32 (Jack, 2026-12-15; `HANDOVER.md`, "Round 32"; designs in `docs/design/mood/`, the capture spec is
`critique.md`'s "Recommendation", the prototype `docs/pitch/round-32/proto-e.html`). Built in stages behind a switch;
this file covers stage 1's foundation. The wheel, its sheet, prompts, history and the engine read and write through
what is here.

**The switch.** Settings › Preview › Mood (`lib/mood/mood_preview_settings.dart`), off by default, this device only
(`moodPreviewProvider`, `lib/mood/mood_preview.dart`, shared_preferences `preview.mood`; kept across sign-out like the
theme). Every mood surface watches it and is absent while it is off; it reads false until shared_preferences answer, so a
consumer watches it rather than reading it once at launch. It hides surfaces only: export, backup, restore,
account deletion and the server's orphan sweep cover `moods` whatever it says. Jack turns it on on the two household
phones.

**The record** (`lib/data/mood.dart`). Collection `moods`, born sealed (`bornSealedCollections`, `moodContentFields`):
plaintext `ownerID` and `createdAt` (the device clock when logged, so an offline log still matches the window query;
for an unanswered prompt, when it came) and `sealed`, a field envelope. The server cannot tell a log from a missed
prompt. Inside, `kind` is `log` or `unanswered` (absent reads as a log; a kind this build does not know reads as locked
and is never resealed).
- A log (`MoodLog`): `feelings`, up to two, each `family` (always), `strength` 1 to 5 (from a touch's distance from
  the centre; absent for a pick by keyboard, screen reader or the Watch), `word` (a flat vocabulary id) and `touch`
  (`{x, y}`, where the finger lifted as a fraction of the wheel's radius, y up, three places); `cantSay` (then no
  feelings); `span` `now` or `today` (Apple Health's momentary emotion and daily mood) with `day` (`yyyy-MM-dd`) for
  `today`, since an evening log after midnight describes the day before; `about`, up to 12 of `work`, `people`,
  `body`, `food`, `sleep`, `training` and `habit:<vice id>`; `via` (`wheel`, `entrySheet`, `checkIn`, `coachAsked`,
  `sayItLater`); `prompted`, with `promptKind` (`entry`, `checkIn`, `coach`), `promptedAt` (epoch ms) and `odds` (0 to
  1, the chance the prompt was shown then; the coach's ask is 1) when asked; `activity`, the habit entry it was made
  from; `vocab`, the vocabulary version; `zone`.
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
  `unansweredMoodPromptsProvider(window)`; `moodDayWindow(day)`, `moodLogsOf`, `moodsOfDay`.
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
- **The mood history** (`lib/mood/mood_history_page.dart`, `/mood`; from the line and from Insights' last card): the
  last 30 days from `moodRecordsProvider` (reaching one day past today, placed by `dayKeyOf`). A week strip (petals per
  day; a tap brings that day's list into view), a pleasantness-by-energy map (each feeling at its word's hand-set
  place, else its family's, jittered by its id; the last 7 days full colour, older ones faded; unknown ids and "can't
  say" have no place), plain counts before habits (`moodsBeforeHabits`, `lib/mood/mood_counts.dart`: for each habit,
  the logs about now named in the two hours up to one of its entries or with it, each log once per habit, read from the
  same 30 days of entries through `viceActivityRangeProvider`; no claim that one led to the other, and nothing leaves
  the device), then each day's logs. A row opens `MoodLogSheet`: each feeling's word (the family's middle-ring words,
  More for the rest) and strength, what it was about (the fixed tags and the habits, an archived habit's tag kept),
  Save (`updateMood` on the log as read, `copyWith`; a strength changed here drops the touch, which would now say
  otherwise), Delete with Undo (`deleteMoodWithUndo`: Undo is `recordMood` at the same id and `createdAt`), and, once
  the wheel lands, Change on the wheel. Writes go through `lib/mood/mood_writes.dart`, settled through
  `rejectedWritesProvider`; a missing key or an oversized log says so in the bar.
- **The habit entry sheet** (`lib/mood/entry_mood.dart`, through `AmountFields`). With the switch on, the trigger
  pickers (the sheet's, the editor's and What was going on?'s tags panel) offer no Feeling area and no Feeling chips;
  the tree keeps the node, since stored entries, Trends' trigger bars, Insights, the note reader and the export read
  it. An old entry's Feeling tags show under "How you felt" as the words they map to (`moodOfFeelingTag`), with no
  remove, and are written back as stored whatever else changes. The wheel's feelings are held by the sheet and written
  only once the entry is (`writeEntryMood`): a new log at the entry's own time with `via: entrySheet` and `activity`
  set, or the linked log (`entryMoodProvider`, the day before to the day after) updated or deleted. Undo log deletes
  the log made with the entry; deleting the entry later leaves its feelings, which stay true.
- **The seam to the wheel** (`lib/mood/mood_wheel_seam.dart`): `moodWheelOpenerProvider`, null until the wheel's part
  lands, returns what was picked and writes nothing. While it is null the entry sheet's "How did you feel?" and the
  sheet's Change on the wheel are absent; old tags and linked logs still show.
