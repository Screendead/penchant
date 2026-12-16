# Audit of the current feature docs (2026-12-16)

Eight readers each took one area of the app, read the docs that describe it, and checked sampled claims against the
code on `master` (1f9decf6). Each section of each doc got one verdict:

- **user-facing**: short, informative, accurate and good enough to show a user or use as marketing copy.
- **technical**: in-depth, precise and reusable enough to serve as technical documentation.
- **neither**: falls between the two, or is too stale, tangled or misplaced to serve as either.

A section cannot be both. "Short?" is yes when the section is a few lines. "Accurate?" is yes when every sampled claim
matched the code, no when one did not (see [Inaccuracies](#inaccuracies)), and unverified when nothing was sampled.

## Summary

169 sections were judged: **1 user-facing, 134 technical, 34 neither.**

- The existing docs are almost all technical. Only one section (the Midwinter theme in `design.md`) reads as something
  a user could be shown. No existing doc could be used to rebuild the app as its user sees it; the area pages in this
  folder now do that job.
- Most technical sections are precise, but many are hard to reuse: single paragraphs of 20 to 60 lines that mix rules
  with decision history, round numbers, trial logs and test names.

The worst problems:

1. `docs/fitness/contract.md` describes a design that was removed: a safety screen, pacing and "see a doctor"
   verdicts, a paused state. None of it exists. It should be deleted or marked as history.
2. `docs/fitness/coach-contract.md` says the session player does not use the session engine or raise breaches yet. It
   does. CLAUDE.md's Train paragraph repeats the same stale claim.
3. `docs/architecture/insights.md` is titled "Insights sources" and never describes the Insights engine itself: the
   day-after, amount and time comparisons, recovery, falls, pairs, refusals, Last night and the saved report. It also
   holds four features from other areas (Note search, Your year, Chapters, Call it), and gets Call it's week wrong.
4. `docs/architecture/training.md` is 948 lines under one heading, with no sub-headings, and holds the whole Food,
   kitchen, spend and weigh-in area inside the Train doc. Its Food page section is stale (three views; there are six
   tabs).
5. The household docs contradict themselves and the code: `docs/design/household.md` says the kitchen bring-in is not
   built and the coach's kitchen writes skip the revision check; both are built. `docs/fitness/coach-kitchen.md` says
   budgets are per person and a joining person's child is not brought in; both are wrong.
6. One user-facing copy bug: the backup page tells the person to find the recovery key under Settings > Account >
   Recovery key. It is under Settings > Privacy and data.
7. Several behaviours have no doc at all: the daily reminder, the Home Screen and Lock Screen widgets, Siri's Log one,
   the Mac menu bar's logging, the habit's line on the Trends chart, and how Call it is scored. See
   [Behaviour no existing doc described](#behaviour-no-existing-doc-described).

## Verdicts by doc

### docs/architecture/urges-and-check-ins.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Urges | neither | no | yes | One wall paragraph: UI, schema, rules, notifications, Trends drawing, Insights statistics, export and history. |
| Random check-ins | neither | no | yes | About half is Insights' statistical method, which belongs in insights.md. |
| Heavy-day prompt | technical | yes | yes | Short, exact rule statement; the best section in the file. |

### docs/architecture/iphone-extras.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Read a label | technical | no | yes | Precise parsing rules; a round tag is the only noise. |
| Night out | technical | no | yes | Thorough reconciliation model; one long paragraph. |
| Apple Watch | technical | no | partly | Precise data flow. "Not yet run on a watch" is a status note the code cannot confirm, likely stale. |
| Train on the Lock Screen | technical | yes | yes | A pointer to training.md. |

### docs/architecture/app-structure.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Intro, Riverpod without codegen | technical | no | yes | Clear contributor conventions. |
| Reads and writes go through providers | technical | no | no | Precise write contract, but the one-tap claim is wrong and the method list is incomplete. |
| What was going on? | technical | yes | yes | Exact panel behaviour and fallbacks. |
| Account and Sign in with Apple | technical | no | yes | Reusable; carries decision dates. |
| Provider chain | technical | no | unverified | Explains a subtle leak and the shape that prevents it. |
| Query bounds | neither | no | partly | One huge paragraph across many features; should be a table. |
| One event, logged once | technical | no | yes | Bulleted contract with its test harness. |
| Tests, Offline | technical | no | yes | Concise and correct. |
| Household seam and pages | neither | no | unverified | The pages paragraph is a UI walk-through with pitch-still references, out of place here. |

### docs/architecture/today-and-trends.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Navigation | technical | yes | yes | Short and reusable. |
| The shell | neither | no | no | Very long paragraph mixing history, Food and Training internals, Settings layout and test names; the menu list is stale. |
| Today | technical | no | yes | Clear top-to-bottom inventory. |
| Tonight | technical | no | unverified | Precise, but sits in the Trends doc. |
| Day Dial | technical | no | yes | In-depth geometry rules. |
| Log fan | technical | no | unverified | Precise wedge rules; rationale adds noise. |
| Trends | technical | no | partly | Precise arithmetic; the Other bucket rule is inexact, the day view is incomplete, and the habit's line on the chart is missing. |
| Split view, Mac window, quit | technical | no | yes | Exact; the quit rule belongs in platform.md. |
| Reduce motion | technical | yes | yes | Names the two mechanisms to keep in step. |
| Page storage, entry time field | neither | no | unverified | Two unrelated topics in the wrong doc. |
| What's still in you | technical | no | unverified | In-depth constants and what is stored or sent. |

### docs/architecture/design.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Tokens, theme roles, extensions | technical | no | yes | Leans on pitch-round history. |
| Themes | technical | no | yes | Complete; lacks each theme's user-facing blurb. |
| Skins | technical | no | unverified | Precise hook inventory. |
| Terminal | neither | no | unverified | Half marketing description, half widget-by-widget list. |
| Midwinter | **user-facing** | yes | unverified | Vivid, short description of what the person sees. |
| Private faces, Fonts | technical | no | yes | Clear licensing and fallback constraints. |
| Habit colour | technical | yes | yes | Short, with an easy-to-break invariant. |
| Mood colours, habits beside food, the bar | neither | no | partly | Three unrelated notes; the bar is not a design-token matter. |
| Report | technical | no | yes | A feature filed under design; the Settings path is imprecise. |
| App lock | technical | no | yes | A feature filed under design. |
| Train design system | technical | no | partly | The strongest part of the doc; belongs in its own file. |

### docs/architecture/insights.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Whole doc | neither | no | no | Never describes the core engine; holds four other areas' features. |
| Health | neither | no | yes | One 36-line paragraph mixing coach sharing, Health writes, sync internals, the cycle and permissions. |
| Calendar and Reminders | technical | no | no | Precise; one sentence is stale. |
| What sets it off (no heading) | technical | no | yes | Precise but has no heading; names test files. |
| Self-experiments | neither | no | yes | Rules buried in simulation logs and superseded figures. |
| Places | technical | no | yes | Clear privacy limits; omits the accuracy drop and name limit. |
| Note search | technical | no | unverified | Belongs with notes. |
| Daylight | technical | yes | yes | Short and reasoned. |
| Your year | technical | yes | yes | Belongs with Trends. |
| Streams family, run without Health | technical | no | unverified | Well structured. |
| Chapters | technical | no | unverified | In the wrong doc. |
| The trace | technical | yes | unverified | A clear contributor rule. |
| Call it | neither | yes | no | Too thin to rebuild from, and the week is wrong. |

### docs/insights/floors-literature.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| The floors | technical | no | no | Sourced, each basis labelled. One row is wrong and the Mood row renders outside the table. |
| The noise check | technical | no | partly | Precise, with its source; "no series run yet" is probably stale. |
| Card lines | technical | no | yes | Exact strings and rules. |
| Sources | technical | no | unverified | Full bibliography. |

### docs/architecture/claude-features.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Intro and Note reader | neither | no | no | Product rules mixed with ops detail; two stale claims. |
| Follow-up question | technical | no | yes | Precise and checkable. |
| Tag older notes | technical | no | yes | Does not say day notes are excluded. |
| Tidy my tags | technical | no | yes | Reusable. |
| Weekly review in words | technical | no | yes | Short and precise. |
| Letter | neither | no | partly | One 24-line paragraph: decisions, payload, checks, storage, trial script. Omits the failure wording. |
| Say it | neither | no | yes | Precise but wanders into Insights and the Mac speech channel; omits the 50-habit limit. |
| Train's coach | technical | yes | unverified | A cross-reference. |
| Claude-working screen | technical | no | yes | A good component contract. |

### docs/architecture/ask-and-analyst.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Ask your journal | technical | no | no | Strong sandbox spec; omits the daily cap and misstates the model. |
| Analyst | technical | no | yes | Complete checks; one very long sentence. |
| Ask from Siri | technical | no | yes | Precise lifecycle. |

### docs/architecture/server.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Callables, monthly summaries, orphan clean-up | neither | no | no | Accurate detail, no structure; one wrong claim and one omission. |
| Regions | technical | yes | yes | Short operational facts. |

### docs/fitness/contract.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Whole doc | neither | yes | no | A frozen pre-build interface for a removed design. Delete it or mark it as history. |

### docs/architecture/training.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Whole doc (structure) | neither | no | yes | 948 lines under one heading; Food and kitchen material inside the Train doc. Needs sub-headings and a split. |
| Intro, what leaves, engine, check-ins, start week | technical | no | yes | Precise and dense. |
| Data, Home, On Today, inbox, Plan, first run, settings | technical | no | yes | Thorough; UI copy mixed with code names. |
| Loads, exercise menu, figures, steps, bounds | technical | no | yes | Some render-test guidance mixed in. |
| Session engine, breach, breach panel, player | technical | no | yes | Correct where coach-contract.md is not. |
| Race last time, wrist start, outside the app, cues, coach in session, live workout | technical | no | partly | The live workout paragraph is one 60-line block. |
| After a session, snacks, feedback, progress, heart rate | technical | no | yes | Exact. |
| Standing, misses, medals, widget | technical | no | yes | Concise. |
| Coach, turns, proactive, switches, place, talking, intake | technical | no | no | Rich; the caps list contradicts the same doc. |
| Notifications | technical | yes | yes | Omits that the switch also silences coach notices. |
| Watch scheduling | technical | yes | yes | Far from the other Watch sections. |
| Photos and food | technical | no | yes | Reusable for an engineer. |
| Meal guide | technical | no | yes | Precise; one long paragraph. |
| Food page | neither | no | no | Stale on structure. |
| When you eat | technical | yes | yes | Omits the 10-day minimum. |
| Kitchen and meal plan | neither | no | yes | Five features, trial costs and model budgets in one paragraph. |
| Food spend | technical | no | yes | Compact. |
| Household switches | technical | yes | yes | Precise. |
| Weigh-ins | technical | no | yes | Does not say the notice is on by default. |

### docs/fitness/coach-contract.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Architecture, capability | technical | no | no | Strong spec; wrong callable timeout. |
| Variant ids, sessions, loads, moves, bounds | technical | no | no | Precise tables; stale "player does not use it yet". |
| Actions, outcomes, undo | technical | no | yes | An excellent action table. |
| Proactive turns, what is sent | technical | no | yes | An exact, auditable allowlist. |
| Breach, after a session, blocks, reply checks | technical | no | no | Stale "player does not raise breaches yet". |
| System prompt, storage, consent | technical | no | unverified | Detailed engineering guidance. |
| Intake, ledger, standing, medals, outside, commitments, live workout | technical | no | partly | The clearest scoring rules in the repo; "about 110 questions" is 112. |

### docs/fitness/coach-kitchen.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| What the person sees | neither | no | yes | Starts user-facing, then carries routes, file names and a price. |
| Intake, buying and the budget | technical | no | yes | Precise household seeding rules. |
| Request, actions, storage, ticks | technical | no | yes | A true wire contract. |
| In a household | neither | no | no | Contradicts its own budget section and the code. |
| Each member's summary | technical | no | yes | Exact field list. |
| Children | neither | no | no | Wrong on bring-in; long trial logs mixed in. |

### docs/fitness/coach-food-photos.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Intro | neither | no | no | Stale coach-state version. |
| Photos | technical | no | yes | Exact storage and request contract. |
| Nutrients, supplements, foods, actions | technical | no | yes | Rebuildable. |
| A cooked batch | technical | no | partly | The release note is stale. |
| The food log | technical | no | yes | Exact. |
| The Food page | neither | yes | no | Describes the old route, not the Food place. |

### docs/design/household.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Status, ask, decision, options | technical | no | yes | A clear decision record. |
| Data, rules, concurrency, backup, deletion, bring-in | technical | no | yes | Precise and reusable. |
| What Jack would see | neither | no | no | Mock-up wording kept as if current. |
| What is built | neither | no | no | A build log that contradicts the rest of the doc. |
| Risks | technical | yes | yes | Short and accurate. |

### docs/architecture/mood.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Intro | neither | no | no | Says it covers stage 1 only. |
| The switch | technical | no | yes | Precise. |
| The record | technical | no | no | Mentions a Watch pick and lists values nothing writes. |
| Vocabulary, display, palette | technical | no | yes | Short and exact. |
| The wheel | technical | no | yes | Thorough; long bullets. |
| Where moods show | technical | no | yes | Detailed; one card is really a row. |
| Prompts | technical | no | yes | Precise. |
| Notes (with placeholder views) | technical | no | yes | The placeholder bullet is misfiled. |
| The coach | technical | no | yes | Does not say the share keeps sending with the preview off. |
| Insights: streams family | technical | no | yes | A good summary. |
| Apple Health | technical | no | yes | Complete. |

### docs/design/mood/

| Doc and section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| README.md | neither | yes | no | A stale index: calls answered designs proposals and misses stage 2 and 3 files. |
| stage-2.md 1 to 4 | technical | no | yes | A rigorous contract. |
| stage-2.md 5, the comparisons | technical | no | yes | Exact tables. |
| stage-2.md 6 and 7 | technical | no | yes | Clear. |
| stage-2.md 8, who owns what | neither | no | unverified | Build scaffolding, out of date once built. |
| stage-2.md 9, pieces together | technical | no | unverified | A measurement record. |
| stage-3.md 1 to 9 | technical | no | yes | A precise build plan, marked not built. |
| stage-3.md 10 and 11 | technical | no | yes | Reusable acceptance criteria. |
| stage-3.md 12 and 13 | technical | no | no | Mixes answers with state; a coach prompt that nothing creates. |

### docs/architecture/data-model.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Intro, activity content, triggers | technical | no | yes | Precise field contract. |
| Day notes | technical | no | yes | Reusable. |
| Rules, updatedAt, limits | neither | no | no | Stale habit update list. |
| Units and price | technical | no | yes | Precise bounds. |
| A habit's line | technical | no | yes | Self-contained. |
| A habit's strength | technical | no | unverified | Same style as its neighbours. |
| Days | neither | no | no | Contradicts the same doc on the stored time zone. |
| Indexes | technical | no | unverified | Rule plus its test. |
| Train | technical | no | yes | Defers to training.md. |
| Households | technical | no | yes | Exhaustive; one long paragraph. |
| Mood | technical | yes | unverified | Points to mood.md. |
| Food spend | technical | no | yes | Precise. |

### docs/architecture/sealing-and-backup.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Sealed fields | technical | no | yes | Precise envelope contract. |
| Key service, sealed device files | technical | no | yes | Fused into one paragraph; omits the 2-minute "Still waiting". |
| Backup | technical | no | no | Wrong Settings location. |
| Mood | technical | yes | unverified | Short. |
| Train | neither | no | yes | One 20-line paragraph across nine kinds of record. |
| The household key | technical | no | yes | Clear key hierarchy. |
| Household in backup, restore, export | technical | no | partly | Omits children from the backup list. |

### docs/architecture/platform.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Mac background sync | technical | no | yes | Says little about what the person sees. |
| Native dependencies | technical | no | yes | Actionable. |
| Client API key | neither | no | no | Says App Check is not enforced; it is. |
| Emulator wiring | technical | no | yes | Precise. |
| App Check | technical | no | yes | Precise, with failure modes. |
| Native auth fields on macOS | technical | no | yes | Explains a non-obvious constraint. |
| Power and heat | technical | yes | yes | Short and exact. |

### docs/architecture/diagnostics.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Intro, event log | technical | no | yes | Clear privacy invariant. |
| Debug bundles, state-only sections | technical | no | yes | Reusable schema. |
| The Insights trace | technical | no | unverified | Very dense. |
| Full sections | technical | no | yes | Precise about what leaves. |
| Replay on the Mac | technical | no | unverified | Developer workflow. |
| The console | technical | no | yes | Precise probe catalogue. |

### docs/backup-format.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| Whole doc | technical | no | partly | Byte-exact; the best-shaped tech doc audited. The household list is incomplete and one version line is ambiguous. |

### CLAUDE.md

| Section | Verdict | Short? | Accurate? | Note |
| --- | --- | --- | --- | --- |
| State, how work is done, hard rules, git | technical | no | yes | Process rules for agents, not product docs. |
| Commands and CI | technical | no | yes | Exact and runnable. |
| Architecture | technical | no | partly | A good index; some paragraphs exceed their 1 to 3 lines, and the Train line about the player is stale. |

## Inaccuracies

Each item gives the doc's claim, then what the code does, with evidence.

### Logging, Today and Trends

- (fixed) `app-structure.md`: a one-tap log logs "the habit's default quantity". It always logs 1; there is no per-habit
  default (`lib/writes/log_one.dart:28`).
- (fixed) `app-structure.md`: the list of write methods reads as complete but omits some, for example `fillViceCategory`
  (`lib/writes/tracker_writes.dart:269`) and `deleteDayNote` (`:506`).
- (fixed) `iphone-extras.md`: "Not yet run on a watch, or on a watch simulator" is a status note the code cannot confirm, and
  is likely stale.
- (fixed) `today-and-trends.md` (the shell): the Penchant menu list omits Chapters, shown while its Preview switch is on
  (`lib/homepage.dart:455-462`).
- (fixed) `today-and-trends.md` (Trends): "past four areas the least merged into Other". The code keeps the top three plus
  Other once there are more than four (`lib/data/trend_breakdowns.dart:98-100`).
- (fixed) `today-and-trends.md` (Trends): a day opened from the chart also lists that day's urges, not only the dial and
  tallies (`lib/trends/trends_day.dart:221-235`).
- (fixed) `design.md` (Report): "Settings > Make a report" sits under Privacy and data (`lib/settings.dart:92,411`).
  Imprecise rather than wrong.

### Insights

- (fixed) `insights.md` (Call it): the person guesses "next week's total". The call is for the week that holds today, and can
  be made or changed only on its Monday, until midnight (`lib/call_it/calls.dart:142-150`;
  `lib/call_it/call_it_section.dart:23`).
- (fixed) `insights.md` (Calendar and Reminders): "Like everything in Insights they wait for Health values". Under Preview >
  Mood, the run on the journal alone includes calendar and reminders without Health, as the same doc's streams section
  says.
- (fixed) `insights.md`: the title lists only sources, yet the doc holds Note search, Your year, Chapters and Call it, and never
  documents the core comparisons or the Insights page.
- (fixed) `floors-literature.md` (Active energy row): "the app reads no body mass". Body mass is read for Train
  (`lib/insights/health_source.dart:124`), though not used for that floor.
- (fixed) `floors-literature.md`: the Mood row follows a paragraph with no table header, so it renders outside the table.

### Claude features and the server

- (fixed) `claude-features.md`: the account gate applies "here and in the four features below". Every Claude callable uses it
  now, about ten (`functions/index.js:390-528`).
- (fixed) `claude-features.md`: journal text leaves the device unsealed only in the note reader, the Letter and Train's coach.
  Tidy my tags also sends own-words tag labels (`functions/tag_tidy.js:59-62`), and Ask, the Analyst and Say it send
  habit names, which are sealed everywhere else (`lib/ask/ask_journal_setting.dart:83`).
- (fixed) `ask-and-analyst.md` never states Ask's daily cap of 60 (`functions/index.js:329`).
- (fixed) `ask-and-analyst.md`: Ask uses "Sonnet by default or Haiku". The app's callable never passes a model, so it always
  gets Sonnet (`functions/index.js:468`; `functions/ask_journal.js:117-118`). Only the trial tool uses Haiku.
- (fixed) `server.md`: the stored typical amount feeds only the Day Dial. It also feeds the amount step
  (`lib/widgets/amount_fields.dart:96`), the habit form (`lib/vice_form.dart:1044`), the time dial
  (`lib/widgets/time_dial.dart:543`) and Say it's "Far above your usual" (`lib/say_it/entry_words_page.dart:476-505`).
- (fixed) `server.md` omits that the orphan clean-up counts a missing guest only on a second run at least 20 hours later
  (`functions/cleanup.js:7-9`).
- (fixed) No doc says that the Letter's daily cap and network failures both show "Check your connection"
  (`lib/letter/letter_store.dart:276`; `lib/letter/letter_page.dart:111`), or that Ask's daily cap shows the generic
  "Couldn't read the question just now. Nothing was counted." (`lib/ask/ask_page.dart:115`). Both are user-facing gaps.

### Training and the coach

- (fixed) `docs/fitness/contract.md` is wholly stale. It refers to a safety screen (`gate.dart`), pacing and stop-see-doctor
  verdicts, a paused state and `programmeWeeks(Track)`. None exist: the verdicts are carry on and drop back
  (`lib/train/plan.dart:17`), the state holds only week and lighter week (`plan.dart:19-25`), and
  `programmeWeeks()` takes no track (`lib/train/programme.dart:20`). Setup does not ask weight
  (`lib/train/train_setup.dart:219-257`).
- (fixed) `coach-contract.md:47`: the coach callable has 120 s. It has 360 s (`functions/index.js:443`).
- (fixed) `coach-contract.md:200-201` and `:428-429`: the player Start opens does not use the session engine or raise breaches
  yet. It does (`lib/train/player/session_player.dart:161,221`; `lib/train/player/breach_flow.dart`). CLAUDE.md's
  Train paragraph repeats the claim.
- (fixed) `training.md:590` lists request capabilities only up to train10; the app sends train11 too
  (`lib/train/coach/turn.dart:42-53`). The same doc mentions train11 at line 663.
- (fixed) `coach-contract.md:646`: "about 110 questions". The bank has 112 (`lib/train/coach/intake_bank.dart`).

### Food, kitchen and households

- (fixed) `training.md` (Food page): "Three views. Day, Trends, Saved foods". The Food place has six tabs: Day, Meals,
  Kitchen, Spend, Trends, Saved foods (`lib/train/food/ui/food_page.dart:40-46`).
- (fixed) `coach-kitchen.md` (The coach in a household): buying level and budget "stay each person's own", and one household
  budget "is not built". The household shares food settings (`lib/train/kitchen/food_budget_provider.dart:17-23`;
  `lib/train/coach/actions.dart:2407`), as the doc's own Buying section says.
- (fixed) `coach-kitchen.md` (Children): "Joining does not bring a personal child in". The bring-in reads children
  (`lib/household/household_bring_in.dart:70`).
- (fixed) `coach-food-photos.md` (intro): coach state version 3. It is 6 (`lib/train/coach/coach_state.dart:29`).
- (fixed) `coach-food-photos.md` (The Food page): describes a route reached from Plan's "Eating to match" card. Food is now a
  place in the shell (`lib/train/food/ui/food_page.dart:40-46`; `lib/homepage.dart:150`).
- (fixed) `coach-food-photos.md` (A cooked batch): "no released build sends train10". Master sends it
  (`lib/train/coach/turn.dart:51`) and the server offers the tool (`functions/coach_talk.js:578`).
- (fixed) `household.md` (What is built): the bring-in merge is "not built", and the coach's kitchen writes "do not yet" pass
  the revision. Both are built (`lib/household/household_bring_in.dart:380`;
  `lib/train/coach/kitchen_apply.dart:154,437`).
- (fixed) `household.md` (What Jack would see): the plan shows both people's portions. Not built (no portion display in
  `lib/train/kitchen/ui/meals_page.dart`).
- (fixed) The Meals tab's empty text says "Your coach plans it from Sunday", but no rule makes the coach plan meals unasked
  (`functions/coach/brief.js:715` is the training week). A user-facing promise the app does not keep.

### Mood

- (fixed) `mood.md` (intro) says it covers stage 1's foundation. It also covers stage 2, Apple Health, the coach share and
  notes.
- (fixed) `mood.md` (The record) says strength is absent for a pick on the Watch. The Watch has no mood logging.
- (fixed) `mood.md` lists the "coach asked" and "said it later" sources and the coach prompt kind as if live. Nothing in the
  app or server writes them.
- (fixed) `stage-3.md` 13.3 says the coach's prompt goes in the ledger. No code creates a coach mood prompt (the kind is only
  read: `lib/insights/links/streams_from.dart:30`; `lib/mood/mood_marks.dart:133`).
- (fixed) `docs/design/mood/README.md` says the designs are proposals until Jack answers round 32. He answered on 2026-12-15
  and stages 1 and 2 are built. It does not list the stage 2 and 3 files.
- (fixed) `mood.md`: the placeholder views bullet sits under Notes, and calls the Insights entry a card where it is a row
  (`lib/insights_page.dart:613-618`).
- A code comment on the check-in mood prompt says it lasts "while its block of the window lasts"; the code keeps it
  until the end of the day (`lib/mood/mood_prompts.dart:196`).

### Account, privacy and platform

- (fixed) `sealing-and-backup.md:82` places Backup at Settings > Account > Backup. It is on the main Settings page under
  Privacy and data (`lib/settings.dart:416-421`).
- (fixed) **App copy bug:** the backup page tells the person to find Settings > Account > Recovery key
  (`lib/backup/backup_page.dart:40,58,147`). The row is under Settings > Privacy and data (`lib/settings.dart:422-427`);
  the Account page has no such row.
- **App copy gap:** the backup page says a backup holds habits, entries, day notes, urges and check-ins
  (`lib/backup/backup_page.dart:34-38`). It holds every owned record except coach photos, plus household shelves
  (`lib/account/account.dart:147-170`).
- (fixed) `data-model.md:142`: the logging time zone is not stored. It is stored, sealed, on each entry
  (`lib/data/activity_content.dart:15,68-69`; the same doc's line 13).
- (fixed) `data-model.md:52-53`: habit updates may change only name, unit, archived and category. The rules allow many more,
  including the unit words, cost, currency, the line and the sealed field (`firestore.rules:142`).
- (fixed) `platform.md:35-36`: App Check is not enforced. It is (`platform.md:68`; `functions/index.js:325`).
- (fixed) `backup-format.md:61-63` and `sealing-and-backup.md:148-149` omit household children (and `backup-format.md` omits
  batches) from the backup. All five shelves are carried (`lib/household/household_lifecycle.dart:174`;
  `lib/household/household_remote.dart:20`).
- (fixed) `backup-format.md:74`: "smaller or zero is not a backup" reads as contradicting line 9, since format 1 still opens
  (`lib/backup/backup_file.dart:110`).

## Behaviour no existing doc described

The area pages in this folder now cover each of these. A tech doc may still want them.

- **Logging:** the daily reminder and its Clean day action; the Home Screen Log widget, the Last week widget and the
  Log one Control; Siri's "Log <habit>"; that habits are archived, never deleted; that day notes start only from the
  heavy-day notification; the Mac menu bar's +1, Undo and "What was going on?".
- **Trends and reports:** the habit's line drawn on the Trends chart and the "Over your line" tile; note search's
  100-result cap; the Mac View menu; the export's full file list in one place.
- **Insights:** the core comparisons as the person sees them (day after, amount, time, lines, bedtime part); hours
  after a use; recovery after heavy days; how cutting down is going; level shifts; before-use, pairs, after events
  and urges at entries; Last night against your usual; the saved report; Copy as text; Places' limits; the weekly
  review's contents; how Call it is scored.
- **Claude:** that every switch is per device; when a note is sent and the 10-second fallback; that Tag older notes
  skips day notes; Say it's 50-habit limit; that Ask sends archived habits and Say it does not; that caps reset at
  midnight UTC and are approximate; that the working screen's look is fixed.
- **Training:** what follows week 16; daily early weeks; session layout rules; readiness thresholds; the readiness
  part of a clean week; that the notifications switch also silences the coach; when snacks and "Log a workout done"
  show; the next-morning check's answers; reminder timing.
- **Food:** When you eat's 10-day minimum; the weigh-in notice on by default; weigh-in, spend and name bounds; Food
  Trends' 30-day default; the Tonight card's limits in the household docs.
- **Mood:** the coach share sending with the preview off; picking a check-in pace turning check-ins on; the findings
  estimate's other wordings; the history's "Mood is off on this device"; the wheel's cancel messages; State of Mind
  writing logs from any device; tapping a chosen word to remove it.
- **Account:** the Mac window and Quit behaviour; guest expiry warnings and guest sign-out erasing the journal; the
  password checklist; password reset never revealing an account; profile fields and email change; the key wait page's
  "Still waiting"; how the recovery key is typed; the recovery key's clipboard expiry and Today card; the sync footer
  wording; that crash reporting has no opt-out; the full Settings order.
