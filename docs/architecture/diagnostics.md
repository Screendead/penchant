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
| coach | `lib/train/coach/talk.dart` | failed turn (failure, ms, trigger); reply refused (server reason); each action not applied (type, reason) |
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
- `full` adds the person's own data, opened, so the engines can be replayed on the Mac. A full bundle is a plain file:
  on the Mac it lives in a private tools folder outside git, under disk encryption, and is deleted after each
  investigation. It never goes in the repository.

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

**The console** (`lib/diagnostics/console/`): a text box for a probe Claude gives the owner, Run, and the result as
plain text with Copy and Share. Run gathers one snapshot (`console_snapshot.dart`, `gatherConsoleSnapshot`) of what the
device already holds: the journal as Ask reads it, the event log, the preferences as `settings.device` has them, the
`health`, `watch` and `scheduler` sections, the sealed Health daily store, the experiment file, and the Insights view
last shown (this launch's, else the sealed last-report file), never computed; it does not ask for the Health daily
sync. A probe sends nothing, writes no document and records no event of its own, and its SQL, the probe and the result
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
  `entries.at`. `insights_tests` joins `diagTables` with the Insights trace.
- `explain experiments`: the running plan, what is put off, whether a plan can be kept, the suggestion, and per finding
  shown whether a plan tests it and why not (archived, read the same day, a measure no plan tests, an amount line shown
  with its recovery: `whyNoPlan`), else its rule and, against the suggestion's own ranking (`rankExperimentIdeas`), why
  it is left out (put off, too few values, not recorded lately, too weak) or its rank, length and power. Where
  `experimentIdea` itself gives none it says so without the gate: the experiment reasons (`ExperimentBlock`), once
  merged, replace `whyNoPlan` and that line. Adherence is worked out as `experimentAdherenceProvider` does, through
  `experimentCards`.
- `explain finding <habit> <measure>`: the habit by number, id or name, the measure by id; its findings in the last
  view with their numbers and plan, its refusals with their reason, or that it was neither (which comparisons ran needs
  the Insights trace).
- `coach packet [<part> | all]`: what the coach would be sent now, from `CoachTalk.packet`: the turn's own path for a
  turn the person starts with no words or photos, stopped at `coachTurnRequest` before the call, so it writes nothing,
  needs no Claude access, and matches what a turn sends (`test/train_proactive_test.dart`). The reads the turn takes as
  they stand (profile, logs, coach state, chat, train state, household) are held open and waited for first, since
  nothing may be listening from Settings; one that never settles is named, as the request then holds none or a
  default. Its parts and sizes, one part, or all of it as JSON. It is also what a Full scope bundle section would
  carry; none is registered yet.
- `health coverage`: the sync state, and per measure the days held, first and last, days in the last 28 and 90,
  coverage as a plan reads it, and whether a plan can test it; no values.
- `events [<area> | all] [<n>]`: the newest n (50) events, of one area or all.
