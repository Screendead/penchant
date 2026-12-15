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

**The console** has a place on the page and no probes yet.
