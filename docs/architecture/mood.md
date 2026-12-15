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

**The coach** (`docs/fitness/coach-contract.md`, "What is sent"; `train11`). "Share my mood and what drives it" in
Coach's settings (`coachState.seesMood`, `moodWords`, `coachMoodWords` 1), off by default and shown while the preview
is on or while it is on (`coachState` is per account, so a device without the preview can still turn it off). Its words name exactly what goes: for each of the last 14 days with a
log, the count, mean pleasantness and energy (`lib/mood/mood_point.dart`: a feeling's word's coordinates, else its
family's; a mixed log the mean of both), up to three vocabulary ids and the share prompted (`coachMoodDays`,
`lib/train/coach/coach_mood.dart`). Never times, about tags, touches, linked entries, odds or misses. Words 2 will add
what drives it, asked again before it goes.

**Apple Health** (`lib/mood/state_of_mind.dart`, `state_of_mind_sync.dart`, `mood_health_settings.dart`). Settings ›
Preview › "Write moods to Apple Health", under Mood while it is on, iPhone on iOS 18+ only (`stateOfMindAvailable`),
off by default, per device and user in shared_preferences `healthStateOfMind.<uid>`; nothing is written while the
preview is off. Turning it on asks Health for
State of Mind write access alone (`requestMoodWrite`); a refusal leaves it off and says where to change it. Off asks
once whether to remove what was written (`deleteMoods`, own samples only). Each log becomes one `HKStateOfMind`:
valence the log's pleasantness; `today` a daily mood placed on the day it describes (23:59 when written after it),
`now` a momentary emotion at its time; labels from `stateOfMindLabels` (each id's nearest of Apple's 38, Claude's
mapping; ids with no fair match write none); no associations. Energy, strength, the word, about tags and habits never
go. Sync identifier `penchant.mood.<id>`, version the device
clock in ms. `stateOfMindSyncProvider` (kept by `MyApp`) keeps the last 7 days' logs in step while the app runs: new
and edited logs are written, a log gone from the window (Undo) or turned "can't say" is removed; memory only, so each
launch rewrites the window once. A log deleted while the app is closed, or older than the window, keeps its sample.
`HealthDays.moodWrite` refuses malformed arguments (`tools/health-days.test.sh`), and the mood read skips Penchant's
own samples (`insights.md`).
