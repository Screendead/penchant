# Handover — Tracker

*Updated 2026-12-16 (round 34 answered). Audience: the next agent, or Jack. The current task; `CLAUDE.md` says what
this file holds and how to keep it.*

## The goal

A production-quality habit journal for Jack's own use (`r2-privacy`, Jack, 2026-11-06): "I'm not actually going to
put it on the App Store; it's just for me." Build it with release polish; the store, legal and payment work waits
until and unless he decides to sell, and what needs a paid Apple team or a release waits too (For Jack to do). The
order stays: make what exists work, keep it safe to change, burn down the debt, then build the journal and insights
from `ideas/`.

## "Do the next thing"

Take the **top unblocked item in the queue below**, do it end to end (branch, PR, merge, with whatever pre-merge
testing the e2e rule in `CLAUDE.md` asks for), tick it off here in the same PR, and stop. Work the queue top down; if
an item is blocked on Jack, skip to the next one and say so. Items under one number can run in parallel in separate
worktrees. `/finish-and-pitch` works through the whole queue: its DECIDED list is the queue, its UNDECIDED list is
"Calls waiting on Jack".

## Where things stand

| Item | State | Where |
|---|---|---|
| Standing rules, CI checks, emulator and iOS e2e harness | Merged 2026-11-02 (#24, #25, #29) | `CLAUDE.md`, `.github/workflows/`, `tools/e2e.sh` |
| Firestore rules rewrite (#27) | Deployed to production by Jack 2026-11-03 | `firestore.rules` |
| Recovered features and the fixes for Jack's two reported bugs (#28) | Merged and live 2026-11-03 | `lib/` |
| Jack's round-1 calls C1–C19 | Picked 2026-11-03; built in wave 3 | below |
| Wave 3: Today and recording C2–C5 (#36), rules details C12–C14 (#33), platform and repo cleanup C1 C6–C11 (#34), ideas rework C15–C19 (#35) | Merged 2026-11-03; #33's rules reached production through CI on 2026-11-04 | `lib/`, `firestore.rules`, `.github/workflows/deploy-firestore.yml`, `ideas/` |
| Wave A of the finish-and-pitch run: Dependabot #37 #38, seed script emulator-only (#44), parsers default every field (#45), shared write layer `TrackerWrites` (#46), versioning 0.1.0 + changelog + release workflow (#43) | Merged 2026-11-03 | `lib/`, `admin/`, `CHANGELOG.md`, `.github/workflows/release.yml` |
| Security patch: cloud_firestore 6.10.2, Firebase iOS SDK 12.19.3, for Firebase's eMudhra CA notice (#56) | Merged 2026-11-03; Jack's iPhone got release 0.1.0 (244) built from it, and both platforms have since been installed as build 964 (queue item 6) | `pubspec.yaml`, `ios/Podfile.lock` |
| Wave B: rules-test deps (#49), accessibility (#51), navigation (#52), offline logging (#53), backend hardening with App Check client wiring (#55), account export, deletion, password reset and verification behind `accountProvider` (#54); register additions (#57); round-3 calls on the pitch page (#58) | Merged 2026-11-03/04. The new activities index is deployed to production (by Claude, with Jack's leave, 2026-11-03). App Check state: `CLAUDE.md` | `lib/`, `integration_test/`, `firestore.indexes.json` |
| Wave C: register additions refreshed (#60), refused offline writes surface in a banner and Manage Data counts offline (#61), startup and load errors show a message with Retry (#62), dead lint and codegen tooling removed with riverpod_lint running in CI through `dart analyze` (#63), the record dialog's vice dropdown keyed on the id (#65, an e2e flake) | Merged 2026-11-04 | `lib/`, `.github/workflows/checks.yml` |
| Wave D: data layer (#68), repo hygiene (#70), usage graph (#69), locale formatting (#67), widget state (#71), dead code and a `dart format` CI step (#66), Today chart keeps vice names readable at large text (#74), admin glob override for Dependabot alerts 197/198 (#75), pitch round 4 (#73) | Merged 2026-11-04. Each ran the full iOS e2e (31 tests) before merge, except #73 (docs) and #75 (seed script only; ran it under the emulators) | `lib/`, `admin/`, `docs/pitch/` |
| CI deploys rules and indexes | On since 2026-11-04 (run 41822697732 first; #71's merge deployed too); the rule is in `CLAUDE.md` | `.github/workflows/deploy-firestore.yml` |
| Web site | Down (`r2-web-site`) | |
| macOS target (#47) | Merged 2026-11-05: `E2E_DEVICE=macos tools/e2e.sh` passes 31/31 (15 files, one `flutter test` each) beside iOS 31/31 | `macos/`, `.github/workflows/macos-build.yml` |
| UI overhaul: Day Dial (`r6-ui-direction`, Jack 2026-11-05) | 1a to 1e merged: 1a #79, 1b #83 with the fidelity pass #94, 1c #89, 1d #100, 1e #99 (2026-11-05/06). 1f partly (#98) and 1g partly (#119); what is left is in the overnight list (D1 to D5) | `lib/design/`, `assets/fonts/`, `lib/widgets/day_dial.dart` |
| Rounds 2–4, 8 and 9 on the pitch page | All picked; status under "Calls waiting on Jack" | https://claude.ai/artifact/FP7t44ss9JtF9BXfhMcFNs |
| Brand: Penchant (`r2-brand`) and "habit" wording | Strings in #81 (2026-11-05). Bundle ID `com.screendead.penchant` done (#84, 2026-11-06); both development profiles exist, and a signed `flutter build ios --release` carries the new ID | `lib/firebase_options.dart`, `ios/`, `macos/` |
| End-to-end encryption (`r2-e2ee`, `r2-e2ee-key`) | On: merged in #130 (2026-11-08), after the crypto core (#115), sealed fields (#117), the migrator (#114), the key UI (#116) and the key service (#124); the post-merge e2e run on a2b5c30 passed. Open follow-ups: the sealed-only rules, sealed-blob binding and migrator edge cases (`tech-debt/firebase-data-layer/`), the recovery-key clipboard (`tech-debt/auth-and-account-lifecycle/`), export compliance (release-pipeline idea), Crashlytics scrubbing (privacy idea). Key sync from iPhone to Mac: P2 | `lib/crypto/` |
| Tech-debt register | Counts in `tech-debt/README.md` (from `tools/tech-debt-recount.py`); 162 issues on 2026-08-11 | `tech-debt/README.md` |
| Product backlog | Counts in `ideas/README.md` | `ideas/README.md` |
| Cloud Functions | Deployed by CI (below) | `functions/`, `.github/workflows/functions.yml` |
| Train: a training programme (16 weeks started at the person's own level, advancing only after a clean week, Apple Watch hand-off through WorkoutKit, notifications) | Merged (#386, 2026-12-08), rules and index deployed; the safety screen, doctor step and pacing track since removed (see Jack's calls, Train's starting point). Unproven on a device: the Watch leg (scheduling, preview, finished workouts), notifications' taps, and Health-fed readiness | `lib/train/`, `docs/architecture/training.md`, `docs/fitness/` |
| Train's coach: a weekly note and one-question answers from Claude, sent only on a tap, with an opt-in switch for Health's weekly trends | Merged (#387, 2026-12-08), then replaced: the app stopped calling `coachTrain` with Train 2 (#401), whose coach speaks in one place, and the function is gone. Unproven on a device: VO2max's HealthKit permission and reads | `docs/architecture/training.md` |
| Train's coach agent: a chat coach that runs the plan (writes and moves sessions, holds owed sessions, weekly verdicts, proactive turns and notices), the ~100-question intake, rewards and standing, gym exercises, distance medals, the three coach switches, backup and restore of its two collections | Merged (#394, 2026-12-08); Train 2 (next row) rebuilt its screens and its player. As built on `claude/train-coach-agent`: data, proactive, settings and voice, then this wave merged in (set results, outside workouts, commitments; tool calls, Opus and Sonnet, purchase search, the coach's notification words, undo; Insights findings, blocks and re-tests, calendar busy times, weight; the coach inside the player; heart rate against target; the Lock Screen player, "Tell my coach" from Siri, the standing widget). Analyze, format, the full `flutter test` (one flaky Insights file test, green alone), functions (141) and rules (250) suites green; the iOS simulator and unsigned macOS builds compile all the Swift. Real-API trial (Sonnet and Opus, 13 turns): blunt and specific, every change backed by a call; one turn sent its message twice (fixed since, untried). Not yet met the real API: `credit_workout`, `commit`, `record_retest`, the purchase search and the coach in the player since tool calls, because the trial key could make no further calls. Open: the server and the app must ship together; an older app drops a log's heart rate when it saves the next-day answer; the week card's foot still says the plan only suggests. Unproven on a device and against the live callable | `lib/train/coach/`, `lib/train/rewards/`, `lib/train/intake/`, `functions/coach_talk.js`, `docs/fitness/coach-contract.md` |
| Train 2: the kit's real loads set without typing, redrawn figures and several moves inside one step, the rebuilt player, the Apple Watch running the workout from either device with live heart rate and a step-shaded graph on the phone, bounds the coach writes ahead and the device checks, the coach asked once on a breach, structured feedback and the coach's debrief, one design for every Train screen, and intake-shaped plans for a second person | Merged (#401, 2026-12-10); functions deployed (run 48454227819) and the post-merge e2e run passed on cf24d70c. Real-API trial (`functions/tools/coach-talk-trial.js`): the debrief turn (case 19) on the final prompt, the breach turn (case 18) before the evidence bundle's last edits (the eating guide, "too hard" easing the programme back, and notes of what the device does not do). Not on Jack's devices yet: the coach's state is version 2, a shape change, so the install waits for his word (#402). Unproven on a device: everything that needs a paired iPhone and Watch (the workout session, each device following the other, Health authorisation and saving, haptics, the stop ceiling on the wrist); the first device build needs `-allowProvisioningUpdates`, since the watch target gained HealthKit. Choices made without a call, and the known gaps: Jack's calls, Train 2 | `lib/train/`, `ios/PenchantWatch/`, `functions/coach_talk.js`, `docs/architecture/training.md`, `docs/fitness/coach-contract.md` |

Cloud Functions deploy through CI: `functions.yml` runs `npm --prefix functions test` on PRs touching `functions/`,
`firebase.json` or itself and, on such a push to `master`, deploys (`firebase deploy --only functions`, pinned
firebase-tools, `firestore-production` environment) while `DEPLOY_FUNCTIONS` is `true`. Jack set it `true` on
2026-11-07; run 42410165620 created `dailyOrphanCleanup` (a dry run; For Jack to do) and updated `monthlySummaries`.
Only the optional Cloud Scheduler "Force run" of the monthly summaries job is left (B6). Since 2026-12-10 every function
runs in London alone, and `monthlySummaries` no longer fails for a person with 500 or more entries in 90 days.

CI and the post-merge e2e run are described in `CLAUDE.md`; why `flutter build macos --release` fails on this machine
is D9.

## Pick up here: after the night of 2026-11-11

Jack went to sleep with "treat this as a /finish-and-pitch". Round 15's page holds the calls open now
(source `docs/pitch/round-15/index.html`, `picks` collection; link in "Calls waiting on Jack").

**Merged that night:**

- #246 Quit on the Mac waits up to 3 s for sync (`lib/writes/quit_when_synced.dart`); unproven on a device that
  AppKit asks the delegate a second time.
- #250 Mac widgets say "Saved. Open Penchant to sync" (helper heartbeat in the App Group).
- #253 Insights keeps its report for the session (`lib/providers/insights_session.dart`); stage timings log as
  "Insights …".
- #255 read-only line under Account Settings › Recovery key: where this device keeps the journal key, plus the
  keychain's refusal status.
- #251 `crowding` C done: level changes behind More, a rise joined to its fall's payoff card, recovery inside the cap
  and joined to the where's-the-line card. #258 names the baseline ("than your usual"; "Range against your usual that
  night" on the joined card).
- #257 Health caches sealed with the journal key (`lib/crypto/sealed_files.dart`, `Caches/sealed/<uid>/`;
  `Sealer.sealFile`): `health-daily`, and one randomly named file per settled hours-after span. The plaintext
  `health-daily.json` is deleted at launch. Jack: "encrypt it with the same key."; "seal the health-daily file too".
  `Caches/health-sync.json` (anchors, no values) stays plaintext. Unmeasured: the cold-open cost of opening one file
  per span.
- #259 `follows` B done: pairs "tend to come together", judged against time since waking (shared-waking false rate
  100% to 0.3%). Split out of #254. Known: a waking time 10 min off brings the pair back in 67.5% of synthetic
  journals; a pair card can show from a clock-only report and be withdrawn when bed times arrive.
- #260 the last Insights report kept sealed (`lib/insights/last_report_file.dart`, `report_codec.dart`, file
  `last-report` under the sealed folder) and shown at a cold open with "Updating…". Unmeasured on a device.
- #261 version 0.2.0 cut (`r10-release` B done).

Devices have 0.2.0 (build 1377, `master` at #261), installed 2026-11-11; Jack reopens the Mac app himself.

**Open pull requests:**

- #254 the fall test, ready (round 15 `fall-test` A, as built: Jack, 2026-11-11 11:01 UTC). `sparse-fell` B was
  built, measured and dropped; a fall's clearest split must stand out among the clearest splits of 499 week-block
  reorderings (`PayoffGates.searchSignificance` 0.02, 1 restores the old rule). Measured (400 seeds; 3 / 1 / 0.5 a
  day): steady false 1.0 / 2.8 / 2.0% (was 1.8 / 11.3 / 11.8); halving at 8 weeks 98.5 / 67 / 35% (was 99 / 93 /
  76). `master` merged in (#259's pairs half already there).
- #273 built for round 15 `key-promotion` C (Jack, 2026-11-11: the iPhone's key is in iCloud
  Keychain; the Mac looked before it arrived). A device with no key, where `keys/{uid}` exists, shows "Waiting for
  your journal key from iCloud Keychain…" and keeps reading the keychain (every 5 s and on resume), opening the
  journal when the right key lands; "Enter recovery key instead" is always there, and after 2 minutes the wording
  says it can take a while. A different key here still goes straight to recovery entry. iOS and macOS alike. No new
  keychain writes. Key change: Jack is asked before it is installed. Not proven on a device: the Mac app seeing the
  synced item without a relaunch, and how long iCloud Keychain takes.
- #256 closed: round 15 `key-promotion` C (Jack, 2026-11-11 11:05 UTC), the Mac gate waiting for the synced key, no
  keychain write; built in #273. #128 (old keychain probe) closed.
- #252 (draft) `mac-background` C part 2: PenchantSync.app, a background-only nested app
  (`com.screendead.penchant.sync`, target from `tools/add-mac-sync-target.rb`) running `macSyncFlushMain` with a
  memory-only Firestore cache and an in-memory write journal, so sign-out leaves nothing in its container. Compiles in
  CI. Before any signed build from it: a Mac development profile for the new bundle id, and that id added to the
  client API key's allowed apps (both Jack's). Then his signed checks (PR body). The app is no longer an
  `LSUIElement` (fix/mac-open-in-front): flush mode turns accessory in `AppDelegate.main()`.

Jack on 0.2.0 on the iPhone, 2026-11-11, asked to time Insights after a fresh launch: "yeah it's instant". How long
"Updating…" then stays, and which stage dominates, are still unmeasured; packing the per-span sample files is not
needed unless that wait proves long.

**Left:**

- Unproven: stutter when a multi-year Insights view is encoded and sealed on the UI isolate.
- `~/development/tracker-tools/flutter-3.47.9` (a staged SDK checkout) can go; `trash` refuses a repository.
- Insights slow open: which stage dominates is unmeasured on a device (read the "Insights …" timing lines).
- The Mac recovery key on Universal Clipboard (register).
- Process: at most about five workers, each verifying once at the end on only the tests it touched; never
  `xcrun simctl shutdown all`; a stacked PR merges into its base branch.

## Fifth run (`/finish-and-pitch`, started 2026-11-12 evening)

The list this run works from, sorted before any building. Tick or strike here as each lands.

**DECIDED (build, PR, merge on green):**

1. ~~"Why not" lines under What sets it off~~ (built: feat/insights-sets-off; unseen on a device).
2. ~~Trigger analysis under What sets it off~~ (built: feat/insights-sets-off; unseen on a device, and untried on a
   journal with real tags).
3. ~~Steps-based waking fallback for hours-after, for a day with no night recorded~~ (built: feat/insights-sets-off;
   synthetic data only, unseen on a device and untried on a Watch charged overnight: how late real first steps run
   after waking is a guess, 0 to 30 minutes in the tests). One calibration run, 40 seeds, every night missing, steps
   0-30 min late: per-window false rate 0-5% before correction (Coffee 1-2 h after waking, the band a late guess
   could bias: 0-5%, against 0-7.5% with nights recorded); Coffee within an hour of waking and at 22:30 refused in
   words; 0 of 40 whole reports with an hours-after finding in each. Hour-before skips such moments. Not measured: a
   first open with no nights reads steps one night at a time, up to about 366 reads, inside the 60 s read limit.
4. More sources (queue 7h, Jack: "add them all"), one at a time since each takes a read-types or codec step: Focus,
   places, daylight (after places: it needs the rough location), music. Music and Focus start with a signing probe
   on the free team; a source the team cannot sign is set aside with the reason. Journaling Suggestions: the
   signing probe only. State: places and daylight built (#280, merged with master's why-not lines, triggers and
   steps waking, then with calendar days (#286); saved report format 5); Focus, music and Journaling Suggestions
   wait for a paid Apple team; none of #280 has run on a device.
   - Focus: set aside 2026-11-12. The free team cannot sign `com.apple.developer.focus-status` (signed iOS build
     with provisioning updates: "Entitlement com.apple.developer.focus-status not found and could not be included
     in profile"); nothing built. Waits for a paid team.
   - Places: built 2026-11-12 (#280, with Focus's note). Not proven on a device: the location prompts
     (When In Use, then Always), visits arriving while the app is closed, and the Swift channel beyond the PR's
     Native build. Visits wait in Swift memory only until sealed, so one reported while no key is loaded is lost if
     the process ends first. Defaults to put to Jack: waking hours fixed at 07:00-23:00, 150 m places, 5 places
     judged, 10-point floor. The "why not" list under What sets it off counts a place card as shown and can give a
     place comparison's refusal ("At Place 2: not enough days of visits yet: 5 of 14").
   - Daylight: built 2026-11-12 (#280). Sunrise, sunset and day length on the device from the most-visited place
     to whole degrees, else the time zone's city; day length held fixed in the day-after comparisons only where
     the month terms miss it (rarely, by design). No "use after sunset" comparison: the clock hour confounds it
     (an evening habit would look tied to darkness in winter alone); an honest one compares the same clock hours
     dark and light, and waits for a call. Not proven on a device: the time zone read through `flutter_timezone`
     inside Insights (tests answer it with none).
   - Music: set aside 2026-11-12. MusicKit is an App Service ticked on the App ID in Certificates, Identifiers &
     Profiles, which a personal team cannot open (Apple grants it on enrolment), and it has no entitlement a build
     could probe; without it the developer token, and so recently played, fails at run time. Nothing built. Waits
     for a paid team. (MediaPlayer's `lastPlayedDate` needs no service but keeps only each song's last play: no
     daily minutes, no "music before a use".)
   - Journaling Suggestions: probed 2026-11-12, the free team cannot sign it. Signed iOS build with provisioning
     updates: "Personal development teams, including [the team owner's name], do not support the Journaling Suggestions
     capability." Entitlement reverted; waits for a paid team.
5. ~~Calendar's rest~~ (built: feat/calendar-rest, PR #286; `ideas/insights/calendar-integration.md`, Needs Jack:
   no): the macOS EventKit channel, per-day calendar features, "Work → Meeting" suggestions in the trigger picker.
   Not its "findings without Health" item (round 14 `no-health` A).
   - [x] Per-day calendar features (this branch): time in meetings, events, back-to-back runs, meetings of 5 or more
     people, meetings over 45 minutes, each a day above the person's median against the rest, under What sets it off.
     The channel now sends each event's number of people listed (never who). Not proven on a device: the Swift
     compiles only in CI; real calendars' attendee counts and plausible cards on real data.
   - [ ] ~~macOS EventKit channel~~ set aside: the Mac computes no Insights without Health, so it would read events
     nothing uses and add a prompt that does nothing.
   - [x] "Work → Meeting" suggestions (this branch): an entry logged in the hour after a calendar event of 15 minutes
     or more ended gets Work › Meeting first in the trigger picker, under "Suggested from your calendar", never picked
     until tapped; only with calendar access already granted; no titles read. The widget's later prompt offers none
     (it carries no entry time). Not proven on a device: the EventKit read as the picker opens.
   - [x] Why-not lines take the calendar days: a habit with a calendar-day card counts as shown; one without can
     give the calendar-day refusal (`calendarDayRefusal`), ranked by refusal, then after the hour-after-event
     comparison and before triggers. Calendar-day and trigger comparisons now count in each other's family. Saved
     report format 4. Not proven on a device: unit and widget tests only.
6. ~~Units and cost per unit~~ (`feat/units-and-cost`): a habit's own unit label, cost per unit and currency, sealed;
   spend for the last 7 days and the range in Trends. Not proven on a device; an older build editing a habit drops
   its label and price. Left: per-entry cost.
   ~~The rest of trend views~~ (`feat/trends-rest`, stacked on `feat/units-and-cost`): a Count/Spend switch on the
   Trends chart for a priced habit, a Health measure under the habit line (iOS, behind a Health chip), and What set
   it off (tagged entries by trigger area per bucket). Not proven on a device: Health under the line is tested only
   against a faked Health read, never a real iPhone's.
7. [x] Reduce motion "Full" over framework animations: built (`PenchantBinding`, `lib/design/motion_binding.dart`;
   widget-tested on a modal sheet both ways). Not proven on a device with iOS or macOS Reduce Motion on.
8. Housekeeping: idea files that lag the code; the staged Flutter SDK in `tracker-tools`; issue #9 (the Trends
   sheet is its graph); iPhone-only install of `master` at the end (the Mac stays on 1422 for #252).

**UNDECIDED (built as options, then pitched on a new page, round 17):**

- Capture detail: which of the granular-logging fields a log can carry and the detail sheet after a one-tap log
  (`r2-data-model` B decided the mechanism, not the fields or the sheet).
- App lock and discreet mode now, or still parked with the store work (`r2-applock` decided free, not when). App lock
  built as an option (draft PR `feat/app-lock`, stills in `docs/pitch/round-17/app-lock/`); discreet mode not built.
- Optional goals and limits: timing was only Claude's "after 1.1".
- Self-experiments (randomised n-of-1 trials of a finding): whether to build.
- Weather from an outside service that would see a rough location, or wait for WeatherKit and a paid team.
- A read-only check in CI of the live project's indexes against `firestore.indexes.json` (the last open register
  item; Claude may not read production). Line "unlisted production indexes were removed by a forced deploy on
  2026-11-09" (third run) disagrees with `CLAUDE.md`'s "the 4 production indexes ... stay"; only the console or
  such a check settles it.
- No "What was going on?" prompt after a Siri or Shortcuts log (Jack ruled only on Control Centre).
- Claude's as-built defaults from the fourth run (list below) were never put to Jack and are not on round 17's
  page, which lists only this run's.

**State at the end of the run (2026-11-12 night):** merged #281 (why-not lines, trigger analysis, steps waking),
#284 (Reduce motion over framework animations), #286 (calendar days, Meeting suggestion), #280 (Places, Daylight;
Focus, Music and Journaling Suggestions need a paid team). The macOS calendar channel was not built. Held for round
17: #282, #287, #283, #285. Refused to Claude here, so Jack's: closing issue #9, deleting the spare Flutter clones
in `~/development/tracker-tools` (a hook leaves disk clean-up to claude-reaper). iPhone: `master` at #280 (6ad60c0, build 1500), installed 2026-11-12; the Mac stays on 1422 for #252.

**Blocked or Jack's:** #252 waits on Jack saying the menu-bar log reached the iPhone
(`~/Library/Containers/com.screendead.penchant.sync` now exists, created 2026-11-12 18:11, so PenchantSync has
run; that alone proves no write); the device checks; `DELETE_ORPHANED_DATA`; the paid team and release items.

## After the fourth run (2026-11-11)

Superseded on state by the section above: devices are on 0.2.0, #240 recovery time merged, #227 is closed, 0.2.0 is
cut. Kept for the defaults, measurements and device checks below.

The fourth run (`/finish-and-pitch`, 2026-11-10) merged #223 to #245 except as listed. Devices have build 1300
(`master` at the instant-quit merge #244), which lacks payoff, replacement and the sample-size gates (#242, #243, #245,
merged after it) and recovery time. This Mac's Flutter is 3.47.9 (Homebrew checkout upgraded; its generated
`pubspec.lock` change is stashed there); a staged copy of the SDK at `~/development/tracker-tools/flutter-3.47.9` can
go. Open: #240 recovery time (draft; a worker is settling one calibration scenario), #227 sealed-binding prototype
(draft, waits on a call), #128 keychain probe.

**Done this run** (merged):

- #224 Flutter 3.47.9 and riverpod_lint 3.1.9 (D9, D11 done).
- #225, #235 recovery key copy: iOS local-only pasteboard item, 2 min; the Mac says other Apple devices can paste, and
  the register keeps the Mac half.
- #226 widget Undo: a background flush sends a late queued delete only after earlier writes went out and the entry is
  still on the server.
- #228 five small fixes: locked-habit Save says why, Reduce-motion pop takes taps, `SnackBarLift`, pending arc share
  hollow, three debt files gone.
- #229 store screenshots: iPhone 6.9-inch set from the e2e harness (`docs/pitch/round-14/store-screenshots/`).
- #230 Health anchored sync and hourly background delivery; daily values and anchors in Caches.
- #231 weekly review (`/insights/week`, optional Monday 09:00 notification).
- #232 where's the line (amount line and last-use cut-off).
- #233 before a use (sleep, HRV, resting heart rate the day before; hour-before heart rate).
- #234 trend overlays.
- #236 one habit after another (within 15 min, against chance).
- #237 Trends day point opens by container transform.
- #238 entry editor as the amount sheet, with Delete; stepper steps by 5 for a stored typical of 10 or more.
- #239 Calendar (iOS, EventKit: use in the hour after an event ends).
- #241 step changes (level shifts held fixed; "What else changed" cards).
- #242 payoff from cutting down.
- #243 replacement (a habit rising as another falls).
- #245 effective sample size and block bootstrap (gates 2 and 4) on the day-level comparisons.
- #244 Mac quit hides windows at once and exits within a second (cause of the slow quit unmeasured).

**Round 14, picked by Jack 2026-11-11** (https://claude.ai/artifact/MVqL7vGeqoyrLnVDxW5pb6, source
`docs/pitch/round-14/index.html`, `picks` collection). Being built by the workflow started that day unless said:

- `tamper`: **A**, leave as is: an accepted limit (done: the debt note now holds only the recovery-key rotation
  issue; prototype #227 closed).
- `crowding`: **C**, three sections and the repeats folded: level-change cards behind More in What it costs, a
  rising habit joined to the payoff card of the one that fell, recovery cards inside the cap and joined to the
  "where's the line" card for the same habit and measure.
- `follows`: **B**, the pair card reworded ("tend to come together"), then Health's waking time as a control.
- `early-recovery`: **A**, a recovery card shows once the first night is off (as built in #240).
- `sparse-fell`: **B**, more time before a fall is called on a habit used less than once a day.
- `no-health`: **A**, Insights computes nothing without Health. No work.
- `mac-background`: **C**, the Mac widgets say when logs are waiting, and background syncing moves into its own
  background-only process so Penchant never comes forward unless opened. Large.

Also from Jack that day: Insights took as long to open the second time as the first (being fixed: keep the report
for the session, show the last one on a cold open); Quit on the Mac must be near-instant and may check sync (#246);
the iPhone-to-Mac journal key sync is being investigated again (P2).

**Claude's defaults; Jack may overturn** (as built):

- Small fixes (#228): the long locked-habit message ("… did not open with your journal key …"); the undo bar's lift
  capped at half the space above it; a pending arc share hollow with a dashed rim.
- Recovery key copy (#225): 2-minute lifetime; a failed secure copy copies nothing, with no plain-clipboard fallback.
- Weekly review (#231): last whole Monday-to-Sunday week; findings compared without hours-after samples (may differ
  from Insights); Monday 09:00 fixed, neutral text, off by default, toggle in Settings › Reminder; entry row at the
  foot of Insights only; free.
- Health sync (#230): hourly background delivery; full re-read of stored days every 30 days; files in Caches.
- Before a use (#233): HRV and resting heart rate from the previous day; existing floors reused (5 bpm resting heart
  rate hides nearly every precursor; revisit with the literature floors); empty-state text unchanged (still mentions
  "another habit"); first use against sleep at the same waking time; hour before is heart rate only on the
  hours-after plan.
- Where's the line (#232): contrast only, never "up to 2, no difference"; days of use only; one of slope and line by
  the smaller search-corrected p; "at 15:00 or later" on the 24-hour clock; whole hours or amount steps, at most 5
  cuts, 7 days a side; refusal wording "A line in the amount: …" / "A cut-off time for the last use: …"; one family.
- Trends day transform (#237): grows from the point's horizontal place at a fixed height; a 20%-to-full scale with
  clip and fade, not an `OpenContainer`; back is a plain fade.
- One habit after another (#236): one family at q = 0.1; 15-minute window, 21 days with both, 7 followed, 10 points
  over chance; "more often" only, stronger direction only; refused pairs not listed.
- Triggers (fifth run): the amount per entry on tagged entries with a trigger against the habit's other tagged
  entries, untagged ones left out; days as the unit (each day's mean per entry), 7 days a side, Welch on the smaller
  side's days less one, two-sided, joining the page's family at q = 0.1; 20% of the other entries' mean as the floor;
  more or less both shown; top-level areas and paths, a free-text label as itself, an area dropped where it covers
  the same entries as one path under it.
- Recovery time (#240): heavy day against the usual mix of nights; heavy = at or over the upper quartile and over the
  median of use days; a rebound night is not mentioned; three measures, three nights.
- Editor as a sheet (#238): new-entry layout with red text Delete and full-width Save, no delete confirmation (Undo);
  step of 5 lands on multiples of 5; the edited bead travels behind the sheet while it is up.
- Calendar (#239): hour after an event ends against nearby event-free days; 60-min window, events under 15 min out,
  gaps under 10 min merged, controls clear 2 h before and 1 h after within 14 days, 14 days a side, 10 points;
  weekday/weekend matching only; iOS only; footer does not mention the calendar.
- Calendar days (fifth run): a feature is judged only with 14 days above 0; "more" is above the person's median day
  (counts read as whole thresholds); use that day on the feature, weekend, trend, period levels and the day before's
  use; 10-point floor; crowded is 5 or more people listed; long is over 45 minutes; whether only, not amount or time.
- Step changes (#241): shift cards use the habit-effect floors; 14 days a side, at most 3 per measure; a habit named
  beside a shift at 1.5x and p < 0.01 over 28 days a side, outside the family; power cost accepted (185 to 123 of 200
  on one-day amount jumps); the existing "uneven" refusal reused; card wording "From March 12, 2026, your resting heart
  rate averaged 6.0 bpm higher than before."
- Payoff (#242): a fall is 25% under baseline overall and over the latest 14 days, 4 weeks a side, weekly totals lower
  at one-sided p < 0.01, windows capped at 13 weeks; "No entries for X since …", not "quit"; the clearest fall in the
  whole history; falls within 14 days of each other both refused, the other habit unnamed; no slow-wander note.
- Replacement (#243): first entries after a fall count as a rise; no rise reported for two falls in one fortnight;
  25% over its own 13-week level, held over 14 days; never "replaced" or "instead"; empty text "rose around the same
  time"; only findings show, in a card of its own.
- Sample-size gates (#245): a bootstrap refusal reuses "within noise"; cards show the widened t interval, bootstrap
  pass/fail only; the redraw holds other terms fixed (no refit); day-level comparisons only; widening only, skipped
  under 14 pairs, capped at 0.9, a week is 7 calendar days.
- Store screenshots (#229): Coffee, Tea, Chocolate, Juice ("Fizzy drink" clipped in the Log fan); Today, Trends,
  Insights, Log fan; Today shows the busiest of the last seven days (a weekday, not "Today"); status bar 9:41 while the
  dial shows the run's time.

**Measured** (synthetic sd-1 noise, 400 seeds, 120 days, per check before the family unless stated; every new
comparison joins the one page-wide family, so earlier per-page rates here predate it):

- Before a use (#233): noise 2.5 to 6.3%; power 99.8 to 100% (1 sd short night), 75 to 79% (half), 40 to 44% (half,
  60 days); hour before 0.3 to 2.5%; page 4.9% raw, 0.1% after, 1.5% of reports. Weekday structure uncalibrated.
- Where's the line (#232): noise 3.6 to 5.4% (uncorrected best cut 11.7 to 19.4%); power 0.8 sd 99% amount, 97% time;
  page 0.10% of checks, 8.0% of reports. A straight-line effect also yields a line.
- One habit after another (#236): noise found 0 to 0.3%; 20% following found 83% (30 days) and 99% (120); 10% mostly
  refused. Shared waking anchor: 100% found.
- Triggers (fifth run, 2000 noise journals of 90 days, own family): 4.7% of tests under 0.05, a card on 7.9% of
  journals; Welch-Satterthwaite's degrees of freedom gave 5.5% and 11.5%, so the smaller side's days less one.
  Power not measured.
- Recovery time (#240, draft): reverse cause with AR(1) 0.6 averages 6.7% (other AR lines about 5.2%), to rerun and
  fix; power 1 sd one night 95 to 97%, 0.5 sd 52 to 53%; page 0.1% of checks, 0.8% of reports.
- Step changes (#241): day-50 step case 19.2% to 4.0%; card check on noise 0.2 to 1.8%; planted 1 sd 50% by card (97%
  held fixed); short spans still 23%; a two-week illness caught 5.5%.
- Payoff (#242): noise 4.0 to 5.8% raw, page 0.1% after; halving found 96.5% at 4 weeks; 1 sd 69%; false "fell" rows
  11.8% every other day. Limits: slow wander 21.7%, 1 sd season 9.6%, reverse cause unhandled.
- Replacement (#243): noise 0 to 3.8%, page 0%; first entries 92.7%, 1 to 2 a day 53.5%, 2 to 3 a day 24.5%; an
  unrelated rise in the same fortnight 16.9%.
- Sample-size gates (#245): runs of use with carried-over noise 13 to 21% to 5.5 to 7% (about 7% at 60 days); report
  time 429-586 ms to 663-786 ms on a busy Mac.
- Calendar has a 30 s read timeout; Health sync, weekly review and the editor carry no rates.

**For Jack on a device:**

- Small fixes: Reduce motion on, Back takes taps at once; the undo bar clears the keyboard at large text; the hollow
  pending arc in both themes.
- Recovery key: on iPhone a copy does not reach another device and is gone after 2 min; on the Mac with Handoff,
  whether it reaches the iPhone (unknown); the Mac clears after 2 min unless something else was copied.
- Weekly review: opens in reasonable time on a multi-year journal; the Monday notification arrives at 09:00 across a
  clock change and its tap opens the review from quit and running.
- Health sync: the permission sheet and reads still work with the background-delivery entitlement; a second Insights
  open is near-instant; findings match before and after; overnight Watch sleep is there without opening the app;
  allowing a new type reads once in full.
- Insights (before a use, line, pairs, step changes, payoff, replacement, recovery, gates): plausible cards and page
  time on real data; rerun the private engine comparison after merge.
- Trends: a day point grows open; Reduce motion fades.
- Editor sheet: dark mode with the keyboard up, Save, Delete and Undo; a deep link opens the sheet from cold.
- Calendar: the prompt only after Connect Calendar; events read without relaunch; deny then allow clears "Off";
  all-day, cancelled and declined left out; years of events within 30 s.
- Store screenshots: App Store Connect accepts 1320x2868 for the 6.9-inch slot.
- Mac widget Undo: a late offline Undo with Penchant closed reaches the server once online, without opening the app.

**Left:**

- Recovery time #240 (draft): rerun the reverse-cause AR(1) 0.6 line beside an AR(1)-alone control; fix the method if
  it holds near 7%.
- Hours-after with no night recorded and no steps either: the page still does not say why it gives nothing (the
  steps-based waking fallback is built, fifth run).
- Cut 0.2.0 (`r10-release` B: gates met; not cut this run).
- The Mac recovery key on Universal Clipboard (register).
- Process for the next run: a ten-worker fan-out drove this Mac to load 189 and Jack stopped it. Cap at about five
  workers, verify once at the end, never `xcrun simctl shutdown all` (it shut down another project's simulators), and
  remember a stacked PR merges into its base branch, not `master`.

Minor calls made as built (Claude's, recommended; Jack may overturn): deleting an entry while the key is missing makes
Undo say "Not restored"; keep the `e2eeEnabled` constant; no Undo on Deleted-habit deletes; the same-bedtime part sits
outside the BH family; the bedtime "can't be told" wording; the entry editor is a fullscreen dialog, so it gets no
edge swipe; under Reduce motion the page below a Back pop ignores taps for the full 320 ms (#207 review; one-line fix
in the PR's review notes if wanted). Out-of-scope follow-ups from #209's review: Save on a locked habit returns
silently; a key whose publish failed is used unchecked for the session.

## The queue (DECIDED work, in order)

Each goal is clear or follows from Jack's calls below. Subagents write PR bodies to uniquely named scratchpad
files: the scratchpad is shared, and a generic `pr-body.md` once put one PR's description on another.

**First: App Check** (Jack, 2026-12-10: "plan in setting up app check as the next task when this is all done", once the
coach's photos and food log are on his devices). The app's side is built (2026-12-10): the iPhone's App Attest
entitlement, DeviceCheck on the Mac, and a log line at each launch saying whether the device passes. Enforced nowhere.
Merged (#412) and installed on both devices; the Mac's line reads `FAILED_PRECONDITION`, as it will until the app is
registered. Next: Jack's console steps, three days of `VALID`, then the functions' switch, then Firestore's. All of it, with what could lock a device out, is in `ideas/release-blockers/backend-hardening.md`.

**Then, also before the numbered items: what round 24 left unbuilt** (Jack, 2026-11-16: "put the unstarted tasks in the
handover to do next rather than starting them yourself"; none is started). Each feature's card in
`docs/pitch/round-24/next-ideas/pitch.html` is its spec; round 24's state is under "Calls waiting on Jack".

- ~~**N1. The entry reader's last misses.**~~ Done 2026-11-16 (Claude ran the trial, 21 cases, six runs). After
  #342 and #343 "some wine with dinner" and "a bottle of wine over dinner" each came back as 1 glass: the bare-name
  exception beat "no number, no entry". The amount rules are now one ordered test (a container, a number, a vague
  word, then the bare name), and the tag rule asks for a quote that nearly restates the tag. Entries and amounts
  matched every expect line on the last four runs. Still there: about one guessed tag a run, a different one each
  time (`place/home` from "after the kids were in bed", `routine/coffee` on a coffee entry); Haiku with thinking off
  does not hold a tag rule that tightly, and the person reviews each draft.
- **Claude runs the real-API trials itself** (Jack, 2026-11-16: asking him to run them "just keeps stalling
  development"). Each trial is a script in the repo: `npm --prefix functions ci`, then
  `node functions/tools/entry-reader-trial.js` with the API key in `ANTHROPIC_API_KEY` (the others beside it:
  `note-reader-trial`, `follow-up-review`, `weekly-words-trial`, `ask-journal-trial`, `letter-review`,
  `analyst-trial`, `tag-tidy-trial`). The key comes from the session's environment, which Jack sets up; never
  print, log or commit it. Run only the trial for the prompt that changed: the Haiku ones are a few dozen short
  calls; `letter-review` and `analyst-trial` use Opus and cost far more, so only when their code changed.
- **N2. Ask your journal from Siri.** First half merged 2026-11-16 (#351): "Ask Penchant" makes Siri ask for the
  question (a phrase cannot carry free text: Xcode refuses a String parameter in one), then opens Ask with it asked
  as if typed; with Ask off, a guest or unverified email, or an emulator build, it opens the place that says why and
  sends nothing. Nothing of it is proven on a device (Siri, the cold-launch hand-off, behind the app lock).
  **Jack's call (2026-11-21, #377: "A · Stop here for now"):** Siri does not speak the answer; nothing more to build.
  What was pitched: whether Siri also speaks the answer without opening the app (about 4 days more: Ask
  moved out of its page into a headless entry point, the spoken sentence built on the phone from a single-number
  card, since the model never sees results; a cold start plus Ask's call of up to 40 s against Siri's patience is
  unmeasured, and a spoken answer skips the app lock unless the intent asks for Face ID). The probe (no code): an
  intent runs in Penchant's process, in the same kind of headless engine as the background flush, and the journal
  key and Auth user are after-first-unlock keychain items.
- ~~**N3. Log from an Apple Watch.**~~ Merged 2026-11-16 (#350) on Jack's "Merge and install"; how it works is in
  `CLAUDE.md`. Never run on a watch or a watch simulator before the install (no watchOS simulator runtime on this
  Mac; `tools/watch-render.sh` renders the views on macOS, stills in `docs/pitch/round-24/watch/`). Logging from the
  watch face is two taps (Apple allows buttons in accessory widgets on iPhone and iPad only). On a
  `project.pbxproj` conflict take `master`'s file and re-run `tools/add-watch-target.rb`; `flutter build ios
  --simulator` needs `-d <udid>`. A workspace build of the `PenchantWatch` scheme alone fails (it tries to build
  Flutter plugins for watchOS); build the target, or the whole iOS app. Unproven: `flutter build ipa` with the two
  new targets.
- ~~**N4. Insights: urges at entries against urges at random check-ins.**~~ Done (#348): per habit, by day, over
  days holding both an answered check-in and an entry with an urge (14 at least); a check-in's 0 is read as 1; floor
  one point; in the page's family; check-ins read once per open by `ownerID` alone (no index); saved report format
  7. Claude's defaults, Jack may overturn: per habit only, late answers count when given. Limits: a person who
  leaves an entry's urge blank when there was none puts entries higher (at 40% of check-ins answered 0 that can
  reach the floor; not simulated); time of day is not held fixed; a mean-zero drift in entries alone rejects at 7.7%
  against a nominal 5% (far under the floor, so no cards). Unseen on a device.
- ~~**N5. A widget test of the restore page's steps**~~ Done (#346): `test/backup_restore_page_test.dart`, and the
  recovery-key field in the keyboard audit. No app code changed.
- ~~**N6. Insights treating caught-up entries differently.**~~ Done (#347): a `caughtUp` entry counts in day totals
  on its calendar day and every use of that habit that day is left out of the time-of-day comparisons
  (`timedUses`); the two Insights subpages say how many. `spoken` entries keep their times. Left as they were: the
  weekly review's busiest hours and the experiment's missed-day check still use the guessed time.
- **Only if needed: the label camera's Claude fallback**, when Jack's use shows the on-device read misses often.

1. **The Day Dial UI overhaul** (`r6-ui-direction`, below), from the mock-up and its Flutter notes (`CLAUDE.md`,
   design). One PR per step, in order; every screen works between steps, and each PR keeps `tools/e2e.sh` green by
   fixing the tests its screens break. Status 2026-11-08: 1a to 1e merged, 1f and 1g partly; left is D1 to D5 in the
   overnight list. The step notes below are history.
   - **a. Theme foundation** (#79): tokens, light and dark `ThemeData` (the mode is now `r9-appearance`'s choice),
     bundled fonts, the habit colour function, hard-coded colours replaced.
   - **b. Today** (#83): the dial (`CustomPainter`, beads at their times, now-hand, clear-day ring), tally rows with a
     `+` each, the one-tap "log one" action (the layout-neutral half of one-tap logging), the Log button and its fan,
     the amount sheet replacing the record dialog for new entries, and the calendar sheet. #83 shipped all but the
     amount sheet: until D1 (#148) a held wedge (or More, past eight habits) opened the record dialog with the habit
     chosen. Left then: the amount sheet (D1, with 1d's editor, which reuses it), the SyncBadge pill (#94), merging a
     dense hour's beads into one arc above about 48 entries (D3), docking the Log button on the Trends sheet (1c). The
     offline banner and the day's pending note stay. Bead size was against the habit's median entry on the shown day
     (no extra read); "your usual" ghost beads and a cross-day typical would cost a 7-day query; `r8-bead-size`
     replaced both (item 4).
     Fidelity pass (#94, `feat/today-fidelity`), after Jack found Today unlike the mock-up: the Penchant wordmark menu
     (Habits, Settings, sync footer) replaces the drawer, the Synced pill uses `waitForPendingWrites`
     (`syncStatusProvider`), the mock-up's spacing fits five tallies above the Log button on a 390 x 844 phone, light
     shadows, stroke icons, dimmed zero pips. Side by side in `docs/pitch/mockups/ui-overhaul/day-dial/fidelity/`;
     re-render with `tools/fidelity/`. Still different, by the 3:1 floor: the clear day's major spokes, pip and wedge
     rims, the sparkline's daily line. Jack's round 8: no coach pill, clear-day majors at 25%, bead size against a
     stored typical (`r8-bead-size`).
   - **c. Trends sheet** (#89, `feat/trends-sheet`, stacked on #83): replaces the Graph tab, over Today, with habit
     chips, range and Day/Week segments, the average stepper, stats, "when it happens", a day point opening its dial,
     and the Log button docked on its edge; weeks per `r4-weekly` B (item 4). Left for 1f (D2): the chart's morph
     between ranges (fl_chart tweens only equal-length series, so a range change snaps) and the day's container
     transform with the `animations` package (it fades in place).
   - **d. Habits, history and the entry editor** (#100, `feat/overhaul-1d-habits`): Manage Data becomes Habits; Habits
     and history in the card style; swipe-to-delete with Undo on history rows and Undo on the editor's delete (the
     register's inconsistent-delete item is gone); Archive and Edit habit moved to the history page; editing reuses
     the amount sheet. Left: the amount sheet (D1; the editor kept its form), the history page's "Last 30 days"
     summary card (D4), page transitions (1f, D2).
   - **e. Auth and settings screens** (#99, `feat/overhaul-1e-account`): one sign-in screen with a segmented control and
     the password checklist; Settings and Account Settings in the card style; copy as written (`r3-delete-copy`); a
     3:1 keyboard focus ring (a 2 pt accent ring in place of Material's 12% overlay) on card rows, the sign-in segments
     and the slider; the unused navigation-bar themes gone with the sign-in BottomNavigationBar. Left: the Habits and
     history `ListTile`s (1d's files) show only Material's overlay. Side by side in `fidelity/signin-*`, `signup-*`,
     `settings-*` (`test/fidelity_account_render_test.dart`).
   - **f. Motion polish:** bead travel, day sweep, springs, page transitions (the mock-up's notes add the `animations`
     package), the reduce-motion fades.
   - **g. e2e rewrite:** rebuild `integration_test/` around the new flows (fan gestures, dial semantics, the sheets), on
     iOS and `E2E_DEVICE=macos`.
2. **The macOS split view: done** (#92, merged 2026-11-06, `feat/macos-split-view`; from `notes.md`, "macOS"; how it
   works: `CLAUDE.md`). The Mac runs the e2e suite on the split view, iOS on the sheet.
3. **Bundle IDs to `com.screendead.penchant`: done** (#84, merged 2026-11-06): Runner and RunnerTests on both platforms,
   the Penchant `GoogleService-Info.plist` on both, `firebase_options.dart`, the macOS keychain group. The idea file is
   deleted; its leftovers (the domain variant, an App Store search on a device) went to the support-pages and
   TestFlight ideas and For Jack to do. iOS e2e 31/31 and a signed release build pass; the review's full
   `E2E_DEVICE=macos tools/e2e.sh` (2026-11-06, load about 7) passed 31/31 with 34 registrations. Under load 40 and up,
   3 of 70 registrations timed out at 30 s (Homepage never appeared), beside 30 s timeouts in no Auth code (a server
   count, a dialog close), so load is the likelier cause than the keychain. If the hang returns on a quiet machine, the
   macOS keychain access group (`macos/Runner/*.entitlements`) is the one ID-specific piece on Auth's persistence path.
4. **The work from the 2026-11-06 picks** (rounds 2 to 4 and 8, below): `r8-clear-spokes` B, `r4-weekly` B (deletes
   the register's oldest-weekly-bucket item), `r8-mac-keys` B, `r8-mac-window` B, Crashlytics (`r2-crash` A), guest
   start with linking an email later (`r2-signin`, the part that needs no paid Apple team), onboarding (`r2-presets`
   A), the data model (`r2-data-model` B), trigger tagging (`r2-triggers` A), and end-to-end encryption (`r2-e2ee` A,
   `r2-e2ee-key` A). Status 2026-11-08: all merged (#103 to #107, #109 to #118, #124, #130; `r8-mac-window` in #145,
   D7). `r8-bead-size`'s monthly summary is built (PR from `feat/bead-summary-function`); the dial sizes beads against
   its typicals. Sign in with Apple waits on the paid team (For Jack to do).
5. **The rest of the register**, medium then low, one class per PR.
6. **Soon: iPhone widgets, Control Centre controls and a Mac menu bar app** (Jack, 2026-11-07). Build all:
   - **Home and Lock Screen widgets** in every WidgetKit size (small, medium, large, extra large on iPad, and the Lock
     Screen's circular, rectangular and inline). One kind shows **last week's usage of every habit**; the other
     **records one usage of one of the top 1, 3 or 8 habits** (the size picks how many).
   - **Control Centre controls** (iOS 18 `ControlWidget`), one button that logs one usage of a chosen habit.
   - **A macOS menu bar app**: the dial on top, the habits below. Clicking a habit logs one usage at the current date
     and time.

   Constraints: native Swift targets (WidgetKit, App Intents), because Flutter does not run in an extension. Writing
   an activity needs no key (its fields are plaintext under `r2-e2ee`), but habit names are sealed, so showing them
   needs the app's Firebase Auth session and the E2EE key through a shared Keychain access group and an App Group. The
   free signing team can sign App Groups and app extensions on iOS (proven 2026-11-08 on `spike/widget-app-group`,
   commit becdcaf: extension `com.screendead.penchant.widgets` read what the app wrote to App Group
   `group.com.screendead.penchant` on Jack's iPhone; `tools/add-widget-target.rb` there generates the target); Apple's
   docs give free teams macOS App Groups, but whether sandboxed macOS needs a TEAMID-prefixed group name is unchecked.
   Read Apple's current WidgetKit, App Intents and ControlWidget docs first. Jack's round 10 picks settle the open
   questions (`r10-widget-top` D, `r10-widget-undo` B, `r10-intents` A, `r10-mac-widgets` A; round 10, below); whether
   WidgetKit can hold and revert the Undo state is unchecked. The idea file is
   [widgets-and-shortcuts](ideas/growth-later/widgets-and-shortcuts.md). Status 2026-11-08: per Jack (2026-11-08: "the
   menu bar app should still be present even when the app is cmd+q'd too"), the Mac menu bar is a native login-item
   helper (`macos/PenchantMenuBar`, a SwiftUI `MenuBarExtra` embedded at `Contents/Library/LoginItems`, registered
   with `SMAppService.loginItem` at each app launch). It reads the widgets' App Group snapshot and queues logs in
   their `LogQueue`, which the app writes, sealed, on its next flush. With the app closed, the helper launches it
   hidden (no window or Dock icon) to flush and quit (`FlushMode`, PR #167; Jack 2026-11-08: "do it properly"), and
   the run leaves its outcome in the App Group: the helper retries a `retry` when the network returns, on wake and on
   a backoff of about an hour, and says "open Penchant to sync" for a `blocked` one. The in-process popover (#157,
   #163) is gone, and with it the private `enableMultiView` call, which also sent VoiceOver to the wrong view
   (`FlutterEngine.mm`, `update_semantics_callback2`). On iOS the log intents are `LiveActivityIntent`s (PR #166), so
   a widget, control, Siri or Shortcuts log runs in Penchant's process, launched in the background if need be; it
   flushes once the Undo hold passes, under a background task, with `BGAppRefreshTask` as the fallback. Jack's "do it
   properly" (2026-11-08) settled `r11-ios-widget-sync` as B. Both platforms installed as build 964; neither path
   proven on a device yet.

7. **Insights, built free** (Jack, 2026-11-08: "build it free for me, we can paywall later"). The Pro features ship
   unlocked; the paywall and StoreKit wait until he decides to sell. Apple Health works on the free team: a signed probe
   build on 2026-11-08 got a profile granting `com.apple.developer.healthkit` and background delivery. One small,
   resumable PR per step, merged on green and ticked here. Health and every source below stay on the device:
   nothing they read goes to Firestore, analytics or crash reports.
   - **a. Engine core** (merged, #170; pure Dart, `lib/insights/`): per-day series from the decrypted journal, a "what
     follows" comparison of an outcome on days after each habit against days without, attributed per habit, and a
     refusal to report below a minimum sample or inside the noise (`ideas/insights/insights-engine.md`).
   - **b. Health reading** (merged, #171; iOS Swift channel): the entitlement, usage string, permission asked from the
     Insights screen only, daily and nightly aggregates (`HKStatisticsCollectionQuery`) for sleep stages, HRV, resting
     heart rate, respiratory rate, oxygen, wrist temperature, steps and energy, kept in an on-device store
     (`ideas/insights/apple-health-correlation.md`, recommendation B with C's aggregates).
   - **c. Insights screen** (merged, #173): connect Health, then show the engine's findings; empty Health reads as
     "no data yet". Stills in `docs/pitch/round-11/insights/`. Not run on a device: the real
     HealthKit sheet and read, and the engine in another isolate, are proven only by widget tests with fakes.
     Findings are now corrected for many tests at once (#175, merged): Benjamini-Hochberg at q = 0.1 across every
     habit x outcome on the page; on pure noise (5 habits x 9 outcomes, 400 seeds) false findings fell from 5.0% of
     checks (91% of reports showing one) to 0.23% (8%). The autocorrelation-corrected sample size and the
     block-bootstrap interval of gates 2 and 4 are still not built; the practical-size floor is (below).
     Spans with faded logging (#181, open): a trend and a second-half level in the model, and a refusal ("Used far
     more at some times than others") for a habit used over 3x as often in one half (p < 0.01); noise rate unchanged
     (0.24%, 8%). Review fix: the 3x check also runs on days gone without (patchy early logging of a daily habit),
     and the test allows for runs of use; even-use false refusals stay under 1% (`tools/insights-calibration/`).
   - **Whole history and Copy as text** (Jack, 2026-11-09: "i've got more than a year's worth of data"; #179, open,
     `feat/insights-whole-history`): the journal query runs from 2000 (the date picker's floor) to today, keyed on
     the day; Health is read from September 2014 (HealthKit's launch) in calendar-year calls, 13 today; the page says
     "From <first entry> to today" (the earliest entry of a habit the page shows), and "Copy as text" puts the
     findings and refusals on the clipboard on a tap. The journal is read once per open with `get()`, not listened
     to, and the Health loop stops when the page is left. Not run on a device: the 13 HealthKit calls' time on a
     phone with years of data, and the one-time read's cost over a multi-year journal (every document once per
     open), are unmeasured.
   - **Ask again for new Health types** (`fix/health-reask`, #184, open): Health connected before #178 was never asked for heart rate; the card now offers "Allow new Health data" when HealthKit's `getRequestStatusForAuthorization` says `.shouldRequest` (a stored read-types version decides when it can't tell), and names where to manage access. Not run on a device.
   - **Archived habits hidden** (Jack, 2026-11-09: "Archived habits shouldn't show any cards"; `fix/insights-hide-archived`, #189, open): no card, no refusal row, out of the Benjamini-Hochberg family; their uses stay as covariates.
   - **Fewer, larger cards** (Jack, 2026-11-09, on his real data: about 27 cards, many near-duplicates too small to
     matter; #192, open, `feat/insights-floor-and-cards`). After Benjamini-Hochberg and every existing refusal, untouched: a
     finding under its outcome's floor (`metricFloors`, `lib/insights/insights_report.dart`) is refused as "Too small
     to matter: under 10 min a night of core sleep", ranked first among a habit's refusals. An amount or a time is
     judged at effect / step x the interquartile range of the habit's day totals or last-use minutes over the days
     used; a use or hours-after effect as is. Floors, **Claude's defaults pending Jack's review**: sleep (asleep, in
     bed, awake, core, deep, REM) 10 min; HRV 3 ms; resting and sleeping heart rate 1 bpm; hours-after heart rate
     2 bpm; breathing 0.3 a minute; blood oxygen 1 point; wrist temperature 0.1 °C; steps 1,000; active energy 50
     kcal. Then one card per habit and family (sleep; heart: HRV, resting, sleeping and hours-after heart rate;
     breathing with blood oxygen; temperature; activity), led by its largest finding by effect / floor, with range
     and days for the headline alone and the rest as short lines ("More per extra drink: REM sleep 4 min less",
     "Later last use: time asleep 11 min less per hour"). Cards sort by headline effect / floor; six show, the rest
     behind "Show N more". Open questions: a habit logged at one amount on most days (but 7 or more days off it)
     has an interquartile range of 0, so every amount finding of it is refused as too small; the calibration rates
     above were measured before the floor and are not rerun (the floor can only lower them).
   - **d. Health history backfill and incremental sync** (anchored queries, then background delivery).
   - **e. Calendar** (`ideas/insights/calendar-integration.md`). **f. Weekly review**, then **g. trend overlays**.
   - **Checkpoint 2026-11-09 (resume here).** Merged and on both devices (build 985): a #170, b #171, c #173, the
     many-comparisons correction #175 (Benjamini-Hochberg, q = 0.1). Open or in flight, in merge order:
     1. **#178** `feat/health-samples`: timestamped samples, paged; nightly sleeping heart rate. Review, merge, install.
     2. **#179** `feat/insights-whole-history`: whole journal history, Health in yearly calls, Copy as text.
     3. **`fix/insights-span-guard`** (check whether its PR exists): a time-trend term and a "used far more at
        some times than others" refusal, so a habit whose logging fades is not credited with a step change in an
        outcome; and a too-few-days refusal that says which side is short.
     4. **Sleep double count, after #178:** `HealthDays.sleepRows` unions every source's asleep periods, so another
        app's single asleep span over a night covers the Watch's awake periods (synthetic: Watch core 23:00-03:00,
        awake 03:00-04:00, core 04:00-07:00 gives asleep 420; add another source's asleep 23:00-07:00 and it gives
        480 with awake 60). **`fix/health-sleep-source`, PR #182:** each sleep (not night) keeps one source's asleep,
        stages and awake: the first source, in one order over the whole read (stages, a Watch, most staged, most
        asleep, bundle id), whose span takes in 3/4 of the sleep's asleep time from every source, else the one with
        the most asleep; in bed from that source or else the one with the most; the sleep is keyed by its chosen
        source's end; sleeping heart rate uses the same choice. Review, merge, install.
        Then **#186** `fix/health-sleep-sessions`: Watch-less sleeps before a Watch main sleep drop; Jack picked B (2026-11-09): drop app-only sleeps before the Watch's main sleep; later ones stay.
     5. **i. Dose and timing: done when this PR merges** (#185, `feat/insights-dose-timing`). Then **j**
        (#187, `feat/insights-hours-after`, below). Jack, 2026-11-09: a habit
        used every day must still yield insights: amount per day, time of first and last use, the hours around each
        use (j), co-occurrence with other habits (l), and the before and after of a streak's start (m).
     6. **#192** `feat/insights-floor-and-cards`: the effect-size floor and one card per habit and family (Fewer,
        larger cards, above). Review, merge, install; Jack to review the floors.
     7. **Next for item 7: build 1A + 2C on top of the trim (#192)**: the round-12 decision (Direction, below). Not
        started.
     8. **Then: floors from the literature** (Jack, 2026-11-09: each floor is the smallest change shown to have
        *some measurable effect*, as a number or a % of the person's usual, so a card can also say what that size
        is likely to do). Replace #192's reasoned floors with sourced ones per metric, citing each. Where a source
        reports a share of baseline, use the person's own usual. Check each floor against the person's
        night-to-night noise so a floor never sits inside it. Add one line per card on what an effect of that size
        has been shown to do, with the source. The research comes first, as an agent pass with citations; then a
        small engine and copy PR. Not started.
   - **Finer than days** (Jack, 2026-11-09: days with and without a habit are "not granular enough"; check whether
     health signals *precede* use, and what happens in the minutes and hours after a use). Engine steps, one PR each,
     after the many-comparisons correction and the whole-history range:
     - **i. Dose and timing: this PR** (#185, `feat/insights-dose-timing`). Two more comparisons per habit and outcome, in
       the same report and the same Benjamini-Hochberg family, both among days with the habit so a daily habit gets
       a slope: the day's amount (`doseFollows`, per unit, or per a 1-2-5 step when the totals spread over more than
       3 units or under half of one, never a fraction of a unit when every total is whole), and the clock time of the
       day's last use (`lastUseFollows`, per hour later; the day's amount is a covariate). Both key a use before
       05:00 (`lateUseCutoffHour`) to the evening before, for the amount as for the time; the used/not-used
       comparison still keys on the calendar day. Same trend and month terms and other habits' indicators. Refused
       as steady when the amount has under 7 days off its commonest value or a spread under 10% of its mean, or the
       time has an sd under 30 min or under 7 days an hour from its median; a time that moves with the amount
       (uses spaced through an evening from a set start) is refused as "later on days with more" rather than
       blamed on another habit; an entangled refusal names the habit whose removal frees the column. An amount or
       time finding that one day decides is refused as within the noise: when the most influential day (by DFBETA)
       moves the effect by over one standard error, the fit without it must still exclude zero. The page keeps one
       reason per habit: a habit with any finding is not listed; otherwise entangled, chance, uneven, noise,
       steady or follows-the-amount, too few days, and on a tie the used/not-used comparison's.
       Measured (`tools/insights-calibration/dose_timing_test.dart`, sd-1 noise, 120 days): one check alone finds
       5.1% (dose) and 5.1% (time) on noise; dose 0.2 sd per unit found 70% (60 days: 41%), time 0.1 sd per hour
       93%; amount rising with the months while the outcome steps 1 sd a month: 5.6% (chance only). One extreme day
       (a 12 among 1 to 4, or a lone 06:00 use, with a 3 sd night after it): 7.5% each, from 39% and 50% before the
       one-day check. Whole page on noise (Coffee, Tea every other day, Water daily; 9 outcomes; 28,809 checks over
       400 seeds): 5.3% raw, 0.17% of checks and 9.8% of reports after BH. Not covered: a change in amount and
       outcome inside one month (step at day 50: 19% false findings; step m). The time of the first use against the
       previous night's sleep is k.
     - **j. Hours after a use: this PR** (#187, `feat/insights-hours-after`). `lib/insights/hours_after.dart`: for each use
       with none of the habit in the 4 h before and every window ended by today's start, heart rate (and HRV) in 0-30,
       30-60, 60-120 and 120-240 min after, less the hour before. Heart rate climbs after waking whatever the clock
       says (review of the first version: same-clock controls gave Coffee-on-waking a false finding in 40 of 40
       whole-day reports, through BH), so moments are timed from waking: the time in bed comes from Health
       (`HealthSampleMetric.bed`, a new `samples` branch in `HealthChannel.swift` over `HealthDays.nights`, one call
       for the year, no new read type), a day's waking is the end of its longest span ending 18:00 the day before to
       15:00, and a moment needs a known waking before its hour before and no time in bed to its last window's end.
       The control is the same difference as long after waking on the nearest day within 7 whose waking is within
       2 h of the use day's (by clock), inside the habit's span and clear of it 4 h either side. So Coffee within an
       hour of waking, or anything within 4 h of bed, is refused in words; a day with no night recorded gives no
       moment (a Watch charged overnight gives no hours-after at all, and the page does not say why: the "needs your
       sleep" refusal exists, but with nothing planned the provider reads no heart rate and the engine skips the
       comparison; steps-based waking, built in the fifth run, now covers a day with steps through the morning). A window is dropped when another habit was used from its baseline to its end, the habit again before
       its end, under 3 readings in baseline or window, or a walk (any 10 min over 60 steps a minute in the
       baseline, or from 30 min before the window to its end); the change in steps a minute is a covariate.
       Moments are averaged per day, one OLS per window on days (intercept, use, steps); at least 10 days each side.
       Results join the page's Benjamini-Hochberg family. A too-few-days refusal names the cause that left out the
       most moments on the short side (few uses, no sleep recorded, near waking or bed, another habit, the habit
       again, readings, walks, no clear nearby days). Copy: "One to two hours after Coffee, your heart rate, set
       against the hour before, averages 6 bpm higher than at the same time after waking without it." Cost: the
       last 120 uses per habit in the last 365 days, one control each, one call for bed then one sample read a day
       per measure (heart rate, HRV, steps; `HealthSampleMetric.stepCount` added), the measures side by side, capped
       at 60 s; the page says so. The page shows the daily report while that runs ("Still reading heart rate ...")
       and recomputes when it lands, so a daily finding can then move to "could be chance". Synthetic year (Coffee,
       Tea, Water): 702 moments, 249 spans, 748 channel calls, 64,729 samples. `sleepingHeartRate` has copy ("heart
       rate while asleep", a night metric) but stays out of `healthStateProvider`'s read: its query holds up the
       whole read and its cost over a year of nights is unmeasured; measure on a device when adding it back. A
       `not-determined` sample read leaves hours-after out, not the page; the Health card's "Allow new Health data"
       (#184) offers the sheet. Measured (`tools/insights-calibration/hours_after_test.dart`, false or true findings
       per window before BH, 0-30 / 30-60 / 60-120 / 120-240): clock-tied morning climb, 400 seeds: noise 2.8 / 3.0 /
       1.5 / 1.0%; walk after 70% of Coffees 4.5 / 5.5 / 1.5 / 1.0%; +1 bpm at 60-120 found 56%, +3 bpm 100%; +1.5
       bpm at 0-30 over 60 days 80%. Whole days with sleep (heart rate 52 asleep, 62 plus a 10 bpm climb over 2 h
       after waking; weekday waking 06:30, weekend 08:30), 200 seeds: Coffee 15-60 min after waking 0 / 0 / 0 / 0%
       (refused near waking; 0 of 40 whole reports, from 40 of 40), Coffee 2-3 h after waking 1.0 / 3.5 / 2.5 / 1.0%,
       weekdays 07:00 2.0 / 1.0 / 0 / 0%, random 09:00-15:00 4.5 / 3.0 / 1.5 / 4.0%, heart rate every 10 min with 30%
       missing 4.0 / 3.0 / 3.0 / 3.0%, 30% of nights missing and 30% split 6.0 / 3.5 / 2.0 / 2.5%, beside Cigarettes
       8 a day 3.5 / 3.5 / 0 / 0%, Cigarettes 8 a day itself 0.5 / 0 / 0 / 0% (refused: no clear days, the habit
       again), bedtime Coffee refused; +3 bpm at 60-120 found 87% (2-3 h after waking) and 100% (random). Whole
       page on noise (9 day outcomes, Coffee, Tea, Water): hours-after raw 3.0% of 4,792 checks, 0.1% after BH; 8.5%
       of reports show any finding, 1.3% an hours-after one. Known limit, not fixed: a use timed by how the person
       feels (Coffee at the day's low point) gives 16 / 5.5 / 14 / 32.5% false findings (regression to the mean
       from a baseline picked low; the first version gave 12 / 7.5 / 7.5 / 18%); it needs another estimator, and the
       page note says so. Not run on a device: the bed read and the 748 calls' time, real Watch sampling density
       (synthetic is a reading every 5 min; the 3-reading gate may refuse sparser data), real sleep records
       (sources, naps, the 18:00-15:00 waking rule), iPhone and Watch step samples double-counted (errs toward
       dropping a moment). HRV at Watch density (a few a day) is refused for too few readings. With no step samples
       at all the walk guard and the steps covariate drop out.
     - **k. Before a use:** the reverse direction: last night's sleep, HRV and resting heart rate against the next
       day's use, and heart rate in the hour before an entry.
     - **l. One habit after another:** how often a habit follows another within minutes, against chance.
     - **m. Step changes:** a level shift in a measure (an illness, a new routine) found and modelled, so it is not
       pinned on a habit that began at the same time.
   - **Direction (Jack, 2026-11-09, "sounds good" to Claude's recommendation):** Insights becomes question-led, not a
     list of "days after X, Y differs" cards. Archived habits show no cards (they stay in the model as covariates).
     **Bedtime on sleep cards, decided (Jack, 2026-11-09): option 2.** Amount and time cards on sleep-minute metrics
     show the total effect as the headline, then a line with the part left at the same bedtime (for example "11 min
     less per hour later, 4 min of it at the same bedtime"). Rework #190 to show both, on top of #192's card lines.
     Build order after the steps in flight (j, the bedtime fix): **n. where's the line** (a dose threshold instead of
     one straight line, and a time cut-off), **o. recovery time** (nights until a measure returns to baseline after a
     heavy day), **p. payoff from cutting down** (measures since a habit fell, against the old baseline), **q.
     replacement** (one habit rising as another falls), then **k. triggers**, where calendar, places and daylight add
     most; plus a daily "last night against your usual". Page structure and where the daily check lives were pitched
     in round 12 (`docs/pitch/round-12/insights/`); **decided (Jack, 2026-11-09): 1A**, the Insights page as three
     question sections, **and 2C**, the last-night check in both places: Today shows sleeping heart rate alone and
     opens Insights, where the full check sits at the top.
   - **h. More sources** (Jack, 2026-11-08: "add them all to the roadmap";
     `ideas/insights/more-data-sources.md`): Health beyond sleep and heart rate, places, daylight, music, Reminders
     and Focus first; Journaling Suggestions, weather, Screen Time and spending carry the blockers in that file.
     First step built (#274, 2026-11-11): workout and mindful minutes a day as outcomes, read
     types version 3 (the Insights card offers the sheet again). A session metric is left out when no day of the
     person's reaches its literature floor (habit-blind; coordinator's call, 2026-11-11). Not run on a device.
     Reminders built (#276, 2026-11-12; iOS only, as Calendar): reminders completed a day and reminders missed (due
     that day, not done by its end), outcomes beside Health's, asked for from an Insights card like Calendar's; floor
     1 a day, kept (no source). Not run on a device. Focus is left.
     Cycle tracking built (#277, 2026-11-12): menstrual flow days, read types version 4, the
     phase inferred on the device and held fixed in the five day-after comparisons (not hours-after, before-use,
     recovery, payoffs or shifts); a finding so compared says so in its basis line. Not run on a device.
     State of Mind built (#278, 2026-11-12): one valence a day (daily mood preferred over momentary emotions),
     counted from 14 days with a log, floor half the person's own SD of daily valence (`mood-floor` A), copy in
     words; read types version 5. Not run on a device. Next: places.

### Third run (`/finish-and-pitch`, 2026-11-09)

Usage: the all-models weekly limit stood at 98% with no overage, so every agent runs on Fable (its own budget) and
the run lands small items first. Stale in the lists below, checked 2026-11-09: D4 (#141), U1 (#155), U6 (#156), D16
(#153) and D2's pills, page fades and range morph (#147, #149, #150) are merged.

**Done, this run (2026-11-09):** T1 #190 (sleep cards: total, then the same-bedtime part), T2 #198 (Insights as
three question sections; last-night check on Today and at the top of Insights), T3 #197 (floors from the
literature, per person, with a source line per card; research in `docs/insights/floors-literature.md`), T4 #151
(macOS e2e in CI after merge; the job patches its copy of firebase-ios-sdk to the file keychain and forces Flutter
auth fields, so a green run proves screens and flows, not keychain sign-in or the native fields of the signed app),
T6 #199 (mini time dial in the amount sheet and editor; edited bead travels to its new time; the day word opens the
calendar), T7 #196 (firebase-data-layer class: the sealing migrator leaves an oversized legacy document in plaintext,
reported by path, instead of failing its batch; the unused vices index removed from the file, still live in
production since deploys never `--force`). T5: 18 `archive/*` tags pushed and verified; deleting the 18 remote
branches was refused by the permission check ("Git Destructive") and waits for Jack. #128 stays open while P2 is
unresolved. None of #197, #198 or #199 has run on a device.

**Round 13, picked by Jack 2026-11-09** (https://claude.ai/artifact/WvhfWBfk8xUfzqwHXpWzMF, `picks`): `hr-floor` A
(5 bpm), `noise-rule` A (half the person's typical change), `energy-floor` A (85 kcal), `empty-sections` A (shown),
`time-dial-day` B (day word opens the calendar), `bedtime-family` A (outside the BH family): all as built, no work.
To build: `usual-range` B (10th to 90th percentile of the last 28 nights), `today-line` B ("Last night · heart rate
3 bpm above usual"), `plaintext-creates` C (rules refuse a vice or activity create without `sealed`, now; the app
writes no plaintext create), `orphan-entries` B (a "Deleted habit" row in Habits to see, export or delete entries
whose habit is gone). `api-key` A: already set, checked by Jack 2026-11-09. `live-indexes`: removed by a forced indexes deploy, 2026-11-09.

**Blocked:** B1 to B6, the branch deletions above. D9 and D11: done 2026-11-10 (fourth run).

### Overnight run (`/finish-and-pitch`, 2026-11-08)

Open work on 2026-11-08: `origin/master` at 82f69f0, open PRs, remote branches, CI on `master`, register, backlog.
Effort: S under a day, M a day or two, L more.

**In progress, owned by other agents (leave alone):**

- **P1.** DONE (#133, merged 2026-11-08): native AppKit auth fields on macOS for Passwords AutoFill, less clunky
  (`feat/mac-native-auth-fields`).
- **P2.** Why the journal key did not sync iPhone to Mac via iCloud Keychain: under investigation on
  `fix/journal-key-sync` (not on `origin` at the inventory).
- **P3.** Mac fullscreen layout pitch, 3 options: `design/mac-fullscreen-a` pushed; b and c local worktrees.

**DECIDED** (goal set by a recorded call or a convention):

- **D1.** DONE (#148, merged 2026-11-08; 1b and 1d leftover): the amount sheet (title, stepper, pill button) replaces
  the record dialog for new entries; the editor page builds the same `AmountFields`. Follow-ups: a mini time dial
  replacing `ActivityDateField`, as mocked (next; D2's edited bead travel needs it); a step of 5 for habits whose
  typical entry is 10+; the editor as the sheet, not a page (with D5, which rewrites the editor e2e flows).
  `lib/widgets/`. M.
- **D2.** The rest of 1f (#98's "Left for 1f"): `animations` page transitions, `OpenContainer` for a Trends day point,
  chart morph between ranges, offline and refused-write pills on a spring, an edited bead travelling to its new time
  (needs D1), reduce-motion day fade, dial drag snap-back. `lib/widgets/`. L.
- **D3.** DONE (#146 from `feat/dense-hour-arc`, merged 2026-11-08; stills in `docs/pitch/dense-hour/`; 1b leftover).
  Above 48 entries a day, a multi-entry hour is one arc; a lone entry stays a bead, pushed clear of arcs. Arcs draw no
  pending rim for unsynced entries (register, `dense-hour-arc-shows-no-pending-entries`). `lib/widgets/day_dial.dart`.
  S.
- **D4.** The history page's "Last 30 days" summary card (1d leftover). History page. S.
- **D5.** DONE (#145 from `feat/e2e-1g-mac-window`, merged 2026-11-08). Rest of 1g: `integration_test/` rebuilt around
  fan gestures, dial semantics and sheets, on iOS and `E2E_DEVICE=macos` (#119 did the finders and one-build suite):
  `log_fan_test.dart` (press-drag-release onto a wedge, release off the fan, Escape, Log's screen-reader actions, a
  wedge's tap and hold via semantics); Trends helpers and checks follow the sheet or split pane. Follow-ups: amount
  sheet tests wait on D1; the macOS suite on the split view is unproven until D6 or a hand run of `E2E_DEVICE=macos
  tools/e2e.sh`. `integration_test/`. M.
- **D6.** macOS e2e in CI after merge, beside iOS (`e2e.yml` runs iOS only; C10 puts e2e in CI; `r2-mac` ships the Mac
  only if its e2e is green). `.github/workflows/e2e.yml`. M.
- **D7.** DONE (#145, merged 2026-11-08): #108 (`r8-mac-window` B, 1200 x 780) carried onto #145 without its 800 x 600
  test override; #108 closed. `macos/Runner/MainFlutterWindow.swift`. S.
- **D8.** Queue item 6: widgets, Control Centre controls, Mac menu bar app; signing check done (proven on iOS; macOS
  App Group naming unchecked). New native targets. L.
- **D9.** `flutter build macos --release` (universal) fails here at Flutter's architecture check; workaround:
  xcodebuild `ARCHS=arm64`. Under Xcode 27 it needs Flutter 3.44.8+ (flutter/flutter#188346, Xcode 27's `lipo`); CI
  pins 3.44.9, last passed 2026-11-05. That Homebrew Flutter 3.44.7 here is the cause is inferred, unverified. 3.44.9
  is at `~/development/tracker-tools/flutter-3.44.9`: switch to it while no agent builds, then rebuild. Machine setup.
  S.
- **D10.** DONE (#136, merged 2026-11-08): `tools/build-version.sh` runs the build command given (`release` skill).
- **D11.** Flutter 3.47 (Dart 3.13) and riverpod_lint 3.1.9, the separate step in `CLAUDE.md`.
  `.github/actions/setup-flutter/action.yml`, `analysis_options.yaml`. M.
- **D12.** DONE (#139, merged 2026-11-08): closed register entries Jack's calls settled or that no longer held:
  `activity-timestamps-come-from-the-device-clock` (`r4-server-time`: as built), `vice-lists-are-unbounded`
  (`r4-vice-cap`: no cap for 1.0), `no-email-verification` (`r3-verify`), `every-firebase-command-targets-production`
  (`r2-testflight`: no beta project). `rules-and-indexes-are-never-deployed-or-tested` stays (re-checked: CI deploys,
  #90 checks the index file); console drift and the unused `archived` index are unchecked. `tech-debt/`. S.
- **D13.** DONE (merged 2026-11-08), one class per PR: generated plugin registrant tracked on macOS only (#137),
  duplicated client API key (#138), template tests (#140), e2e record helper flake (#142). `tech-debt/`.
- **D14.** DONE (#139, merged 2026-11-08): `ideas/` refreshed. "Needs Jack" drops the calls Jack has made (E2EE, age,
  Mac, Pro, billing, TestFlight, icon, guests, check-in, presets, triggers, Today, app lock); idea files for shipped
  work (`end-to-end-encryption`, `one-tap-quick-logging`, `trigger-tagging`, `granular-logging-and-data-model`, part
  of `guest-mode-and-sign-in`) deleted or trimmed. The E2EE file's open items moved to
  `tech-debt/firebase-data-layer/` (sealed-only rules, binding scope and key rotation, migrator edge cases),
  `tech-debt/auth-and-account-lifecycle/` (clipboard), the release-pipeline idea (export compliance) and the privacy
  idea (Crashlytics scrubbing).
- **D15.** Close draft #128 (keychain probe, CONFLICTING, "not for merge") once P2 no longer needs it. S.
- **D16.** Reduce motion row in Settings (`r10-reduce-motion` B, round 10): Follow system / Reduce / Full. PR #153
  (`feat/reduce-motion-setting`). Full can't restore framework-scaled motion: with iOS Reduce Motion on, every default
  `AnimationController` runs at 5% length and no release-mode API turns that off. So Full covers the app's own
  controllers (`AnimationBehavior.preserve`: dial, log fan, tallies, day picker, Undo timer, status pills
  (`PillDrop`), the Trends range morph (`RangeMorph`)) and pushed pages (`DialPageRoute`); sheets, dialogs and
  implicit animations (segment thumbs, label fades) followed the system until the fifth run's binding override
  (`MotionOverride`), which now carries the choice to every `AnimationController`.

**Were UNDECIDED; all decided in round 10 (2026-11-08)** (U1 to U8; picks in Jack's calls, round 10):

- **U1.** Mac fullscreen layout (P3's options): `r10-mac-fullscreen` B. M.
- **U2.** Queue item 6's questions (what "top" habits means, Undo after a widget or menu bar tap, Siri, Shortcuts and
  the Action button via one App Intent, macOS desktop widgets from the same code): `r10-widget-top` D,
  `r10-widget-undo` B, `r10-intents` A, `r10-mac-widgets` A; queue item 6 holds them.
- **U3.** Reduce motion row in Settings, as mocked: `r10-reduce-motion` B (D16). S.
- **U4.** Other languages: `r10-languages` A, English only. No work.
- **U5.** Content-free analytics beyond Crashlytics (`ideas/v1-must-haves/crash-reporting-and-analytics.md` defers it
  to 1.1): `r10-analytics` A, none. No work.
- **U6.** Reminders (`r2-days` ruled out the daily check-in, not reminders;
  `ideas/v1-must-haves/evening-check-in-and-reminders.md`): `r10-reminders` B, one optional daily nudge. M.
- **U7.** Pushed pitch-source branches with no PR: `r10-pitch-branches` C. The Day Dial files landed in the
  `docs/round-10-picks` PR; archive tags and branch deletions fall to the main session after it merges. S.
- **U8.** When to cut 0.2.0 and install on Jack's iPhone and Mac: `r10-release` B, wait. S.

**BLOCKED on Jack** (tasks, not decisions; detail under For Jack to do):

- **B1.** Read `dailyOrphanCleanup`'s dry-run logs for a few days; then Claude pitches the `DELETE_ORPHANED_DATA`
  flip. S.
- **B2.** Done: nothing waits on the signing team (Jack, 2026-12-10).
- **B3.** Waits on a release: domain, support and legal pages, privacy-policy details, an App Store search.
- **B4.** The main checkout's modified `macos/Runner.xcodeproj/project.pbxproj`: discard or keep.
- **B5.** Delete the old `com.screendead.tracker.tracker` install, then its two iOS registrations in the console.
- **B6.** Optional: Cloud Scheduler "Force run" on the monthly summaries job, to fill them before the 1st.

**CI on `master`:** last finished e2e run green (a2b5c30, #130); 82f69f0's (#132, #134) still running at writing. The
one red run, fef30f9 (#116, 2026-11-07), was followed by green ones. The 2026-11-07 Dependabot failures (functions'
minimatch and glob) predate #120; no alerts open. Skipped tests: fidelity renders (skip without an output directory)
and DST guards (skip in a zone without DST; CI sets `TZ=Europe/London`); none by mistake.

### This run (`/finish-and-pitch`, second pass, started 2026-11-06)

Closed: every track below, the first pass (waves A to D) and #83, merged 2026-11-06/07. CI was down 2026-11-06
(Actions billing limit) until Jack made the repo public and renamed it `Screendead/penchant` that day.

**DECIDED** (in order; code PRs stacked, to merge once CI was back or Jack waived it):

- **Track A, the overhaul, stacked on #83:** 1c Trends sheet, then 2 macOS split view, then 1d Habits/history/editor
  (amount sheet, swipe-to-delete with Undo, settling the register's inconsistent-delete item), 1e auth and settings
  (keyboard focus on list rows, navigation destinations and the slider, which #82 found at about 1.2:1), 1f motion
  polish, 1g e2e rewrite. One PR each, stacked.
- **Track B, Apple platform debt, off `master`:** done. CocoaPods sunset (`chore/swift-package-manager`: both
  platforms on Swift Package Manager, no Podfile left); the failing `flutter build macos --release`, legacy signing
  config and dead scaffold assets (`chore/apple-build-config`, stacked on #87). Flutter version: D9; 3.47: D11.
- **Track C, reliability and tooling, off `master`:** a refused write queued by an earlier launch was dropped silently
  (#88, `fix/rejected-write-earlier-launch`, reviewed: a device journal checked on the next launch); the minimatch
  override broke firebase-tools glob paths, and nothing checked the index file against the queries (both #90,
  `chore/minimatch-and-index-check`, stacked on #88: a range-keyed override and `test/firestore_indexes_test.dart`; no
  app change, so no e2e).
- **Docs:** land `design/day-dial-system` (the published design system's sources) on `master`.

**UNDECIDED:** none then: round 9 picked 2026-11-07, every earlier call 2026-11-06; `r7-ci` and round 5 moot. Other
languages, then unasked, were decided in round 10 (U4).

**Blocked on Jack:** the paid Apple team and the release (B2, B3).

Housekeeping rides with whatever PR touches it: deleting fixed tech-debt and shipped idea files with their README
lines, and the recount (`tech-debt/README.md`).

## Jack's calls, round 1 (2026-11-03)

Picked on the pitch page, which keeps the options and costs.

- **C1. Rules deployment** (`rules-deploy`): **CI deploys rules and indexes on merge to `master`.** On since
  2026-11-04; rule in `CLAUDE.md`.
- **C2. Today with 1 or 2 vices** (`today-few-vices`): **bars below 3 vices, the radar from 3 up.** Superseded by
  `r6-ui-direction` (round 6).
- **C3. Save timeout** (`record-timeout`): **close the dialog and say the entry will sync.**
- **C4. Undo duration** (`undo-duration`): **8 seconds.**
- **C5. Clean day** (`clean-day`): **quietly positive**: green tint, short encouraging copy, no streak pressure.
- **C6. Platforms** (`platforms`): **iOS first, through TestFlight.** "Delete the rest. Add a MacOS target too,
  fully-supported." Android and web go.
- **C7. `functions/`** (`functions`): **delete it** and close its Dependabot PRs. Back for `r8-bead-size`
  (2026-11-06, below).
- **C8. Licence** (`licence`): **proprietary, all rights reserved.**
- **C9. Stale git state** (`git-cleanup`): **archive the stashes, then clean**; keep `copilot/fix-9`.
- **C10. E2E in CI** (`e2e-ci`): **in CI on `master` after merge, debounced** (Jack, 2026-11-06, superseding "local
  only"; `e2e.yml`, #96). Rule in `CLAUDE.md`.
- **C11. PR previews** (`pr-previews`): **drop them.** Moot once web goes (C6).
- **C12. Quantity** (`quantity`): **greater than 0** on a new activity, so a free day isn't a zero entry.
- **C13. Vice name length** (`name-length`): **60 characters at most.**
- **C14. Vice ownership** (`vice-owner`): **check it**: an activity's vice must belong to its logger.
- **C15. Positioning** (`positioning`): **a neutral journal, for seeing trends and learning about yourself.** Jack's
  note, condensed: strengthen the journal and trends significantly; cutting down may coexist, but the journal is the
  point. Wanted, as intelligent insights: what causes use (calendar meetings; triggers from options that narrow as
  you click, remembering your most common, or free text) and what follows from one vice against another (Apple
  Health: sleep, HRV, heart rate and the like, history included, disambiguating which vice a health effect
  correlates with over time). Maximum granularity. Privacy is fine while sensitive processing and storage stay on
  the device; all of it regenerates from the raw data.
- **C16. Framing** (`framing`): **neutral, rated 17+**, with a disclaimer. Now 18+ (`r2-age`, below).
- **C17. Business model** (`business`): **free 1.0, then a one-time Pro unlock in 1.1.**
- **C18. New fields on vices** (`goals-fields`): **yes**, optional or, with a first-launch migrator, mandatory; rule
  in `CLAUDE.md`.
- **C19. Name** (`name`): **a distinct brand plus a descriptive subtitle.** Penchant (`r2-brand`, round 2).

## Jack's calls, round 2

- **`r2-web-site`** (2026-11-03, in chat): **take the live web site down now.** Firebase Hosting on the production
  project is outside Claude's reach under the hard rules, so Jack did it; 404 since (checked 2026-11-04). Done.
- **`r2-icon`** (2026-11-05, in chat): **candidate 38** of 38 on the icon sheet
  (https://claude.ai/artifact/JGnHCcPxaTLHKiyZeFgNmK, sources on tag `archive/mockup/icon-sheet`): the Today radar's
  coloured segments, spokes running past them, centred on a light background. Shipped as the iOS and macOS icon
  (`assets/icon.svg`, `assets/icon-macos.svg`) in the PR recording this. Independent of the brand. Done.
- **`r2-brand`** (2026-11-05, on https://claude.ai/artifact/NBsbWYMVPh2phzS3wKDRCH, no note): **Penchant**, with the
  recommended App Store subtitle **"Habit journal & sleep insights"**. Identity strings in #81, bundle IDs in #84.
  Backups if unusable: Kenning, then Sounding. Settles C19. **`r2-brand-icon`** (2026-11-06): "We
  already have a brand I like": the icon stays candidate 38. Mock-up habit names are made up; "Tracker" there is a
  placeholder.
- **`r2-presets`** (2026-11-06): **A, the plain names** (Alcohol, Coffee, Cigarettes, Vape, Cannabis, Energy drinks,
  Sweets, Gambling) in a first run for an account with no habits: intro, presets plus "Something else", the
  disclaimer, an optional first log. Built from `feat/onboarding-presets` (`lib/onboarding/`).
- **`r2-mac-config`** (2026-11-05): the Mac shares the iOS app's Firebase registration and config file
  (recommended; `CLAUDE.md`).
- **No trademark search** (2026-11-05, Jack): none, professional or otherwise. Don't raise it again.
- **Wording** (2026-11-05, Jack, #81): the UI says **"habits"**, not "vices"; code and data keep `vice` (`CLAUDE.md`).

## Jack's calls, round 6

- **`r6-ui-direction`** (2026-11-05, from the `picks` collection of the UI overhaul pitch page
  https://claude.ai/artifact/23uvjtPyS7TqPvXaEBw9Px): **Day Dial**, the day as a 24-hour dial, each entry a coloured
  bead at its time. Settles **`r2-today`** (A, the journal layout, superseded); supersedes C2 (`today-few-vices`):
  radar and bars left Today in #83, mooting round 5 (`r5-radar-inset`, `r5-key-height`, `r5-key-always`). Allows
  the one-tap **"log one"** (`CLAUDE.md`). Chrome is ink on paper; the five icon colours mean habits only, assigned
  by creation order on the device, no stored field (scheme in `CLAUDE.md`). Units stay the existing enum; new units
  are `r2-data-model`. Built as queue item 1.
- **Contrast** (2026-11-05, in chat): **every colour pair meets WCAG 2.2 AA in both themes**: 4.5:1 for text, 3:1 for
  icons, meaningful graphics, control edges and focus. Fix, never flag; habit colours keep the icon's five hues
  (lightness, rims and inks may change). Pairs in `docs/design-system/day-dial/project/contrast-pairs.json`, checked
  by `tools/contrast-check.py` and `test/contrast_test.dart`; a new colour use adds its pair. One exception:
  `r8-clear-spokes` (2026-11-06, below).

## Jack's calls, rounds 2 to 4 and 8 (2026-11-06)

Picked on https://claude.ai/artifact/FP7t44ss9JtF9BXfhMcFNs, which keeps the options and costs. Notes are Jack's,
condensed. `r2-presets`, `r2-brand`, `r2-brand-icon`: round 2; `r2-today`: round 6.

- **`r2-privacy`**: **no privacy policy for now.** Penchant is for Jack's own use ("I'm not actually going to put it
  on the App Store; it's just for me"): production polish, but store, legal and payment work (privacy-policy
  details, App Store listing, Pro and billing, TestFlight) waits until and unless he decides to sell.
- **`r2-testflight`**: **Production** (no separate beta project). "Just Do It Right." Moot until a paid team.
- **`r2-signin`**: **guest start, link an account later, plus Sign in with Apple.** Jack's production data, under an
  email-and-password account, must end up on his Apple ID; linking the Apple credential to that user keeps the uid,
  so no data copy. Sign in with Apple needs the paid team; guest start and email linking don't.
- **`r2-e2ee`**: **yes, before 1.0**: names, units, amounts and later notes sealed on the device (AES-256-GCM); dates,
  IDs and owner stay plaintext. Key in iCloud Keychain plus a printable recovery key. Amounts stay plaintext after
  all (Jack, 2026-11-06, for `r8-bead-size`); `CLAUDE.md` lists the sealed fields.
- **`r2-e2ee-key`**: **a Today card after a week; Settings any time.**
- **`r2-data-model`**: **optional fields, plus a first-launch migrator (for a vice category) and a decimal amount**
  next to the whole-number quantity.
- **`r2-days`**: no option picked; the call: **a day with nothing logged is clean.** No check-in, no days collection.
- **`r2-triggers`**: **Areas of life** (Social, Feeling, Work, Body, Routine, Place, Craving), against the
  recommended B.
- **`r2-age`**: **18+** (Apple retired 17+ in July 2025, superseding C16's "17+"); neutral framing, disclaimer
  (C16). **`r2-mac`**: **the Mac ships with iOS 1.0 if its e2e is green.** Both moot until a release.
- **`r2-pro`**: **the analysis layer, $24.99**. **`r2-billing`**: **StoreKit 2 directly.** **`r2-applock`**: **app
  lock and discreet mode both free.** Parked with the store work.
- **`r2-crash`**: **Crashlytics only.**
- **`r2-cli`**: **upgrade the global Firebase CLI** (`npm install -g firebase-tools@latest`).
- **`r3-delete-copy`**: **ship the deletion wording as written.** **`r3-verify`**: **nothing requires a verified
  email.** **`r3-cache`**: **keep the on-device cache.** **`r3-attest`**: **App Attest with DeviceCheck fallback, as
  built.** All as built; no work.
- **`r4-server-time`**: **the phone's clock, as built.** **`r4-vice-cap`**: **no cap for 1.0.** No work.
- **`r4-weekly`**: **round the range down to whole weeks** (30 days shows 28), against the recommended A. Built (queue
  item 4).
- **`r8-clear-spokes`**: **25%, as the mock-up**, against the recommended A: on a clear day the major spokes are
  decoration (the 00/06/12/18 labels give the time), classed so in `contrast-pairs.json`, a contrast-rule exception
  for that state only. Built (queue item 4).
- **`r8-coach`**: **don't build the "Tap Log" pill.**
- **`r8-bead-size`**: C, **a typical amount stored per habit**, on Jack's terms: not editable, computed monthly by a
  scheduled job over the last 3 months only. Generally, precompute per-user reads into one document per user
  wherever possible, cutting reads and load times, above all for graph and calendar. Runs as **a Cloud
  Function** (Jack, 2026-11-06, over the app refreshing the document). Built as `monthlySummaries` from
  `feat/bead-summary-function`.
- **`r8-tally-target`**: **44 x 38, as built.**
- **`r8-mac-window`**: **about 1200 x 780, the split view by default.** Built with 1g in #145 (D7).
- **`r8-mac-keys`**: **Cmd-1 to Cmd-9 log one of the Nth habit now**, listed in the menu bar. Built (queue item 4).

## Jack's calls, round 9 (2026-11-07)

Each as recommended on the pitch page:

- **`r9-archive`**: A, **the archive button on the habit's history page, as built.**
- **`r9-appearance`**: B, **a Match system / Light / Dark choice, saved per device** with shared_preferences (no
  data-model or rules change). Built from `feat/r9-picks`.
- **`r9-export`**: B, **also an Export row in Settings, as the mock-up**; Account Settings keeps its row beside
  Delete; both share one export action. Built from `feat/r9-picks`.

## Jack's calls, round 10 (2026-11-08)

Picked on the round 10 pitch page (`docs/pitch/round-10/`). All but `r10-mac-widgets` match
Claude's recommendation (B, later). Notes are Jack's.

- **`r10-mac-fullscreen`**: B, **responsive scaling**: both panes grow with the window, the dial with the height.
  With Claude's two pitch conditions: cap the dial near 480 pt; keep Today's column at
  504 pt at 1200 x 780. Built from `design/mac-fullscreen-b` (tag `archive/design/mac-fullscreen-b` once archived;
  U1).
- **`r10-widget-top`**: D, **top habits = most logged in the last 30 days, overridable in the widget's settings.**
- **`r10-widget-undo`**: B, **a 5-second Undo where you tapped**, on each surface (widget, control, menu bar row). If
  WidgetKit can't hold and revert that state, Claude falls back to C (the app's Undo on the Mac menu bar only) and
  says so.
- **`r10-intents`**: A, **Siri, Shortcuts and the Action button through the same log intent**, built with the widgets.
- **`r10-mac-widgets`**: A, **macOS widgets from the same code**: the WidgetKit code as a Mac extension, built with
  the iPhone widgets, for the desktop and Notification Centre. Depends on the journal key reaching the Mac (P2).
  Jack: "Widgets for the Notification Centre are useful to me."
- **Mac menu bar after quit** (2026-11-08): Jack: "the menu bar app should still be present even when the app is
  cmd+q'd too." Built as a login-item helper (queue item 6); a hidden flush-mode launch writes a log made with the
  app closed within seconds (PR #167).
- **`r10-reduce-motion`**: B, **a Follow system / Reduce / Full row in Settings, saved per device** in
  shared_preferences like Appearance. PR #153 (`feat/reduce-motion-setting`): Full covers only the app's own
  controllers and pushed pages, since iOS Reduce Motion scales default controllers to 5% and no release-mode API
  turns that off (D16).
- **`r10-languages`**: A, **English only** (register: `no-localizations-delegates-or-supported-locales`).
- **`r10-analytics`**: A, **none** beyond Crashlytics.
- **`r10-reminders`**: B, **one optional daily nudge**, off by default. Jack: a long press should offer something like
  "Nothing further" or "Clean day"; it needn't do anything, but should feel good to press.
- **`r10-pitch-branches`**: C, **land the Day Dial mock-up files, tag the rest as `archive/*`, then delete those
  branches.** Files in `docs/pitch/mockups/ui-overhaul/day-dial/`; every other pushed pitch-source branch with no PR
  (`mockup/*`, `design/ui-overhaul-*`, `design/mac-fullscreen-*`, `spike/*`) is tagged `archive/<branch>`. The main
  session runs the tag and delete commands, in the PR from `docs/round-10-picks`, after it merges.
- **`r10-release`**: B, **wait**: cut 0.2.0 once the picked Mac fullscreen layout and PR #133 (AutoFill) land, then
  install it on Jack's iPhone and Mac. Its first launch runs the sealing migrator over his real journal.

Later that day, in chat, on the widgets (#158) and the nudge (#156):

- **Background refresh, battery-light.** Jack: "Background refresh now. Don't use up all of my phone's battery with
  it." A widget, control or Siri log reaches Firestore without opening the app; no polling, no silent push. Built in
  #158, both only while logs are queued: on iOS a system-timed `BGAppRefreshTask`; on the Mac, while the app runs, a
  retry every 15 minutes or more at utility priority. Since reworked (PR #166, PR #167, `r11-ios-widget-sync` B);
  current mechanism: queue item 6.
- **Plaintext habit names and counts in the App Group are acceptable.** The widgets' snapshot and queue stay
  as built in #158 (cleared on sign-out).
- **The Lock Screen shows the top 3**, as built in #158.
- **The daily nudge fires every day regardless**, even on a logged day. Jack: "in case something was missed".
  **"Clean day" just dismisses** (option c). Both as built in #156.
- **Log widget = Hero with Glow** (Jack 2026-11-08: "B, with C's glow"). The first habit is a dial with a + badge,
  the rest pills with their count and a + button, each on a soft glow of its colour. Renders in
  `docs/pitch/round-11/log-widgets/final/`.

- **Insights: how steep a change in use is refused** (Jack, 2026-11-09: **C**, against the recommended A). Built in
  #183, merged into #181: a level per calendar month plus the trend; from two periods on, the only balance refusal
  is fewer than 2 months with days both with and without the habit; a span of one period keeps #181's halves guard.
  Cut-downs with a real effect are found (80% to 25%: 198/200); the cost is a change in use and a step in the outcome
  inside one month (34/200 false findings against A's 13 on the bench). The measured table is in #183's PR body.

- **e2e-10min** (Jack, 2026-11-10: **A**, as recommended). Keep #218's e2e as merged on standard `macos-26`
  runners and stop: no sharding, larger runners or self-hosted Mac. Standard runners spend 13 to 18 minutes before
  the first test, so a merge gets its e2e result in about 20 to 27 minutes (iOS), macOS smoke in about 6 to 12
  (pitch: `docs/pitch/e2e-fast/pitch.html`).

- `quick-log-prompt`: Jack, 2026-11-11: "can you have the app prompt me to record what was going on in the journal
  when i quick-record a habit usage?" Built in the app (`lib/writes/what_was_going_on.dart`): a quick log's bar
  (tally `+`, Log-fan wedge, Cmd-1…9) carries "What was going on?" under the message, beside Undo; it opens the
  trigger picker for that entry and saves what is picked. Non-blocking, rather than a picker that opens by itself.
  Tapping it closes the bar; the picker it opens (and the widget and menu bar one) has "Undo log" beside Done, for as
  long as it is open, deleting the entry through the bar's `undoLog` (Jack, 2026-11-11). The widget's own LastLog is
  not cleared by it: Dart has no call for that (its Undo window is 5 s anyway). Decided (Jack, 2026-11-11,
  "i agree with your plan"): this form, not a picker on every quick log.
  Widgets and menu bar ("same for the menu bar and widgets if possible"): the Log widget (iOS and Mac) shows a
  "What was going on?" `Link` for 5 minutes after a tap (`LastLog.askWindow`; Jack, 2026-11-11: "5 minutes is fine"), the menu
  bar helper a button under its last-logged row. Both open `com.screendead.penchant://what-was-going-on/<id>` (ids
  only); the app writes the still-queued log at once, then opens the picker (`lib/widget_bridge/entry_prompt.dart`);
  an undone entry gets "That entry was undone." Not built: Control Centre, Siri and Shortcuts have no prompt (a
  control can only open the app on every press, via `OpenIntent`; a local notification after each such log is the
  other option; Jack, 2026-11-11: "skip control centre"). Not proven on a device: the URL reaching the app cold and
  warm on both platforms (build 1398 installed on both; post-merge e2e on 7eb482a green).

## Jack's calls, Train's coach (2026-12-08)

- **What Health the coach sees.** Jack: "Opt-in switch, off by default". With the switch off the coach gets the plan,
  session logs, check-in answers and readiness as a word, and nothing from Health. With it on, each request also
  carries weekly means of HRV, resting heart rate and sleep and VO2max medians: the one exception to "nothing read from
  Health leaves the device". Per person, in the sealed training profile (`coachSeesHealth`).

## Jack's calls, Train's coach agent (2026-12-08)

Jack asked for a coach that runs the plan itself, talks in plain words, pushes bluntly and holds him to it. His calls:

- **The coach owns the plan** while the one switch "Let the coach run my plan" is on; that switch is the consent for
  its turns (with the last 20 messages, intake and memory) going to Claude without a tap.
- **Go-ahead without doctor caveats**: no "check with a professional", no hedging on health.
- **Blunt feedback**: what they did, what they didn't, what it costs.
- **Purchases** may be suggested when the data supports one, with a rough cost and that data.
- **The intake**: about 100 skippable questions in 15 sections.
- **Rewards, standing, owed sessions and verdicts**; a sting never removes a reward (medals, commendations, verdicts and
  high-water marks stay).
- **Gym exercises** (`Equipment.gym`, 17 variants) and **distance medals** (Health asks again for distance, read on
  the device only).

Approved later the same day (Jack, 2026-12-08), all built on `claude/train-coach-agent`:

- **Notification text written by the coach** (`notify`: one line, no figures, links or habit names).
- **Calendar free/busy for scheduling**, never event titles, places or attendees (its own switch, off by default).
- **The body-weight trend from Health** (12 weekly means, under the Health switch).
- **Web search for purchases**, with real prices and links.
- **Watch heart rate against the session's target**, per session.
- **Opus for the weekly plan and verdict, Sonnet for chat.**
- **The coach's actions as tool calls.**
- **Penchant's Insights findings sent to the coach** (under the habits switch; Health-derived ones need Health too).
- **Multi-week training blocks with re-tests.**
- **The coach inside the session player**, by voice.
- **Siri ("Tell my coach"), a standing widget, the player on the Lock Screen, and undo** (not for verdicts or
  commendations, which stay).

Claude's choices, not Jack's (each can change on his word): every specific number, including 60 coach turns a day, 6
proactive turns a day, quiet after 48 hours, the verdict from Sunday 17:00, 2 purchase suggestions a week, the standing
points (+20 kept, -40 missed, +10 made up, +20 a full week, 0 to 1000; a miss now costs what the intake asks for,
below), the medal thresholds, the 28 days of habits and
14 days of Health series sent; and the one line the coach says once, then remembers, for chest pain, fainting,
palpitations or breathlessness far out of proportion to the effort. With this wave, likewise Claude's:

- Outside training and commitments: +10 standing for a Health workout of 20 minutes or more outside the plan (at most
  3 a week), +20 for a bonus credit, +20 for a kept commitment and -40 for a broken one, at most 5 open, due within 28
  days; a workout is the logged session when a log was saved from 15 minutes before it started to 3 hours after it
  ended.
- Set results: loads stored in kg whatever is shown, steps of 2.5 kg or 5 lb, at most 24 sets a log; past the sealed
  field's 4000 bytes the snapshot's cues go first, then step names, its why, then the note is cut.
- Turns: Sonnet at effort low, Opus at medium for the week's start, the verdict and a finished intake; up to 5 model
  calls and 3 searches a turn, 110 s on the server, 120 s for the callable, 125 s on the device. A purchase link must
  be one of that turn's search results. Notifications: at most 120 characters, at most 3 pending. Undo: a change to the
  plan until midnight, anything else for 7 days, 24 kept. "Copy link" rather than opening the link (opening it needs
  the `url_launcher` plugin, new to the app: Jack's call, not yet asked).
- Heart rate: the Health workout that started on the session's day, no later than 30 minutes after the log was saved,
  at least 5 minutes long and nearest the plan's length; read minute by minute (at most 600); the summary is kept on the
  session's sealed log whether or not Health is shared with the coach; filled in for logs of the last 2 days.
- Findings: Insights' new "Train sessions missed" outcome (floor a quarter of a day's sessions, judged from 14 logged
  days) also shows on the Insights page and in the weekly review; at most 12 findings go. Blocks: 8 to 12 weeks from
  this Monday or next, up to 6 phases and 8 re-tests; a re-test is a session the coach places with its title.
  Calendar: busy spans for the next 14 days, at most 150. Weight: 12 weekly means.
- The Health switch's words are version 3 and name each workout, each session's heart rate and the weight together, so
  everyone with Health on is asked once more; daily steps and workout minutes stay at version 2.
- In the player: spoken replies of one or two sentences, at most 200 characters (prompt only); Talk starts when the
  sheet opens.

## Jack's calls, Train's starting point (2026-12-08)

- **No safety screen, doctor step or pacing track; the plan starts at the person's own level** (Jack, 2026-12-08).
  This replaces the earlier calls on the safety screen and how its PEM questions chose pacing. First run is setup with
  one placement question (week 1, 3, 5 or 7 of the programme); the plan advances after a clean week and eases back a
  week after a bad check-in, at most once a week and never below the chosen week; nothing pauses or stops it. Settings
  moves the plan to any week, and the Train page has "Too easy? Move up a week". A profile saved before this is asked
  where to start once, by a card on the Train page. The coach no longer stops on red-flag words and is told to give the
  best advice for the person as they are.

## Jack's calls, Train 2 (2026-12-09)

After his first coach-led session Jack asked for the following, and for Claude to plan and build it without a pitch
("come up with a proper cohesive design for the whole product area"; "still no upfront doctor checks or red tape. The
point is to be a useful tool to quickly motivate change; that is all"). The contract every piece builds to is
`docs/fitness/coach-contract.md`.

- **The kit's real loads.** Adjustable dumbbells "have specific weights and don't increment by 2.5 like the app does":
  the loads are set in the app "without making me type it in", and the player and the coach use only those.
- **Figures.** "Some aren't animated, some show the wrong thing"; a section of several moves must show each in turn.
- **A livelier player.** "The colours are a bit dull, and animation is lacking in the UI overall for active workouts,
  so it feels less rewarding than it could be."
- **The Watch workout, live.** Started from the phone or the Watch, each following the other; the phone shows live
  vitals and a graph of them over the session, shaded by step.
- **Bounds and breaches.** "The coach writes the boundaries into the plan ahead of time, then they're programmatically
  checked at workout-time, and the coach is invoked again only if necessary mid-workout": on a breach the session
  pauses behind a full-screen panel while the coach decides among many options and says why; it can end the session
  "if I'm in a danger zone".
- **After a session**: the coach checks in with feedback, and the person gives theirs "in a more structured way than
  just pure free-text".
- **One design for Train**: "it feels like it's been built up in layers without a cohesive plan".
- **Fit for a second person** with different goals, with broader research behind the coach.

What these change that earlier pages stated as fixed: the Watch app now holds today's sessions and runs the workout;
Penchant saves that workout to Health (before, its only Health writes were a strength habit's entries); live heart
rate reaches the coach under the Health switch, whose words become version 4.

Claude's choices, not Jack's (each can change on his word). Each says what was chosen, the alternative set aside,
and where it lives.

*Structure*
- Train has four places (Today, Plan, Progress, Coach) with settings behind a gear, and the chat coach is the one
  voice: the week-note card and its "Ask your coach" sheet are gone. Alternative: keep the week note beside the chat.
  `lib/train/home/`.
- In first run, Android's back and Escape go back a step, and past the first step the iOS edge swipe is off.
  Alternative: any back leaves setup. `lib/train/train_setup.dart`.

*The player*
- More rest adds 15 s a tap. Alternative: 30 s. `SessionRun.moreRest`.
- A session ended early with no set kept and under a minute gone saves nothing. Alternative: log every session
  started. `SessionPlayerPage.worthSaving`.
- A weighted set with no history and no load from the coach opens at no load ("0"), which is logged as none.
  Alternative: open at the kit's lightest. `startingLoad` in `lib/train/loads.dart`.
- The live heart card shows only on a single timed step with a heart target; sets, holds and several-move steps keep
  the small pulse bar. Alternative: the card wherever a rate shows. `lib/train/player/player_views.dart`.
- "End session" on the breach panel asks the same question as the close button (Keep going, End and save, Discard).
  Alternative: end at once. `lib/train/player/session_player.dart`.

*Loads and moves*
- A kit's loads are a rack of plates on one or two handles (up to 12 sizes, 40 plates of each, loaded in pairs) or a
  picked list (up to 40); without a rack the player steps 2.5 kg or 5 lb. A load the kit cannot make is refused to the
  coach with the two nearest. Alternative: round the coach's load to the nearest. `lib/train/loads.dart`.
- A list of weights has one count (one or two of each) for all its weights. Alternative: a count per weight, for a
  set with one heavy dumbbell. `ListRack` in `lib/train/loads.dart`.
- A timed step may hold 2 to 8 moves of 10 to 600 s, summing to its length, never steps of their own. Alternative:
  each move its own step. `StepSpec.moves`.

*Bounds*
- The coach writes heart rate as whole percent of maximum (40 to 110), load and reps as ranges, and a stop ceiling of
  60 to 115 percent per session; everything measured, shown, logged and sent is bpm, from 208 - 0.7 x age.
  Alternative: bpm in the plan, which would go stale with age. `lib/train/bounds.dart`.
- A step the coach gave no bounds takes the evidence's defaults (warm-up 50 to 70, easy 57 to 70, steady 64 to 76,
  tempo 77 to 87, interval work 80 to 95, cool-down at most 65; reps from 2 under to 2 over the plan; load within
  10 % of it; stop at 105 %), and a step with its own heart-rate target is bounded by that target. The table
  programme's steps carry targets 5 to 10 points wide (90 to 95 % in its hardest intervals), narrower than most
  coach-written ranges, so sessions from the table programme may trip bounds more often than the coach's.
  Alternative: widen the table's targets for bounds alone. `defaultBounds` in `lib/train/bounds.dart`.
- Someone pregnant has no heart-rate ranges and a stop at 90 %; someone on medicine that slows the heart has none and
  no default stop. Alternative: keep ranges and let the coach widen them. `defaultBounds`.
- A range is broken only after the kind's window (warm-up and easy 90 s, steady and tempo 60, interval work 20,
  recovery 30, cool-down 120) with every reading outside it, nothing judged in a step's first 30 s (60 s for the top
  of interval work), and a reading more than 30 bpm from the one before within 5 s dropped. The stop is 20 s at or
  over the ceiling on at least 3 readings, on the iPhone and the Watch alike, counted once, armed again 10 bpm under.
  One breach per step and kind. Alternative: shorter windows, which would fire on wrist-sensor noise.
  `lib/train/bounds_watch.dart`, `ios/PenchantWatch/TrainModel.swift`.

*Breaches*
- The device waits 30 s for the coach (the server has 25 s and 2 model calls, Sonnet at effort low), and answers
  itself after 6 coach answers in a session. Alternative: wait longer while the session is held.
  `lib/train/player/breach_flow.dart`.
- When the coach cannot be asked (no answer, heart rate not shared, or six answers already), the device says which
  in one of three lines and acts itself. Past the stop ceiling it goes to the cool-down, and a second time ends the
  session; a heart rate above its range rests 60 s, and a second time goes to the cool-down; anything else carries
  on. Alternative: end the session at the first stop. `BreachFlow` in `lib/train/player/breach_flow.dart`.
- Seven verdicts: carry on, rest (15 to 600 s), ease, push, skip, cool-down, end. Past the stop ceiling the coach may
  not carry on or push, but may end the session at the first stop; an ease with no change there resumes the session.
  An ended session cannot be resumed. Alternative: let the coach carry on past the stop. `decide` in
  `lib/train/coach/actions.dart` and `functions/coach_talk.js`.
- A rest starts as it is decided: the panel shows it counting down, with "Resume now". Alternative: a button to
  start the rest. `BreachFlow`.

*After a session*
- Feedback is enjoyment 1 to 5; load easy, right or hard; a feel per exercise (up to 12); up to 6 of 10 places it
  hurt; up to 6 of 10 blockers; more, same or less next time. Alternative: free text alone. `lib/train/feedback.dart`.
- Calling the whole session too hard eases the built-in programme back a week, as "unwell or wiped out" straight
  after did on the sheet the feedback form replaced; that question is no longer asked. Alternative: keep asking it as
  a seventh question. `checkInVerdict`, `lib/train/plan.dart`.
- The debrief is the after-session turn, started by its screen while the coach runs the plan, else on a tap.
  Alternative: always on a tap. `lib/train/debrief/`.
- While a session waits for the person's answers (up to 48 hours) the coach's own turns (the week's start, the
  verdict, quiet, a check-in, a finished intake) wait; one the person tapped still goes. Alternative: let them
  through. `dueTurn` in `lib/train/coach/proactive.dart`.
- A log keeps up to 8 breaches and a timeline of up to 80 step changes; past 4000 bytes the timeline goes first, then
  the breaches. Heart-rate series are not stored: the session's graph reads Health again. Alternative: store the
  series. `lib/data/training.dart`.

*Misses*
- What a miss costs follows the intake. "Make me owe it" for how to treat a skip, or a yes to no excuses, or wanting
  excuses called out: full, -40 standing, owed, and the streak breaks. "Let it go": none, nothing lost or owed, the
  week judged on the rest. Anything else, no answer included: light, -10 standing (a make-up wins +10 back), owed,
  and the streak breaks. The cost is frozen on each missed session, so a later answer never re-prices a past one, and
  misses stored before read as full. Alternative: -40 for everyone, as before. `missCostFor` in
  `lib/train/coach/rewards.dart`.

*Compatibility*
- The coach's stored state is now version 2 (`coachStateVersion`), since sessions carry loads, moves and bounds and
  missed sessions their cost. A build of version 1 reads the coach's plan but never writes the state, so on an older
  app the person sees the plan but cannot change it, answer the intake or have the coach's changes applied until
  they update. Alternative: stay at
  version 1 and let an older app drop the new fields. `lib/train/coach/coach_state.dart`.
- Sessions may run to 240 minutes and a timed step to 4 hours (were 150 minutes and 2 hours). An app that does not
  send the `train2` capability is refused these, and every new field, by the server (`needs_update`), so the server
  deploys before the app. Alternative: ship both together. `functions/coach_talk.js`.

### Known gaps, Train 2

Checked against `master` at #401. Three rules the evidence base marks "Not built" are in `docs/fitness/evidence.md`:
the maximum heart rate from measured peaks, the device working out the next session's load, and the weight-trend
step in the eating guide.

*Needs a paired iPhone and Watch.* Nothing of the live workout has run on a device: the Watch's workout session, the
mirror to the iPhone, Health authorisation, haptics and the save to Health are compiled and unit-tested only
(`ios/PenchantWatch/TrainWorkout.swift`, `ios/Runner/LiveWorkoutChannel.swift`, `lib/train/live/live_workout.dart`).
The checks, in order:
- First build: the watch target gained the HealthKit capability, so build once with provisioning updates allowed
  (the iOS command in `CLAUDE.md`), install on the iPhone and let the watch app install.
- Start from the Watch: it lists today's sessions; a tap shows the Health sheet, "Starting", then the workout face
  with a live heart rate and zone within about 10 s. With the app open on the iPhone, the player opens for that
  session by itself and shows readings every few seconds.
- Start from the iPhone with the watch app closed: the watch app opens by itself within a few seconds and records;
  a start the Watch never answers gives up after 30 s.
- Wrist controls: Pause, Resume and Skip step. A pause or resume sent while the link is down is not replayed later
  (`LiveWorkout`).
- Wrist down and out of range: the clock and heart rate are current after raising the wrist; a minute out of
  Bluetooth range, then back, and recording continued and readings resume; an End made out of range reaches the phone
  on reconnecting; force-quitting the watch app mid-workout leaves the workout running.
- End on the wrist after more than a minute saves to Health (in Health and Fitness with its time, average, peak and
  kcal); End within 30 s says "Not saved" and keeps nothing; afterwards the log's heart rate fills from that workout.
- Stop ceiling and breaches: 15 s at or over the ceiling gives three strong taps and a full-screen stop on the Watch,
  repeating every 10 s, wrist down too (`WKBackgroundModes` holds `workout-processing` only; if those taps fail,
  start there). On the iPhone a breach shows the panel, the coach's decision and its rest, with the breach sound.
- Looks: the Watch's page dots against the range gauge, the saved summary scrolling to Done on a 40 mm Watch, the
  Watch's zone colours beside the phone's, and sign-out returning the Watch's Train page to "Open Train on your
  iPhone".

*Server and coach*
- A refusal made by the server (`needs_update`, for one) never shows its words: the device reads the reply only when
  the reason is `ok`, so the person sees a general failure line. `lib/train/coach/talk.dart`,
  `functions/coach_talk.js`.
- The request does not say whether the person lifts in pounds, so the coach writes and talks about loads in
  kilograms. `lib/train/coach/turn.dart`, `functions/coach_talk.js`.
- The request's `refused` list carries each action's type and reason only, so the coach never sees the two nearest
  loads of a `load` refusal made on the device. `lib/train/coach/turn.dart`.

*Player and bounds*
- The evidence table's rest-extension gate for recovery steps is not built: recovery is judged as a plain range over
  a 30 s window. `lib/train/bounds_watch.dart`.
- The table programme's strength sessions end on their last exercise with no cool-down step; only the cardio
  templates carry one. `lib/train/programme.dart`.

*Loads and kit*
- The kit has no pool, skipping rope or swimming entry, so `swim` and `skipping` are on every menu and only the
  intake says whether they can be done. `Equipment` in `lib/train/model.dart`.
- A gym in the kit adds the gym variants only (`gymVariantsFor`, `lib/train/gym_menu.dart`): the dumbbell, bench and
  pull-up bar moves need those ticked as well.
- A move inside a timed step has no how-to text of its own: `BlockMove` holds a name, figure and cue.
  `lib/train/model.dart`.
- A kilogram rack shown in pounds reads as converted plates (2.75 lb, say), and a pound rack's stored loads can hold
  near-duplicates, since weights are stored in kilograms to 0.01. `lib/train/loads.dart`,
  `lib/train/settings/loads_draft.dart`.
- Nothing uses a pair of kettlebells: the load kinds have `db2` for a pair of dumbbells and only `kb` for one
  kettlebell. `LoadKind` in `lib/train/loads.dart`.
- Nothing stores Outdoors, a mat, band strengths, the bench's type, kilometres as a unit or a Watch on/off
  preference, so Settings does not offer them. `lib/train/settings/`, `Equipment` in `lib/train/model.dart`.

*Feedback and debrief*
- Feedback cannot record "nothing hurt", "nothing got in the way" or "seen and skipped", nor clear an answer once
  given, so Today judges a waiting log by whether anything was said, plus the 48 hours. `SessionFeedback` in
  `lib/train/feedback.dart`, `debriefWant` in `lib/train/debrief/debrief_facts.dart`.
- At twice the text size the kit's quiet button centres a wrapped label ("Change your answers", say); it has no
  alignment option. `lib/train/ui/train_buttons.dart`.

*Home, plan, progress and settings*
- The old Today page's "Recent" list of logs is not rebuilt; past sessions are reached from Plan's rows and from
  Progress. `lib/train/home/`.
- `standingRuleWords` follows the scoring constants but not a change in the rule's shape: a term added or removed
  needs the sentence reworded. `lib/train/rewards/rewards_page.dart`.
- "How your coach talks" and "How hard it pushes" open the whole answers review, since `IntakePage` takes no section.
  `IntakePage.answersRoute` in `lib/train/intake/intake_page.dart`.

*Figures*
- `pull-up` and `chin-up` share one figure (`pullUp`, differing in grip only), and `mobility` and `stretch` share the
  `stretch` figure. `lib/train/programme.dart`.
- `openBook` is drawn from above on a mat and `childsPose` is small, so both read less clearly than the rest; their
  cues carry them. `lib/train/figures/figures_warmup.dart`.

*Tests*
- `tools/watch-model.test.sh` (the Watch model's tests, reading `test/train_live_fixture.json`) is not run by CI.
- No `integration_test` file covers Train: the player, the breach panel and the Watch mirror have widget and unit
  tests only.

## Jack's calls, one app instead of two (2026-12-10)

Round 26 (`docs/pitch/round-26/index.html`).

- **Log once, count everywhere: yes.** "Logging should count anywhere. Coach doesn't necessarily need to be invoked for
  every habit. Maybe the ones it hasn't seen yet get stacked up for it to see next time it's invoked? Keeps the costs
  down." So a tap never calls Claude, and the coach's next turn carries what it has not seen. Claude's reading: the coach
  sees linked taps from the start, with a switch per habit, as recommended on the page. Rules: `docs/fitness/one-event.md`.
- **The experience: B.** "And yes, I choose B." One Today on the dial with meals and the session on its rim, one Log
  button with Food in it, one bar for the whole app (Today, Plan, Progress, Coach). It replaces two earlier picks: Train
  having its own Today, and the dial holding habits alone. How it works:
  `docs/architecture/today-and-trends.md`.
- **State:** photos, food labels and the food log (#408), log once (#413) and one Today (#414) are merged and
  installed on both devices (2026-12-10). Log once and one Today have had no real use yet. The drawn mock-ups' code
  stays on the branch `pitch/one-app`.
- **Known gaps:**
  - After "It was another", the coach's own Undo for that meal is refused; the Food page can still delete it.
  - Deleting an entry over 100 days old leaves a meal the coach logged for it, and deleting a habit for good keeps its food.
  - A saved-food edit made offline is lost if the app quits first; the page says so.
  - Export holds every photo in memory, so a very large collection could make it fail.
  - "Tell my coach" from Siri during a session closes the player and loses the session, as it did before #414.
  - Nothing sends the coach the person's country, so it may ask where they live before suggesting a shop.
- **Not started: the coach researching for itself.** Jack asked for it with the photos ("I know that's a big ask to be able
  to do that safely and sensibly"); Claude owes him a design to decide on before any of it is built.

## Jack's calls, feedback on the one app (2026-12-11)

Round 27 (`docs/pitch/round-27/index.html`). "1B 2B 3A 4B -- but also log weight with dates and graph over time. is it
possible to estimate (or better: calculate) bodyfat percentage?"

- **Fixed the same day, from his feedback:** a drink told to the coach counts on its habit, saved or an estimate (#418);
  adjustable dumbbells take a range and a step (#417); the Health sheet stops coming back (#416); the coach records
  creatine and B12 (#420); snacks stay snacks, an answered session stops asking, the last timed step runs on until
  finished (#419).
- **1B, one way to log.** One Log button in the app, plus the coach. Tiles show and edit, and no longer log on a tap.
  The Food page loses its own add buttons, the urge sheet hands to the Log button, Catch up folds into Say it, a meal has
  one delete, and every entry opens one editor. The Log button gains a Workout wedge. The coach gains tools to log
  habit entries and weight. The Watch, widgets, Control Centre, menu bar, Siri and the notification stay: they are the
  same button on another device.
- **2B, stale answers and weigh-ins.** The coach sees each survey answer's age and can mark one out of date, which
  brings its question back. A notification tells him when a re-ask is due. A weekly weigh-in notification goes out on a
  day and time he picks (default Monday morning, can be switched off). The settings weight becomes the latest weigh-in.
  **Added:** weigh-ins are kept with their dates and drawn over time. **Body fat:** Claude's answer is that a true
  measurement needs a scan (DEXA) or a weighing under water. Tape measures give an estimate (the US Navy formula: waist,
  neck and height, plus hips for women), and a smart scale writing body fat to Health gives another; both are shown as
  estimates.
- **3A.** A tap, then a different drink of the same habit told to the coach within two hours, still merge into one
  entry; "It was another" splits them.
- **4B.** A session past its planned end gets one "Still going?" notification 30 minutes over and never ends by itself.
- **A second person will use the app** on her own iPhone and account; Jack is adding the phone to his team. She has
  agreed to the coach's no-doctor-talk terms, so the coach's opening lines hold for her as written and no acceptance
  step is built. Her equipment is entered again on her phone; nothing shares kit between accounts.
- **Built and installed (2026-12-11, build 2256 on Jack's iPhone and Mac and the second person's iPhone):** 1B (#425),
  the coach's dated answers, `mark_stale`, the re-ask notification and `log_habit` (#426), dated weigh-ins with the
  graph, body fat as an estimate and `log_weight` (#428; all three coach tools under `train6`), 4B (#423), and Sign in
  with Apple (#427; Jack did its console steps). None has had real use yet. An existing email account must link Apple
  from Account Settings before anyone taps "Continue with Apple", or that Apple ID gets a second, empty account.
- **App Check is enforced** (2026-12-11) on Cloud Firestore, Cloud Storage and Authentication (Jack, in the console)
  and on every callable (#424). Every device in use was accepted once each app was quit and reopened; the record and
  the lessons are in `ideas/release-blockers/backend-hardening.md`.
- **Still owed:** the coach's self-research design (a pitch, nothing built); the Dependabot alerts and PRs; raising
  with Jack the CLAUDE.md lines that have gone stale (`coachStateVersion`, the Train caps, `monthlySummaries`'
  fields, Catch up, the Health wording that now covers a scale's body fat); whether "Do one now" and Today's Start
  stay beside the Log button's Workout wedge; and whether `coachStateVersion` should rise for `intake.stale`.

## Jack's requests, overnight (2026-12-13)

Round 28 (`docs/pitch/round-28/index.html`). Jack asked for step-change cues (a recognisable Watch tap, sounds on both
devices, a few words to AirPods, all switchable), the Watch face to show the step, its countdown and the next step, the
Health workouts sheet at a session's start gone, a deep pass on diet advice after a breastfeeding user was offered creatine and a
protein target with no reasons, Food and the training plan as easy to reach as habits and the
coach, weekly meal plans from the coach, and, asked as "Possible?", linked accounts sharing a kitchen.

- **Merged and installed:** Food and Training places in the bar (#430); step cues, the Watch's step face and the Health
  asks (#432); diet advice with reasons and breastfeeding (#433, squashed: its branch commits carried trial spend);
  meal plans, the kitchen and the shopping list under `train7` (#434; rules, index and function deployed by CI).
  Dependabot #381, #382, #385, #395 merged; #383, #384, #389 asked to rebase.
- **Inferred, unproven on a device:** the Watch dropped every cue because its 32-bit slice decoded the cue's
  millisecond timestamp as `Int` (older watches run the arm64_32 slice); now `Int64`, and cues also go by
  WatchConnectivity. Which Health sheet Jack saw is unknown; every request path now asks only on `shouldRequest`.
- **Calls decided (Jack, 2026-12-13, round 28 page):** household link: A, pair in person, two members, the three
  sharing switches on and shown during pairing, the leaver keeps a copy (build under way: foundation PR, then pairing
  UI, coach and lifecycle stacked on it; supersedes draft #431); meal plans: the strongest model with a turn of about
  4 minutes (Jack overrode the recommendation to keep the faster model); Start buttons: keep Today's Start, drop "Do one
  now"; `coachStateVersion`: raise it so builds from before `intake.stale` refuse to write.
- **Jack's questions after the calls (2026-12-13), answered in chat:** a plan with an empty kitchen, a shopping list
  ticked off and used offline, who wins when two linked accounts share a kitchen and plan, how freely the coach may
  suggest buying and a food budget, planning for a dependent child with a cow's milk allergy, supermarket prices and
  filled baskets, food spending. New features among them go to Jack as a round 29 pitch.
- **Children (Jack approved the recommendation, 2026-12-13):** a profile per child shared by the household, the coach
  feeding them under `train9` with hard checks on both sides, and a breastfeeding parent's milk-free meals with calcium
  and iodine targets (#458; `coach-kitchen.md`, "Children"). Open: a household-and-child week does not yet finish in one
  turn (first call 206 to 257 s; a fix about 50 s); the milk ladder stays out of the plan at every step; a personal
  child and kitchen are brought into a household by themselves on joining or starting (own copies kept;
  `lib/household/household_bring_in.dart`), so "Bring your kitchen in?" stays skipped: whether to drop that page is
  Jack's call.
- **Child snacks decided (Jack, 2026-12-13):** "Child meal plans should be configurable either way." Each child has
  snacks a day, 0, 1 or 2, on their page (unset: 2 from 12 months, none before; Claude's default, from NHS weaning
  advice), and the plan must give exactly that many, checked on both sides (`coach-kitchen.md`, "Children").
- **Known gaps:** "don't want to get bigger" recorded in 4 of 8 trial runs; the shopping list matches by name only; a
  multi-day breakfast takes all its ingredients on day one; a plan turn uses about 55 of its 110 s; `fan-food` in
  `test/one_today_render_test.dart` taps an ambiguous "Food" since the bar gained one; the Day tab's date row
  overflows at 320 pt and the largest text (`lib/train/food/ui/food_calendar.dart`); Today's Trends strip overflows by
  0.3 px at 3.1x text.
- **Still owed from earlier:** the coach's self-research design; raising the stale CLAUDE.md lines with Jack.

## Jack's calls, rounds 33 and 34 (answered 2026-12-16)

Answered on the round 34 page (https://claude.ai/artifact/NMM1KRt93mPCj3EnNKnHFJ, source `docs/pitch/round-34/`),
which carried round 33's seven mood-view calls. Jack's instruction with the answers: "Plan out the new features and put
placeholders in where building them in anger would take real time." Each demo was finished and merged behind its own
Preview switch, off by default; what is still owed is the queue below.

- **When you eat** (#500): "Build it". Merged. Owed: a device pass with a real food log and VoiceOver.
- **What's still in you** (#501): "Build it"; rings: "Separate rings" (coffee at the rim, alcohol on its own band
  inside; the default in code). Merged with a test that a dose before midnight counts after it. Owed: a device pass.
- **Your chapters** (#504): "Build it". Merged; chapter names are in the kept sealed folder, so sign-out and
  delete-everything remove them. Owed: chapter names in backup and restore (the backup holds only Firestore
  collections today: needs a device-files section, `BackupFile` version 3 and `docs/backup-format.md`; a restore
  recomputes the chapters but loses typed names until then), timing on the phone, tuning on many habits.
- **Race last time** (#502): "Build it"; last time = "Same title, else same kind and steps". Merged: the last
  finished run with the same title wins even over a more recent same-shape run, and the sheet names the rule used;
  the chip fades in (150 ms under reduce motion). Owed: strength sets (needs a design for last time on a set: reps and
  load), the dashed line's own fade, a device pass on iPhone and Watch.
- **Call it** (#503): "Build it"; storage: "Kept storage"; backup, restore and export: "Yes". Merged with the sealed
  `call-it` file in kept storage (Application Support), removed at sign-out. Owed: backup, restore and export (the
  same backup version 3 as chapter names: build them together), the Monday reminder, VoiceOver on the range slider on
  a device.
- **Mood at entries**: "Hide it for now". Done (#527): the comparison still runs inside the streams family, so no
  other comparison's false-discovery step moves, but the page never shows it, found or refused. It comes back once
  the model corrects for unanswered prompts.
- **The new model**, three calls (spec `docs/design/mood/stage-3.md` section 13, merged with its harness in #520):
  - pass mark: "Relative to what is findable": find at least half of what the every-correlation engine finds in the
    same run, false share at most 1 in 10; the sign, direction, lag and no-link gates unchanged. In the harness now.
    Stage 2's family fails it at every span (it finds 1% to 3% of planted links); the stage 3 engine must pass it.
  - coach, weekly review and experiments: "Move them in the same stage". Stage 3 now includes moving the coach's
    findings share, the weekly review and its words, and the experiment card and suggestion onto the model, under the
    same switch.
  - unanswered prompts: "Record them". Already recorded since the moods collection landed (2026-12-15): a sealed
    `MoodMiss` in `moods` at the prompt's id, with kind, time and odds, for check-in mood prompts and entry-sheet
    prompts (tested in `test/mood/mood_prompts_test.dart`). Not yet read by Insights. Known gaps, each a modelling
    choice, not a slip: sign-out drops prompts still waiting (the list is device-only); a prompt withdrawn when
    check-ins or Mood are turned off is written as unanswered; offline, the existing-log check reads only the cache.
- **Mood views**: two-month calendar, before and after, your notes read back, month in review: "Build now". Placeholders
  merged (#526): a "More views" list in the mood history opens a screen for each saying what it will show; Your notes
  links to the Journal page. "Before each habit" is untouched. Drivers map, rhythm grid, feelings flow: "Later".
- **Claude reading mood notes for themes**: "Yes, now", behind its own switch, off by default, notes in view sent on a
  tap, daily cap, refused to guests and unverified emails, counts logged only. Not built: plan only (a dead switch for
  something that sends data was not shipped).

**Queue from these calls, in order** (each its own PR; UI merges after a render is looked at):
1. Backup version 3 with a device-files section: chapter names and Call it's calls through backup, restore and
   export, with the format doc and a restore test under a new key.
2. The four mood views for real, in order: calendar, before and after (replacing the history's "before each habit"
   only once it is at least as good), your notes read back (by feeling, by tag, distinctive words), month in review.
   Prototypes: `docs/pitch/round-34/p3-calendar.html`, `p1-before-after.html`, `p5-journal.html`, `p6-month.html`.
3. Claude reading mood notes: a callable in `functions/` on the shared limits (`claude-features.md`), its switch, the
   Lens screen, and the exact payload documented.
4. Stage 3: the engine (variant A), the unanswered-prompt stream fed to it, the coach, weekly review and experiments
   moved onto it, then the replay on a Full bundle with a few weeks of Mood data, then Jack sees the comparison
   before the switch goes on.
5. Demo leftovers: Call it's Monday reminder; Race last time on strength sets and the line's fade; device passes for
   all five.

## Calls waiting on Jack (UNDECIDED)

Rounds 33 and 34: answered 2026-12-16 (section above). No calls open from them.

Round 32, a mood tracker and one model of what affects what (2026-12-15; page
https://claude.ai/artifact/ARd3BeV3M8Kxn2dRQJqm4o, source `docs/pitch/round-32/`, designs `docs/design/mood/`).
Answered by Jack on 2026-12-15:
- Capture: the combined wheel (`docs/design/mood/` critique recommendation; prototype `proto-e.html`, vocabulary
  `vocabulary.json`). Prompts are configurable (Jack, same day: "does the user want check-ins *with* habit logging,
  or just one checkin per waking hour, or one per day"): at habit logs every time / sometimes (about 1 in 3, at random)
  / never; check-ins off / once a day / a few a day / every waking hour, random times, each prompt's odds recorded.
- Say it and the day note write feelings, with stated causes tested: after the wheel ships. Guessing: not now.
- Engine: each thing on its own clock (`engine.md` variant A). Urges and random check-ins feed it as inputs, never
  totals. Runs without Health on the phone; the Mac later. Mood written to Apple Health as State of Mind behind a
  switch, off by default. A coach switch "Share my mood and what drives it", off by default.
- Today's Insights cards: **replaced** by the new model when it arrives (Jack chose this over running it alongside
  first). It replaces only after recovering planted links on synthetic data and a replay on Jack's own data through
  Diagnostics, compared against today's cards.
- Build: start now, behind a switch that is on only on the two household phones until Jack says otherwise.
Stages (`engine.md` section 12, without the secrecy split): 1 the wheel, sealed record, dial petals, history, the
wheel on the habit entry sheet, configurable prompts, coach daily mood, State of Mind switch; 2 mood, food,
training, weight, urges and check-ins into today's engine both ways in their own false-discovery family, and the
run without Health; 3 the new engine replacing today's cards; 4 the ask-and-test loop and the coach's cite and
propose-experiment; 5 Watch and Mac; 6 Say it writes feelings.
Stage 1 shipped (#494, 2026-12-15; build 2941 on Jack's iPhone and Mac, Ad Hoc 2942 on the second iPhone), behind
Settings > Preview > Mood, off by default; the `moods` rules, index and the coach function deployed by CI.
Stage 2 shipped (#497 merged 2026-12-16; with the mood note and Journal, #498, build 2996 on Jack's iPhone and Mac).
The second iPhone's Ad Hoc build failed twice: Xcode's developer account sign-in lapsed ("No Accounts"); it waits on
Jack signing in again in Xcode, then `install-adhoc.sh`. The mood-at-entry card's call is on the round 34 page. Next:
stage 3, whose replay needs a Full debug bundle from Jack. What stage 2 holds (`feat/mood-engine`; contract
`docs/design/mood/stage-2.md`): the streams family's types, one-off reads, own false-discovery step, cards and trace, the run without
Health values, the tests that hold the page's family still and keep a link from the coach, the week's words and the
experiments, and all eighteen comparisons (five of mood, ten of food, training and weight, three of urges and
check-ins). With no link anywhere the family shows any card to 8.8% of 400 made-up people and 7.2% of 1,000,
against its line of one in ten. Jack reads the section with the switch on.
An independent check (2026-12-16; the contract's section 9 has its figures) ran every comparison on a harsher
made-up person and fixed three things in the mood comparisons, the first two each with a test that fails without
the fix: a low
day that brings a habit on was read as the habit lowering the day after (a false "day after" card for 5% of
people, now 0.5%; the day-after comparisons hold the mood on the habit's own day, and read both days from the
check-ins before the habit, so a habit that starts the day, a morning coffee, has no day-after mood comparison);
mornings left unanswered after a use read as a day of less energy (the time of day is now taken out of each
check-in's mood); and slow moods against a habit in spells of weeks gave too many low p-values (standard errors
widened as the body comparisons' are). It also proved
the switch off is `master` to the byte on six made-up journals, and the page's family unchanged with all eighteen
comparisons really run.
Left open (the contract's section 9): "mood when you log a habit" sets entry-sheet feelings against check-ins, two
ways of answering, so a person who skips check-ins when low gets a difference that is not the habit's (a third of
the floor in the check's simulation, a card for 12% of people judged alone against the line of 10%), and nothing
can hold that fixed until unanswered prompts are kept: whether it stays on the page until then is Jack's call
(not yet pitched); the weight trend against a habit that comes in spells of weeks gives 8.3% of p-values under 0.05
where 5% is the rate, three remedies tried and none kept; "mood before a use" with a prompt an hour stays at 8% to
9%; the one-column weekday hold shrinks a weekly habit's day-after difference a little (towards nothing); the
simulations add about three and a half minutes to `flutter test` in CI. The prompt answered with the phone in hand
for the first glass was measured and is small (a seventh of the floor).

Round 31, nine options walked through (2026-12-14; page https://claude.ai/artifact/BLdj86KoL1pALtPosUjDj2, source
`docs/pitch/round-31/`). All answered by Jack on 2026-12-15 and merged: the year look-back (#477), the dial's minute
clock (#478), the dinner card (#473) as built; "I had this" (#475) also takes the meal's ingredients out of the
kitchen and marks it cooked, once per shared meal, Undo restoring (Jack: "Yes, and take the ingredients out of the
kitchen too"; a household offline logs without touching the shared kitchen); the cookbook (#472) with a second way in
at the top of the Kitchen; strength pages (#476) plus a list of every lift, bodyweight lifts by reps and holds by
seconds (Jack: "Also build the list of all lifts"); drawn empty screens (#470) in the soft wash, extended to every
empty screen (Jack: "Do all of the remaining empty screens too"); the place fade on Paper and Ink only, slide variant
deleted (#474); decrypt only what changed (#471, "Merge now"). Jack also asked that every exercise the coach might
suggest be animated: all 100 catalogued exercises already were; #484 adds a name-matched fallback drawing for steps
unknown to a build and a test that fails on a catalogued exercise without its own drawing.


Round 25 (`docs/pitch/round-25/index.html`, https://claude.ai/artifact/Pn7BJkeUUjNA3W8urddqi7), sent 2026-11-16.
Call 1 answered (Jack, 2026-11-16: "Merge and install"): the Watch app is merged (#350) and build 1883 (`master` at
#350) is on the iPhone and Mac, the watch app and its complications embedded in the iPhone app; nothing of it is
proven on a watch yet (the look, the iPhone waking for a log with Penchant closed, the haptic, Undo, sign-out).
Call 2 answered (Jack, 2026-11-21, #376: "A · Keep the account ID"): the watch keeps the account's uid, as built; no
work. Call 3 answered (Jack, 2026-11-21, #377: "A · Stop here for now"): Siri stops at opening Ask with the question
and speaks no answer; no work. The Ask trial after #350 (its schema note gained `watch`):
29 passed, 1 failed, 10 unchecked of 40, as before (the steps question is declined as `unknown_habit`).

Round 24 (`docs/pitch/round-24/next-ideas/pitch.html`, https://claude.ai/artifact/2oXcwWedx2PyhYcjgDWYSX): Jack
picked all fifteen on 2026-11-16 ("I chose all of them. I like them all - and it's really important they're done
*well*."). Each card on the page is that feature's spec; a build that departs from its card says where and why.
Order (Claude's): the shared Claude-working screen first; then log an urge, strength and units, a night out on the
Lock Screen, Insights reads day-note tags; then say it to log, catch up in words, tag older notes, tidy own-words
tags; then random check-ins, the label camera, the one-page report, note search; last the sealed backup (it touches keys; held
for Jack, who then merged it), Ask from Siri (after Ask has met the API) and the Watch app (after a signing
probe). A UI feature merges only after Claude has looked at a render of it.

Claude-working screen (Jack, same message): every Claude call today shows "a single quiet text line. I want something
animated and exciting", "appear fullscreen while it's thinking, making me feel like someone is taking a close look
and trying to help me behind the scenes", using Flutter's heroes and animation. One shared component for every call
site; Jack is shown directions as a recording before the look is settled.
Jack picked Lens on 2026-11-16 ("lens is coolest, use that"); built (#325), the default everywhere.

Round 24 state on 2026-11-16 (build 1838 on Jack's iPhone and Mac). Built and merged: Insights reads day-note tags
(#320), a night out on the Lock Screen (#321), strength and units (#322) with the Apple Health write (#328), log an
urge (#323), the one-page report (#327), the sealed backup (#329; Jack: "Merge and install"; restore writes check-ins
too, #332), random check-ins (#330), note search (#326; meaning search off by default: in a 60-note trial it barely
beat words), the label camera (#333, on-device only), tag older notes and tidy own-words tags (#334; Jack, on tidy
rewriting stored entries where the card described a reversible mapping: "Rewrite entries"), say it to log and catch
up in words (#335, prompt tightened in #338). Not built: Ask from Siri; the Watch app (signing probe first); the
Insights comparison of urges at entries with random check-ins (the card's point; answers are being collected); the
label camera's Claude fallback (the card: only if the on-device read misses often); Insights treating caught-up
entries differently; a widget test of the restore page's steps. Two adjacent PRs each added a Swift file to
`ios/Runner.xcodeproj` under one object id and broke the device build (#337 fixed it and tests for it).

Real-API trials Jack ran on 2026-11-16 (`~/development/tracker-tools/run-trials.sh`, logs beside it in `trials/`):
note reader, follow-up, weekly words, Ask and the letter passed first time; the analyst passes 5 of 5 after three
fixes to its checks (#324, #331, #336); tidy tags passed; the entry reader made three kinds of mistake (a range as
two entries, an invented amount, a bottle as one glass), fixed in the prompt (#338; later rounds under N1 in the
queue). Jack has yet
to read the letter and follow-up logs before turning those on. Unproven on a device: the night-out Live Activity,
urge and check-in notification buttons, the Lens screen on a real call, the report's preview and share, backup save
and restore against the real server, the Health write, on-device speech, the label read on real labels.

Round 23 (`docs/pitch/round-23/analyst-letter/pitch.html`, https://claude.ai/artifact/KUAjJZZsrE7TcPG1BSvuzF), both
picked by Jack on 2026-11-16 as recommended ("yes to both recommendations"; after the retention correction below,
"Yes, build both"):

- `analyst`: Opus runs queries on the device and reads their results (counts, dates, tags; never note text, which
  the database refuses in that mode), asked before each investigation. Built (#317, CLAUDE.md), off by default. Limits Claude chose, stricter than the
  page's: 6 steps and 50 rows a result (the page said about a dozen and 200). Known weak point: its numbers check
  accepts any numeral in a result sent, and dates and a literal in the model's own SQL put many there.
- `letter`: Opus writes a review of a chosen period from notes and entries, on request, after a preview of what is
  sent. Built (#315, CLAUDE.md), off by default.

Neither has met the real API: the workspace allows Opus 0 requests a minute until Jack raises it. Before switching
either on he runs `functions/tools/letter-review.js` and `functions/tools/analyst-trial.js` with `ANTHROPIC_API_KEY`
in his own terminal and reads what they write.

Retention, checked 2026-11-16 (https://privacy.claude.com/en/articles/7996866 and the API data-retention page): API
inputs and outputs are deleted within 30 days for every model unless a zero-retention agreement exists; flagged
content up to 2 years; never used for training without permission; only Fable and Mythos are Covered Models. Rounds
20, 22 and 23's pages wrongly said "not retained by default". Every in-app disclosure now says
it (#316).

Ask your journal was rebuilt in #316 (Jack, 2026-11-16: "yeah do it... just has to be maximally secure"): the model
writes read-only SQL, run on the device against an in-memory database behind a sandbox; results never leave it. It asks Sonnet 5.5 by default (Haiku allowed). Unproven: its trial script
against the API, query time on Jack's full journal (queries run on the UI thread, 250 ms each at most).
Cutting Firestore reads per open of Insights and Ask (about 4,900 each) by an `updatedAt` field and a delta read:
Jack, 2026-11-16, "Yes, cut reads"; built in #313. Its fast path has not run against a real device's disk cache.

Round 22 (`docs/pitch/round-22/claude-ideas/pitch.html`,
https://claude.ai/artifact/5YcMe2TUMsGQCNHbr4SNQu), three calls answered by Jack on 2026-11-15. Built (CLAUDE.md), each
behind its own off-by-default switch in Settings' Claude group. None has met the real API: Jack runs
`functions/tools/weekly-words-trial.js`, `ask-journal-trial.js` (40 questions; Haiku first, Sonnet only if Haiku
misreads) and `follow-up-review.js` (40 notes, his review of what it asks before he switches it on), each with
`ANTHROPIC_API_KEY` in his own terminal. Workspace limits he set: Haiku 60 and Sonnet 10 requests a minute, spend
[amount] a month. Open with Jack (Claude's recommendation, not decided): spend limit near [amount], and the Claude callables
refusing guest accounts, since any signed-in guest can call them and App Check is not enforced. Short of the
mock-ups: the weekly paragraph gets most new findings as a count only (their lines carry Health amounts, which
never leave the device), and Ask's Insights hand-off is generic.

- `weekly-words`: **Sonnet writes it** (not the recommended Haiku): a paragraph at the top of the weekly review from
  figures the device computed, habits sent as placeholders, every number in the reply checked against what was sent,
  else the lists alone.
- `ask-journal`: **Claude writes the query** (as recommended): the question and habit names are sent, the device runs
  the query and shows the answer with the query in words; "why" questions go to Insights. Haiku against Sonnet to be
  tried on 40 written questions before choosing.
- `follow-up`: **Claude writes the question** (not the recommended pick from a written set): one optional question
  after a note, about circumstances only, never amounts or advice; its answer saved sealed with the note. Before
  release Jack reviews what it asks for a set of made-up notes.

Round 21 (`docs/pitch/round-21/trigger-tree/pitch.html`, https://claude.ai/artifact/3xNRWLCyXA9nzSvWsVCDgw):
`tag-list`, picked by Jack on 2026-11-15, "Adopt it all": 174 tags in 11 areas with search in the picker. Built.

Round 20 (`docs/pitch/round-20/what-happened/pitch.html`,
https://claude.ai/artifact/XgwhCLdR4JzTQmBpC7dCZA), all four picked by Jack on 2026-11-15: "Take all 4
recommendations; but the time of that notification should be user-configurable." Built (CLAUDE.md: What was going
on?, Note reader, Day notes, Heavy-day prompt). Jack's trial of Claude on the 12 notes: all answered, median 1.2 s,
slowest 2.6 s. He set a [amount] a month spend limit and 10 Haiku requests a minute on the workspace, and allowed device
installs of the build with day notes. Not yet proven: the live token exchange from the deployed function (the
federation rule's project field was left blank), whether the deploy account may make `readNote` publicly invocable,
the notification on a device, and tag labels on a 390 pt phone. A follow-up worth pitching: Insights reading day-note
tags.

- `note-reader`: Claude Haiku through a Cloud Function, off until switched on, returning starter-tree triggers the
  person confirms before anything saves. Apple's on-device model (`tools/note-tagging-trial.swift`: 12/12 answered,
  median 0.9 s, about half tagged well, a floor: one untuned prompt, plain-text answers) is not used; Jack's iPhone
  13 Pro Max cannot run it.
- `heavy-day`: a neutral notification naming no habit or amount, off by default, at a time the person sets (default
  21:00), on a day in the top tenth of a habit's last 90 days once it has 30 days of history.
- `day-text`: a new sealed day-note document, one per day. Insights does not read its tags yet (new comparison work,
  not in this build).
- `panel-questions`: "What was going on?" as locked panels moved only by Back and Next: note, tags read from it,
  urge. The record sheet and entry editor are unchanged.

Round 19 (`docs/pitch/round-19/tally-rows/index.html`,
https://claude.ai/artifact/9NyyLbvt7fc5k66AAp9UUd): `tally-rows` C, picked by Jack on 2026-11-13, "C, but greyed out
if they're 0": Today's habits as tiles two across, a habit at zero keeping its name grey (#301). Not yet seen on a
device.

Round 18 (`docs/pitch/round-18/index.html`,
https://claude.ai/artifact/9cDnMB8RnA2SS1pB21o4Ah, `picks`), all eleven picked by Jack on 2026-11-13 (round 17's
page, https://claude.ai/artifact/TBYTkS8zciMvfoS43gGLz7, was superseded by it and holds no picks). Mock-ups and
notes for the four product calls are in `docs/pitch/round-17/<call>/`; the built result is compared with the picked
mock-up before it is called done:

- `units-cost` A: merge #282 and install on the iPhone now (a singular form for an own unit label goes in first).
- `trends-views` A: merge #287 (spend, the Health line, trigger bars) once #282 is in.
- `calendar` B: keep the busy-day cards and the Meeting suggestion; build the Mac calendar reader for the
  suggestion (`feat/mac-calendar-suggestion`).
- `places` A, `daylight` A: keep as built.
- Seeing a place before naming it (Jack, 2026-11-13, "both, with the map behind a tap"): the naming sheet shows
  the photos taken there and when he was there, on the device, and a map only on a "Show on map" tap, since
  drawing it sends the place's coordinates to Apple (`feat/place-look`). No address lookup. Not yet run on a device.
- `capture-detail` C: silent fields (time zone, written-at, how logged) plus an urge row (1 to 5) and a one-line
  note on the amount sheet, editor and tag picker (`feat/capture-detail`).
- `goals` C: an optional line per habit, per day or week, and Insights' "where's the line" card offers to set it
  (starts once #282 is merged, since both add habit fields).
- `self-experiments` C: an experiment from a finding card, with a daily notification (`feat/self-experiments`).
- `weather` C: wait for a paid Apple team; nothing built.
- `app-lock` A: #283 merged 2026-11-13 (off by default; not yet run on a device).
- `index-check` B: leave; #285 closed, branch `chore/index-drift-check` kept.

Also from Jack on 2026-11-13: the Mac background sync check passed (a menu-bar log with Penchant quit reached the
iPhone) but Penchant itself opened behind the other apps, which he questions; #252 stays a draft until that is
explained. The Places prompts (While Using, then Always) both appeared on the iPhone. Issue #9 closed. Jack let Claude read
the clean-up job's logs with `gcloud` once, then made it standing (the rule and his words are in `CLAUDE.md`, Hard
rules): six nightly
`dailyOrphanCleanup` runs, 2026-11-08 to 11-13, each scanned 1 owner, found 0 missing, 0 candidates, no errors, so
the delete path has never had anything to act on. Reported by Jack on build 1500: Insights was slow after turning
on Places and Reminders, and Connect Reminders stays shown and dead after access is granted
(`fix/insights-stall-reminders`).

A backlog file's "Needs Jack: no" is Claude's recommendation, never a decision: new features from one stay
unmerged until Jack picks.

Round 16 (`docs/pitch/round-16/index.html`, https://claude.ai/artifact/DkKHDabq8g6XaDUmB5XcE4, `picks`), all
picked by Jack on 2026-11-12: `mood-floor` A (a State of Mind change is reported only when at least half the
person's own day-to-day SD of daily valence, Norman, Sloan and Wyrwich 2003; counted only after 14 days with a mood
log), `key-rotation` A (leave: a new recovery key re-wraps the same journal key; the register note stays as an
accepted limit), `mac-copy` A (keep Copy on the Mac; register note stays as an accepted limit), `probe-pr` A (#128
closed). Also 2026-11-12: Jack OK'd installing the key change (#273); iPhone has master bd2d1cf (build 1425).

Round 15's two (`fall-test` A, `key-promotion` C) and round 14's seven were picked on 2026-11-11; every earlier
call is picked.

## For Jack to do (not decisions)

- **Train 2 on the iPhone and Watch** (installed 2026-12-10): one session started from the Watch and one from the
  iPhone, by the checks under "Known gaps, Train 2". Nothing of the live workout has run on a device.
- **A second person's iPhone** must be registered with the signing team and have the build installed from this Mac
  before they can use Train; their own sign-in is a separate account, and the intake starts from nothing.

- **#252 Mac background sync, one real check.** Jack reported the checks "seem fine" (2026-11-12), and its
  container `~/Library/Containers/com.screendead.penchant.sync` exists since 2026-11-12 18:11, so PenchantSync has run;
  whether the entry reached the server is unseen from here. Asked: Cmd+Q Penchant, log from the menu bar, wait 30 s, see the entry on the iPhone before reopening
  the Mac app. Merge #252 only after that passes; the Mac stays on 1422 until then.

- **From the night of 2026-11-11** (also on round 15's page): reopen Penchant on the Mac after an install; for the
  Mac background app (#252), create the development profile for `com.screendead.penchant.sync`
  (`xcodebuild -allowProvisioningUpdates`) and add that bundle id to the client API key's allowed apps; test Quit
  on the Mac (log, Cmd+Q, reopen) and the second Insights open.
- **Orphaned guest data cleanup runs as a dry run** (`dailyOrphanCleanup` in `functions/index.js`, 04:30 UTC;
  deployed 2026-11-07, first run 2026-11-08; overnight list B1). It logs "Orphan cleanup would delete" with each uid
  and its document counts once two runs a day apart find the account gone. Jack reads those logs for a few days
  (Claude can't read production logs); then Claude pitches the one-line flip `DELETE_ORPHANED_DATA = true` in its
  own PR.
- **`monthlySummaries`'s runtime account** (the default compute service account) needs Firestore read and write
  (`roles/datastore.user`), which it holds unless it was trimmed.
- **Functions deploy setup, done; for the record:** (1) `screendead-vice-tracker` on the Blaze plan; (2) the Cloud
  Functions, Cloud Build, Artifact Registry, Cloud Scheduler, Cloud Run, Eventarc and Pub/Sub APIs enabled; (3) the
  deploy service account (then Firebase Rules Admin, Cloud Datastore Index Admin, Service Usage Consumer) granted
  `roles/cloudfunctions.admin`, `roles/iam.serviceAccountUser` on the default compute service account,
  `roles/cloudscheduler.admin` and `roles/artifactregistry.admin` (for the CLI's image cleanup policy; or run
  `firebase functions:artifacts:setpolicy` once); (4) `DEPLOY_FUNCTIONS=true`; (5) the Cloud Functions workflow
  re-run on `master`. A deploy names any permission still missing.
- **Done, 2026-11-06:** Jack reported the checklist done. Checked from here: Dependabot PRs #22 and #42 are closed,
  and the CLI's configstore no longer maps the main checkout to production (`firebase use --clear`, checked again
  2026-11-08). The console steps (Email Enumeration Protection, the email templates, a budget alert) can't be seen
  from here; taken as done on his word.
- **Still open:** the main checkout still shows `macos/Runner.xcodeproj/project.pbxproj` modified (the 2026-11-04
  signing attempt; #47 carries the team). `git checkout -- macos/Runner.xcodeproj/project.pbxproj` in
  `~/development/tracker` discards it; Claude leaves it, as it is Jack's working tree.
- **App Check, six console steps** ("Jack's steps" in `ideas/release-blockers/backend-hardening.md`): a DeviceCheck key,
  the Team ID, registering the app with App Attest and with DeviceCheck, `com.screendead.penchant.sync` on the client
  API key, then reopening both apps. Firestore's Enforce comes later, after three clean days.
- **No longer waits on the signing team** (Jack, 2026-12-10): App Check (above), TestFlight, Sign in with Apple and the
  App Store.
- **Sign in with Apple, built** (Jack, 2026-12-11: "really that should be the preferred way to sign in"; branch
  `feat/apple-sign-in`; how it works: `app-structure.md`). Jack's steps, in order: enable Apple in Firebase
  Authentication with the Services ID, Team ID, key ID and private key (deletion's token revocation needs all four);
  regenerate both development profiles with the two `-allowProvisioningUpdates` commands in `CLAUDE.md` (the Runners
  now carry `com.apple.developer.applesignin`), ticking the capability on the App ID if Xcode does not; then, on the
  installed build, sign in with email as now and tap Account Settings > Sign in with Apple > Add *before* tapping
  Continue with Apple anywhere (else his Apple ID gets a second, empty account). Until the console holds the key, an
  account with Apple cannot be deleted (revocation fails first, removing nothing). The production Anonymous provider
  switch (guest start) is still his too.
- **Waits on a release:** the domain variant (`penchant.com` is held, `penchant.app` parked) and the support and
  legal pages it addresses, an App Store search for Penchant, and the privacy-policy and support details
  (`r2-privacy`).
- **The old app install:** the build under `com.screendead.tracker.tracker` stays on the phone beside Penchant until
  Jack deletes it; its two iOS registrations in the console can go once it is, and that registration's API key stays
  valid until revoked there.

## How to test here

The rules (never against production; emulators under `demo-tracker`; Firebase docs first; e2e in CI after merge) are
in `CLAUDE.md` "Hard rules", and the commands, ports and CI triggers in its "Commands".
`GeneratedPluginRegistrant` is gitignored on both platforms; `flutter pub get` and every flutter build regenerate it.

## Where the backlogs are

- `tech-debt/README.md`: what is wrong, by class and severity.
- `ideas/README.md`: what to build next, as pitches, ordered as a roadmap to a paid release.

Each README states its own conventions.

## Thoughts

- The app is a small Flutter + Firestore codebase (about 3,000 lines in `lib/`). Tests now exist at three levels
  (rules tests, unit and widget tests, 31 e2e tests), but most of the app is still untested. Most of the work before
  release is making it trustworthy, not adding screens.

## Set aside, with reasons

- **Rebasing or force-pushing the recovered feature branch** to tidy its history: it was already pushed, and
  force-pushing needs Jack. It merges `master` in instead.
- **Android release, the web app, PR previews** (C6, C11): removed 2026-11-03; re-add only on a new call. Cloud
  Functions, removed with them (C7), came back with `r8-bead-size` (Jack, 2026-11-06).
- **Harm-reduction framing, and the moderation, alcohol-only and quit-counter positionings** (C15, C16): the app is a
  neutral journal. Goals and limits survive as an optional, later feature.
