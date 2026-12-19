# Build order

Where the Swift code lives, what CI runs, how the work is proven, the milestones to a build that can replace the
Flutter app on Jack's iPhone and Watch, the server's order against them, the kept-feature checklist and the cutover.
Rows are cited by area and number from `../feature-map/`; rules are the twelve in `../feature-map/debt-lessons.md`.
"Inferred" marks what was not read from code or current documentation. Checked on 2026-12-17: this repository's
workflow triggers (`.github/workflows/*.yml`) and `CONSTITUTION.md`; GitHub's hosted `macos-26` image (generally
available, Xcode 26 base, watchOS 26 simulator runtimes listed in its release notes); and that watchOS Simulator
destinations on Apple silicon are `arm64` while the `arm64_32` slice is built only for a generic watchOS device
destination (Swift Package Index build logs and Apple developer forum threads, not Apple documentation). Nothing in
this section sends data anywhere; the one thing it moves off a device is a recorded device run, which holds only
made-up journals (section 3).

## 1. What Jack sees

Nine milestones, each a whole app, built on the `rebuild` branch and proven on the Simulator against the emulators.
There is no second app id (Jack, 2026-12-18): the new app is the same app, with the same bundle id, and installing it
on a phone replaces the old one in place. So until a phone switches, Jack sees each milestone as a short Simulator
clip (iPhone, and the Watch from M3) and in the browser prototype, not as an app on his phone. His phone switches as
soon as the new app covers what he uses, and never before logging works: there is never a time a phone with the new
app cannot log (Jack, 2026-12-18). What he uses (Jack, 2026-12-18): habits, the label reader, the coach, logging
meals and nutrition goals, and training with the Watch. The build that holds all of those is the switch build
(section 5). Between builds nothing is asked of him except new calls. His Mac is used only for
what needs a device, the GPU or signing; everything else compiles and tests on hosted runners.

## 2. Where the Swift code lives

**Decision (Jack, 2026-12-18): the same repository, no new codebase.** "The new version should be done in the same
project." The Swift app is built on a long-lived branch, `rebuild` (it exists, cut from `master`), on which the
Flutter app's code is deleted and the new app is built from the ground up at the repository root. There is no
`swift/` subfolder.

- **Work lands on `rebuild` through PRs into it.** `rebuild` merges into `master` at the switch (section 8).
- **Server changes land on `master`.** Rules, indexes and functions deploy only from `master`, and the frozen app
  must survive each of them, so they merge there first, with their rules tests, and `rebuild` merges `master` in. The
  server always goes first, because it refuses what a build has not declared, never the reverse (section 6).
- **Known-answer vectors are made on `master`.** The Dart generators run there and commit under `fixtures/`; `rebuild`
  gets them by merging `master`. Envelopes the Swift app writes reach `master`'s `fixtures/swift/` by a small PR, and
  a Dart test there opens them, so the check runs both ways against one copy (rule 1, in the place where a mismatch
  makes the journal unreadable).
- **The action schema.** `actions.schema.json` and `actions.fixture.json` (`coach-kit-and-actions.md` section 2) are
  generated from the Swift types on `rebuild`. A change to an action is two PRs: the schema file and the server check
  to `master` first (deployed), then the Swift change on `rebuild`, whose diff check fails if its types and the
  committed schema differ.
- **The frozen app stays buildable and untouched on `master`.** A fix-forward for it is one PR to `master`, with the
  same checks as today.
- **One lead, one handover, one privacy check, one debt register.** The repository is public and already carries the
  cloud lead and the privacy hook.
- **The local folder keeps its name** for now. Renaming it to `penchant` is left to the switch.

On `rebuild`, `CLAUDE.md` is rewritten for the Swift app and its rules; on `master` it is unchanged until the merge.

Layout on `rebuild` (inferred; a seam for every section, changeable until the first PR):

| Path | Holds |
| --- | --- |
| `Packages/Wire` | Watch and App Group wire models, fixed-width integers only (watch section 3) |
| `Packages/Store` | The collection table, sealing, keys, outbox, backup (seam 2); its `Actions` target is the catalogue, the only code that can reach the store's `package` write API (seam 1) |
| `Packages/Engine` | DayModel, statistics, the report, Needs (seams 3 and insights) |
| `Packages/CoachPhone` | Parser, lookups, gates, the callable client (seam 4) |
| `Packages/Kit` | Generated tokens, components, skins (seam 5) |
| `App`, `Widgets`, `Watch` | Thin targets in one Xcode project: views, intents, entitlements |
| `fixtures/` | Dart-made vectors and goldens (from `master`), Swift-made envelopes, `actions.*.json`, the coach fixtures |
| `functions/`, `firestore.rules`, `firestore.indexes.json`, `tests/firestore-rules/` | As on `master`, arriving only by merging it |

The Dart generators live on `master` in `tools/rebuild/` (tests and tools only; no shipped Flutter code changes).
Native dependencies come from Swift Package Manager only, with `firebase-ios-sdk` at the frozen app's pin or higher
(12.19.3, never lower), checked by the same kind of `Package.resolved` test as today.

## 3. CI and the Mac

Hosted runners are free while the repository is public; Jack's Mac is not free, so it gets only what needs it.

| Where | When | What runs |
| --- | --- | --- |
| `swift-checks.yml`, `macos-26`, on `rebuild` | PR into `rebuild` | `swift test` for each package on the macOS host, no Simulator (inferred: needs every package to build for macOS); a diff check that regenerates `Tokens.swift`, `actions.schema.json` and the rules field sets from the collection table and fails on a difference; an unsigned build of the app, widgets and Watch app for the iOS Simulator and for a generic watchOS device (the `arm64_32` slice) |
| `checks.yml`, Linux, on `master` (exists) | PR to `master` touching Dart or `fixtures/**` | As today, plus: the Dart tests that open Swift-made envelopes and re-open the committed vectors |
| `rules-tests.yml`, on `master` (exists) | PR touching rules | As today; each new collection's block arrives with its tests |
| `functions.yml`, on `master` (exists) | PR touching `functions/**` or `fixtures/actions/**` | As today, plus: the old fixtures against the old callables on every change (coach-brain section 13), and the new callables' checks against `actions.fixture.json` |
| `swift-after-merge.yml`, `macos-26`, on `rebuild` | Push to `rebuild`, debounced like `e2e.yml` | One Simulator run against the emulators (`demo-tracker`): the two-client test below, the in-place upgrade on the Simulator, and UI-test screenshots of the fixed render scenes in Paper, uploaded as stills for the eye |
| `swift-calibration.yml`, `macos-26`, on `rebuild` | Weekly and by hand | The null simulations at each comparison's false-alarm line (rule 11); never on a PR |
| `e2e.yml`, on `master` (exists) | Push to `master` touching Flutter paths | The frozen app's suite, unchanged, so a fix-forward is still proven |
| The Mac renderbox | A `needs-mac` issue | The recorded Simulator runs and clips; the device probes; theme frames that need Metal (a hosted runner's virtual GPU is not trusted for shader stills, inferred); the Flutter theme reference set; the local-only replay of Jack's journal through both engines; after the switch, signed installs on Jack's iPhone and Watch |

- **The two-client test** is the one end-to-end test the rebuild adds: against one emulator, the Flutter harness
  writes a journal and a household, the Swift app reads it, edits it and adds its new collections, and the Flutter
  harness reads it back and rewrites it; nothing is dropped either way (rule 9, spine section 5). The Flutter half
  is gone from `rebuild`, so the workflow checks out `master` at a pinned commit beside it and runs that half from
  there. It guards what no eye can see and what would cost the most to break.
- **`arm64_32`** (spine 3a, decision 12). A hosted runner can build the 32-bit slice but cannot run it (see the
  check at the top; inferred from those sources). So: CI builds it for a generic watchOS device; the wire and engine
  tests run on the arm64 Watch simulator; the wire package uses only fixed-width integers so width cannot change a
  value; and the device run at the switch proves the 32-bit slice, on a 32-bit Watch if one is in use.
- **Every heavy job on the Mac** runs under the load level and the project lock, as now. The whole run for a
  milestone is one `needs-mac` issue, not one per check.
- **Emulators** stay `demo-tracker`; the Swift app's startup refuses a non-`demo-` project when its emulator flag is
  set, as the Flutter app's does.

## 4. Test strategy

`CONSTITUTION.md`: the eye is the test; a test must guard something the eye cannot see and that would be costly to
break unnoticed. So the Swift tree has four kinds of proof and nothing else.

1. **Known-answer vectors** (spine section 6). Made by running the Dart code, never by copying it; committed under
   `fixtures/`; checked in both directions. Twelve sets for sealing, keys, backup, stored documents, days and
   measures (`data-sync-and-sealing.md` section 6). **The vectors PR is the first PR of the rebuild** and merges
   before any store code.
2. **Parity goldens.** The statistics at three strengths, exact, within Monte Carlo error, and decisions
   (`insights-and-models.md` section 12); the coach's reply checks from one shared fixture run by server and phone
   (`coach-brain.md` section 7); household shelves and the Watch wire models from Dart-made fixtures; the training
engine (programme advance and drop-back, start week, `planHeadline`, readiness, closing days into the ledger, owed
and miss costs, medals; `training.md`, proof); the figure functions, the query registry and the
heavy-day test (`insights-and-models.md` 2a and 11); the body-load maths (`history-and-settings.md` 5a). Goldens are
   pinned to one `master` commit and regenerated only with a named reason.
3. **One invariant test per debt rule**, each written once and holding for every later feature:

   | Rule | The test |
   | --- | --- |
   | 1 | Generated files match their source; a grep fails on a second computation of a named figure |
   | 2 | Every delete in the collection table has its cascade case |
   | 3 | Every action through the screen path, the phone tier and a server fixture gives one stored result; every action has a UI entry and a coach tool, or is on the UI-only list |
   | 4 | Food, kitchen, shopping and the coach on an account with no training profile |
   | 5 | Every stored field has a reader; no preview switch in a release build |
   | 6 | Every refusal and reason code has its own words; every route named in copy exists |
   | 7 | Kill after each kind of write, and after a coach send; all survive |
   | 8 | Every route, intent and notification fired during a session; the session is intact |
   | 9 | An unknown key round-trips; an unknown action or card is refused with update words; the two-client test |
   | 10 | Not a test: the recorded device run below |
   | 11 | The scheduled null simulations |
   | 12 | A sign-in that would open a second empty account says so; leaving a household with no household key |

4. **Proof on a device** (rule 10). A milestone is done only after a recorded run on the iPhone and Watch
   Simulators, against a made-up journal on the emulators or a test account, never Jack's own. The recording goes to
   him with the build. What only hardware shows (the 32-bit Watch slice, haptics, the background key read, shader
   cost, a live workout) is run on a device. Before the switch that device is Jack's phone, through a throwaway probe
   app with its own name and bundle id, on it for a few minutes per check (Jack, 2026-12-18; M0). Until a phone
   switches, every milestone's run is on the Simulator;
   after the switch it is on Jack's iPhone and Watch. Each section's device list
   (`watch-and-system.md` section 11, `themes-and-design.md` section 12, `today-and-needs.md` section 6,
   `coach-brain.md` section 16) is run in the milestone that ships the surface.

**Not written:** tests that pin a layout, a copy string, a colour or today's numbers; snapshot tests of screens; a
test "to prove a piece is done". The render scenes produce stills for the owner and Jack to look at; nothing asserts
on their pixels except the contrast pairs and the Terminal corner rule, which are numbers. Tests of rules, crypto
and keys are never deleted on an audit's judgement. Workers run their package's tests once at the end, on a runner.

## 5. Milestones

Each is a whole app with no placeholder (rule 5): a place, a tab or a Need exists only once its feature does, so the
bar shows only the places whose features exist, and the Needs list holds only kinds whose inputs exist. Work for
later milestones runs in parallel from the start (the engine and the theme reference sets begin at M0). The numbers
stay as other sections cite them. M7 is in two parts: M7a, food logging, and M7b, the meal plan and the household.

The order builds reach Jack:

1. M0, M1, M2.
2. M3 and M4 as one build (Jack, 2026-12-18: the coach in the conversation and the Watch and widgets "can both come
   at the same time in the same build").
3. **The switch build: M7a and M8 together.** With it the new app covers everything Jack named (section 1), so it is
   the first build that can replace the old app on his phone. Backup and restore ship in it (M4's text). Screen Time
   logging ships in it too (Jack, 2026-12-19): a permission page (the Family Controls ask, then the app and category
   picker), a DeviceActivityMonitor extension that records each day's passed step (15, 30, 60, 90, 120, 180 minutes)
   silently into the App Group, and the app sealing those into the journal; insights read them once the new
   statistics arrive (`insights-and-models.md` section 3). The second phone's Ad Hoc builds carry it only after Apple
   grants the Family Controls distribution entitlement (For Jack to do, `HANDOVER.md`).
4. After the switch: M5, M7b, M6, M9. Patterns wait for the new statistics model.

The label reader ships at M2 (section 7). Rows cut by `cut-list.md` appear in no milestone. Every build uses the real bundle id, and every build
from M1 carries the one-time handover from the old app, so whichever build first reaches a phone replaces the old
app in place (section 8).

**M0. Ground.** No app. The vectors PR to `master`; the skeleton on `rebuild`, the workflows above and the
generators; the Dart golden generator and the Flutter reference set for Paper, Terminal and Neon; and seven checks,
each a throwaway probe with a yes or no. First, the in-place upgrade rehearsal: the Swift app, installed over a copy
of the old build, reads the old app's keychain item for the journal key with nothing typed. Then: Firestore's queued
writes surviving a kill; whether the app stays alive in the background long enough to post "Your reply is ready"
locally (spine 3a, decision 7); that no Swift-written turn other than the weekly verdict's paragraph can enter a
frozen `coachTalk` request (decision 5); a widget-button intent running in the app's process; that the key, in the
keychain item the upgrade left, can be read by a background handler after first unlock (Lock Screen and Watch
answers are allowed, Jack, 2026-12-18); and the cost at rest of one Terminal and one Neon shader. The Simulator
answers what it can. Three checks need hardware: the background key read, how haptics feel, and the shader cost.
They run on Jack's iPhone through a throwaway probe app (Jack, 2026-12-18: "Yes, on my phone"). It has its own name
and bundle id, so it does not replace Penchant; it is on the phone for a few minutes per check and deleted after.
Jack's note: "Just make sure to reinstall the old one after every time you need to put the test one on, if putting
the test app on my phone replaces the old one." It does not replace it, but after each probe session the run checks
that Penchant is still installed and opens, and reinstalls it if not. The in-place keychain read needs no hardware:
the Simulator answers it, with the old Flutter build installed in a Simulator and the Swift build installed over it.
The bar is the design system's own (decision 10), so no system bar API needs a probe. One server trial: that a
conversation rebuilt between turns without thinking blocks is accepted (`coach-brain.md`'s inferred claim). *Jack
sees:* one page of seven results, each with a clip, and any design change a "no" forces.

*M0 results so far (2026-12-18; Simulator iPhone, iOS 26, emulators only; probe code is on the `rebuild` branch under
`tools/probes/`).* Five of the seven are answered, all yes:

1. In-place upgrade keychain read: yes. The Swift app, installed over the Flutter app with the same bundle id and
   entitlements, read the journal key with nothing typed (`data-sync-and-sealing.md` section 5, "Keys").
2. Firestore queued write survives a kill: yes (Firebase iOS SDK 12.19.3, persistent cache). Set the host, the
   plaintext flag and the cache in one `FirestoreSettings`; setting them after `useEmulator` dropped the plaintext flag.
3. A widget-button intent in the app's process: yes, with `LiveActivityIntent` (`watch-and-system.md` section 2).
4. Frozen `coachTalk` guard: the plan holds with three changes (`coach-brain.md` section 13).
5. Conversation rebuilt between turns without thinking blocks: yes (`coach-brain.md` section 6).

On Jack's iPhone (2026-12-18, the probe app beside Penchant; code under `tools/probes/m0-hardware/` on `rebuild`):

6. Shader cost at rest: yes. Terminal at 15 fps: 1.24 ms GPU a frame, 1.9% busy; Neon at 20 fps: 1.80 ms, 3.6%; even
   at 60 fps both stay under 2.5 ms (14.5% and 13.2% busy). Thermal state nominal throughout, Low Power Mode off.
7. Screen Time threshold records reach the app: yes. A DeviceActivityMonitor extension wrote each crossing (1, 5 and 15
   minutes of the chosen app) to both an App Group file and App Group defaults, each on the minute. The system's
   permission sheet took about a minute to appear. Jack, 2026-12-19: logging ships in the switch build, with no report
   page (`insights-and-models.md` section 3).
8. Background key read while locked: yes (second run, 2026-12-19). Start, then the side button: iOS announced the data
   lock within a second, and every background read of the AfterFirstUnlock key returned it until the background task
   ended 26 s later, while the WhenUnlocked control item was refused (so the phone really was locked). So the key itself is
   readable while locked: code that is running then can seal and save. Whether a Watch or widget answer wakes the app
   to run is not shown here; that is M3 and M4's device run.
9. Haptics: 8 of 10 good. Bad: the +1 log's `.increase` and Undo's `.decrease`. So a +1 uses `.impact(weight:
   .medium)` (rated good), and Undo uses `.impact(weight: .light)`, a single beat of the Neon press Jack rated good
   (Claude's choice, unfelt; Jack judges it on the first device build). The rest keep the probe's mapping
   (`themes-and-design.md` section 5).
10. "Your reply is ready" background time: as in the Simulator. A 20 s reply arrived in the background at +21 s and
    notified (28 s offered, 24 s granted from leaving the screen); a 60 s reply did not (29 s offered). So a reply that
    lands within the granted time notifies; a longer one waits as a strip line on Today (`coach-brain.md`, the working state).
    iOS 26's `BGContinuedProcessingTask` could keep a long reply alive with system progress UI; it is probed when the
    coach is built (M3), not before.

**M1. The journal, and logging a habit.** Sign in (Apple and email), the journal key arriving or the recovery key
typed, "Start a new journal", the second-empty-account warning; the handover from the old app's keychain item; first
run and habit presets; Today's day (the Day Dial, habit rows with +1, day navigation, the day line, the tally flash);
the Log button's habits, the amount flow, edit, delete, Undo, "What was going on?"; a habit's definition, line and
archive, on each habit's page in a first whole form (the day's entries, Edit, Your line, Archive; its trend and whole
history join at M5, and no link to Trends exists before then); offline with the outbox; sign out; Paper in light and
dark, reduce motion, largest text. The store, the actions module and the kit exist in full shape with the members
this needs. With no conversation yet, M1 opens on Today, and its bar holds only Today. *Jack sees:* a Simulator clip
against the emulators, or against his own journal on a test install: a coffee logged in a tunnel survives a force
quit and appears in the Flutter app on the Mac. Each tile's +1 logs one (Jack, 2026-12-17); a tap elsewhere on the
tile opens the habit's page. There is no guest path: sign-in is Apple or email only, plus the one-screen link step
for a frozen-app guest (`history-and-settings.md` 9.1).

**M2. Needs and the phone tier.** The Needs engine and the walk-through; the conversation as the opening
place (Jack, 2026-12-18, option C: the app opens in the conversation, or in the walk-through when something is
needed; `today-and-needs.md` section 4) and the bar with Coach first, then Today, History absent until M5; urges
and "Still there?"; mood (`logging-and-inputs.md` owns its input); the one check-in with its notification, window
and budget; day notes; weight and a workout by hand; the label reader as one flow, read on the phone, from the Log chooser's "Read a label" row, the habit form's
strength line and the amount flow's More (its meal and Foods doors join with meal logging); "type or say it" with speech on the phone and the fixed parser;
the phone tier in the conversation (log by words, undo, open a page, counts, "what's next", settings by talk); the
message kit's blocks those answers use; Settings, Reminders and "Turn off all reminders"; refused changes,
recovery-key and verify-email Needs; yesterday's gaps with "Nothing" saving a clean day (`day.markClean`,
`dayStates`); urge counts in plain words on the urge receipt; questions about the app answered on the phone from the
generated app guide (`coach-brain.md` 3.4); crash reporting. No evening "Anything to add to today?" notification
(Jack, 2026-12-17: dropped). No Claude. The phone tier meets the parser bar in `coach-brain.md` 3.3: at least 80 in
100 of the UAT's and Jack's logging phrasings parsed whole on a device, the rest shown as an editable review card of
what was read (inferred target; Jack's eye sets the final bar). *Jack sees:* the Needs walk-through open at launch,
cleared in seconds; "two coffees and a 7 for mood" typed or said, answered on the phone, offline, with Undo.

**M3 and M4: Claude in the conversation, the Watch and the system, in one build** (Jack, 2026-12-18).

The conversation itself opens the app from M2, as the phone tier, because option C needs it. "The coach" in Jack's
answer on order means Claude in the conversation, and that comes in this build with the Watch and widgets.

*M3, Claude.* The consent card and sheet, "What leaves the device", the allowance (about a hundred ordinary messages
a day, Jack, 2026-12-18), the "what I read" footer, working lines and Stop, the waiting-for-a-connection state; the
router and the first five abilities: the general coach, words-to-entries the parser could not read, quick questions
about the journal (the query runs on the phone), note tags with the one follow-up question, older notes and tag
tidying; looser questions about the app answered by `talk.general` from the cached app guide (`coach-brain.md` 3.4).
Replies are terse by default (`coach-brain.md` 5.2). The Trends chart component and the figure functions it
draws on land here, with their Dart-made goldens (`insights-and-models.md` 2a), so a chart in a reply is drawn from
proven figures; until Trends exists (M5) the kit offers no block whose tap target is unbuilt
(`coach-kit-and-actions.md` 5.2). *Leaves the device:* what each ability's row in `coach-brain.md` section 9 names,
only under ticked areas.

*M4, the Watch and the system.* The Watch app (habit list, one-tap log, Undo, complications, the Log control, the
relevant widget); iPhone widgets (Log, Next on your list), the control; "Log wine in Penchant" with a snippet and Undo;
check-in answers from the Lock Screen and the Watch; Health reads asked beside their features; Terminal and
Neon, each judged by Jack on contact sheets before it counts, which with Paper (M1) are the app's only three themes
(Jack, 2026-12-17); backup and restore (format 2, restorable in the old app), since a switched phone must always have
a way back and the switch must not wait for M9. They are built here and ship to Jack's phone in the switch build
(M7a and M8, section 8).

*Jack sees:* "am I drinking more than last month?" answered "Yes, a bit." with a chart drawn on the phone and a line
saying what was read; a tap on the wrist arriving on the phone once; the app in Terminal.

**M5. History.** The History tab: Trends as a page (chart, ranges, compare, hour ring, weekday grid, spend and
units, Health under the line, open a day), each habit's page gains its trend and whole history, the Journal and
search by words, mood history and its calendar, "What's still in you" (`history-and-settings.md` 5a), the one-page
report. *Jack sees:* every chart on the kept-feature list, as pages with the bar alive.

**M6. Patterns and the long abilities** (reaches Jack after the switch, after M7b). Patterns wait for the new statistics model (Jack,
2026-12-18); there is no port of today's engine first. M6 holds the new model (mood stage 3, `insights-and-models.md`
owns its design) and its named changes (clean days, self-logged moods behind their null simulation, Reminders,
Places and photos absent); Patterns (findings, labelled descriptions, refusals in words, what changed and when with
marked dates); Calendar as the one extra source, behind its own permission; plain comparison lines and
urge counts on the strip, Trends and the weekly card; the weekly card waiting
for the next open, Call it (its Monday row, a guess any day that week, a first score from past weeks, calls synced),
the year; and the three long abilities: the deeper look, the Letter (with 12 months and "this year"), the weekly
read with its grade on the next open. *Jack sees:* findings from the new model on his journal in the local-only
replay, reachable from Today and from the coach; a letter.

**M7. Food and the household,** in two parts. `food-and-household.md` and `cut-list.md` own what of this stays and
how it looks. Neither part reads the training profile (rule 4).

*M7a, food logging* (in the switch build, with M8). Food with no training profile: four ways to log a meal, the label
reader's meal and Foods doors, saved foods, the day's nutrients, and nutrition goals (the meal guide's protein aim
and items, on the Day and Today's protein line); the food coach for logging and questions. Jack is in a household
whose other phone keeps the frozen app, and nutrition goals read the household's `settings/food` shelf, so M7a
reads and keeps every household shelf the frozen app writes, changes none it does not yet show, and keeps writing
Jack's summary and shared targets in the current shapes (`food-and-household.md` section 10). Its run includes one
Swift phone and one Flutter phone in a household: the Flutter phone's plan, kitchen and portions are unchanged after
the Swift phone has logged meals and changed its goal. *Jack sees:* a meal logged from a label and from words, and
the day's protein against his aim.

*M7b, the meal plan and the household* (after the switch). "When you eat", kitchen, meal plan with "I had this",
dinner scheduling and its calendar blocks, shopping, weight trend and the weigh-in Need, Tonight; the household
screens (pair, leave without a key, shared shelves at level 1), children; week planning. Food spend kept small: one
"Log a shop" row and a weekly total on the meal plan, no Spend tab. The milk ladder acts, gated and fixture-proven
(`food-and-household.md` 11a); its run includes lowering a step with a plan saved, offline. Its run repeats the
mixed household with a plan. *Jack sees:* the Food tab appear when he chooses it; a week of dinners planned in the
conversation and ticked off on the Flutter app on the second person's phone.

**M8. Training** (in the switch build, with M7a). Setup and intake, the programme and start week, readiness, the plan, the session host and player,
cues, the Lock Screen player, two Watch routes and heart-rate bounds, breaches, the debrief and next-morning
check, progress (week streaks, medals and owed sessions; no standing number, Jack, 2026-12-17), the coach running the
plan. *Jack sees:* a session started on the wrist, run with the phone locked, surviving a kill and every route,
intent and notification fired during it.

**M9. The rest of the kept list.** Account settings, delete account with "Export first", export streamed to disk with "habit" columns and its note, App lock, About and
Diagnostics. Jack's phone has switched before M9 (section 8). *Jack sees:* nothing he used is missing.

## 6. The server against the milestones

The server is additive, lands on `master` and deploys on merge while the repository variable `DEPLOY_FUNCTIONS` is
`true` (its current value is read before S1; not checked here). Every server step merges, deploys and is called by a
trial script before the build that needs it is cut, because the server refuses what a build has not declared, never
the reverse. `rebuild` merges `master` in after each step.

| Step | Before | What merges |
| --- | --- | --- |
| S0 | M1 | Rules, rules tests and the server sweep's second constant for `accountState`. Each later collection's rules merge with its reader: `dayStates` M2, `allowances` (with the `eraseAllowance` callable) and `coachThread` (with its `ownerID, createdAt` index) M3, `dateMarkers`, `calls` M6, `shoppingLists` and the household `settings/shopping` shelf M7b. Food settings fold into `accountState`'s profile (spine 3a, decision 8) |
| S1 | M3 | `coachTurn`: gates, the consent check, the allowance, the router (`claude-haiku-5-5`), and `talk` (general), `log`, `ask`, `notes`, `tags`; the CI test of old fixtures against old callables |
| S2 | M6 | `coachLong`: `look`, `letter`, `week` (`claude-opus-5-5`) |
| S3 | M7a and M8 (the switch build) | `talk`'s food variant for logging and food questions, with no training gate |
| S4 | M7a and M8 (the switch build) | `talk`'s training variant, breach turns, plan-writing weeks under `coachState` version 6 |
| S3b | M7b | Meal-week planning in `talk`'s food variant; the rules for the household's dinner documents (dinner time and shared evening spans, `food-and-household.md` section 6) |
| S5 | Retirement | The eight old callables deleted by hand. The orphan job stays dry (Jack, 2026-12-17) |

The new app uses the old app's bundle id, Firebase registration, App Check registration and provisioning profiles;
nothing new is registered.
"Clean day" is saved and Call it stays (Jack, 2026-12-17), so `dayStates` (M2) and `calls` (M6) are added with
their rules.
**No last release of the frozen app** (Jack, 2026-12-18: the freeze holds). Two phones use it, Jack's and the second
person's; both switch when the new app is ready enough. What that leaves: nothing makes an old install stop writing
old shapes, so the old app on the Mac (and on a phone not yet switched) can write them until it is replaced, and the
new app tolerates them (rule 9, the two-client test); and an account deleted from the old app leaves the new
collections' sealed documents behind. S5 waits until no device runs the old app, which is removed by hand.
The daily job that finds data left by erased accounts stays dry (Jack, 2026-12-17): `DELETE_ORPHANED_DATA` stays
false at every step, so nothing in this plan deletes those documents.
**Decided (Jack, 2026-12-18):** about a hundred ordinary messages a day for one account, a server constant set at S1
and changeable without a build. No instance is kept warm: Jack, "fast enough as-is"; both coach functions start cold.

## 7. The kept-feature checklist

This is a list of what is kept, not a promise of parity with the Flutter app: rows Jack cuts on the cut page
(`cut-list.md`, approved with changes on 2026-12-18) leave their cells and are listed as "Cut" in Other. M3 and M4 ship as one build; M7a and M8 ship as the switch build, and M7a's rows are named in the Other column. Every Keep, Improve, Merge and Coach row has one milestone: the build in which its last part ships. A row whose
parts ship earlier is named in that milestone's text above. "Mac" is the later Swift Mac build (decision 5), outside
this plan. Jack rows ship in the milestone shown if his answer keeps them. Dropped rows are listed so nothing is
unaccounted for. A milestone closes only when each of its rows has been seen in the device run.

| Area | M1 | M2 | M3 | M4 | M5 | M6 | M7 | M8 | M9 | Mac | Other |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Logging (50) | 1, 2, 4, 6, 8, 9, 10, 11, 13, 18, 19, 23, 43, 44, 49 | 3, 16, 17, 24, 25, 26, 28, 30, 50 | 15, 33, 34 | 35, 37, 38, 39, 40 | 46, 48 | 14 | 47 | 32, 45 | | 12, 21, 41, 42 | Drop (Jack): 20 (no guests), 27 (no evening reminder). Cut: 5, 7, 22, 29, 31, 36 |
| Training (29) | | 26 | 20, 21, 22, 25 | | | | | 1 to 11, 13 to 18, 23, 24, 27, 28, 29 | | | 18 without its standing number (Jack). Cut: 12, 19; 22 without its Siri half |
| Claude (14) | | | 1, 2, 3, 4, 5, 6, 8, 12 | | | 7, 9, 11 | | | | | 13, 14: server jobs, unchanged. Cut: 10 |
| Food (20) | | | | | | | 1, 3, 5 to 11, 14 to 20 | | | | M7a: 1, 3, 5, 19; M7b: the rest. 14 kept small (Jack); 17's milk ladder acts (Jack); 19 kept (Jack). Cut: 2, 4, 12, 13 |
| Insights (19) | | | | | | 1 to 4, 6 to 9, 14 to 19, and 4 of the 7 sub-rows | | | | | 10 and 18: Calendar only, Reminders, Places and photos dropped (Jack); 16 kept with fixes (Jack). Cut: 5, 11, 12, 13 and the experiment notification sub-row |
| Mood (22) | | 2, 3, 4, 6, 7, 8, 9, 10, 11, 21 | 16, 20 | | 5, 12, 13, 14 | 15, 18 | | | | | Drop: 1. 18 counts self-logged moods, adjusted (Jack). 22, the new model: M6. Cut: 17, 19 |
| Trends (35) | 32, 34 | 1, 4 | | 30, 31, 33 | 9 to 19, 24, 26 | 21, 22 | | | 27, 28, 29, 35 | 5, 6, 7, 8, 20 | Drop: 2. 28 renamed to "habit" in the export (Jack); 31 three themes (Jack). Cut: 3, 23, 25 |
| Account (22) | 1, 2, 5, 7, 8, 9, 10, 13 | 16, 19 | 22 | 11, 21 | | | 15 | | 4, 6, 12, 14, 18 | 20 | Drop: 17; 3 (no guests, Jack) |

Notes on rows that span builds: logging 32, the label reader, ships at M2 from the Log chooser's "Read a label" row, the habit
form's strength line and the amount flow's More, and its meal and Foods doors join with meal logging (M7a, in the
switch build); logging 33 and 34 work on the phone in M2 and through Claude in M3; training 25 gains its food logging
actions in M7a, its training actions in M8 and its plan, kitchen and shopping actions in M7b; training 27's policy is
M2 and its session notifications M8; food 18's weight log is M2 and its weigh-in Need and trend M7b; food 20's
logging context is M7a and its plan and kitchen context M7b; insights 2's Health source is M4; account 9's saving
flow is M1 and its Need M2; account 11, backup and restore, is built in M4 and first reaches Jack's phone in the
switch build; training 23's food answers are M7a.

Jack's answers on the second calls page (2026-12-17) are applied above: guests dropped (account 3, logging 20); the
evening reminder dropped (logging 27); Call it kept with its fixes (insights 16); food spend kept small (food 14);
Calendar kept, Reminders, Places and photos dropped (insights 10 and 18, logging 14); the standing number dropped and
streaks, owed sessions and medals kept (training 18); three themes (trends 31); "habit" export columns (trends 28);
the +1 (logging 19), plain counts and comparison lines (logging 50), labelled descriptions and self-logged moods
(insights 6, mood 18), clean days, the weekly windows, the year letter (claude 11) and the acting milk ladder (food
17) built where shown; the orphan job kept dry (claude 14).

## 8. Cutover and retiring the Flutter app

The mechanism is `data-sync-and-sealing.md` section 9; this is the order.

1. **Until a phone switches:** the old app stays on both phones; the new app runs on the Simulator and on test
   installs only, against the emulators or a test account, writing only shapes the frozen app understands and new
   data in new collections.
2. **Gate for Jack's phone:** the new app covers what Jack uses, every cell of the milestones so far seen working,
   and logging works (Jack, 2026-12-18: "There should never be a time where I can't log from my phone; if I can't,
   the new app isn't ready to be installed on my phone yet."); the upgrade rehearsal repeated on a copy of the
   then-current Flutter build; a backup made by the Swift app restored in the Flutter app (backup and restore ship in the switch build, M4's
   text); the mixed-household run (M7a: the second person's frozen phone reads its plan, kitchen, portions and
   Jack's summary unchanged); and Jack's go-ahead, since this install carries a key, sign-in and data handover
   (`CLAUDE.md`, devices rule). The switch build is M7a and M8 together, on top of M1 to M4 (Jack, 2026-12-18: habits,
   the label reader, the coach, logging meals and nutrition goals, and training with the Watch).
   On switch day his phone lacks: History (Trends as a page, the Journal, mood history, the report; M5), the meal
   plan, kitchen, shopping, dinner scheduling and the household screens (M7b), Patterns, the Letter and the weekly
   read (M6), and the account page, export, App lock and About (M9). None of these is on his list. The Flutter app
   on the Mac still has them until each ships.
3. **Jack's phone and Watch, in place.** The Swift app installs over the old one, same bundle id, higher build
   number; the one-time handover runs as a durable intent. For 30 days the handover has deleted nothing and the last
   Flutter build can be reinstalled.
4. **The second person's phone and Watch** move the same way once M7b's mixed-household run has passed and the
   Swift app covers what they use.
5. **`rebuild` merges into `master`** once Jack's phone has switched. Before the merge the last Flutter commit is
   tagged `flutter-final`; the Flutter tree, `checks.yml` and `e2e.yml` leave `master` with the merge. The local
   folder may be renamed `penchant` then.
6. **The Mac keeps the Flutter app** until a Swift Mac build exists, as installed. A fix it needs is built from a
   branch cut at `flutter-final`; nothing on that branch deploys. Any account opened on the Mac stays at level 1.
7. **Retirement, per account,** the day no device opens the Flutter app on it: the level rises, the last plaintext
   is sealed, and profile answers fold into one home. For a household both members must be there.
8. **After the last account retires:** S5, and the `flutter-final` branch is deleted. The committed vectors stay as
   the record the Swift tests keep passing.

The Mac keeps the Flutter app until a Swift Mac build exists (decided on the lean, Jack, 2026-12-18), so steps 7 and
8 wait for that build.

## 9. Small fixes made in the section files

Wording only, each to match the seam's owner: the App Group handoff file is the store's, and intents run in the
app's process (`data-sync-and-sealing.md` sections 4 and seams, `logging-and-inputs.md` section 11 and seams, to
match `watch-and-system.md` section 2); the surface name on a request is not the stored `loggedVia`, which stays
one of eight (`watch-and-system.md` section 2); a new recovery key's effect is the store's to state, not "revokes"
(`coach-kit-and-actions.md` section 4); the food coach is a variant of `talk` inside the new callables, not a
separate endpoint (`food-and-household.md` section 13).

## 10. Contradictions between the first drafts

Each needed one owner's decision and edits in more than one file. All are now settled by the spine's section 3a, and
the ten section files edited in the consistency pass follow it.

1. **Check-in pace** (off, 1 or 3; six or hourly elsewhere). Settled by the spine, decision 1, then by Jack
   (2026-12-18): check-ins start once a day and rise, up to three, only when a pattern needs it.
2. **The coach's check-ins and the budget** (taking a random slot, or two a day on top). Settled by the spine,
   decision 2: at most one a day, outside the budget, never within 30 minutes of a random moment.
3. **A withdrawn prompt** (a new "withdrawn" value, or nothing written). Settled by the spine, decision 3: nothing
   reaches the server; the phone's sealed prompt file keeps moment, odds and state.
4. **When a day turns** (05:00, or food's 04:00 from a day function no section defined). Settled by the spine,
   decision 4: local-midnight day keys; one 05:00 late-night rule in the engine's DayModel; 04:00 a named parity
   difference.
5. **Where the conversation is stored** (a new collection, or keys on `coachMessages`). Settled by the spine,
   decision 5, revised in the review pass: a new collection, `coachThread`, because the frozen app sends every
   `coachMessages` text turn to Claude.
6. **The consent record** (server-readable, or sealed in `accountState`). Settled by the spine, decision 6: areas
   and version in plaintext on `accountState`, owner-written.
7. **A "reply is ready" notification** (sent, or impossible without remote push). Settled by the spine, decision 7:
   a ninth local kind only if the M0 probe allows; otherwise a strip line.
8. **Collections the store's checklist did not list.** Settled by the spine, decision 8: `allowances/{uid}`,
   `shoppingLists/{uid}` and the household `settings/shopping` shelf are in the store's table; food settings fold
   into `accountState`'s profile.
9. **Action names** (four naming schemes; food, night-out and session rows missing). Settled by the spine,
   decision 9: the catalogue's ids everywhere; the catalogue gained the kitchen, shopping, budget, children, Night
   out, session and `place.open` rows.
10. **The bar** (system tab view with a bottom accessory, or a themed bar). Settled by the spine, decision 10: one
    custom bar in every theme, drawn by the design system.
11. **Rows no section designed** (Training screens; Trends views, report, App lock, sign-in, account, About and
    Diagnostics). Settled by the spine, decision 11: `training.md` and `history-and-settings.md`.
12. **Running tests on the 32-bit Watch slice.** Settled by the spine, decision 12: CI builds it for a generic
    watchOS device, tests run on the arm64 simulator, the device run proves the slice.
13. **The spine** (place count, Settings as a place, the Coach's position, the question count). Settled by the
    spine's own edit, then by Jack (2026-12-18): four places, Settings a page from Today, and the app opening in the
    conversation (option C), with Coach first in the bar; every call since answered (spine section 1).

## Seams I assumed

- `data-sync-and-sealing.md`: the generator for the vectors is a Dart test that writes files and changes no
  shipped code; the collection table can emit the rules' field sets for the diff check; the cutover mechanics.
- `coach-kit-and-actions.md`: `actions.schema.json` and `actions.fixture.json` are generated by a command a runner
  can execute without a Simulator.
- `coach-brain.md`: the new callables live in their own folder under `functions/`; each ability has a trial script
  that runs against made-up journals; abilities can be deployed in the three groups of section 6.
- `insights-and-models.md`: the engine package builds and tests without UIKit; the golden generator runs on Linux.
- `themes-and-design.md`: Paper is whole at M1; Terminal and Neon can land at M4 without changing any screen.
- `today-and-needs.md`: the Needs engine accepts kinds arriving milestone by milestone; a bar with one or two tabs
  is a designed state, not a gap.
- `watch-and-system.md`: Watch logging does not depend on Training; the session engine arrives whole at M8.
- `food-and-household.md`: nothing in M1 to M4 needs a food record; meal logging and nutrition goals arrive whole in
  M7a, and nothing in M7a needs the meal plan. A habit's usual food (logging 7) is cut.

## Questions for Jack

None open. Every question this plan asked is answered; the answers below are applied throughout.

## Decided, 2026-12-18 (Jack, two calls after the plan page)

- **What his phone needs before it switches:** "Those, plus training with the Watch": habits, the label reader, the
  coach, logging meals and nutrition goals, and training with the Watch. The switch build is M7a and M8 together
  (section 5); backup and restore ship in it.
- **Hardware checks:** "Yes, on my phone": a throwaway probe app on his iPhone for a few minutes per check, with his
  note to reinstall the old app if the test app ever replaces it (M0).

## Decided, 2026-12-18 (Jack, on the plan page)

The 18 feature-map questions were answered on 2026-12-17. The plan's own questions, by subject:

- **Where the conversation sits:** option C, the app opens in the conversation; when something is needed it opens in
  the Needs walk-through (`today-and-needs.md`).
- **No number on the app icon;** a dot on Today only while something is about to expire, always clearable.
- **Claude's proposed changes:** one reversible change applies at once with Undo; anything that edits or deletes
  what you made, changes a setting or touches many records waits for a tap.
- **The Watch, widgets and Lock Screen follow the theme** in colour, type and shape, with no animation.
- **Terminal's licensed typeface (Comic Code) goes into every build Jack makes**, all targets. Jack: "This is
  noncommercial, undistributed personal software and well within the licence I paid for." It stays out of the public
  repository: builds copy it from the Mac's font folder; CI and renders keep Red Hat Mono (`themes-and-design.md`).
- **Check-ins and notifications:** at most 6 notifications a day; check-ins start once a day, rising only when a
  pattern needs it; offered once, on day 3 or when a pattern first needs them, never again after a no; never through
  a Focus; answers from the Lock Screen and the Watch allowed, both. Workout step alerts are ordinary notifications.
- **The coach:** about a hundred ordinary messages a day; no warm instance (Jack: "fast enough as-is"); replies terse
  by default (`coach-brain.md`); both apps' limits usable in one day while both exist; the fixed parser first, the
  Apple model in the build after; meals planned a day per step; a rough protein aim shown at once with no training,
  marked rough; a size line is a one-tap confirm.
- **Statistics:** patterns wait for the new statistics model, with no port first; the two over-reporting comparisons
  start hidden until fixed.
- **No second app id:** the new app is the same app and replaces the old one in place. The phone switches as soon as
  the new app covers what Jack uses, never before logging works.
- **No last release of the frozen app:** the freeze holds; both phones switch when the new app is ready enough.
- **Order:** the coach in the conversation and the Watch and widgets in one build, after logging.
- **The Mac keeps the old app** until a Swift Mac build exists.
- **Recovery keys are never revoked** in this plan. Jack: "I am EXTREMELY WARY about the idea of locking out old
  recovery keys!" A new recovery key behaves as today (`data-sync-and-sealing.md` section 5).
- **The cut list** is approved with changes (`cut-list.md`): the label reader stays, more streamlined; protein and
  other nutrition goals stay in some form.
- **Same project:** the new app is built on the `rebuild` branch of this repository (section 2).
- **The plan is approved** with these changes. Groundwork has started.
