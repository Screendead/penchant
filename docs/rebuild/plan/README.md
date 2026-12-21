# The rebuild plan

The plan for Penchant's ground-up rebuild in Swift. Jack approved it with changes on 2026-12-18; the changes are
applied throughout, and the groundwork has started (`build-order.md` section 5, M0). Evidence and inventory are one level up (`../README.md`, `../feature-map/`); this folder is the design.

This page is the spine: the decisions in force, the shape, the shared vocabulary and the seams between sections. Every
section file follows it. Where a section needs to break it, the section says so and why, and this page is updated in
the same commit.

## 1. Decisions in force

Jack, 2026-12-17, on the first calls page (all five as recommended):

1. **The current Flutter app is frozen.** It gets fixes for breakages and installs only. It stays in use on the Mac and
   on the second person's phone, against the same database and server, until the Swift app replaces it. It is a
   permanent second client for the whole build.
2. **The coach sees everything, after one consent.** "Everything" is the list on that consent screen: habits, food,
   training, mood, notes, Health summaries, calendar (reads busy times only, never titles; adds the meal blocks you
   choose, Jack, 2026-12-18), findings. Each area can be unticked; one Privacy page
   changes it later. Every answer says what it read. Places, photos and Reminders were not on the list, and the app
   does not read them at all (second calls page).
3. **One coach does every Claude feature.** Ask, the deep look (Analyst), the Letter, Say it, the weekly words, the
   note reader, tag tidying and the training coach become abilities of one conversation. Jack's note: "It doesn't need
   to do everything in a single call to the LLM. It could be, for instance, an initial Haiku/Sonnet routing call to
   different endpoints that provide specialised prompts (and even use different models/effort levels if
   appropriate)." That is a direction, not a spec; `coach-brain.md` designs it.
4. **The phone answers routine chat first; Claude does the thinking.** Logging, undo, opening a page, counts and
   simple lookups are handled on the device, instantly, free, offline. Open-ended requests go to Claude. A Claude
   reply says what it read; a phone reply has no footer (Jack, 2026-12-18: "checked on this phone" means nothing to a user).
5. **The first build is iPhone and Watch, iOS and watchOS 26 and later.** The Mac keeps the Flutter app until a Swift
   Mac build follows.

Standing rules that bind the plan (from `CLAUDE.md` and Jack's earlier calls): production data is untouchable; the data
shape stays compatible (optional fields fine, a mandatory one only with a migrator); rules and indexes reach production
only through CI on merge; Claude features are off until consented, refuse unverified emails (and guests, which only the frozen app can make), and log reason
codes and counts only, never content; nothing read from Health, Calendar or the journal leaves the device except
through the coach consent; device files holding journal content are sealed.

Jack, 2026-12-17, on the second calls page (all 17; the 18th, the Mac, was settled by the first-build call): no guest
accounts; three themes (Terminal, Neon and the light theme Paper); a +1 on each habit tile; the evening "Anything to
add to today?" notification dropped; Call it kept, with a Monday Need page, a guess any day that week, a first
score from past weeks and calls in backup; Calendar the only extra source (Reminders, Places and photo history not
read); Insights adds plain descriptions labelled "description, not a finding"; resisted urges as plain counts and
plain comparison lines with real numbers ("4 this week. Usually 3."), with no praise words; self-logged moods counted, adjusted, with
each result saying what counted; "Clean day" saved; the weekly grade and Call it's week wait for the next open;
training's standing number dropped, streaks, owed sessions and medals kept; food spend kept small (a "Log a shop" row
and a weekly total, no tab); the milk ladder step acts on the meal plan (`food-and-household.md` 11a); a 12-month or
"this year" letter; the export's "vice" columns renamed "habit", in the export only, with a note; the server's orphan
clean-up job kept dry. Every section follows these.

Jack, 2026-12-18, on the plan page (every call answered; `build-order.md` lists them):

- **The direction is right, with changes.** Copy: "What you keep" is "What you track" everywhere; first run asks
  "What do you want to track?" and "Add your habits", each with no subtitle, and ends on "You're all set!" with no
  subtitle; the coach consent reads exactly "Enabling lets your coach get to know you better. Your data is retained
  for 30 days by Anthropic before deletion, subject to their terms." Jack: "Stop adding subtitles unless they're
  really needed!" (`themes-and-design.md` 4a). The coach is terse when a short answer will do (`coach-brain.md`).
- **The app opens on Today** (Jack, 2026-12-21, superseding option C, "the app opens in the conversation"): Today is
  the home, an "Ask or tell your coach" row sits above the bar on every place and opens the conversation over the
  window, and Coach is not a place in the bar. What follows is option C as first decided. When something is needed it opens with the Needs walk-through
  already open, each page with "Not now"; otherwise in the conversation, under a short status line for today so far,
  worked out on the phone (`today-and-needs.md` section 1).
- **The cut list is approved with changes** (`cut-list.md`).
- **About a hundred ordinary messages a day; no warm server** ("fast enough as-is"). At most 6 notifications a day;
  check-ins start once a day, rising only when a pattern needs it; check-ins may be answered from the Lock Screen and the Watch.
- **No second app id; no last release of the frozen app.** The new app replaces the old in place on a phone, as soon
  as it covers what Jack uses and never before logging works. Two phones use the old app, Jack's and the second
  person's; both switch when the new app is ready enough. What Jack uses (his answer the same day): habits, the label
  reader, the coach, logging meals and nutrition goals, and training with the Watch, so his phone switches with the
  build that adds food logging and training (`build-order.md` section 5). Hardware checks before then run in a
  throwaway probe app on his phone.
- **The coach in the conversation and the Watch and widgets come in one build**, after logging. Patterns wait for the
  new statistics model.
- **Terminal's licensed face goes into every build Jack makes.** No recovery key is ever revoked.
- **Same project, no new codebase:** the new app is built on the `rebuild` branch of this repository
  (`build-order.md` section 2).

Jack, 2026-12-17, on the design direction: "When you get to the point of being ready to build the app, can you build
cheap placeholders showing the planned UI's shape just in the browser so I can see the direction you're going in and
provide feedback? I'm expecting more full-screen cards/windows on the app, where the user gets walked through multiple
steps (if there are multiple that need to be done) by effectively having the whole window be a multi-page form. Each
individual screen should be avoiding being noisy as much as possible, even if it means there's a lot of negative
space. Focused and intentional is the name of the game." Claude's reading, which every section follows: one purpose
per screen; a task of more than one step is a **flow** (the whole window, one question per page, a quiet progress
mark, Back, a way out, at most one primary button); opening with several Needs walks through them as pages; Today
shows far less, with detail one step away; the coach can hand off to flows; no tile grids, chip rows or long sheets
of controls. The rules are in `themes-and-design.md` section 4a. The browser prototype in `prototype/index.html`
shows the shape and is the reference for it; the static `mockups/` show the earlier, denser design and are
superseded.

## 2. What the app is for, in one paragraph

Penchant is a private journal of habits, food, training and mood that comes to the person. Opening it answers one
question first: what does the app need from me today? That list can be ticked off in seconds, and once it is empty the
person knows nothing they care about will be missed. Everything else is reachable two ways: by asking the coach, which
can do anything the screens can do and shows its results as rich, tappable cards; or by the screens themselves, which
stay free, fast and offline. Notifications exist only for what the models need on time (the check-in) and what the
person scheduled (a session, a coach check-in); never a flood.

## 3. The shape

The conversation, where the app opens, then four places (Today, History, and Training and Food only for people who
chose them), one Log button, and a Settings page opened from Today. Names below are the vocabulary every section uses.

| Name | What it is |
| --- | --- |
| **Today** | One tap away in the bar, with room to breathe; the app opens in the conversation (option C). At most four things: the **Need slot** (the put-off walk-through's card, or the **status line**: a few words on today so far and what is next, worked out on the phone), the Day Dial, the habit rows (each with a +1), and the **strip** when no Need card shows. Meals, the session and the entry list are on **The day**, one tap on the dial. |
| **Need** | One thing the app needs from the person, worked out on the phone by the **Needs engine** and resolved through one **action**. Any on open start the **walk-through**, already open at launch: one Need per full-window page, each with "Not now". Today never lists Need rows. |
| **Flow** | Any task of more than one step: the whole window, one question per page, a quiet progress mark, Back, a way out, at most one primary button. Leaving part-way writes nothing; the last required page's primary is the one write (exceptions in `themes-and-design.md` 4a). Logging, check-ins, set-up, consent, the Monday card, Call it, the weigh-in, training intake and first run are flows. |
| **Log** | One button on every screen. Opens a full-window chooser, "What are you logging?": the person's habits, then "Read a label", then a meal and mood where chosen, and "Something else" (urge, note, workout, weight, a shop, type or say it). Every way of logging, from every surface, goes through one **logging pipeline**. |
| **Coach** | One conversation. Replies carry calm **cards** from the **message kit**, one idea per card; a reply with several decisions hands off to a flow. It reaches every place and performs every **action**. It is the first tab and the place the app opens on (Jack, 2026-12-18). Replies are as short as the question allows. |
| **History** | Trends, each habit's page, Patterns (findings, what changed), the Journal (notes, search), the year, report and export. |
| **Training** | For people who chose it: the plan, the player, progress. |
| **Food** | For people who chose it: foods, the day's nutrients, kitchen, meal plan, shopping, household. |
| **Settings** | A page opened from Today, not a place in the bar, including the one **consent**, "What leaves the device", and one "Turn off all reminders". |

Navigation (bar, sheets, how places nest) is designed in `today-and-needs.md`; the Coach's place in it is shared with
`coach-kit-and-actions.md`.

## 3a. Decisions made in the consistency pass (Claude, 2026-12-17)

The first drafts of the sections disagreed in thirteen places (`build-order.md` section 10). The decisions below
settle them. Every section follows these; where a section's text still differs, this list wins.

1. **Check-in pace:** off, or once a day by default, rising to at most three only when a pattern needs it (Jack,
   2026-12-18). No hourly, no six.
2. **The coach's own check-ins:** at most one a day, outside the random check-in budget, never within 30 minutes of a
   random moment. They never take or remove a random moment.
3. **A withdrawn check-in prompt** writes nothing to the server. The phone's sealed prompt file keeps each prompt's
   drawn moment, odds and state for the engine.
4. **When a day turns:** stored day keys stay local midnight, as the data contract requires. A late-night window to
   05:00 is one engine rule, owned by the engine's DayModel, used for "last night", attribution in analyses and food's
   "When you eat". The Flutter app's 04:00 for "When you eat" becomes a named parity difference.
5. **Where the conversation is stored:** a new sealed collection, `coachThread/{autoId}`, which the frozen app never
   reads (revised in the review pass: the frozen app puts every `coachMessages` turn that has text into each
   `coachTalk` request, `lib/train/coach/talk.dart` and `turn.dart`, so Swift turns stored there would leave from the
   Mac or the second person's phone under the old training switches, phone-tier answers included). Only the weekly
   verdict's paragraph, a Claude-tier training output the frozen app already stores there, is still written to
   `coachMessages`. No `coachMessages` rules change. The same holds for `coachState`, whose `memory`, coach
   check-ins and commitments the frozen request also carries (`turn.dart`): only `talk.train` writes them there; the
   Swift coach's other memory notes, check-ins and commitments live in `accountState`'s sealed envelope, which the
   frozen app ignores. M0 checks that nothing written outside `talk.train` lands in any record a frozen `coachTalk`
   request reads. The frozen app's inbox on the Mac shows only its own turns.
6. **The consent record:** areas and version in plaintext on `accountState`, written only by the owner, read by the
   server, which refuses a request that needs an unticked area. They are switches, not journal content.
7. **"Your reply is ready":** a ninth notification kind only if the M0 probe shows the app stays alive long enough to
   post it locally. Otherwise the reply waits as a strip line. No remote push.
8. **New collections:** `allowances/{uid}`, `shoppingLists/{uid}` and the household shopping shelf join the store's
   table and checklist. Food settings fold into `accountState`'s profile; no `foodSettings` collection.
9. **Action ids:** the catalogue's ids in `coach-kit-and-actions.md` are canonical in every file. The catalogue gains
   the rows other sections named (kitchen, shopping, budget, children, Night out, sessions, opening a place).
10. **The bar:** one custom bar in every theme, drawn by the design system. No dependence on the iOS 26 bottom
    accessory.
11. **Two more sections:** `training.md` (every Training screen outside the player and the session engine, which stay
    in `watch-and-system.md`) and `history-and-settings.md` (Trends views, the report, the Journal, App lock, sign-in
    and account pages, About and Diagnostics).
12. **The Watch's 32-bit slice:** CI builds it for a generic watchOS device; tests run on the arm64 simulator; the
    device run proves the slice.

Added in the review pass (Claude, 2026-12-17). Decisions 13 to 15 are engineering choices with no money, device or
visible product effect, taken off the questions list (the section text already followed each lean). Decisions 16 to
19 settle reviewers' findings of inconsistency between sections; each is visible to the person and stays open to
Jack's veto on the second calls page:

13. **Both apps' daily Claude limits** may be spent by one person while both apps are in use; the frozen callables
    are not edited (`coach-brain.md` section 13).
14. **Apple's on-device model** is not in the first build: the fixed parser ships first, the Apple model in the
    milestone after, behind the same checks (`coach-brain.md` 3.1).
15. **A week of meals is planned one day per step** within the turn, each day shown as it lands and retried alone
    (`food-and-household.md` section 6).
16. **Size and time confirms are not consents.** Decision 2's one consent is the only consent. The Letter's "sends
    about 140 notes and 2,100 entries" line and the deep look's "takes about 30 seconds" line are one-line confirms
    with Send or Go, and the "what I read" footer reports what went. The Calendar row on the consent exists because
    Calendar is kept as an input (Jack, second calls page), stated once in `coach-brain.md` section 9.
17. **One owner per set-up offer.** The Needs engine holds each offer's state (check-ins, the coach consent, Health,
    the Watch, the coach running the plan); every surface reads it. A declined offer is never raised again by the
    app; it appears only when the person asks for the thing that needs it (`today-and-needs.md` section 2).
18. **Needs on open are a walk-through, not rows** (revised for Jack's design direction, section 1, and his
    2026-12-18 answer): any Need opens the app in a full-window walk-through, one per page, Closing first; news (the weekly card) moves to the strip
    (`today-and-needs.md` section 2). Call it's guess is a Monday Need, by Jack's answer on the second calls page, and
    is a page of the Monday card's flow.
19. **Experiments and letters stay sealed device files** in the first build, carried by the cutover handover; no
    `experiments` collection. Experiments are since cut from the first build (`cut-list.md`), so the handover
    carries letters only (`insights-and-models.md` section 5; `data-sync-and-sealing.md` section 9).

## 4. The seams

Five shared mechanisms. Each has one owner section; the others use it and never build a second one (debt-lessons rule
1: one source of truth).

1. **Actions** (owner: `coach-kit-and-actions.md`). Every change the app can make is one typed action: an id, an input
   schema, its checks, its effect through the store, its undo, and its words. Screens, the coach (phone tier and
   Claude tier), Siri and App Intents, widgets, the Watch and Needs all call actions; nothing writes the store any
   other way. Parity is a test, not a hope: every action is reachable from the UI and from the coach, except a short
   named list of security controls that stay UI-only. The server checks the coach's proposed actions against the same
   schemas (`coach_talk_fixture.json` today).
2. **The store** (owner: `data-sync-and-sealing.md`). One Swift data layer over the existing Firestore database:
   typed models, sealing and opening, offline writes that survive a quit (rule 7), schema gates for mixed clients
   (rule 9), and the compatibility checklist in `../keep-data-contract.md` section 10.
3. **Needs** (owner: `today-and-needs.md`). A pure function from the store, the models and the clock to an ordered
   list of Needs. It also decides which Needs may notify. The coach reads the same list; it never keeps its own.
4. **The coach pipeline** (owner: `coach-brain.md`). Phone tier, then a routing call, then a specialist endpoint; one
   daily allowance across all of them; the "what I read" line; the consent; server and device checks.
5. **The design system** (owner: `themes-and-design.md`). Tokens, type, components, motion, Terminal and Neon. Cards
   in the coach are the same components as the screens, so a chart in a reply and a chart on Trends are one view.

## 5. Coexistence with the frozen app

Both apps run against one database and one server for months. Every section respects this:

- **No new mandatory field, no changed meaning of an old one.** A new optional field or collection must pass the
  current production rules, or ship a rules change that the frozen app also survives. Each new field or collection is
  checked against the rules' field sets, `Account.ownedCollections` and `OWNED_COLLECTIONS`, backup, export and
  account erase (`data-sync-and-sealing.md` keeps the list).
- **The server is additive.** Functions deploy to production on merge. The router and specialist endpoints are new
  callables; the existing callables keep serving the frozen build unchanged until it is retired.
- **Mixed households.** One person on the Swift app and the other on the Flutter app must not drop each other's data.
- **Cutover.** One bundle id: the new app replaces the old in place on a phone, reading its keychain item. That, and
  the day the Flutter app is retired, are designed in `data-sync-and-sealing.md`; the order in `build-order.md`.

## 6. Proving the Swift engines equal without copying code

The Swift code is written fresh. Where behaviour must match (sealing, recovery keys, backup, units and day arithmetic,
the statistics, the coach fixtures), equality is proven by **known-answer vectors and fixtures generated from the
current Dart code** and checked by Swift tests. Sealing comes first: a mismatch there makes the journal unreadable.
`../keep-data-contract.md` open question 1 notes that no cross-language vectors exist today.

## 7. Sections

| File | Owner's scope |
| --- | --- |
| `today-and-needs.md` | Today, the Needs engine and every Need, the strip, the day, navigation and places, notifications |
| `coach-brain.md` | The coach pipeline: phone tier, router, specialist endpoints, models and effort, allowance, consent, "what I read", server callables, offline, misroutes |
| `coach-kit-and-actions.md` | The action catalogue and parity, and the message kit: every card and control a reply can show |
| `logging-and-inputs.md` | The logging pipeline and every input: habits, urges, mood, the check-in, food entry, weight, Health, typing and speech |
| `data-sync-and-sealing.md` | The store, sealing, keys, backup, export, erase, households, schema gates, coexistence and cutover |
| `insights-and-models.md` | The statistics engine, findings, experiments, the weekly card, what the models need from the person |
| `themes-and-design.md` | The design system, Terminal and Neon in SwiftUI and Metal, accessibility, motion |
| `watch-and-system.md` | The Watch app, complications, widgets, Live Activities, App Intents and Siri, HealthKit, the training player |
| `food-and-household.md` | Foods, nutrients, kitchen, meal plan, shopping, households, children, the meal guide |
| `training.md` | Training's screens: setup and intake, the programme and start week, the plan, readiness, how-tos, progress, medals and owed sessions, training settings, the coach running the plan |
| `history-and-settings.md` | History's pages (Trends views, each habit's page, the Journal, search, the year, report, export), Settings, App lock, sign-in and account, About and Diagnostics |
| `build-order.md` | The `rebuild` branch and CI, test strategy, milestones, the switch on Jack's phone, kept-feature checklist, cutover |

## 8. Rules every section follows

- Design for the person first. Say what they see and do, then how it works.
- Every feature-map verdict in scope is either honoured or overruled with a reason. Cite rows by area and number.
- Every debt-lessons rule that applies is named where the design satisfies it.
- Name what leaves the device for every feature that sends anything.
- No placeholder ships: a feature is in a milestone whole, or it is not in it (rule 5).
- Mark inferred claims as inferred. Cite code by path for what exists today.
- Model ids, Apple frameworks and Firebase behaviour are checked against current documentation, not memory.
