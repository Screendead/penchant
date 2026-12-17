# Debt lessons for the rebuild

**Claude's proposal, not a decision.** Nothing here is decided until Jack makes the rebuild's calls.

Sources: the debt register (`tech-debt/README.md`, 57 items as of 2026-12-16, and its item files) and
`docs/product/docs-audit.md` (the docs audit). Item ids below are the register's file names under `tech-debt/`.
Groupings into root causes are Claude's reading (inferred); each item's facts come from its file.

## Root causes and the rule that prevents each

| # | Root cause | Items it explains | Testable design rule for the rebuild |
| --- | --- | --- | --- |
| 1 | **Two sources of truth for one fact.** A value is held or computed in two places that drift. | `food-and-household/household-meals-page-shows-the-planners-target` (plan `kcal` is the planner's target, not the reader's); `train-and-coach/standing-rule-words-follow-constants-only` (explanation sentence separate from the rule); `firebase-data-layer/rules-and-indexes-are-never-deployed-or-tested` (console vs repo); `train-and-coach/pound-racks-show-converted-plates` (kg stored, lb kit); docs audit items 2, 3, 5 (docs contradict code); UAT open question 8 (Trends vs Insights, Ask vs Investigate), `docs/rebuild/uat-against-the-vision.md:400` | Every derived figure shown on screen or sent to the coach comes from one named function; a test greps for a second computation of the same figure. Explanatory copy for a rule is generated from the rule's own definition. Per-person values are keyed by person, never by "who asked". |
| 2 | **Features bolted on later, with links patched in afterwards.** A feature added to another's data leaves orphans and half-links. | `offline-and-write-reliability/deleted-entry-or-habit-leaves-its-food`; `offline-and-write-reliability/coach-undo-refused-after-it-was-another`; `food-and-household/meals-logged-before-log-once-stay-uncounted`; `food-and-household/cooked-mark-household-only`; `food-and-household/shopping-list-matches-by-name-only` | Every link between records is an id, and every delete of a record has a test that its linked records are removed or kept by an explicit rule. Nothing links by name. |
| 3 | **Coach is a separate channel from the app, not the same actions.** The coach's view of state and units differs from the screens'. | `train-and-coach/coach-talks-about-loads-in-kilograms-only`; `train-and-coach/coach-not-sent-the-country`; `train-and-coach/refused-loads-lack-nearest-options`; `train-and-coach/server-refusal-words-never-shown`; `offline-and-write-reliability/coach-undo-refused-after-it-was-another` | Each coach tool calls the same action function the UI calls, with the same settings (units, locale). A test runs each UI action through the coach path and compares results. Depends on call 3 (one coach) and call 4 (where requests run). |
| 4 | **Train-shaped gates on app-wide features.** Food, kitchen and coach live inside Train and need its profile. | Food area held in the Train doc (docs audit item 4; `lib/train/food/`); recent fixes on master for a coach without a training profile (commits `ac974298`, `8f30c4c0`); UAT question 5, `docs/rebuild/uat-against-the-vision.md:393`; `train-and-coach/kit-cannot-describe-common-equipment` | No feature outside training reads the training profile. A test opens food, kitchen, shopping and the coach with no training profile and each works. |
| 5 | **Placeholders and preview switches shipped.** Work half-built ships behind switches and never gets finished or seen. | `unverified-on-device/preview-demos-device-pass`; `train-and-coach/evidence-rules-not-built`; `food-and-household/milk-ladder-never-relaxed` (stored, never used); `train-and-coach/strength-sessions-have-no-cool-down`; `train-and-coach/timed-step-moves-have-no-how-to`; UAT question 6 (Mood views, Call it window), `uat-against-the-vision.md:395`; Chapters found only through Settings, `uat-against-the-vision.md:91` | No Preview switch in a release build. A stored field must have a reader that changes what the person sees, checked by a test that fails when a field has no reader. |
| 6 | **Copy that contradicts state.** Words describe a state the app is not in, or a place that is elsewhere. | `train-and-coach/server-refusal-words-never-shown`; `train-and-coach/feedback-cannot-say-nothing-or-clear`; `insights-calibration/withdrawn-prompts-recorded-as-unanswered`; `train-and-coach/intake-sections-open-the-whole-review`; docs audit item 6 (backup page names the wrong Settings path, `lib/backup/backup_page.dart:40`); backup contents copy gap (`lib/backup/backup_page.dart:34-38`); Ask's cap shows a generic error (`lib/ask/ask_page.dart:115`) | Every navigation path named in copy is a route constant, checked by a test that the route exists. Every error state has its own words; a test fails on a generic fallback for a known reason. Every answer can be "nothing" and can be cleared. |
| 7 | **Writes that live only in memory.** Data waits in memory for a key or a connection and dies with the process. | `offline-and-write-reliability/offline-saved-food-edit-lost-on-quit`; `offline-and-write-reliability/place-visit-lost-without-a-key`; `offline-and-write-reliability/export-holds-every-photo-in-memory`; `unverified-on-device/mac-quit-waits-for-sync`; `insights-calibration/withdrawn-prompts-recorded-as-unanswered` (prompt list device-only) | Every user write goes to a durable local queue before the call returns; a test kills the process after each write and checks it survives. Exports stream to disk. |
| 8 | **Navigation that ignores work in progress.** A global jump tears down a running screen. | `offline-and-write-reliability/siri-tell-my-coach-ends-a-running-session` (high) | A running session is state outside the view tree; no navigation can end it. A test opens every deep link and intent during a session and checks the session is intact. |
| 9 | **Mixed builds on one shared data set.** Older clients mishandle newer fields. | `offline-and-write-reliability/older-builds-mishandle-newer-household-data`; `server-refusal-words-never-shown` (`needs_update`) | Readers keep unknown fields on rewrite; a schema version gates writes. A test round-trips a document with an unknown field and checks it is kept. |
| 10 | **Built but never seen on a device.** Native surfaces pass CI and stay unproven. | All 8 `unverified-on-device/*` items; `ci-and-quality-gates/watch-model-tests-not-in-ci`; `ci-and-quality-gates/no-integration-test-covers-train-player` | A feature is done only after a recorded run on the target device; the Watch model's tests run in CI on every architecture shipped. Depends on call 5 (first targets). |
| 11 | **Statistics without a calibration gate.** Comparisons ship above their own false-alarm line. | All 5 `insights-calibration/*` items | A finding ships only with a null simulation at its false-alarm line in CI, run outside the per-PR suite (`ci-and-quality-gates/mood-family-simulations-slow-the-suite`). |
| 12 | **Account and key edge cases.** | `auth-and-account-lifecycle/apple-sign-in-can-open-a-second-empty-account`; `firebase-data-layer/a-new-recovery-key-does-not-revoke-the-old-one`; `auth-and-account-lifecycle/mac-recovery-key-copy-reaches-universal-clipboard`; `food-and-household/locked-member-cannot-leave` | A sign-in that would create an account checks for an existing one first and says so. Rotating a recovery key revokes the old one, tested. Leaving a household needs no household key. |

## Items that vanish in a Swift rebuild

Specific to Flutter or this codebase's shape. Inferred unless noted.

| Item | Why it vanishes |
| --- | --- |
| `accessibility-and-localization/food-calendar-date-row-overflows`, `trends-strip-overflow-at-largest-text`, `quiet-button-centres-wrapped-label` | Flutter layout; native Dynamic Type layout replaces these screens. They return only if new screens are not tested at large text. |
| `design-drift/terminal-theme-keeps-round-shapes` | Theme is re-specified from `docs/rebuild/keep-themes.md`; vanishes only if every shape reads the theme (rule 1). |
| `ci-and-quality-gates/fan-food-scene-taps-an-ambiguous-label`, `household-tick-path-has-no-widget-test` | Flutter test harness and render scenes. |
| `ci-and-quality-gates/mood-family-simulations-slow-the-suite` | Tied to `flutter test` shards; rule 11 places simulations elsewhere. |
| `repo-docs-and-release-hygiene/ideas-link-to-a-deleted-register-file` | The dependency was a Flutter macOS build failure. |
| `train-and-coach/intake-sections-open-the-whole-review` | A page that takes no section argument; native routes can. |
| `unverified-on-device/insights-and-ask-performance` (part) | "Sealed on the UI isolate" and queries "on the UI thread" are Dart isolate issues. Real-journal speed still needs measuring. |
| Docs audit items 1 to 5 | Stale docs describe this code; the rebuild writes new docs. |

## Items a rebuild carries over unless designed against

| Item | Rule above that stops it |
| --- | --- |
| `siri-tell-my-coach-ends-a-running-session` | 8 |
| `deleted-entry-or-habit-leaves-its-food`, `shopping-list-matches-by-name-only` | 2 |
| `household-meals-page-shows-the-planners-target` | 1 |
| `coach-talks-about-loads-in-kilograms-only`, `coach-not-sent-the-country`, `refused-loads-lack-nearest-options`, `server-refusal-words-never-shown` | 3 and 6 |
| `meal-plan-turns-near-their-time-budget` | Server-side; stays while the server stays (`docs/rebuild/keep-server-contract.md`). Needs a time budget designed per turn. |
| `older-builds-mishandle-newer-household-data` | 9; worse during the rebuild if old and new apps share households. Depends on call 1 (whether the current app is frozen). |
| `a-new-recovery-key-does-not-revoke-the-old-one`, `apple-sign-in-can-open-a-second-empty-account` | 12; the data and key model stays, so the gap stays. |
| `rules-and-indexes-are-never-deployed-or-tested` | 1; the database and deploy path stay. |
| All `insights-calibration/*` | 11; the statistics are data, not Flutter. |
| `evidence-rules-not-built`, `milk-ladder-never-relaxed`, `strength-sessions-have-no-cool-down`, `kit-cannot-describe-common-equipment`, `shared-and-unclear-figures`, `timed-step-moves-have-no-how-to`, `recovery-steps-judged-as-a-plain-range`, `multi-day-breakfast-takes-everything-on-day-one`, `pound-racks-show-converted-plates` | 5 and 1; content and logic gaps that a port copies unless the programme spec is reread. |
| `feedback-cannot-say-nothing-or-clear`, `withdrawn-prompts-recorded-as-unanswered` | 6; also shapes the "today's list" (an answer of nothing must tick an item off). |
| `apple-watch-live-workout` and other `unverified-on-device/*` | 10; the Watch connection stays, so its proof is still owed. |
| `coach-trial-misses` | Model behaviour; carries over whatever the client. |
