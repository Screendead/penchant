# History and Settings

History's pages (Trends, each habit's page, the Journal and search, mood history, the year's place, the report and
export), Settings as one page, App lock, sign-in and account pages, About and Diagnostics. Follows the spine
(`README.md`, section 3a included). Approved by Jack with the plan on 2026-12-18, his changes applied. Rows are cited as "trends 10", "account 14",
"mood 12" from `../feature-map/`; "rule N" is `../feature-map/debt-lessons.md`; "UAT x" is `../../uat/2026-12-17/x.md`.
Patterns, findings, chapters and the year's cards are `insights-and-models.md`'s; Today and navigation are
`today-and-needs.md`'s; this file places and links them and does not redesign them.

## 1. What the person sees

- **History is a tab** that opens on Trends (2.1), one habit at a time. Under it, rows: the habit's page,
  **Patterns** (`insights-and-models.md`), **Journal** (with search at its top; **Mood** inside), **Look back** (the
  year, letters, marked dates), **Report and export**. Every row is a labelled page pushed inside History, so the bar stays live
  (today-and-needs section 5). Nothing here sits behind a logo menu (trends 2, Drop, honoured there).
- **Every number is complete or says it is not.** A chart never draws from half the data. While a range loads the
  chart shows its frame and "Loading the year"; offline it says how much of the range this phone holds. Priya's
  "51 glasses" against a true 450 (trends 10, UAT priya, priya-2) cannot be shown.
- **A habit's page leads to everything about that habit**: its days, its trend, its patterns, its line, its edits.
- **Settings is one page**, opened from the small round button at the top right of Today. Every non-security row can also be
  changed by asking the coach, which answers with a confirm card holding the changed row. Security rows link only.
- **"What leaves the device" is a real page**, shown when an account is made and at the coach's consent, and the
  coach answers "what do you send?" from the same text (account 22).
- **App lock says "Face ID or passcode"** and does what it says (trends 35, account 14).

## 2. Trends

One page per habit, reached from History › Trends, from a habit's page, from a coach `chart` block (a tap opens Trends
at that block's spec), and from a strip line (today-and-needs section 3). It replaces the sheet over Today, which
closed on over-scroll and killed the tab bar (trends 10, UAT priya, priya-2; today-and-needs section 5).

### 2.1 What the person sees, top to bottom

Trends follows the focused-page rule (`themes-and-design.md` 4a; prototype `#history`). It is History's landing
page: one habit at a time, behind a switch of habit names at the top (with more than three habits, the switch shows
the three most logged and "More"), over the last 30 days. The page shows five things:

1. **One large figure**: the daily average, named once with its basis ("1.8 glasses a day").
2. **One plain line**: "Usually 1.4." with no red or green, never a comparison without its numbers. Plain comparison lines are allowed (Jack,
   2026-12-17); the words and bands come from one function, `plainComparison` (`insights-and-models.md` section 4b),
   so this line, the strip and the Monday card agree.
3. **One chart**: the habit's line, its moving average, the personal line dashed (trends 11). Drag readout, VoiceOver
   adjust and a spoken summary (trends 12, Keep); the readout calls a bucket "this week", never "avg" (trends 10, UAT
   sue, priya-2). A tap on a bucket opens that day read-only, with "Open on Today" (trends 13).
4. **One description**, tagged "description, not a finding" (`insights-and-models.md` section 4a).
5. **Rows leading on**: the habit's page (section 3), Patterns, Journal, and Look back, report and export. The
   detail that used to stack on this page is one step in, on the habit's page and its rows:
   - **More ranges and views**: 90 days, 1 year, **All time** (new; trends 10, UAT priya); day or week buckets (whole
     weeks back from today, as today); the moving average; Count, Spend for a priced habit, Units for a habit with a
     strength, switching the figure and chart together (trends 17, UAT gareth), with one line on what a unit is (UAT
     sue, priya); group choices such as "All alcohol" (trends 16).
   - **Compare**: up to three other habits as thin lines, plus **mood** (daily mean) and **weight** on their own axis
     (UAT marcus major), under the same completeness rule (trends 16, UAT priya-2 major); none on Spend or Units. One
     Health measure dashed under the line (trends 18); before Health is connected its row reads "Connect Health" and
     runs `source.connect {health}`, raising Apple's sheet (`lib/trends/trends_sheet.dart:303`; UAT marcus, marcus-2).
   - **When it happens**: the hour ring and the average week (trends 14, 15), on the range picked. Proposal: drop the
     ring's 90-day cap (`hourProfileMaxDays`, `lib/trends/trends_sheet.dart:276-279`; inferred cheap); if a timing
     run on Jack's journal shows All time is slow, the cap stays and the title states it in the range's own words.
   - **What set it off**: tagged entries per bucket by area, counted in entries, "of 23 tagged entries" (trends 19;
     UAT priya, priya-2).

**Share** sits in the toolbar and makes the one-page report preset to this habit and range (section 6; trends 26;
UAT gareth major).

### 2.2 How it works

- **Every figure comes from the engine's named functions.** Totals, averages, peaks, units, spend, the hour profile,
  the weekday grid and trigger shares are functions in the insights engine package, called by Trends, the habit
  page, the report and the coach's `stat` and `chart` blocks alike (rule 1; `insights-and-models.md` section 2).
  The grep test there covers Trends: no view computes a bucket total.
- **Which day an entry counts on.** The engine's `DayModel` counts an entry before 05:00 to the evening before (spine
  3a.4). `insights-and-models.md` section 13 already has Trends' charts read the day model; extending the rule to
  the habit page and the report is this section's choice. All three use it, so a chart on Trends and the coach's "1.8 a day" are one
  figure. The hour ring and weekday grid stay on wall-clock time, as they plot when things happen. A day opened from
  the chart shows the dial of that evening's day, and its readout names late entries: "4 glasses, 1 after midnight
  counted to this evening". **Named parity difference:** the Flutter app's Trends and report count by calendar day
  (`bucketTotals` in `lib/data/usage_series.dart` uses no late-day rule; `lateDayOf` is used only under
  `lib/insights/` and `lib/mood/`), so during coexistence the Mac's daily figures can differ by late entries. Today's
  habit rows count the dial's calendar day, so a late drink also reads on different days on Today and Trends. Question 1
  asks Jack whether he wants this.
- **Complete or loading.** Trends asks the store for a range read and draws only when the store reports the range
  `complete`. The store owns the signal (seam): a range is complete once a snapshot of its query arrives with
  `metadata.isFromCache == false`, or once the store's own persisted "synced through" mark for that query shape
  covers the range and nothing is pending. Firestore's cache is on by default on Apple platforms and a listener can
  ask for metadata changes to see where a snapshot came from (Firebase, "Access data offline", checked 2026-12-17).
  Offline (the live window unconfirmed for 3 s) and not covered, the page greys what the phone holds under "Syncs
  when you're back online." (Jack, 2026-12-21: no lines about the mechanism). Online and unconfirmed, it shows the
  loading line until the read lands; a read the server refuses is never treated as offline. The cause of Priya's chart (a first snapshot from a part-filled
  cache, `lib/trends/trends_sheet.dart:578-583`) is inferred, not proven, so the M5 device run includes the exact
  sequence she used: open a fresh install, Wine, 30 days to 1 year, day to week (rule 10).
- **Group totals.** A group adds habits only in a shared measure: alcohol in UK units (8 g, the figure Trends and the
  body-load maths use today), caffeine in mg, spend in the person's currency. A habit with no strength set is left
  out of a units group and named under the chart: "Cider has no strength, so it's not in this total". A category
  without a common measure gets compare lines, never a sum of unlike units.
- **One chart component.** The design system's `Chart` (`themes-and-design.md` section 4) draws Trends, the habit
  page, the report's preview and the coach's `chart` block. Swift Charts views carry an audio graph through
  `AXChartDescriptor` (as `coach-kit-and-actions.md` 5.2 records); the spoken summary is a sentence from the engine.
- **The coach.** "Wine this year by week" is a `chart` block with spec `{series:[wine], range:"1y", bucket:"week"}`;
  its tap opens this page at that spec. "Show by weekday" needs the hour ring and grid as block views: the spec gains
  `view: line | hours | weekdays` and `range: "all"` (seam). Nutrient series in a `chart` block open Food's own trend
  page (`food-and-household.md`), which uses the same component; Trends does not grow nutrient pickers (the
  "Food trends inside Trends" merge is honoured as one component, not one page).
- **Selection memory.** Trends keeps the habit, range, bucket and view per device across launches, as today.
- **What leaves the device:** nothing. A Trends answer from the coach's phone tier sends nothing; "Why?" goes to the
  Claude tier under the consent (`coach-brain.md` section 9).

Split view (trends 20) waits for the iPad and Mac builds (decision 5).

## 3. Each habit's page

Opened by a tap on a Today habit row, a Trends name, a coach `link` block or a search result. One page, one route
`Route.habit(id)`, pushed inside whichever place opened it. It follows the focused-page rule:

- **Top:** today's count with a large +1, then the plain line from 2.1, then the week's total, then "3 urges this
  week, 2 passed" in plain words with no praise (Jack, 2026-12-17). Urges never join the habit's totals.
- **Then rows**, each one step in: **The last 30 days** (a small chart that opens Trends; "See all of it" opens All
  time; the "One habit view" merge, UAT priya, priya-2); **Entries** (each opening its edit flow, `entry.edit`,
  `entry.delete`, older days paged in through the store's history query); **Patterns** for this habit and its
  chapters, with its labelled descriptions under its findings (`insights-and-models.md` 4a); **Settings for this
  habit**: Edit (`habit.edit`), Your line (`habit.setLine`), Archive (Usual food, logging 7, is cut: `cut-list.md`)
  (`habit.archive`).
- **Log an urge** (`urge.log`) and **Make a report** (section 6, preset to
  this habit) are rows at the foot (Start a night out is cut with Night out, logging 31). Each is the same action the coach calls (rule 3).

## 4. The Journal and search

### 4.1 What the person sees

- **One Journal of everything the person wrote**: entry notes, day notes, mood notes, urge words and follow-up
  answers, newest first, grouped by day (mood 5 and 13, Merge; the "One Journal of notes" merge; UAT ellie). Chips
  filter by kind. A row opens its own sheet (entry, day note, mood) to read or edit in full.
- **History's search field** searches the Journal by words, and also matches habit names (opens the habit page) and
  dates ("18 November" opens that day). Results group by day with the matched words highlighted, as today
  (`lib/notes/note_search.dart`). It is the one search; Settings and the Mac's Find (later) open it (trends 7, 24).
- **Feelings without a note are found.** Searching "anxious" also finds mood logs whose word is anxious, with no
  note (mood 13; UAT ellie minor: the hint promised this and missed).
- **Locked items** (a document the phone cannot open) are skipped and counted in one line, as today.

### 4.2 How it works

- Word search runs on the phone over opened text: fold case and diacritics, drop stop words, rank by matches, as
  `lib/notes/note_search.dart` does today; the Swift version is checked against fixtures generated from the Dart
  function (spine section 6). Mood words match through the mood vocabulary's names, not stored text, since ids are
  permanent and words are display (`mood.md`).
- The coach's phone tier runs the same function as a `table` block with a query id `journal.search` (rows open the
  note; Rosa's "manager" search, UAT rosa) (trends 24; decision 4).
- **Search by meaning is not rebuilt** (trends 25, Merge, honoured). "Find where I felt trapped" goes to the coach's
  Claude tier. Lost: a meaning search that works offline with no consent. **What leaves the device:** the question,
  and notes only if the Notes area is ticked, listed in the reply's "what I read" line (`coach-brain.md` section 9).
- Chapter names (trends 23) are cut (`cut-list.md`); chapters keep their marked dates (`insights-and-models.md`
  section 6, `marker.add`).

## 5. Mood history

Always in History: mood is a normal part of the app and its Preview switch goes (`logging-and-inputs.md`; mood 1,
account 17, rule 5). Before the first mood log the page says how to log one.

- **Top line in plain words**, from the engine: "Last 2 weeks: anxious 4 times, mostly about work, mostly evenings"
  (mood 12; UAT ellie suggestion).
- **The energy-by-pleasantness map** with a colour key, and a tap on a dot names it (mood 12; UAT ellie major).
- **The month calendar**: each day coloured by its mean pleasantness, a tap opens the day. Built whole in M5 or not at
  all; no "Coming in a later build" (mood 14, Merge into this page; UAT ellie major; rule 5).
- **Each day's logs**, opening the one mood sheet (`mood.edit`, `mood.delete`; mood 11).
- **"Before your habits" and "after your habits"** are `insights-and-models.md`'s cards (mood 12's "after", mood 18;
  UAT marcus major), placed here and on Patterns.
- The coach shows the same summary and map as cards with a link here. **What leaves the device:** nothing from this
  page; the coach's mood reading is under the Mood area of the consent.

## 5a. What's still in you (logging 48, Improve)

**What the person sees.** From the strip's bedtime line (`today-and-needs.md` section 3, rank 5) or a habit's page,
one sheet: the 24 hours around now, one band per habit with a strength (caffeine, alcohol), the slow and fast
clearers' range shaded and the middle as a line, the person's bedtime marked, and one sentence: "At 23:00 about 60 mg
of caffeine is still in you (range 40 to 90)". **What if** adds a pretend coffee or drink at a chosen time and redraws
the band dashed, saving nothing. Bedtime is a `SettingKey` (Settings › Reminders › Check-ins), no longer a Preview
switch. The dial's underlay band is not rebuilt, overruling that part of today's Preview (logging 48 asks for the
view out of Preview, not the band): the band was off by default, took no taps and said nothing to a screen reader,
and the sheet carries the same curves, so the dial keeps one meaning (colour means habits).

**How it works.** The maths sits in the engine package as figure functions (`insights-and-models.md` section 2a),
written fresh from today's arithmetic: caffeine by the Bateman function (absorption 4 an hour, half-lives 3, 5 and 7
hours), alcohol as one pool absorbed over 40 minutes and cleared at 10, 8 and 6 g an hour, an entry's amount from its
own strength else the habit's, entries with none counted in the sentence (`lib/body_load/body_load.dart`;
`docs/architecture/today-and-trends.md`). `ModelOutputs.bodyLoadAtBedtime` carries the bedtime figure to the strip.
**Proof:** a known-answer fixture generated from `lib/body_load/body_load.dart` (a day of mixed entries, a strength
missing, a what-if) checked exactly by Swift tests. **Leaves the device:** nothing. By talk, "if I have a coffee at
3, how much at bedtime?" is a phone-tier lookup over the same function, answered with the sheet as a card.

## 6. Look back, the report and export

### 6.1 Look back

A History row holding the year's cards in season and last year's after it (`insights-and-models.md` section 9), saved
letters (`coach-brain.md`'s Letter ability, `letter` blocks open them), and marked dates with "Mark a date"
(`marker.add`, trends 22 and 23). The year row is always visible here, not only from 1 December, so last year's cards
stay reachable (UAT lena-2: the row sat at the foot of Insights). "Write my year" sits beside the cards (Jack,
2026-12-17: "Yes, add a year"): it opens the Letter's confirm on "this year", with 12 months one tap away; a period
too large for the payload is trimmed from its start and the confirm says from which day.

### 6.2 The one-page report (trends 26, Improve)

**What the person sees.** History › Report and export › Make a report, or Share on Trends or a habit page, or "make a
report for my GP" to the coach (`report.make`, confirm, tap-only). Options: habits (preset from where it was opened),
period **Last 4 weeks** (default), Last 3 months, Last 6 months, Last 12 months, each rolling back from today, never
"calendar month so far" (UAT gareth major: "1 month" was 1 to 17 December and showed 1 dram, not 9). Notes off by
default, as today. The PDF holds:

- a top line in the measure a clinician uses: "3.2 units a week over the last 4 weeks" for a strength habit, else
  "2.1 a day";
- totals, average, peak and the personal line, the week table in counts and units, the hour profile;
- a month grid where a day with none reads "none" in a calm shade, not black "none logged" (UAT gareth minor);
- locked items counted and left out, as today (`docs/architecture/design.md`, Report).

Preview, then Share. The page says once that a shared file is outside the encryption for good, as today.

**How it works.** Figures from the engine's functions (rule 1). The report reads a complete range (2.2): offline and
not covered, it refuses with "This phone doesn't have all of those weeks yet" rather than a low figure. The PDF is
drawn on the phone from SwiftUI page views through `ImageRenderer.render(rasterizationScale:renderer:)` into a PDF
`CGContext`, one page per call (Apple, ImageRenderer, iOS 16+, checked 2026-12-17); A4, or Letter in the regions the
Flutter app lists. The file is written to a temporary folder, handed to the share sheet as a URL and the folder is
emptied when the sheet answers, as today. Black on white, theme-independent. **What leaves the device:** the PDF,
only by the person's tap in the share sheet.

**Copy as text (insights 13, Merge).** Patterns' "Copy as text" is not rebuilt as its own control: the report and
export are the one share path, and a pattern's card offers **Share** (its plain sentence and numbers as text through
the share sheet); asked "send me that as text", the coach's reply carries the same text in a `text` block the person
can copy. Nothing leaves except by the share sheet.

### 6.3 Export (trends 27, account 12, Improve)

**What the person sees.** History › Report and export › Export my data (Settings › Your data links to the same route),
or a coach card with one button (`export.start`, confirm, tap-only). Progress in words: "Writing entries (2 of 5
files)", then the share sheet, then "Saved 5 files" or "Not saved" from the sheet's answer (UAT priya, priya-2: a
silent 15-second spinner, no confirmation).

**How it works.** The store's export (`data-sync-and-sealing.md` section 10): reads with `FirestoreSource.server`,
which errors offline instead of falling back to the cache (Firebase reference, checked 2026-12-17), so an export is
never partial; each file and photo streamed to disk (rule 7). This section owns the progress and the words. The
CSV's unit column uses the unit word the app shows ("cups", not "drink", UAT priya-2), from the same unit table the
screens use (rule 1). Export first stays on account deletion (trends 29).

**Columns say "habit"** (Jack, 2026-12-17: "Rename in the new app"; trends 28 and account 12). The Swift app's
export names its columns `habit`, `habitID`, `habitName` and so on wherever the frozen app's say `vice`, from one
column table. This changes the export only: Firestore field names, document shapes and the frozen app's own export
are untouched. Each CSV keeps one clean header row so spreadsheets still open it; the note lives beside it:
`about-this-export.txt` in the export says "Columns named vice in exports from older versions of Penchant are named
habit here; the data is the same", with the old-to-new name table, and the JSON export carries the same note and table
under a top-level `note` key. A test checks that every renamed column is in the table and that no `vice` survives in
any header.

## 7. Settings

### 7.1 The page

Opened from the small round button at Today's top right (today-and-needs section 5). One page of eight rows, each
a title only, with no caption (`themes-and-design.md` 4a); everything else is one step in (prototype `#settings`).
Household shows only with Food. Each row and each page inside is a
`Route` constant, and every `SettingKey` names its row (coach-kit 3.6).

| Row | One step in | Designed in |
| --- | --- | --- |
| You | Verified state, Sign in with Apple linked, Units, App lock ("Face ID or passcode"), Sign out, Delete account | here, 8 and 9 |
| Privacy | The consent, What leaves the device, Claude today (the allowance band), What your coach remembers | `coach-brain.md` 8 and 9; here, 7.2 |
| Reminders | Turn off all reminders, one line per notification ("Off", never a time when off), check-ins (off, or once a day rising to three when a pattern needs it; window; mood prompts) | `today-and-needs.md` 6; `logging-and-inputs.md` 7 |
| Appearance | Terminal, Neon, Paper; reduce motion (trends 34) | `themes-and-design.md` |
| What you track | Each habit (its page), Add a habit (`habit.create`), archived habits; Training and Food settings, or "Add Training", "Add Food" | here, 3; `training.md`; `food-and-household.md` |
| Household | Dinner time (one time for the household, set in the first plan), pairing, members, what you share (calendar evening busy times among the switches), leave | `food-and-household.md` 6 and 10 |
| Your data | Recovery key ("Saved" once saved), Backup and restore, Export my data | `data-sync-and-sealing.md` 5 and 10; here, 6.3 |
| About | Licences, Diagnostics | here, 10 |

There is no Preview section (account 17, Drop, honoured; rule 5). "Make a report" leaves Privacy for History (account
16, trends 4; UAT gareth "I'd never have thought to look under privacy"). Every Claude and coach switch is in
Privacy, not under Training (trends 4, account 16; `../today-coach-reach.md:542-543`).

**By talk.** Every non-security row is a `SettingKey` changed by `setting.set`, `reminders.allOff`, `checkIns.set`,
`moodPrompts.set` or `consent.narrow`, each with a confirm card showing the changed row (account 16). Rows in
Account, Your data's keys and backups, Household pairing, App lock and widening the consent are UI-only; the coach
answers with a `link` block to the row (coach-kit section 4).

Appearance lists three themes: Terminal, Neon and Paper, the one light theme (Jack, 2026-12-17). The other seven are
not built; a stored theme id the Swift app does not know reads as Paper (`themes-and-design.md`).

### 7.2 What leaves the device (account 22, Improve)

**What the person sees.** A page in plain words, one short block per path, each with what goes, who can read it and
how to stop it:

- **Your account's server copy:** content sealed so only your devices open it; readable by the server: who owns each
  record, when, which habit and how much (`data-sync-and-sealing.md` section 11).
- **Claude, through the coach:** only the areas ticked, only for questions the phone cannot answer, each answer saying
  what it read; the last twenty "what I read" lines listed under it (`coach-brain.md` section 9).
- **The consent record itself:** which areas are ticked, stored in plaintext so the server can refuse what is not
  allowed (spine 3a.6; `data-sync-and-sealing.md` section 11).
- **The older app's coach:** while the older Penchant app is still in use, its coach sends what you log there to
  Claude when you use it: meals, kitchen, meal plans, household summaries, food spend and weigh-ins
  (`coach-brain.md` section 13).
- **Your household:** what the other member's phone receives (`food-and-household.md`), including, with the
  household calendar switch on, this phone's evening busy spans (start and end only, never titles), sealed under the
  household key so the server cannot read them. Meal blocks Penchant adds to your calendar carry the dish name in
  their title and leave with whatever syncs that calendar.
- **Apple Health:** what is read stays here; what is written back, behind which switch (`watch-and-system.md`
  section 10).
- **Crash reports:** the error's type and where it happened, never what you typed (account 19).
- **Only when you tap Share:** reports, exports, backup files, debug bundles.

**How it works.** One text source, a table of paths in the app's strings, assembled from the lines each owning section
wrote. Three readers: this page, the two-line summary on the account-creation page (9.1), the consent sheet's footer
link; and the coach's phone tier answers "what do you send?" by quoting the same rows with a `link` block here (rule
1). A test fails if a path that sends data (a callable, a share sheet, the household writer, Crashlytics) has no row
here (inferred enforceable by listing those call sites in the registry the actions module already keeps).

## 8. App lock (trends 35, account 14, Improve)

**What the person sees.** Settings › You › App lock: "Ask for Face ID or your passcode when Penchant opens". Under it one
line: "Without Face ID, your iPhone passcode is asked instead. Widgets, your Watch and Siri still show and log your
tallies." Turning it on runs one check first and turns on only if it passes (as today). On: the app locks at launch
and after one minute away; the app switcher shows a plain cover; the lock screen asks once by itself, then waits for
its button.

**How it works.**
- LocalAuthentication's `.deviceOwnerAuthentication` policy: biometry first if available and enrolled, else the
  passcode (Apple, LAPolicy, checked 2026-12-17). That is exactly the label; Nadia's rig had no Face ID, so it asked
  for the passcode under a Face ID label (UAT nadia, nadia-2 major).
- No passcode on the phone: the switch cannot be turned on and says why. If the passcode is removed later, the next
  open turns the lock off and says so in a strip line (rule 6), instead of opening silently as today.
- The cover is a view above the root, mounted before the first frame from a per-device setting read at launch, so a
  locked journal never flashes (as `docs/architecture/design.md` describes today). The scene's inactive state draws
  the switcher cover; the system's own auth sheet does not start the one-minute clock.
- **Outside the app while locked** (inferred; `watch-and-system.md` does not say, seam): widgets, Controls, the Watch and log intents keep working through the actions
  module (they show tallies, never notes); a notification tap, a link or an intent that opens the app lands behind
  the lock and continues after it. The coach cannot turn the lock on or off: UI-only, per `coach-kit-and-actions.md`
  section 4, which overrules trends 35's "coach may turn it on" for one rule across security controls.
- Proven on a phone with Face ID and on one without, in M9 (rule 10; `tech-debt/unverified-on-device/
  live-activity-app-lock-and-sharing.md`).

## 9. Sign-in and account

### 9.1 Sign-in (account 1, 2; Improve, Keep)

**What the person sees.** The first page of first run (`logging-and-inputs.md` 1a): **Sign in with Apple** the
primary, "Use email instead" the quiet secondary, which opens its own page of email and password with the live
password checklist (praised, UAT nadia-2) and errors that never reveal whether an account exists. Like every first-run page it is a title and its controls, with
no subtitle (`logging-and-inputs.md` 1a); what is sealed and what the server sees is in Settings › Privacy › What
leaves the device (UAT nadia-2). Never "private to your account" to someone who has none
(`lib/onboarding/presets.dart:40`). "Forgot password" sends a reset link and always
says "If an account uses this email, a link is on its way" (account 2, Keep).

**How it works.** Firebase Auth's Apple and email providers. The second-empty-account check (rule 12) and the journal
key arriving or the recovery key typed are the store's (`data-sync-and-sealing.md` section 5); this page only shows
their words. No Need exists before sign-in; the coach does not exist before sign-in (account 1).

There are no guest accounts (Jack, 2026-12-17; account 3). There is no "Start without an account" and no anonymous
sign-in. A frozen-app guest whose journal reaches the Swift app (an in-place upgrade on a phone that was signed in
anonymously) sees one full-screen step before anything else: "Keep this journal: add Sign in with Apple or an email".
It links the provider to the same account, so nothing moves and the uid stays (Firebase Auth account linking); the
app opens only once linked. "Start fresh instead" signs out, leaving the guest's sealed data to the server's dry
orphan job (`data-sync-and-sealing.md` section 10).

### 9.2 Account page (account 4, Improve; 5 and 6, Keep)

- Name, email, "Verified" or **Verify**; change email (re-verify first); link Sign in with Apple. The photo address
  field goes (UAT nadia-2).
- **Sign out** asks once, "Sign out? Unsent entries are sent first." (account 5; UAT nadia-2 found it instant), then
  the store's wait-and-wipe.
- **Delete account**: Export first offered, prove identity, then the store's erase (`data-sync-and-sealing.md`
  section 10). For an Apple account, Firebase holds no Apple token, so the person signs in with Apple again and the
  app revokes the token with its authorisation code before deleting (Firebase, "Authenticate using Apple", checked
  2026-12-17); the Flutter app does this today (`lib/account/account.dart:445`). The erase intent includes it (seam).
- The coach's "needs a verified account" card links here (account 4; `coach-brain.md` gate table). All of this page is
  UI-only.

## 10. About and Diagnostics (account 18, Improve)

**What the person sees.** About: version and build, licences (the OFL fonts travel with their licence,
`themes-and-design.md`), Diagnostics. Diagnostics: "What happened recently" (the event log, filterable by area,
newest 200) and **Send a debug bundle**, State only by default, with Full behind its own plain warning ("everything,
unencrypted, for your own Mac"). When a coach turn or a write fails, the reply offers "Send a debug bundle" as a
button (`diagnostics.bundle`, state-only, tap-only); Full is UI-only (coach-kit section 4).

**How it works.** The Swift event log keeps today's rules (`docs/architecture/diagnostics.md`): codes from one enum
with an area and a wire name; values restricted to bools, numbers, durations, enums, ids and reason codes, so no
sentence fits; two rings (2,000 events, 300 timings) kept 14 days; a sealed device file attached once the key loads;
forgotten at sign-out and deletion. The bundle keeps `schemaVersion` 1 and the section names where a section means the
same, so `tools/debug-bundle/` keeps replaying; new sections join the one registry. Bundles are written to a temporary
folder and shared from it, emptied when the sheet answers.

**The console and the "Claude working" page** exist only in builds compiled with a developer flag (Jack's own
installs), never behind a runtime switch, and never in a build anyone else gets: account 18 asks to hide them, and
account 17 and rule 5 forbid preview switches in a release build; a compile-time flag satisfies both. Inferred: Jack's
device installs can carry that flag; the build-order owner confirms how installs are configured.

**What leaves the device:** a bundle, only by the owner's tap in the share sheet.

## 11. Verdicts in scope

| Row | Verdict | Here |
| --- | --- | --- |
| trends 2, 3, 9 | Drop, Improve | Honoured in `today-and-needs.md` (logo menu gone; the sync line is cut, `cut-list.md`, and the sync pill and comparison line are strip lines) |
| trends 4, account 16 | Improve | Honoured, 7.1 |
| trends 5 to 8, 20, account 20 | Keep | Wait for the Mac and iPad builds (decision 5) |
| trends 10, 16, 17, 19 | Improve | Honoured, 2.1 and 2.2 (complete or loading, All time, group totals, the figure follows the view, labelled axis) |
| trends 11, 12, 13 | Keep | Honoured, 2.1 |
| trends 14, 15 | Improve | Honoured: follow the range, or say the cap in the range's words |
| trends 18 | Improve | Honoured: the chip connects |
| trends 21, 22 | Merge, Improve | Placed in Look back; designed in `insights-and-models.md` |
| trends 23 | Improve | Honoured through marked dates (`insights-and-models.md`, store) |
| trends 24, 25 | Improve, Merge | Honoured, 4 |
| trends 26, 27, 29 | Improve, Improve, Keep | Honoured, 6.2 and 6.3 |
| trends 28, account 12 (columns) | Jack | Renamed to "habit" in the export only, with a note (Jack, 2026-12-17), 6.3 |
| trends 30 to 34 | Keep, Jack, Keep, Improve, Keep | `themes-and-design.md`; Appearance rows here |
| trends 35 | Improve | Overruled in part: no coach action (coach-kit section 4); the rest honoured, 8 |
| account 1, 2, 4, 5, 6, 14, 18, 22 | Improve, Keep, Improve, Keep, Keep, Improve, Improve, Improve | Honoured, 7 to 10 |
| account 3 | Jack | No guest accounts (Jack, 2026-12-17), 9.1 |
| account 17 | Drop | Honoured, 7.1 |
| mood 5, 11, 12, 13, 14 | Merge, Improve, Improve, Merge, Merge | Honoured, 4 and 5 |

## 12. Debt-lessons rules this section satisfies

- **1. One source of truth.** Every figure from the engine's functions; one chart component for Trends, habit pages,
  the report and coach cards; one "What leaves the device" text; one unit table for screens and export.
- **2. Links by id.** Habit pages, search results and chart taps open records by id; a missing record says so.
- **3. Coach is the same actions.** Every change on these pages is a catalogue action; the coach's search is the same
  function.
- **5. No placeholders.** No Preview section; the mood calendar is built whole or absent; developer pages are compiled
  out of distributed builds.
- **6. Words match the state.** Reminder rows say Off; App lock says what it asks for; the report names its period;
  every place named in copy is a route constant.
- **7. Durable writes, streamed exports.** Export and report stream to disk.
- **10. Seen on a device.** App lock, sharing, Priya's Trends sequence and the export run on a phone before done.
- **12. Account edge cases.** Second empty account, Apple token revoked on delete.

## Seams I assumed

- **Store (`data-sync-and-sealing.md`; now in its sections 3, 4 and 10):** a range read that reports `loading`, `complete` or `partial(coveredFrom)`,
  backed by server-confirmed snapshots and a persisted "synced through" mark per query shape; a paged per-habit
  history query; Apple token revocation inside the erase intent; export progress events (file n of m) and the share
  sheet's answer passed back; the consent record in plaintext on `accountState` per spine 3a.6.
- **Actions (`coach-kit-and-actions.md`; done in the review pass):**
  - the `chart` block's spec gains `view: line | hours | weekdays`, `range: "all"`, group series (`category`), and
    mood and weight as compare series;
  - a `table` query id `journal.search`;
  - route names: the catalogue's "Settings › Privacy and data › Export" becomes History › Report and export (Settings
    › Your data links there); "History › Chapters" for `marker.add` becomes History › Look back and Patterns.
- **Coach pipeline (`coach-brain.md`; done):** its Settings paths name the rows of Settings › Privacy; the phone tier answers "what do you send?" from the 7.2 text table.
- **Insights (`insights-and-models.md`):** named functions for range totals, averages, peaks, units, spend, group
  totals in a shared measure, the hour profile over any range, the weekday grid and trigger shares, all on the
  `DayModel`; the mood two-week summary sentence; "after your habits".
- **Needs (`today-and-needs.md`):** a strip line when App lock turned itself off; `Route.habit(id)` pushed in either
  place.
- **Design system (`themes-and-design.md`):** the report's page views as black-on-white components outside the
  themes.
- **Navigation (`today-and-needs.md` section 5's nesting table):** History's root gains a Mood row; Settings gains
  Check-ins, Your data, Household and Units sections beside the ones it lists.
- **System surfaces (`watch-and-system.md`):** widgets, Controls, the Watch and log intents keep working while App
  lock is on and show tallies only; an app-opening intent lands behind the lock.
- **"What's still in you"** is now owned here: section 5a.
- **Build order:** Settings, Reminders and the account Needs in M2; sign-in in M1; What leaves the device in M3;
  Trends, habit pages, Journal, mood history and the report in M5; account page, export, App lock and About in M9, as
  `build-order.md` already lists. A compile-time developer flag for Jack's installs.

## Questions for Jack

None open. These two were not put to Jack on their own and stand on the lean with the plan's approval (2026-12-18);
he can change either:

1. **Should a drink at 01:00 count to the evening before on Trends and the report?** Today Trends and the report count
   by calendar day, while Patterns counts anything before 05:00 to the evening before, so the same night can read
   differently on two screens, and the coach's "1.8 a day" may not match the chart. Option A: Trends, the habit page,
   the report and the coach count late drinks to the evening (one figure on every chart; Today's habit rows still follow
   the dial's calendar day, and the Flutter app on the Mac shows slightly different daily totals for late nights
   until it is retired). Option B: Trends and the report keep calendar days (matches Today's habit rows and the Flutter
   app; the coach's figures and Patterns can disagree with the charts by late entries). Lean: A. If you do nothing:
   A.
2. **While App lock is on, should widgets and the Watch keep showing habit names and tallies?** Today they do, and the
   lock covers only the app. Option A: keep them, and say so plainly under the switch (no extra work; anyone holding
   the phone sees tallies on the Lock Screen). Option B: with App lock on, widgets and the Watch show neutral counts
   with no habit names (more private; logging from the wrist gets harder to read). Lean: A for the first build, with
   the plain sentence, since a neutral widget is already a parked idea. If you do nothing: A.
