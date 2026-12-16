# Tech-debt register

An exhaustive catalogue of this repository's known technical debt and gaps as of 2026-12-16. Each subdirectory is one
class of debt; each file inside is one issue: what it is, what it costs, and the evidence, never a prescription for
the fix, which is the PR's to design. The register burns down by deletion: when an issue is fixed or stops being true,
the PR deletes its file and its line below (and a directory it empties). When this directory is gone the debt is gone.

What is not here: work Jack decided to build (the queue in `HANDOVER.md` owns it), placeholders shipped on purpose
behind a Preview switch, and calls waiting on Jack. A gap that misleads a person using the app is debt even when the
feature around it is queued.

`tools/tech-debt-recount.py` recomputes the counts, drops lines whose file is gone, keeps both sides of a merge
conflict in this file, and fails if a report file has no line (`--check` exits 1 if a rewrite would change the file).
It resolves paths from its own location, so run the copy inside the worktree you are changing.

Severity: **critical**: broken right now, or a real security or data-integrity exposure. **high**: actively costs
correctness or velocity, or breaks the next routine action. **medium**: drift, friction, or risk that compounds.
**low**: clutter. Within each class, entries are ordered by severity.

Evidence line numbers refer to the working tree at `master` on 2026-12-16 (`1f9decf6`); citations drift as code
moves. Where a gap is known only from a trial or a merged PR's notes, the evidence names that record.

**57 issues: 0 critical, 2 high, 17 medium, 38 low.**

## Offline and Write Reliability (7)

Firestore persistence, writes that can be lost or refused, destructive actions that leave or lose data, and connectivity feedback.

- **high** — ["Tell my coach" from Siri during a session closes the player and loses the session](offline-and-write-reliability/siri-tell-my-coach-ends-a-running-session.md)
- **medium** — [A saved-food edit made offline is lost if the app quits first](offline-and-write-reliability/offline-saved-food-edit-lost-on-quit.md)
- **medium** — [Deleting an old entry, or a habit for good, leaves the food the coach logged for it](offline-and-write-reliability/deleted-entry-or-habit-leaves-its-food.md)
- **medium** — [Export holds every coach photo in memory at once](offline-and-write-reliability/export-holds-every-photo-in-memory.md)
- **low** — [A place visit reported while no journal key is loaded is lost if the process ends](offline-and-write-reliability/place-visit-lost-without-a-key.md)
- **low** — [After "It was another", the coach's own Undo for that meal is refused](offline-and-write-reliability/coach-undo-refused-after-it-was-another.md)
- **low** — [An older build can drop or refuse newer household data](offline-and-write-reliability/older-builds-mishandle-newer-household-data.md)

## Auth and Account Lifecycle (2)

Sign-in, linking, re-authentication, recovery keys, account deletion and export, and sign-out semantics.

- **medium** — ["Continue with Apple" with a hidden or different email opens a second, empty account](auth-and-account-lifecycle/apple-sign-in-can-open-a-second-empty-account.md)
- **low** — [On the Mac, a copied recovery key still reaches Universal Clipboard](auth-and-account-lifecycle/mac-recovery-key-copy-reaches-universal-clipboard.md)

## Train and Coach (16)

Train, its player and the Claude coach: gaps in what the feature does or tells the person, against its own spec or evidence base.

- **medium** — [Meal-plan turns run close to their time budget](train-and-coach/meal-plan-turns-near-their-time-budget.md)
- **medium** — [Session feedback cannot record "nothing" or be cleared](train-and-coach/feedback-cannot-say-nothing-or-clear.md)
- **medium** — [The coach writes and talks about loads in kilograms only](train-and-coach/coach-talks-about-loads-in-kilograms-only.md)
- **medium** — [The coach's refusal words from the server never reach the person](train-and-coach/server-refusal-words-never-shown.md)
- **low** — ["How your coach talks" and "How hard it pushes" open the whole answers review](train-and-coach/intake-sections-open-the-whole-review.md)
- **low** — [A kilogram rack shown in pounds reads as converted plates](train-and-coach/pound-racks-show-converted-plates.md)
- **low** — [A move inside a timed step has no how-to text](train-and-coach/timed-step-moves-have-no-how-to.md)
- **low** — [Nothing sends the coach the person's country](train-and-coach/coach-not-sent-the-country.md)
- **low** — [Recovery steps are judged as a plain range, without the rest-extension gate](train-and-coach/recovery-steps-judged-as-a-plain-range.md)
- **low** — [Some exercises share a figure, and two figures read poorly](train-and-coach/shared-and-unclear-figures.md)
- **low** — [The coach never sees the nearest loads when the device refuses one](train-and-coach/refused-loads-lack-nearest-options.md)
- **low** — [The kit cannot describe some equipment, so menus offer what the person may lack](train-and-coach/kit-cannot-describe-common-equipment.md)
- **low** — [The standing rule's sentence follows the scoring constants, not the rule's shape](train-and-coach/standing-rule-words-follow-constants-only.md)
- **low** — [The table programme's strength sessions have no cool-down step](train-and-coach/strength-sessions-have-no-cool-down.md)
- **low** — [Three rules the evidence base marks "Not built"](train-and-coach/evidence-rules-not-built.md)
- **low** — [Trials record coach answers that miss or misstate](train-and-coach/coach-trial-misses.md)

## Food and Household (7)

The food log, kitchen, meal plans, shopping list and households.

- **medium** — [In a household, the meals page totals against the planner's energy target](food-and-household/household-meals-page-shows-the-planners-target.md)
- **low** — [A breakfast planned for several days takes all its ingredients on day one](food-and-household/multi-day-breakfast-takes-everything-on-day-one.md)
- **low** — [A child's milk-ladder step is recorded but never relaxes the plan](food-and-household/milk-ladder-never-relaxed.md)
- **low** — [A locked household member cannot leave from the Household page](food-and-household/locked-member-cannot-leave.md)
- **low** — [Drinks the coach logged before "log once" still count nothing](food-and-household/meals-logged-before-log-once-stay-uncounted.md)
- **low** — [The coach sees the cooked mark only on a household plan](food-and-household/cooked-mark-household-only.md)
- **low** — [The shopping list and kitchen match items by name only](food-and-household/shopping-list-matches-by-name-only.md)

## Insights Calibration (5)

Insights comparisons whose false-alarm rate, reach or inputs fall short of their own target.

- **medium** — ["Mood before a use" over-reports with a prompt an hour](insights-calibration/mood-before-moment-hourly-prompts.md)
- **medium** — [The weight-trend comparison over-reports against habits that come in spells](insights-calibration/weight-trend-false-share-with-spells.md)
- **low** — [A mood prompt withdrawn by a switch is recorded as unanswered](insights-calibration/withdrawn-prompts-recorded-as-unanswered.md)
- **low** — [Food comparisons cannot tell careful logging from a real link](insights-calibration/food-and-habit-share-logging-care.md)
- **low** — [The day-after comparisons miss some habits and shrink weekly ones](insights-calibration/day-after-comparisons-reach-and-shrink.md)

## Firebase Data Layer (2)

Firestore security rules, index and query shapes, the document schema contract, and project-level Firebase configuration.

- **low** — [A new recovery key does not revoke the old one](firebase-data-layer/a-new-recovery-key-does-not-revoke-the-old-one.md)
- **low** — [Nothing checks the rules and index files against the live project](firebase-data-layer/rules-and-indexes-are-never-deployed-or-tested.md)

## Accessibility and Localization (3)

Screen-reader semantics, text-scale and overflow behaviour, theme colour roles, and locale-sensitive formatting.

- **medium** — [The Food page's Day tab date row overflows at 320 pt and the largest text](accessibility-and-localization/food-calendar-date-row-overflows.md)
- **low** — [Today's Trends strip overflows by 0.3 px at 3.1x text](accessibility-and-localization/trends-strip-overflow-at-largest-text.md)
- **low** — [Train's quiet button centres a wrapped label at large text](accessibility-and-localization/quiet-button-centres-wrapped-label.md)

## Design Drift (1)

Screens or themes that depart from the design or mock-up Jack picked.

- **low** — [The Terminal theme still draws some round shapes](design-drift/terminal-theme-keeps-round-shapes.md)

## CI and Quality Gates (5)

Test depth, what CI runs, and tests that cost more than they should.

- **medium** — [No end-to-end test covers Train's player](ci-and-quality-gates/no-integration-test-covers-train-player.md)
- **medium** — [The Watch model's tests are not run by CI](ci-and-quality-gates/watch-model-tests-not-in-ci.md)
- **low** — [The `fan-food` render scene taps an ambiguous "Food"](ci-and-quality-gates/fan-food-scene-taps-an-ambiguous-label.md)
- **low** — [The household tick path on the shopping page has no widget test](ci-and-quality-gates/household-tick-path-has-no-widget-test.md)
- **low** — [The mood family's simulations add about three and a half minutes to `flutter test`](ci-and-quality-gates/mood-family-simulations-slow-the-suite.md)

## Repo, Docs and Release Hygiene (1)

Git working state and refs, documentation that contradicts the code or links to nothing, and release records.

- **low** — [An ideas page links to a register file that no longer exists](repo-docs-and-release-hygiene/ideas-link-to-a-deleted-register-file.md)

## Unverified on Device (8)

Behaviour compiled and tested in CI but never seen working on a real iPhone, Watch or Mac, grouped by what a check needs.

- **high** — [Nothing of the live workout has run on a paired iPhone and Watch](unverified-on-device/apple-watch-live-workout.md)
- **medium** — [Health reads and writes are unproven on a device](unverified-on-device/health-reads-and-writes.md)
- **medium** — [Notification taps and actions are unproven on a device](unverified-on-device/notification-taps-and-actions.md)
- **medium** — [The camera, photo pickers and QR scanner are unproven on a device](unverified-on-device/camera-pickers-and-scanner.md)
- **low** — [Insights and Ask speed on a real journal is unmeasured](unverified-on-device/insights-and-ask-performance.md)
- **low** — [Quit on the Mac waiting for sync is unproven against AppKit's second ask](unverified-on-device/mac-quit-waits-for-sync.md)
- **low** — [Several iPhone surfaces are unproven on a device](unverified-on-device/live-activity-app-lock-and-sharing.md)
- **low** — [The five Preview demos have had no device pass](unverified-on-device/preview-demos-device-pass.md)

## Widget State and View Logic (0)

Riverpod provider semantics and lifecycle, resource disposal, build-phase side effects, and the chart and graph computation pipelines.

## Error Handling and Observability (0)

Swallowed failure states, unguarded bootstrap, inconsistent exception surfacing, and the absence of logging or telemetry.

## Dependency and Tooling Drift (0)

Version lag and resolver locks across Dart, Node and Swift, dead or incompatible lint tooling, and unmaintained local scripts.

## Platform and Delivery Config (0)

The iOS, watchOS and macOS platform trees, scaffold leftovers, signing and icons.
