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

Still open, on the second calls page (17 questions from `../feature-map/README.md` section 6). Sections write on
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

Five places, one button, one conversation. Names below are the vocabulary every section uses.

| Name | What it is |
| --- | --- |
| **Today** | The opening place. Top to bottom: **Needs** (the checklist), a short **strip** of the most useful fact today, then **the day** (the Day Dial, habit tiles, meals, the session). |
| **Need** | One row of the checklist. Worked out on the phone by the **Needs engine**. Each Need resolves through one **action** (inline where it can: a tap, a picker; otherwise it opens the place that resolves it). |
| **Log** | One button on every screen. Opens the **Log fan**: habits, urge, mood, food, workout, weight, and "type or say it". Every way of logging, from every surface, goes through one **logging pipeline**. |
| **Coach** | One conversation, one tap from everywhere. Replies carry **cards** from the **message kit**. It reaches every place and performs every **action**. |
| **History** | Trends, each habit's page, Patterns (findings, what changed, experiments), the Journal (notes, search), the year, report and export. |
| **Training** | For people who chose it: the plan, the player, progress. |
| **Food** | For people who chose it: foods, the day's nutrients, kitchen, meal plan, shopping, household. |
| **Settings** | One page, including the one **consent**, "What leaves the device", and one "Turn off all reminders". |

Navigation (bar, sheets, how places nest) is designed in `today-and-needs.md`; the Coach's place in it is shared with
`coach-kit-and-actions.md`.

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
| `build-order.md` | Repository and CI, test strategy, milestones to the first build on Jack's phone, parity checklist, cutover |

## 8. Rules every section follows

- Design for the person first. Say what they see and do, then how it works.
- Every feature-map verdict in scope is either honoured or overruled with a reason. Cite rows by area and number.
- Every debt-lessons rule that applies is named where the design satisfies it.
- Name what leaves the device for every feature that sends anything.
- No placeholder ships: a feature is in a milestone whole, or it is not in it (rule 5).
- Mark inferred claims as inferred. Cite code by path for what exists today.
- Model ids, Apple frameworks and Firebase behaviour are checked against current documentation, not memory.
