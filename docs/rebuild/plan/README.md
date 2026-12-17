# The rebuild plan

The plan for Penchant's ground-up rebuild in Swift. No Swift goes into the new app until Jack has approved the whole
plan. Evidence and inventory are one level up (`../README.md`, `../feature-map/`); this folder is the design.

This page is the spine: the decisions in force, the shape, the shared vocabulary and the seams between sections. Every
section file follows it. Where a section needs to break it, the section says so and why, and this page is updated in
the same commit.

## 1. Decisions in force

Jack, 2026-12-17, on the first calls page (all five as recommended):

1. **The current Flutter app is frozen.** It gets fixes for breakages and installs only. It stays in use on the Mac and
   on the second person's phone, against the same database and server, until the Swift app replaces it. It is a
   permanent second client for the whole build.
2. **The coach sees everything, after one consent.** "Everything" is the list on that consent screen: habits, food,
   training, mood, notes, Health summaries, calendar busy times, findings. Each area can be unticked; one Privacy page
   changes it later. Every answer says what it read. Places, photos and Reminders were not on the list and are not
   added by this decision.
3. **One coach does every Claude feature.** Ask, the deep look (Analyst), the Letter, Say it, the weekly words, the
   note reader, tag tidying and the training coach become abilities of one conversation. Jack's note: "It doesn't need
   to do everything in a single call to the LLM. It could be, for instance, an initial Haiku/Sonnet routing call to
   different endpoints that provide specialised prompts (and even use different models/effort levels if
   appropriate)." That is a direction, not a spec; `coach-brain.md` designs it.
4. **The phone answers routine chat first; Claude does the thinking.** Logging, undo, opening a page, counts and
   simple lookups are handled on the device, instantly, free, offline. Open-ended requests go to Claude. Each reply
   says which answered.
5. **The first build is iPhone and Watch, iOS and watchOS 26 and later.** The Mac keeps the Flutter app until a Swift
   Mac build follows.

Standing rules that bind the plan (from `CLAUDE.md` and Jack's earlier calls): production data is untouchable; the data
shape stays compatible (optional fields fine, a mandatory one only with a migrator); rules and indexes reach production
only through CI on merge; Claude features are off until consented, refuse guests and unverified emails, and log reason
codes and counts only, never content; nothing read from Health, Calendar or the journal leaves the device except
through the coach consent; device files holding journal content are sealed.

Still open, on the second calls page (17 calls: the 18 questions in `../feature-map/README.md` section 6, less the
Mac question, which the first-build call settled). Sections write on
Claude's lean and mark each place an answer would change with a line starting **Waits on Jack:** naming the question
in words, so a different answer flips one marked place.

## 2. What the app is for, in one paragraph

Penchant is a private journal of habits, food, training and mood that comes to the person. Opening it answers one
question first: what does the app need from me today? That list can be ticked off in seconds, and once it is empty the
person knows nothing they care about will be missed. Everything else is reachable two ways: by asking the coach, which
can do anything the screens can do and shows its results as rich, tappable cards; or by the screens themselves, which
stay free, fast and offline. Notifications exist only for what the models need on time (the check-in) and what the
person scheduled (a session, a coach check-in); never a flood.

## 3. The shape

Four places (Today, History, and Training and Food only for people who chose them), one Log button, one
conversation, and a Settings page opened from Today. Names below are the vocabulary every section uses.

| Name | What it is |
| --- | --- |
| **Today** | The opening place. Top to bottom: **Needs** (the checklist), a short **strip** of the most useful fact today, then **the day** (the Day Dial, habit tiles, meals, the session). |
| **Need** | One row of the checklist. Worked out on the phone by the **Needs engine**. Each Need resolves through one **action** (inline where it can: a tap, a picker; otherwise it opens the place that resolves it). |
| **Log** | One button on every screen. Opens the **Log fan**: habits, urge, mood, food, workout, weight, and "type or say it". Every way of logging, from every surface, goes through one **logging pipeline**. |
| **Coach** | One conversation, raised over the current place from a coach field that sits above the bar on every screen (a tab instead only if Jack chooses it, or if the field fails on a device). Replies carry **cards** from the **message kit**. It reaches every place and performs every **action**. |
| **History** | Trends, each habit's page, Patterns (findings, what changed, experiments), the Journal (notes, search), the year, report and export. |
| **Training** | For people who chose it: the plan, the player, progress. |
| **Food** | For people who chose it: foods, the day's nutrients, kitchen, meal plan, shopping, household. |
| **Settings** | A page opened from Today, not a place in the bar, including the one **consent**, "What leaves the device", and one "Turn off all reminders". |

Navigation (bar, sheets, how places nest) is designed in `today-and-needs.md`; the Coach's place in it is shared with
`coach-kit-and-actions.md`.

## 3a. Decisions made in the consistency pass (Claude, 2026-12-17)

The first drafts of the sections disagreed in thirteen places (`build-order.md` section 10). The decisions below
settle them. Every section follows these; where a section's text still differs, this list wins.

1. **Check-in pace:** off, once or three times a day. No hourly, no six.
2. **The coach's own check-ins:** at most one a day, outside the random check-in budget, never within 30 minutes of a
   random moment. They never take or remove a random moment.
3. **A withdrawn check-in prompt** writes nothing to the server. The phone's sealed prompt file keeps each prompt's
   drawn moment, odds and state for the engine.
4. **When a day turns:** stored day keys stay local midnight, as the data contract requires. A late-night window to
   05:00 is one engine rule, owned by the engine's DayModel, used for "last night", attribution in analyses and food's
   "When you eat". The Flutter app's 04:00 for "When you eat" becomes a named parity difference.
5. **Where the conversation is stored:** new optional keys on `coachMessages`, so the frozen app's inbox shows the
   words within its 4000-byte budget. The rules change ships with its tests. M0 checks on the Mac that a whole-app
   conversation reads acceptably in the frozen app's training inbox; if not, a new collection instead.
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
- **Cutover.** Bundle id, the keychain item, both apps on one phone, and the day the Flutter app is retired are designed
  in `data-sync-and-sealing.md`; the order in `build-order.md`.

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
| `build-order.md` | Repository and CI, test strategy, milestones to the first build on Jack's phone, parity checklist, cutover |

## 8. Rules every section follows

- Design for the person first. Say what they see and do, then how it works.
- Every feature-map verdict in scope is either honoured or overruled with a reason. Cite rows by area and number.
- Every debt-lessons rule that applies is named where the design satisfies it.
- Name what leaves the device for every feature that sends anything.
- No placeholder ships: a feature is in a milestone whole, or it is not in it (rule 5).
- Mark inferred claims as inferred. Cite code by path for what exists today.
- Model ids, Apple frameworks and Firebase behaviour are checked against current documentation, not memory.
