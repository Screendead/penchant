# Diagnostics: the event log, debug bundles and the console

Settings > About > Diagnostics (`lib/diagnostics/diagnostics_page.dart`, always shown; About is `lib/about_page.dart`:
version, licences, Diagnostics) is how a build that does not do what was meant gets explained from the person's own
encrypted data, on either household phone. Jack, 2026-12-15: it replaced "Copy coach data", which is gone whole
(setting, code, docs and test). Nothing here leaves the device except a bundle the phone's owner sends with the share
sheet.

**The event log** (`lib/diagnostics/diag_event.dart`, `diag_log.dart`, both pure Dart so a Mac tool can load them).

- `diag.event(DiagCode.watchStartTimeout, {'ms': watch.elapsed})`. `diag` is one global `DiagLog`, so code with no
  `ref` records too; recording never throws, waits or reports, except the debug assert below.
- Codes are the `DiagCode` enum, each with a `DiagArea` (the viewer's filter) and a wire name (`watch.start.timeout`).
  A new event adds a code; there are no string codes at call sites.
- Field keys are lower camel case. Values may be `bool`, `int`, a finite `double`, `Duration` (stored in ms), an enum
  (its name), `DiagId` (`[A-Za-z0-9_-]{1,64}`: a document, session or plan id) or `DiagReason`
  (`[A-Za-z0-9][A-Za-z0-9_.:-]{0,63}`: a Firebase or platform error code, a server reason, a stage name). Neither takes a
  space, so no sentence fits; a value that fails its pattern is stored as `?`. A raw `String` fails a debug assert and
  is dropped in release; anything else refused is dropped and counted under `dropped`. Never pass `e.toString()` or a
  message: pass `e.code` or `e.runtimeType`.
- Each event is `{t: UTC ms, c: code, r: launch id, s: sequence in that launch, f: fields}`; the file's `runs` maps each
  launch id to its build and start time.
- Two rings: 2,000 events and 300 timings (`DiagCode.timing`, Insights stages), each kept 14 days, so routine timings
  never push a rare failure out.
- Stored as the sealed device file `diag-events` under Application Support (`keptForUser`; `sealing-and-backup.md`),
  attached by `diagKeeperProvider` (listened in `main.dart`, never by the headless flush) once a key is loaded. Events
  recorded before that (a decryption failure with no key) stay in memory and join the file on attach. Writes are
  debounced 10 s and made as the app goes inactive or hidden, only when memory holds something the file lacks, one at a
  time (a flush during a write waits, then writes once more). Sign-out and account deletion call `diag.forget()` in
  `clearDeviceFiles`, before the files go: memory empties and the next attach, for anyone, starts from the file alone;
  another user's attach empties memory too. `DeviceFiles.clearAll` removes the file.
- The viewer lists the newest 200 of the filtered events, newest first, filterable by area.

Where events come from:

| Area | Where | Codes |
| --- | --- | --- |
| watch | `lib/train/live/live_channel.dart` | start asked (session id, kind, cardio, linked), ok, refused (problem), timeout (ms); the Watch's own failure (`fail`, problem, state); state changes; end (save); channel errors (method, code) |
| health | `lib/insights/health_sync.dart` | each sync (ms, metrics, spans read, store held and kept, whole and changed days, written); a sync that threw (platform code or type); unavailable; store unreadable or not written |
| scheduler | `lib/train/train_watch.dart` | each scheduling's outcome and counts; platform errors |
| claude | `lib/account/claude_access.dart` (`callClaude`, every callable) | function, ms, token retry; failure code |
| coach | `lib/train/coach/talk.dart`, `lib/train/coach/proactive.dart`, `lib/train/coach/store.dart`, `lib/train/intake/intake_store.dart` | failed turn (failure, ms, trigger); reply refused (server reason); each action not applied (type, reason); each recording of the coach's state at an open, a close or before a message (`coach.open`, a timing: `by`, Health's read `health` and its `rows` and `own`, `fresh` workouts recorded, `stored`, `outcome` written, unchanged or why not, ms); each write of the coach's state (`coach.state.write`, a timing: `outcome` ok, refused, firebase, timeout or threw, with `reason` the refusal or Firebase code, transaction `attempts`, total `ms` to commit, and `readMs` (the server read), `openMs`, `sealMs` summed over attempts, the sealed `bytes`); each edit through the intake store (`coach.edit`, a timing: `outcome` as `IntakeSave`, `waitMs` queued before its drain began, `ms` to its answer, `batch` edits written with it) |
| writes | `lib/writes/rejected_writes.dart` | refused write (code, created or changed document id, and `when`: `answered` inside the wait, with its collection; `queued`, refused later; `earlierLaunch`, found missing by the launch check); held coach edit refused |
| sealing | `lib/data/sealed.dart`, `lib/crypto/sealed_files.dart`, `lib/train/coach/store.dart`, `lib/train/kitchen/meal_plan_store.dart`, `lib/household/` | a document that will not open (collection, id, error type), once per listener; the coach state; a plan's ticks; a household document, plan's ticks or summary (never the member's uid); a device file that will not open |
| insights | `lib/insights/insights_timing.dart` | each stage (name, ms, ok) |
| experiment | `lib/providers/experiment_provider.dart` | start, stop, run on, settled (habit id, metric, kind, weeks); save failed |

**Debug bundles** (`lib/diagnostics/diag_bundle.dart`, pure Dart; `diag_sections.dart`). "Send a debug bundle" collects
every registered section the chosen scope includes, writes one JSON file and hands it to the share sheet (AirDrop to the
Mac), named `penchant-debug-<build>-<yyyymmdd-hhmm>-<scope>.json` in local time. The scope is chosen each time; the
choice shows only once a `full` section is registered.

- `state` (State only, the default) holds no content: build, switches and settings, counts and dates, sync and key
  status, watch and scheduler state, the running experiment's plan, the event log.
- `full` adds the person's own data, opened, so the engines can be replayed on the Mac (`tools/debug-bundle/`). A full
  bundle is a plain file: on the Mac it lives in a private tools folder outside git, under disk encryption, and is
  deleted after each investigation. It never goes in the repository (`.gitignore` refuses `penchant-debug-*.json` and
  `*.debug.json`). The page says plainly, under the Full choice, that it is everything unencrypted and for the owner's
  own Mac.

The share sheet's own copy of a file made from bytes is never removed, so a bundle is written to
`<temporary directory>/penchant-debug/` (`DiagBundleFiles`, `lib/diagnostics/diag_share.dart`) and shared from there
(`ExportFile.path`). The folder is emptied once the sheet answers on iOS (after the transfer), ten minutes later on
macOS (whose sheet answers when a service is picked, before it reads the file), before every send, when the page
opens, and at sign-out and deletion (`clearDeviceFiles`).

The document:

```json
{
  "schemaVersion": 1,
  "app": {"version": "0.2.0", "build": "212"},
  "platform": {"os": "iOS", "version": "..."},
  "createdAt": "2026-12-15T09:05:00.000Z",
  "utcOffsetMinutes": 0,
  "scope": "state",
  "sections": {"build": {}, "settings": {}}
}
```

`schemaVersion` rises with a change a reader must know of; a section's own shape changes carry a `v` inside it.
`DiagBundle.decode` refuses a newer schema. A section that throws or takes over 30 s holds only
`{"error": "<type>"}`, never the message, and the rest still go.

The section registry: `DiagSection(id:, scope:, collect:)`, `collect` taking a `DiagContext` (`read` a provider,
`value` waits for an `AsyncValue` provider while listening to it, up to 10 s; `scope`, `now`). A part of the app adds its
sections to `diagSections` in `diag_sections.dart`; `diagSectionsProvider` serves the list (tests override it). A
`state` section returns only names, counts, dates, switches and codes.

State only sections (`lib/diagnostics/state_sections.dart`):

- `build`: release, profile or debug; the emulator define; Dart version; this launch's id; the coach caps; the format
  versions (coach state, Health read types, Insights view, the log file).
- `settings`: every shared_preferences key on the device (a uid in a key becomes `<uid>`): booleans and numbers as they
  are, strings only for the choices in `_plainStringPrefs`, else `text(<length>)`, lists as `list(<length>)`. The
  training profile's switches and schedule (no birth year, weight or heart rate) and the coach state's switches and
  counts.
- `collections`: per owned collection (`Account.census`), the server's `count()` and the cache's count, and the first and
  last `createdAt` among cached documents; coach photos are counted only. A count that fails is null.
- `health`: HealthKit's sync state (`Caches/health-sync.json`: generation, metrics, which types hold an anchor, which
  metrics read whole, days waiting per metric) and the sealed daily store's per-metric day counts and first and last day.
  No value.
- `sealing`: whether sealing is on and a sealer loaded, the journal key's state, whether it was checked with the server,
  the recovery key's saved, dismissed, location and keychain refusal flags (never the key, `keyID` or recovery key),
  first-launch sealing's phase, the household's state (members counted, never named), the sealed device files' names.
- `watch`: availability, Health access, state, link, a session present, start problem, the last summary's length.
- `scheduler`: WorkoutKit available, asked, allowed, and the last scheduling's outcome and counts.
- `experiment`: the running plan as `ExperimentPlan.toJson` less the finding it tests (habit id, metric, weeks, rule), and
  how many finished and are put off.
- `events`: the log as its file holds it.

**The Insights trace** (section `insights`, `lib/diagnostics/insights_trace_section.dart`; engine side pure Dart in
`lib/insights/insights_trace.dart` and `insights_recorder.dart`). Collecting it runs the engine again, traced, in
another isolate, on what the page last ran it on (`InsightsSession.lastInputs`, set wherever the page takes a
result); a launch that has not opened Insights starts its reads (the whole journal among them) and waits up to 20 s for
the view to settle, else `status` says why (`signedOut`, `notLoaded`, `notRun`). The section may take 95 s
(`DiagSection.wait`; others keep 30 s); a traced run still going at 90 s is left to finish unread and `status` is
`traceTimedOut` with the input's counts. Experiment adherence comes from the finished plans over the same reads
(`experimentCards`), not the screen's provider. Nothing of it is kept.

- No result changes. While `recordInsights` runs, a zone holds an `InsightsRecorder`, and the engine writes into it
  and never reads it: each comparison's `_Judged` takes down every gate it meets (`check`, which returns the gate's
  own boolean) and notes the level, widening, covariates and estimate; `computeInsights` times each family
  (`insightsStage`) and hands over its day-after and hours-after comparisons before and after the false-discovery step
  with every other family's count of p-values. Outside a traced run `insightsRecorder` is null and nothing is kept.
  `test/insights/insights_trace_test.dart` checks a traced run's report against an untraced one, byte for byte through
  the report codec; on adding the recorder the reports of seven synthetic journals were also compared byte for byte
  with the engine from before it.
- Each comparison of the page's family (`comparisons`, in the family's order): habit id and alias, measure, kind, lag,
  window, cut, step, days, with and without days; every gate as `{gate, pass, value, limit}` (`pass` null for a note)
  and `stoppedAt`, the first that failed (the days and each side's days are checked together, so all three are taken
  down); the engine's verdict and refusal reason (and hours-after's shortfall, the habit it is entangled with); estimate,
  interval, p-value, the bootstrap's verdict (`passed`, `failed`, `noBlocks`, `notReached`); for the minutes of sleep,
  the same-bedtime run's gates; the false-discovery line and whether it kept the comparison; the size against the
  outcome's floor; `status` (`shown`, `refused`, `chance`, `tooSmall`, `hiddenBySlopeOrLine`), whether it is the refusal
  the page gives for its habit, and experiment eligibility: for a finding shown, the plan or the first gate that stops
  one, exactly as its card composes them (`experimentCardBlock`, then `experimentOffers`, the why-not functions), else
  `notShown` with the kind's own block (`experimentKindBlock`). Hours-after gates are read from its result (days with,
  days without, the interval, else a fit with no solution). The other twelve families give one row per comparison from their results (`families`:
  ids, counts, estimate, interval, p-value, verdict), not their gates.
- Also: the window, coverage per stream (each habit's entries, days, first and last day; each outcome's days; Health
  samples; calendar events, place stays, tagged days, check-ins; conditions held fixed), each stage's milliseconds,
  the false-discovery step (q, family size, each family's p-values, the line, how many it kept), the report's counts
  and floors, what the top of Insights says about experiments (`experimentOutlook`), `sameAsShown` (the page's report
  from the same inputs, byte for byte) and `withHoursAfter`.
- The streams family (`mood.md`, Insights), only when the run had streams: `streams` holds its own false-discovery
  step (q, how many it judged, per test, the line, how many it kept), every link (test, habit, subject, direction,
  days, estimate, interval, p-value, floor, size in floors, verdict, each gate it met; in a full bundle the figures
  its words read) and the page's comparisons a run without Health values left out. Coverage adds each stream's count
  and days (mood by source), the stages each test's time (`streams.<id>`).
- Names. In State only a habit is `habit n` by its place in the habit list (creation order, archived included; one not
  in it `other habit n`), and a trigger or day-note tag, which may be free text, `tag n`. A full bundle adds
  `habitNames` and shows tags as written, and the raw means of each side.

The section is registered after the Full sections, so in a Full bundle `full.insights` has already opened Insights
and waited for its run. The console reads the same JSON (`insightsTraceOf`) as its `insights_` tables, below.

Full sections (`lib/diagnostics/full_sections.dart`; every id starts `full.`, `diagFullPrefix`), each read the way the
app reads it:

- `full.<collection>` for every collection in `Account.ownedCollections` but `coachPhotos` (half a megabyte each; State
  only counts them): every owned document from the server, opened as the export opens them (`Account.readOpened`), in
  the lossless form of `lib/diagnostics/diag_values.dart` (a Timestamp as seconds and nanoseconds, bytes as base64, so
  the app's parsers read them back; a document that will not open keeps its envelope and parses as locked). Two minutes
  each, being server reads.
- `full.household`: the household's kitchen, plans, own summary, children and batches, opened as the export has them
  (`Account.openedHousehold`).
- `full.healthDaily`: the sealed Health daily store as it holds it, every metric (Train's included) by day.
- `full.insights`: what the Insights engine was last given and made (`lib/diagnostics/insights_capture.dart`): the
  session's run the page shows (`InsightsSession.lastComputed`: with hours-after samples, else the daily one), or, when
  this launch has none, the run opening Insights makes, waited for up to 90 s or until Insights has no report to make
(no Health, a locked phone, the Mac: `computed: false` with the Health state's name). `inputs` is `EngineInputs` whole: the
  journal's uses (habit, time, amount, tags, urge, how logged; never a note), Health daily values, the hours-after
  samples (time in bed included, which no device file keeps), calendar events as start, end and number of people,
  reminders and training outcomes, place stays as place number and times, the rough location, day tags and check-ins,
  and, while the Mood switch is on, the streams (`engineInputsFormat` 2; a format 1 bundle reads back as a run without
  them): each mood log as time, day, pleasantness, energy, how it came to be made, its habit and odds; each meal item
  as day, time, kcal, caffeine, alcohol and the habits it was also logged as; sessions as day, time, outcome and
  effort; weigh-ins; urges; check-ins. Never a word, a name, a note or what a meal was.
  `phone` is the report as `report_codec.dart` writes it, less the Health values `inputs` holds. `suggestion` is the
  experiment the page would suggest, read for up to 5 s (none may mean not yet loaded). `EngineInputs.toInput` is what
  `_engineProvider` gives the engine, so the replay cannot drift from it.
- `full.experiment`: the experiment file whole, its findings included.
- `full.settings`: every shared_preferences value as it is.
- `full.coachRequest`: the newest coach request this launch sent (`diagKeepCoachRequest` in `lib/train/coach/talk.dart`,
  memory only, for the signed-in uid), exactly what the coach received, each photo's bytes replaced by their length.
  Null when no turn ran since launch; forgotten at sign-out and deletion (`diagForgetCoachRequest`).

**Replay on the Mac** (`tools/debug-bundle/`, code only; its `README.md` says where bundles live and how to run it):
`flutter test tools/debug-bundle/replay_test.dart --dart-define=BUNDLE=<path>`, skipped without the define.
`bundle_loader.dart` turns a bundle back into the app's types through its own parsers (and into `AccountData`, so the
export's writers read it); `replay.dart` runs
`computeInsights` on `full.insights`'s inputs and lists every path where the result differs from the phone's report
(doubles within one part in 10⁹), runs `experimentSuggestionProvider` in a container whose Insights view is the replayed
one, with the bundle's plans and journal, and totals Today's tiles for the bundle's day with `dialEntries` and
`dayTotals`. It warns when the Mac's offset at the bundle's moment differs from `utcOffsetMinutes` (kept through
`DiagBundle.decode`), since days are local midnights. `test/debug_bundle_replay_test.dart` seeds a fake app (a journal
and Health with a link, hours-after samples, calendar events, an archived habit, a document that will not open), makes
a Full bundle through the real sections with Insights unopened, and replays it to the same inputs, report and
suggestion. A changed `insightsViewFormat` between the phone's build and the Mac's is reported, not compared. When the
bundle holds the phone's Insights trace (`insights`), `replayTraceDiff` traces the same inputs on the Mac and lists,
per comparison (habit, measure, kind, lag, hours), every gate, verdict and number that differs, and the other
families'; a trace of another run than `full.insights` holds (the window or coverage differ) is said to be one, not
diffed. Experiment eligibility, which needs the phone's key and file, is not compared. The round trip test checks the
trace diff is empty too.

**The console** (`lib/diagnostics/console/`): a text box for a probe Claude gives the owner, Run, and the result as
plain text with Copy and Share. Run gathers one snapshot (`console_snapshot.dart`, `gatherConsoleSnapshot`) of what the
device already holds: the journal as Ask reads it, the event log, the preferences as `settings.device` has them, the
`health`, `watch` and `scheduler` sections, the sealed Health daily store, the experiment file, and the Insights view
last shown (this launch's, else the sealed last-report file), never computed, except that a probe reading the Insights
trace runs it (once per Run, up to 90 s, opening Insights' reads if this launch has not); it does not ask for the
Health daily sync. A probe sends nothing, writes no document and records no event of its own, and its SQL, the probe and the result
go into no log or report; the reads it makes do what they do anywhere (a journal read logs its Insights stage timings
and moves its read cursor, the experiment file settles a finished plan, `coach packet` reads Health while the coach
shares it). The probe, the snapshot and the result live only in the card's memory.
The result can hold the owner's own words and values; it leaves the device only through Copy (the clipboard) or Share,
which sends it as text, never a file (`ExportShare.shareText`), so nothing unsealed is left in the share folder. Every
result starts `# Penchant <version> (<build>) · <local time and offset> · <probe>`; a table prints at most 200 rows (SQL
500) and counts the rest, cells cut at 60 or 200 characters; the card lays out 20,000 characters and Copy and Share
carry all of it. The probes (`console_probes.dart`, pure functions of a snapshot, each tested on fake data in
`test/diag_console_test.dart`):

- `help`: the probes, and every table with its columns.
- `sql: <statement>` (or a bare SELECT or WITH): read-only SQL over `JournalDb.build(diag: consoleRows(snapshot))`,
  Ask's tables and every one of Ask's layers (`ask-and-analyst.md`), plus the console's own tables, filled by
  `console_tables.dart`: `habit_ids` (the tables' habit numbers to document ids), `runs`, `events` and `event_fields`
  (one row per field, `number` set for a number or boolean, since SQL here has no JSON functions), `settings`,
  `health_days` (the daily store's values), `experiments` (running, finished, put off), `findings` and `refusals` (the
  last view's report), `watch_link` and `scheduler` (the sections flattened to name and value). Times are local text as
  `entries.at`. The `insights_` tables are filled only when the statement names one, from the Insights trace
  (`consoleTraceRows`, State only names, habits by `habit_ids` number): `insights_tests` (a row per day-after and
  hours-after comparison: days, the first failing gate, the engine's verdict, estimate, interval, p-value, bootstrap,
  the false-discovery line and whether it kept it, `status`, `reason`, experiment eligibility), `insights_gates` (a row
  per gate, `run` `main` or `sameBedtime`), `insights_families` (the other families' rows, extra fields in `more`; the streams family's links as family
  `streams`, test in `key`, subject in `metric`) and
  `insights_stages`. When the trace did not run the result says why first (`notRun`: open Insights once).
  `test/diag_console_test.dart` fails when a trace comparison gains a key `insights_tests` neither reads nor leaves
  out (`consoleTraceKeys`, `consoleTraceSkipped`).
- `explain experiments`: the running plan, what is put off, whether a plan can be kept, the suggestion, and per finding
  shown whether a plan tests it and, if not, the gate that stops it as the cards work it out (`experimentOffers`: the
  `ExperimentBlock` by name, then the card's words; an archived habit says so), else its rule and, against the
  suggestion's own ranking (`rankExperimentIdeas`), why it is left out (put off, too few values, not recorded lately,
  too weak) or its rank, length and power. Adherence is worked out as `experimentAdherenceProvider` does, through
  `experimentCards`.
- `explain finding <habit> <measure>`: the habit by number, id or name, the measure by id; its findings in the last
  view with their numbers and plan, its refusals with their reason, or, when it was neither, the trace's rows for the
  pair (each comparison's first failing gate and verdict, and the other families'), or that the engine made none.
- `coach packet [<part> | all]`: what the coach would be sent now, from `CoachTalk.packet`: the turn's own path for a
  turn the person starts with no words or photos, stopped at `coachTurnRequest` before the call, so it writes nothing,
  needs no Claude access, and matches what a turn sends (`test/train_proactive_test.dart`). The reads the turn takes as
  they stand (profile, logs, coach state, chat, train state, household) are held open and waited for first, since
  nothing may be listening from Settings; one that never settles is named, as the request then holds none or a
  default. Its parts and sizes, one part, or all of it as JSON. A Full bundle carries the last request a turn
  actually sent (`full.coachRequest`), not this packet.
- `coach workouts`: Health's workouts as a recording of the coach's state reads them, without recording: the window's start
  (`workoutsSince`), the read's outcome, its rows and Penchant's own among them (the read has no row limit), whether
  HealthKit would still ask for a read type (then reads of it return nothing), each row (local start, activity, minutes,
  own, recorded: yes, own, before the window, empty or no; whether `plannedWorkout` calls it planned), the stored
  workouts of the last 14 days (id, start, activity, minutes, credit), `takenOverAt`, `closedThrough`, `nextWorkout`,
  and the last 8 `coach.open` events. It reads Health and the coach state, nothing more.
- `health coverage`: the sync state, and per measure the days held, first and last, days in the last 28 and 90,
  coverage as a plan reads it, and whether a plan can test it; no values.
- `events [<area> | all] [<n>]`: the newest n (50) events, of one area or all.
