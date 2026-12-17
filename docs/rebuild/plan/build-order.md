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

Nine builds, each installed on his iPhone beside the Flutter app and each usable for real from the first: the first
logs a coffee against his real journal in a tunnel; the last replaces the Flutter app in place. Before each he gets a
short recording of it running on the phone (and the Watch from the fourth), not a test report. Between builds
nothing is asked of him except the calls in the last section. His Mac is used only for what needs a device, the GPU
or signing; everything else compiles and tests on hosted runners.

## 2. Where the Swift code lives

**Decision: the same repository, in a new top-level folder `swift/`, with shared fixtures in a new top-level
`fixtures/`.** Not a new repository. Reasons, each a thing the other sections already rely on:

- **Vectors run both ways in one CI.** `data-sync-and-sealing.md` section 6 has a Dart test (in `checks.yml`) open
  Swift-written envelopes, and Swift tests open Dart-written ones. In two repositories one side would test against a
  copy, which is rule 1's two sources of truth, in the place where a mismatch makes the journal unreadable.
- **The server reads a file the Swift build generates.** `actions.schema.json` and `actions.fixture.json`
  (`coach-kit-and-actions.md` section 2) are generated from Swift types and read by `functions/`. One PR changes the
  action, the schema and the server check together, and CI fails on a stale copy.
- **Rules, indexes and functions deploy from one `master`.** Rules reach production only through CI on merge, and
  each new collection ships rules, rules tests and its reader in one PR (rule 5). A second repository could not carry
  that PR.
- **The frozen app stays buildable and untouched.** Flutter owns `ios/`, `macos/`, `lib/` and `test/`; the Swift app
  never edits them. A fix-forward for the frozen app is still one PR here, with the same checks as today.
- **One lead, one handover, one privacy check, one debt register.** The repository is public and already carries the
  cloud lead and the privacy hook.

Costs, and how each is met: Swift-only merges would start `checks.yml` and `e2e.yml` (both ignore only prose), so
`swift/**` joins their ignored paths while `fixtures/**` stays a trigger; `CLAUDE.md` is 24 bytes under its 28,000-byte cap
(`test/claude_md_size_test.dart`), so the Swift
app's rules live in `swift/README.md` and `CLAUDE.md` gains one line pointing at it (the cap rises only on Jack's
say-so).

Layout (inferred; a seam for every section, changeable until the first PR):

| Path | Holds |
| --- | --- |
| `swift/Packages/Wire` | Watch and App Group wire models, fixed-width integers only (watch section 3) |
| `swift/Packages/Store` | The collection table, sealing, keys, outbox, backup (seam 2) |
| `swift/Packages/Actions` | The catalogue; the only importer of the store's write API (seam 1) |
| `swift/Packages/Engine` | DayModel, statistics, the report, Needs (seams 3 and insights) |
| `swift/Packages/CoachPhone` | Parser, lookups, gates, the callable client (seam 4) |
| `swift/Packages/Kit` | Generated tokens, components, skins (seam 5) |
| `swift/App`, `swift/Widgets`, `swift/Watch` | Thin targets in one Xcode project: views, intents, entitlements |
| `fixtures/` | Dart-made vectors and goldens, Swift-made envelopes, `actions.*.json`, the coach fixtures |
| `tools/rebuild/` | The Dart generators (tests and tools only; no shipped Flutter code changes) |

Native dependencies come from Swift Package Manager only, with `firebase-ios-sdk` at the frozen app's pin or
higher (12.19.3, never lower), checked by the same kind of `Package.resolved` test as today.

## 3. CI and the Mac

Hosted runners are free while the repository is public; Jack's Mac is not free, so it gets only what needs it.

| Where | When | What runs |
| --- | --- | --- |
| `swift-checks.yml`, `macos-26` | PR touching `swift/**` or `fixtures/**` | `swift test` for each package on the macOS host, no Simulator (inferred: needs every package to build for macOS); a diff check that regenerates `Tokens.swift`, `actions.schema.json` and the rules field sets from the collection table and fails on a difference; an unsigned build of the app, widgets and Watch app for the iOS Simulator and for a generic watchOS device (the `arm64_32` slice) |
| `checks.yml`, Linux (exists) | PR touching Dart or `fixtures/**` | As today, plus: the Dart tests that open Swift-made envelopes and re-open the committed vectors |
| `rules-tests.yml` (exists) | PR touching rules | As today; each new collection's block arrives with its tests |
| `functions.yml` (exists) | PR touching `functions/**` or `fixtures/actions/**` | As today, plus: the old fixtures against the old callables on every change (coach-brain section 13), and the new callables' checks against `actions.fixture.json` |
| `swift-after-merge.yml`, `macos-26` | Push to `master` touching `swift/**`, debounced like `e2e.yml` | One Simulator run against the emulators (`demo-tracker`): the two-client test below, and UI-test screenshots of the fixed render scenes in Paper, uploaded as stills for the eye |
| `swift-calibration.yml`, `macos-26` | Weekly and by hand | The null simulations at each comparison's false-alarm line (rule 11); never on a PR |
| `e2e.yml` (exists) | Push to `master` touching Flutter paths | The frozen app's suite, unchanged, so a fix-forward is still proven |
| The Mac renderbox | A `needs-mac` issue | Signed installs on Jack's iPhone and Watch; the recorded device runs; theme frames that need Metal (a hosted runner's virtual GPU is not trusted for shader stills, inferred); the Flutter theme reference set with the licensed face present, kept out of the repository; the local-only replay of Jack's journal through both engines |

- **The two-client test** is the one end-to-end test the rebuild adds: against one emulator, the Flutter harness
  writes a journal and a household, the Swift app reads it, edits it and adds its new collections, and the Flutter
  harness reads it back and rewrites it; nothing is dropped either way (rule 9, spine section 5). It guards what no
  eye can see and what would cost the most to break.
- **`arm64_32`** (spine 3a, decision 12). A hosted runner can build the 32-bit slice but cannot run it (see the
  check at the top; inferred from those sources). So: CI builds it for a generic watchOS device; the wire and engine
  tests run on the arm64 Watch simulator; the wire package uses only fixed-width integers so width cannot change a
  value; and the device run proves the 32-bit slice, on a 32-bit Watch if one is in use.
- **Every heavy job on the Mac** runs under the load level and the project lock, as now. The whole device run for a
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

4. **Proof on a device** (rule 10). A milestone is done only after a recorded run on Jack's iPhone, and on his Watch
   from M4, against a made-up journal on the emulators or a test account, never his own. The recording goes to him
   with the build. Each section's device list (`watch-and-system.md` section 11, `themes-and-design.md` section 12,
   `today-and-needs.md` section 6, `coach-brain.md` section 16) is run in the milestone that ships the surface.

**Not written:** tests that pin a layout, a copy string, a colour or today's numbers; snapshot tests of screens; a
test "to prove a piece is done". The render scenes produce stills for the owner and Jack to look at; nothing asserts
on their pixels except the contrast pairs and the Terminal corner rule, which are numbers. Tests of rules, crypto
and keys are never deleted on an audit's judgement. Workers run their package's tests once at the end, on a runner.

## 5. Milestones

Each is a whole app with no placeholder (rule 5): a place, a tab or a Need exists only once its feature does, so the
bar shows two tabs until Food and Training land, and the Needs list holds only kinds whose inputs exist. Work for
later milestones runs in parallel from the start (the engine port and the theme reference sets begin at M0); the
order below is the order builds reach Jack. Every build from M1 to M8 runs under the second bundle id.

**Waits on Jack:** whether the Swift app may run under a second bundle id beside the old app while it is built. If
not, M1 to M8 are proven on the Simulator and a spare install only, and Jack's daily use starts at M9.

**M0. Ground.** No app. The vectors PR; the `swift/` skeleton, the workflows above and the generators; the Dart
golden generator and the Flutter reference set for Paper, Terminal and Neon; and eight device checks, each a
throwaway probe with a yes or no: the journal key read from the second bundle id; Firestore's queued writes
surviving a kill; the in-place upgrade rehearsal on a copy of the old build; whether the app stays alive in the
background long enough to post "Your reply is ready" locally (spine 3a, decision 7); that no Swift-written turn
other than the weekly verdict's paragraph can enter a frozen `coachTalk` request (decision 5); a widget-button intent
running in the app's process; whether the key can be read by a background handler after first unlock; and the cost
at rest of one Terminal and one Neon shader. The bar is the design system's own (decision 10), so no system bar API
needs a probe; the bar itself is seen working on Jack's iPhone at M1, before anything is built on it. One server trial: that a conversation
rebuilt between turns without thinking blocks is accepted (`coach-brain.md`'s inferred claim). *Jack sees:* one page
of eight results, each with a clip, and any design change a "no" forces.

**M1. The journal, and logging a habit.** Sign in (Apple and email), the journal key arriving or the recovery key
typed, "Start a new journal", the second-empty-account warning; first run and habit presets; Today's day (the Day
Dial, habit rows with +1, day navigation, the day line, the tally flash); the Log button's habits, the amount flow,
edit, delete, Undo, "What was going on?"; a habit's definition, line and archive, on each habit's page in a first
whole form (the day's entries, Edit, Your line, Archive; its trend and whole history join at M5, and no link to
Trends exists before then); offline with the outbox; sign
out; Paper in light and dark, reduce motion, largest text. The store, the actions module and the kit exist in
full shape with the members this needs. *Jack sees:* his own journal in a second app; a coffee logged in a tunnel
survives a force quit and appears in the Flutter app on the Mac. Each tile's +1 logs one (Jack, 2026-12-17); a tap
elsewhere on the tile opens the habit's page. There is no guest path: sign-in is Apple or email only, plus the
one-screen link step for a frozen-app guest (`history-and-settings.md` 9.1).

**M2. Today's list and the phone's coach.** The Needs engine, the strip and the bar with History absent until M5
(Today alone needs no tab bar; the coach bar and Log sit at the foot); urges and "Still there?"; mood (wheel,
words, about-tags, petals, edit); the one check-in with its notification, window and budget; day notes; weight and
a workout by hand; "type or say it" with speech on the phone and the fixed parser; the phone tier in the
conversation (log by words, undo, open a page, counts, "what's next", settings by talk); the message kit's blocks
those answers use; Settings, Reminders and "Turn off all reminders"; refused changes, recovery-key and verify-email
Needs; yesterday's gaps with "Nothing" saving a clean day (`day.markClean`, `dayStates`); urge counts in plain words on
the urge receipt; questions about the app answered on the phone from the generated app guide (`coach-brain.md` 3.4);
crash reporting. No evening "Anything to add to today?" notification (Jack, 2026-12-17: dropped). No Claude. The phone tier meets the parser bar in `coach-brain.md` 3.3: at least 80 in 100 of the UAT's
and Jack's logging phrasings parsed whole on a device, the rest shown as an editable review card of what was read
(inferred target; Jack's eye sets the final bar). *Jack sees:* an opening list he can clear in seconds; "two coffees and a 7 for
mood" typed or said, answered on the phone, offline, with Undo.

**M3. Claude in the conversation.** The consent card and sheet, "What leaves the device", the allowance, the
"what I read" footer, working lines and Stop, the waiting-for-a-connection state; the router and the first five
abilities: the general coach, words-to-entries the parser could not read, quick questions about the journal (the
query runs on the phone), note tags with the one follow-up question, older notes and tag tidying; looser questions
about the app answered by `talk.general` from the cached app guide (`coach-brain.md` 3.4). The Trends chart
component and the figure functions it draws on land here, with their Dart-made goldens (`insights-and-models.md`
2a), so a chart in a reply is drawn from proven figures; until Trends exists (M5) the kit offers no block whose tap
target is unbuilt (`coach-kit-and-actions.md` 5.2). *Jack sees:* one
conversation that answers "am I drinking more than last month?" with a chart drawn on the phone and a line saying
what was read. *Leaves the device:* what each ability's row in `coach-brain.md` section 9 names, only under ticked
areas.

**M4. The Watch and the system.** The Watch app (habit list, one-tap log, Undo, complications, the Log control,
the relevant widget); iPhone widgets (Log, Last week, Next on your list), the control, Night out; "Log wine in
Penchant" with a snippet and Undo; the one coach phrase for Siri; Health reads asked beside their features and the
behind-a-switch writes (a habit's entries, State of Mind); Terminal and Neon, each judged by Jack on contact sheets
before it counts, which with Paper (M1) are the app's only three themes (Jack, 2026-12-17). *Jack sees:* a tap on the wrist arriving on the phone once; his phone in Terminal.

**M5. History.** The History tab: Trends as a page (chart, ranges, compare, hour ring, weekday grid, spend and
units, Health under the line, open a day), each habit's page gains its trend and whole history, the Journal and
search by words, mood history and its calendar, "What's still in you" (`history-and-settings.md` 5a), the one-page
report. *Jack sees:* every chart on the kept-feature list, as pages with the bar alive.

**M6. Patterns and the long abilities.** The engine equal to Dart on the goldens, then its named changes (clean
days, self-logged moods behind their null simulation, Reminders, Places and photos absent); Patterns (findings,
labelled descriptions, refusals in words, what changed and when with marked dates, experiments); Calendar as the one
extra source, behind its own permission; plain comparison lines and urge counts on the strip, Trends and the weekly
card; "Last night", the heavy-day question, the weekly card waiting for the next open, Call it (its Monday row, a
guess any day that week, a first score from past weeks, calls synced), the year; and the three long abilities: the
deeper look, the Letter (with 12 months and "this year"), the weekly read with its grade on the next open. *Jack sees:* the same
findings as the Flutter app on the same journal, reachable from Today and from the coach; a letter.

**M7. Food and the household.** Food with no training profile: five ways to log a meal, the label reader, saved
foods and batches, the day's nutrients, "When you eat", kitchen, meal plan with "I had this", shopping, weight
trend and the weigh-in Need, the meal guide, Tonight; the household (pair, leave without a key, shared shelves at
level 1), children; the food coach and week planning. Its device run includes one Swift phone and one Flutter phone
in a household. Food spend kept small: one "Log a shop" row and a weekly total on the meal plan, no Spend tab. The
milk ladder acts, gated and fixture-proven (`food-and-household.md` 11a); its device run includes lowering a step
with a plan saved, offline. *Jack sees:* the Food tab appear when he chooses it; a week of dinners planned in the conversation
and ticked off on the Flutter app on the second person's phone.

**M8. Training.** Setup and intake, the programme and start week, readiness, the plan, the session host and player,
cues, the Lock Screen player, three Watch routes and heart-rate bounds, breaches, the debrief and next-morning
check, progress (week streaks, medals and owed sessions; no standing number, Jack, 2026-12-17), the coach running the
plan. *Jack sees:* a session started on the wrist,
run with the phone locked, surviving a kill and a "Tell my coach" from Siri.

**M9. The build that replaces the Flutter app.** Account settings, delete account with "Export first", backup and
restore (format 2, restorable in the old app), export streamed to disk with "habit" columns and its note, App lock, About and Diagnostics; the
handover; the real bundle id. Section 8. *Jack sees:* an update to Penchant on his phone, with nothing typed and
nothing lost.

**Waits on Jack:** whether the first Swift build shows today's patterns or waits for the new "what affects what"
model. On the lean (port first), stage 3 (mood 22) is the first work after M9; on the other answer M6 holds the
new model and moves after M8.

## 6. The server against the milestones

The server is additive and deploys on merge while the repository variable `DEPLOY_FUNCTIONS` is `true` (its current
value is read before S1; not checked here). Every server step merges, deploys and is called by a trial script
before the build that needs it is cut, because the server refuses what a build has not declared, never the reverse.

| Step | Before | What merges |
| --- | --- | --- |
| S0 | M1 | Rules, rules tests and the server sweep's second constant for `accountState`; the second bundle id registered for App Check. Each later collection's rules merge with its reader: `dayStates` M2, `allowances` (with the `eraseAllowance` callable) and `coachThread` (with its `ownerID, createdAt` index) M3, `dateMarkers`, `calls` M6, `shoppingLists` and the household `settings/shopping` shelf M7. Food settings fold into `accountState`'s profile (spine 3a, decision 8) |
| S1 | M3 | `coachTurn`: gates, the consent check, the allowance, the router (`claude-haiku-5-5`), and `talk` (general), `log`, `ask`, `notes`, `tags`; the CI test of old fixtures against old callables |
| S2 | M6 | `coachLong`: `look`, `letter`, `week` (`claude-opus-5-5`) |
| S3 | M7 | `talk`'s food variant and meal-week planning, with no training gate |
| S4 | M8 | `talk`'s training variant, breach turns, plan-writing weeks under `coachState` version 6 |
| S5 | Retirement | The eight old callables deleted by hand. The orphan job stays dry (Jack, 2026-12-17) |

The second app's registration in the Firebase project, its App Check registration and its provisioning profile are
Jack's own actions before S0, not merges.
"Clean day" is saved and Call it stays (Jack, 2026-12-17), so `dayStates` (M2) and `calls` (M6) are added with
their rules.
**Waits on Jack:** whether the frozen Flutter app may get one small compatibility release. If yes it is built at
M9, reads the account's level, goes read-only once the account has moved on and sweeps the new collections on
delete; if no, S5 depends on removing the old app from every device by hand.
The daily job that finds data left by erased accounts stays dry (Jack, 2026-12-17): `DELETE_ORPHANED_DATA` stays
false at every step, so an account deleted from the old app leaves the new collections' sealed documents behind, and
nothing in this plan deletes them.
**Waits on Jack:** how much Claude one account gets in a day, and whether one server instance is kept warm. Both are
server constants set at S1 and changeable without a build.

## 7. The kept-feature checklist

This is a list of what is kept, not a promise of parity with the Flutter app: rows Jack cuts on the cut page
(collected question 25) leave their cells. Every Keep, Improve, Merge and Coach row has one milestone: the build in which its last part ships. A row whose
parts ship earlier is named in that milestone's text above. "Mac" is the later Swift Mac build (decision 5), outside
this plan. Jack rows ship in the milestone shown if his answer keeps them. Dropped rows are listed so nothing is
unaccounted for. A milestone closes only when each of its rows has been seen in the device run.

| Area | M1 | M2 | M3 | M4 | M5 | M6 | M7 | M8 | M9 | Mac | Other |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Logging (50) | 1, 2, 4, 6, 8, 9, 10, 11, 13, 18, 19, 23, 43, 44, 49 | 3, 16, 17, 24, 25, 26, 28, 30, 50 | 15, 33, 34 | 5, 31, 35, 36, 37, 38, 39, 40 | 46, 48 | 14, 22, 29 | 7, 32, 47 | 45 | | 12, 21, 41, 42 | Drop (Jack): 20 (no guests), 27 (no evening reminder) |
| Training (29) | | 26 | 20, 21, 25 | 19, 22 | | | | 1 to 18, 23, 24, 27, 28, 29 | | | 18 without its standing number (Jack) |
| Claude (14) | | | 1, 2, 3, 4, 5, 6, 8, 12 | 10 | | 7, 9, 11 | | | | | 13, 14: server jobs, unchanged |
| Food (20) | | | | | | | 1 to 20 | | | | 14 kept small (Jack); 17's milk ladder acts (Jack) |
| Insights (19) | | | | | | 1 to 19, and the 7 sub-rows | | | | | 10 and 18: Calendar only, Reminders, Places and photos dropped (Jack); 16 kept with fixes (Jack) |
| Mood (22) | | 2, 3, 4, 6, 7, 8, 9, 10, 11, 21 | 16, 20 | 19 | 5, 12, 13, 14 | 15, 17, 18 | | | | | Drop: 1. 18 counts self-logged moods, adjusted (Jack). After M9: 22 |
| Trends (35) | 32, 34 | 1, 3, 4 | | 30, 31, 33 | 9 to 19, 24, 26 | 21, 22, 23, 25 | | | 27, 28, 29, 35 | 5, 6, 7, 8, 20 | Drop: 2. 28 renamed to "habit" in the export (Jack); 31 three themes (Jack) |
| Account (22) | 1, 2, 5, 7, 8, 9, 10, 13 | 16, 19 | 22 | 21 | | | 15 | | 4, 6, 11, 12, 14, 18 | 20 | Drop: 17; 3 (no guests, Jack) |

Notes on rows that span builds: logging 33 and 34 work on the phone in M2 and through Claude in M3; training 25
gains its food actions in M7 and its training actions in M8; training 27's policy is M2 and its session
notifications M8; food 18's weight log is M2 and its weigh-in Need and trend M7; insights 2's Health source is M4;
account 9's saving flow is M1 and its Need M2; training 23's food answers are M7.

Jack's answers on the second calls page (2026-12-17) are applied above: guests dropped (account 3, logging 20); the
evening reminder dropped (logging 27); Call it kept with its fixes (insights 16); food spend kept small (food 14);
Calendar kept, Reminders, Places and photos dropped (insights 10 and 18, logging 14); the standing number dropped and
streaks, owed sessions and medals kept (training 18); three themes (trends 31); "habit" export columns (trends 28);
the +1 (logging 19), plain counts and comparison lines (logging 50), labelled descriptions and self-logged moods
(insights 6, mood 18), clean days, the weekly windows, the year letter (claude 11) and the acting milk ladder (food
17) built where shown; the orphan job kept dry (claude 14).

## 8. Cutover and retiring the Flutter app

The mechanism is `data-sync-and-sealing.md` section 9; this is the order.

1. **M1 to M8:** both apps on Jack's phone, one account, the Swift app writing only shapes the frozen app
   understands and new data in new collections. The old app's reminders and Health writes are off on that phone.
2. **Gate for Jack's phone:** every M1 to M9 cell above seen on the device; the upgrade rehearsal repeated on a
   copy of the then-current Flutter build; a backup made by the Swift app restored in the Flutter app;
   and Jack's go-ahead, since this install carries a key, sign-in and data handover (`CLAUDE.md`, devices rule).
3. **Jack's phone and Watch, in place.** The Swift app ships under the real bundle id with a higher build number;
   the one-time handover runs as a durable intent; the development app is deleted. For 30 days the handover has
   deleted nothing and the last Flutter build can be reinstalled.
4. **The second person's phone and Watch** move the same way once M7's mixed-household run has passed and the
   Swift app covers what they use.
5. **The Mac keeps the Flutter app** until a Swift Mac build exists. So the frozen app outlives the phone cutover,
   `checks.yml`, `e2e.yml` and the Flutter tree stay, and any account opened on the Mac stays at level 1.
6. **Retirement, per account,** the day no device opens the Flutter app on it: the level rises, the last plaintext
   is sealed, profile answers fold into one home, and new keys in old envelopes become allowed. For a household
   both members must be there.
7. **After the last account retires:** S5; one PR removes `lib/`, `test/`, `integration_test/`, the Flutter `ios/`
   and `macos/` trees and their workflows; the Dart generators go with them, and the committed vectors stay as the
   record the Swift tests keep passing.

**Waits on Jack:** how long the Mac keeps the Flutter app once the phones have moved. On the lean (keep it), steps
6 and 7 wait for a Swift Mac build; on the other answer they follow step 4.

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

1. **Check-in pace** (off, 1 or 3; six or hourly elsewhere). Settled by the spine, decision 1: off, once or three
   times a day.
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
    spine's own edit: four places, Settings a page from Today, the coach a field above the bar; the 17 calls since
    answered (spine section 1).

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
- `food-and-household.md`: nothing in M1 to M6 needs a food record except a habit's usual food (logging 7), which
  waits for M7.

## New questions for Jack

1. **After logging works, which comes first: Claude in the conversation, or the Watch and widgets?** Neither
   blocks the other, and both are built in parallel; the question is which build reaches you first. Claude first gives a coach-first app to
   judge early, on the phone only. Watch first gives wrist logging early and leaves the conversation answering
   only what the phone can. Lean: Claude first.
2. **Does your phone switch to the new app only at full parity, or as soon as it covers what you use?** Until the
   switch, both apps sit on your phone. Full parity means every kept feature is seen working first, at the
   ninth build. Switching earlier ends the double install sooner but leaves anything unbuilt reachable only on the Mac.
   Lean: full parity, since the second app costs you nothing while it waits.

## Questions for Jack, collected

Every new question from the ten sections, merged where two asked the same thing. The 18 questions in the feature
map are answered (the Mac question by the first-build call, the other 17 on the second calls page, 2026-12-17) and
followed throughout the plan.

**The shape of the app**

1. **Where does the conversation sit: a field always on screen, a tab, or the opening screen itself?** Today it is
   one tab of four and reads as a training page; eight testers were unsure it was where to ask about habits or food.
   Your goal says the chat should be the main way people use the app. Three options, each mocked as a still of the
   7:00 open: (a) a field above the tabs on every screen, raising the conversation over where you are, at the cost of
   a strip of height and a custom bar; the app opens on Today. (b) a tab, simpler, one of several equals again. (c)
   the app opens in the conversation, its first message of the day being today's checklist as a card you tick in
   place, with Today one tap away; the most coach-first, but the day's dial and tiles are no longer the first thing
   seen, and an empty or offline morning opens on a thread. Lean: (a), because it keeps the checklist and the day in
   one glance while making the coach reachable from everywhere; (c) is the one to choose if you want chat first
   in fact, not only in reach. If nothing is decided: (a).
2. **Should Penchant ever put a number on its app icon?** Today the Coach tab carries a count one tester could
   clear only by agreeing to something untrue. Lean: no icon badge; a dot on Today only while something is about
   to expire, always clearable. If nothing is decided: no badge.
3. **When Claude, not the phone, proposes a change, does it apply at once with Undo or wait for a tap?** Today it
   applies at once. Lean: one reversible change (a log, a move, a tick) applies at once with Undo; anything that
   edits or deletes what you made, changes a setting or touches many records waits for your tap.
4. **Should the Watch, widgets and Lock Screen follow the chosen theme?** Today they are always the plain look.
   Lean: follow it in colour, type and shape, with no animation there.
5. **Should Terminal keep its licensed typeface?** Today it loads only on your own builds; everyone else sees a
   free face. Licensing it for the app has unknown terms. Lean: keep it on your own builds only, as today.

**Check-ins and notifications**

6. **May a check-in be answered from the Lock Screen or the Watch without opening the app?** Today every answer
   opens the app, because the key that seals the journal cannot be read by the part of iOS that handles a
   notification button. Allowing it lets that key be read in the background once the phone has been unlocked since
   starting, and adds one screen to the Watch showing only the check-in's choices. More answers land inside the
   hour that counts. Lean: allow both.
7. **Should check-ins be offered unasked in the first week, off unless the person says yes?** Today they are found
   only in Settings and no tester learned what one was. The plan offers them once, as a checklist row on day 3 or
   when a pattern first waits for them, and never again after a no. Lean: offer them that way.
8. **May a check-in break through a Focus?** An answer counts for 60 minutes; in a Focus it arrives late and the
   sample is lost. Breaking through interrupts a Focus up to three times a day. Lean: no.
9. **Should workout step alerts on a locked phone with no Watch sound through Silent and a Focus?** A new iOS
   alarm feature allows it, with its own permission. Lean: no; ordinary notifications, and spoken cues if the
   phone's own workout session keeps the app awake.

**The coach**

10. **How much Claude does one account get in a day?** Today ten separate, approximate limits; the rebuild has one
    exact allowance. Lean: about a hundred ordinary messages, a letter counting as ten. If nothing is decided,
    that ships.
11. **May the coach's server keep one instance warm?** Without it the first reply after a quiet spell is a few
    seconds slower; with it there is a small standing monthly cost. Lean: yes, for ordinary turns only.
12. Decided in the review pass on the lean (spine 3a, decision 13: both apps' limits accepted); not asked.
13. Decided in the review pass on the lean (spine 3a, decision 14: fixed parser first, Apple model next); not asked.
14. Decided in the review pass on the lean (spine 3a, decision 15: meals planned a day per step); not asked.
15. **With no training set up, does the meal guide show a rough protein aim at once, or ask six questions first?**
    Lean: show the rough aim, marked as rough, and ask when the person plans meals or taps "Why?".

**Statistics**

16. **Does the first Swift build show today's patterns, or wait for the new "what affects what" model you approved
    on 16 December?** That model can now only be built in Swift. Port first: the new app's patterns equal the old
    app's from the start, and the new model swaps in later. New model first: patterns, the weekly card and the
    coach's pattern answers wait for it. Lean: port first. If nothing is decided: port first.
17. **May the two comparisons that over-report start hidden?** Weight trend against a habit shows a false pattern
    to about 12 in 100 people where the limit is 10; mood before a use over-reports at hourly check-ins. Hidden, a
    real weight link shows nothing until the fix. Lean: hide them. If nothing is decided: hidden.

**Two apps at once, and the old app's end**

18. **May the new app run under a second bundle id beside the old app while it is built?** One phone cannot hold
    two apps with one id. It needs a second iOS app registered in the Firebase project and a second provisioning
    profile, both made by you. Without it each try of the new app replaces the old. Lean: yes.
19. **May the frozen app get one small compatibility release?** Today nothing can make an old install stop writing
    old shapes, and its Delete account would leave the new app's sealed records on the server. One invisible
    release would make it read-only with "Update Penchant" once the account has moved on, and sweep the new
    records on delete. Lean: yes, as the last change it gets.
20. **How long does the Mac keep the old app once the phones have moved?** While any device opens it, the new app
    writes only shapes it understands. Three things wait: sealing the last old plaintext records, a true "revoke
    my recovery key", and any change to the coach's stored plan format. Lean: keep it until a Swift Mac build
    exists.
21. **Should "New recovery key" truly lock out the old one?** Today the old key still opens any backup saved under
    it. True revocation re-encrypts the whole journal, which is unsafe while an old app can still write offline.
    Lean: build it after the old app is retired, and say plainly until then what a new key does.

**Order**

22. **After logging works, which reaches you first: Claude in the conversation, or the Watch and widgets?** Both
    are built in parallel and neither blocks the other. Claude first gives a coach-first app to judge early, on the
    phone only. Watch first gives wrist logging early and leaves the conversation answering only what the phone
    can. Lean: Claude first. If nothing is decided: Claude first.
23. **Does your phone switch to the new app only at full parity, or as soon as it covers what you use?** Until the
    switch both apps sit on your phone. Full parity means every kept feature is seen working first. Switching
    earlier ends the double install sooner but leaves anything unbuilt reachable only on the Mac. Lean: full
    parity. If nothing is decided: full parity.

**Added in the review pass**

24. **How many notifications may Penchant send in a day, and how many check-ins does saying yes start with?** Today's
    plan allows 6 a day, not counting follow-ups to something you just did, and saying yes to check-ins starts at
    three a day (the pace choices are fixed at off, once or three). On a training day with a coach check-in that
    reaches 6 by default. Lower means less interruption; fewer check-ins means patterns take longer to appear (each
    needs 14 days with a check-in). Lean: a ceiling of 4, and check-ins starting at once a day, rising to three only
    when a pattern says it needs more and you agree. If nothing is decided: 6 and three.
25. **Which kept features make the first build?** Of 211 features mapped, 6 are dropped (3 by your answers on the second calls page); every other has a
    milestone, so the plan still rebuilds almost everything the Flutter app has (food's four sections with a small
    spend row, household, children and the milk ladder; training's medals and owed sessions; the guessing game, Night
    out, the year, chapters, letters, experiments). A one-page cut list would rank each area's features by evidence
    of use from the user test, draw a proposed line, and say what is lost below it; anything cut leaves the build and
    can return later. Lean: make the cut page before approving the plan, cutting what no tester used and no model
    needs. If nothing is decided: everything mapped is built.
