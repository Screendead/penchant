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

**Prompts** (`lib/mood/mood_prompts.dart`, settings `lib/mood/mood_prompt_settings.dart`). Under Preview's Mood switch
while it is on: "At habit logs" every time, about 1 in 3 (drawn afresh at each log, `drawEntryPrompt`) or never
(`moodAtEntriesProvider`, default about 1 in 3), and "Check-ins" off, once a day, a few a day (3) or every waking hour,
which is the random check-ins' own pace (`CheckInFrequency`, `urges-and-check-ins.md`), so a mood prompt is the
wheel after the urge question is answered and no new notification exists. Turning Mood on offers check-ins when they
are off (`offerCheckIns`). Beside them an estimate of when findings could show: prompts a week (logs in the last 7
days at the entry odds, plus check-ins), 60% answered, against 150 answered, never under 6 weeks
(`moodFindingsEstimate`); a guess, and labelled one.
- Nothing is asked until a wheel exists: `moodWheelOpenerProvider` is null until the wheel's part sets it, and
  `moodPromptsActiveProvider` (Mood on and a wheel to open) gates every prompt.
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
