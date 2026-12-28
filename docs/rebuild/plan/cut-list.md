# The cut list

**Taken back since:** a habit's usual food or drink, logged with each tap (Jack, 2026-12-27: "keep the habit's usual drink");
habit entries written to Health, deleting an account in the app, and photos the coach can look back at (2026-12-25).

**Approved by Jack with two changes (2026-12-18):** the label reader and nutrition goals stay. This page answers `build-order.md`'s collected question 25: which kept features
make the first Swift build. It ranks every kept row of the feature map by evidence, draws a line, and says what each
cut loses and what still does the job. A cut feature is left out of the build. Its data is not touched, and it can
return in a later build.

Jack's second calls page (2026-12-17) is applied throughout. His design direction of the same day, focused and
intentional, with one purpose per screen and multi-step work as full-window flows, is the reason the line sits where
it does: every feature kept is a flow, a page or a Need to design, and every cut is one fewer.

## 1. How the rows were ranked

Each kept row (Keep, Improve, Merge or Coach in `../feature-map/`) was judged on three things, in this order:

1. **Use.** Did a tester in `../../uat/2026-12-17/` use it, ask for it, hit it as a dead end, or never touch it? The
   rig could not exercise the Watch, widgets, Siri, Live Activities, the camera, Health, Face ID or iCloud
   (UAT README, "Limits of the evidence"). Silence there is not disuse, so no row is cut for silence alone where the
   rig was blind. Each such cut below gives a cost reason as well.
2. **Dependence.** Does a model (the insights engine, the check-in, mood findings), the coach, a safety rule (the milk
   ladder, sealing, recovery, cutover) or another kept feature need it?
3. **Cost.** How much it adds to its milestone in `build-order.md` section 5: new collections, server steps, device
   probes, notifications, Needs.

**The line.** A row is cut when no tester used or wanted it, nothing kept depends on it, and Jack has not kept it. A row
that meets the first two but was untestable is cut only if it also costs a probe, a new system surface or a server
change.

**Rules every cut follows.**

- **Cut the surface, never the data.** The frozen Flutter app keeps writing every collection it writes today. So the
  store, backup, export and account erase still carry every field, cut or not. This caps how far M1 and M9 shrink.
- **A cut is whole** (debt-lessons rule 5). Its Need, its actions, its consent row and its Settings line go with it.
- **Rows are not distinct features.** Some features are mapped in two areas (feature-map README section 2). A cut or a
  keep matches in both: the last-night line (logging 22, insights 5) is cut in both; Tonight, households, the session
  card, Say it, the year, App lock, export and mood findings are kept in both.

## 2. Totals

Five buckets, so each area sums to its row count. "Removed by Jack" means rows his second-page answers took out.
"Later" means rows already outside the first build: the Mac rows (first call 5) and the next insights model. Jack chose (2026-12-18) no
port of today's patterns: findings arrive with the new model, whose milestone `build-order.md` places.

| Area | Rows | Built | Cut here | Removed by Jack | Dropped in the map | Later |
| --- | --- | --- | --- | --- | --- | --- |
| Logging and Today | 50 | 38 | 6 | 2 | 0 | 4 |
| Training and coach | 29 | 27 | 2 | 0 | 0 | 0 |
| Claude features | 14 | 13 | 1 | 0 | 0 | 0 |
| Food and kitchen | 20 | 16 | 4 | 0 | 0 | 0 |
| Insights | 19 | 14 | 4 | 1 | 0 | 0 |
| Mood | 22 | 18 | 2 | 0 | 1 | 1 |
| Trends, history, reports | 35 | 26 | 3 | 0 | 1 | 5 |
| Account, privacy, platform | 22 | 19 | 0 | 1 | 1 | 1 |
| **Total** | **211** | **171** | **22** | **4** | **3** | **11** |

Insights also has 7 sub-rows outside the 211. Of those, 4 are built (the Calendar source, plain descriptions, urge at
entries against check-ins, the weekly card in words), 1 is cut (the experiment notification, with experiments), and
2 are removed by Jack (photo history, and "Show on map", which goes with Places). Reminders and Places, which shared
the Calendar sub-row, are removed by Jack too.

Kept by Jack against this list's first draft (2026-12-18): the label reader (logging 32) and the meal guide's protein and other nutrition goals (food 19). Both are built, in the forms below.

Removed by Jack: guests (account 3) and with them the guest expiry warning (logging 20); the evening "Anything to add
to today?" notification (logging 27); Places (insights 10). Two Jack rows are built in a changed form: the other eight
themes (trends 31) become one light theme, and the standing number (training 18) goes while streaks, owed sessions
and medals stay.

## 3. Each area, ranked

Within each area the kept rows are listed in three tiers, highest first: used or asked for by testers; needed by a
model, the coach or a safety rule; kept for Jack's calls or as cheap glue. The cuts follow.

### Logging and Today (38 built, 6 cut)

- **Used or wanted:** 9 Log fan and one-tap log (seven testers praised it), 17 Today, 19 habit tiles with +1, 10
  Undo bar, 11 amount sheet, 25 urges and "Still there?" (Tom's reason to open the app), 26 the check-in, 13 "What
  was going on?", 46 Trends strip, 48 "What's still in you" (Maya), 16 feelings (the wheel becomes a field and word list, `logging-and-inputs.md` section 5), 23 the Day Dial, 18
  day navigation, 43 the tally flash, 49 offline and refused writes (Tom), 1 first run, 4 habit definition, 45
  session card, 47 Tonight and 44 the day's food line (Jo and Kemi wanted food on Today), 28 one reminders switch
  (Pat), 30 day notes, 50 neutral words with plain counts (Jack's "Both").
- **Needed by a model, the coach or safety:** 6 your line, 8 archive, 15 the note reader's tags (first call 3), 33
  and 34 Say it, now and for earlier days (first call 3), 24 mood petals, 2 the "before you start" note (now the
  consent flow), 3 the first log (the day-1 "Log your first one" Need
  page in the walk-through; first run ends on "You're all set!").
- **Jack's calls or cheap glue:** 32 read a label (kept by Jack, 2026-12-18), 14 a calendar event offered as a
  tag (Jack kept Calendar), 39 and 40 Watch logging
  and complications (first call 5), 35 the Log widget, 37 the Control and 38 Siri "log one" (all three run the same
  log action as the Watch; cheap once it exists).

| Cut | What is lost | What still does the job |
| --- | --- | --- |
| 5 Write to Apple Health. **Back (Jack, 2026-12-25)** | A habit's entries copied into Apple Health | Entries stay in Penchant and its export; Health reads are untouched |
| 7 Usual food or drink. **Back (Jack, 2026-12-27)** | A coffee logged as a habit also adding its nutrients to the day | Log the food too, or tell the coach "a latte", which logs both |
| 22 "Last night" line | Today's line comparing last night's heart rate with the usual | Training's readiness reads the same Health data for anyone who trains; the coach can answer it |
| 29 Heavy-day question | The evening prompt after an above-usual day asking what went on | Day notes, "What was going on?" on each entry, and the check-in; the heavy-day test stays in the engine |
| 31 Night out | A Lock Screen Live Activity counting a night's drinks | One tap from the Watch, the Log widget or the Control |
| 36 Last week widget | A Home Screen widget of last week's totals | The Monday card and the Trends strip |

Two testers (Pat and Tom) found "Ask about heavy days" confusing; no tester used Night out, the Health writes or the
widgets, though the rig could not run the last two. Each costs a system surface: a Live Activity, HealthKit write
types, a widget.

**Read a label stays, streamlined** (logging 32; kept by Jack, 2026-12-18). **The coach's model reads it** (Jack, 2026-12-28: "in
the old app i'd just send the image to the coach ... and it was pretty accurate"), from one photo, taken or chosen. The first build read live video on the phone and moved on at the first figure two frames
agreed on, which made a name of an energy drink's ingredients and a drink's caffeine of what 100 ml held. Unwrapping the curve of a
can (his idea) was tried on a made-up one: with five frames flattened into one the phone read 131 of 137 words against 56, and still
could not say what the drink was, how big or how strong; the coach's model could from one ordinary photo, 18 readings of 18, for
about a cent. It is one full-window flow with three steps:
the camera, then the read result as one confirm page (name, strength or nutrients per 100 g and per serving, and
**Save** as the one primary), then done, back where it started. No separate sheet, no stacked buttons. Jack uses it several times a day, so it ships at M2 from the Log chooser's
"Read a label" row, the habit form's strength line and the amount flow's More; the meal flow's first page and
Food › Foods join with meal logging (`logging-and-inputs.md` section 3; `build-order.md` section 5).

### Training and coach (27 built, 2 cut)

- **Used or wanted:** 6 the player (three testers), 1 setup and 2 the programme (Dan, Alex, Bev), 4 today's session,
  5 the plan, 14 race last time (Alex), 17 progress, 15 the debrief, 24 the coach running the plan (Dan, the one
  case where the coach changed the result), 20, 21 and 25 the coach, its chat and what it can do, 23 the intake
  (Dan asked why it was not part of setup), 27 notifications (Bev), 9 how-tos.
- **Needed by a model, the coach or safety:** 3 readiness, 7 the coach in a session, 8 bounds and breaches, 10 step
  cues, 13 live workout and heart rate on the Watch, 16 heart rate against target, 11 the player on the Lock Screen
  (an outdoor run is done with the phone locked), 26 workouts outside the plan, 28 training settings, 29 private by
  design, 22 talking to the coach (its Siri half goes with Claude 10 below).
- **Jack's calls:** 18 streaks, owed sessions and medals, with no standing number.

| Cut | What is lost | What still does the job |
| --- | --- | --- |
| 12 Watch: scheduled workouts | Sessions appearing in Apple's own Workout app | Penchant's Watch app runs the same session live (13), with heart rate and bounds |
| 19 The standing widget | A Home Screen widget of training standing | Training's progress page: streaks, owed sessions, medals; the standing number itself is gone by Jack's answer |

Dan's Watch badge, asking him to allow sessions on a Watch he did not own, came from the scheduled route. Cutting it
leaves two Watch routes to build and prove, not three.

### Claude features (13 built, 1 cut)

- **Used or wanted:** 8 asking the journal (Rosa, Sam), 9 the deep look (Rosa), 11 the Letter (Ben: "exactly the
  Sunday read"), 12 Say it (Zoe), 7 the weekly words, 1 who may use Claude, 2 the working lines and Stop (Rosa).
- **Kept only because Jack chose them:** 3 suggested tags, 4 a follow-up question on a note, 5 tagging older notes, 6
  tag tidying. No tester reached them; first call 3 names each as an ability of the one coach.
- **Server jobs, unchanged:** 13 monthly summaries; 14 the orphan clean-up, which stays dry (Jack's "Keep it dry").

| Cut | What is lost | What still does the job |
| --- | --- | --- |
| 10 Ask from Siri (and "Tell my coach" from Siri, training 22) | Asking or telling the coach by voice without opening the app | The coach field on every screen, with speech; Siri "log one" stays |

Untestable on the rig, so cut on cost: a Siri phrase that reaches Claude needs the journal key in a background handler
(an M0 probe) and has a high-severity debt item today (a Siri "Tell my coach" ends a running session). The abilities
stay; only the Siri door goes.

### Food and kitchen (16 built, 4 cut)

- **Used or wanted:** 1 logging a meal (Jo, Liam), 5 the day view (Jo), 7 "When you eat" (Kemi), 6 food trends
  (Kemi), 9 the week's meals and 11 shopping (Jo and Jo-2 wanted both), 8 the kitchen (Jo hit it as a dead end; the
  meal plan reads it), 20 what the coach sees of food (Jo-2).
- **Needed by safety or another kept feature:** 17 children, because the milk ladder now changes what the meal plan
  allows (Jack's "Make it act"); 15 households, which the second person uses and which carries the children and the
  shared plan; 16 Tonight; 3 saved foods; 10 "I had this" (the plan's link to the log); 18 weight and the weigh-in.
- **Jack's calls:** 14 food spend, kept small: one "Log a shop" row and a weekly total on the meal plan, no tab; 19
  nutrition goals, the meal guide (Jack kept them "in some capacity"): the protein aim and the guide's other items for
  the person's goal, shown on the Day and used by the planner, built whole as mapped.

| Cut | What is lost | What still does the job |
| --- | --- | --- |
| 2 Photos to the coach. **Back, kept so that it can look again (Jack, 2026-12-25)** | A meal or fridge photo for the coach to read | Type or say the meal; add kitchen items by hand or by talk |
| 4 A cooked batch | Saving a dish cooked once and eaten over days, by portion | A saved food with a portion count |
| 12 Buying level and food budget | A setting that tells the planner to plan cheaper or dearer | Say it while planning ("cheap this week"); spend's weekly total shows the result |
| 13 Cookbook | A list of saved recipes | The meal plan, where dinners can now be added by hand, and saved foods |

Jo saw the photo option and the empty Cookbook and used neither; her blocker was that she could not plan dinners
herself, which the meal plan now fixes. No tester reached batches or the buying level. These four cuts also take out
the meal-photo path and three action families from the food coach's server step; label photos the phone cannot read
still go to the coach on the person's tap.

### Insights (14 built, 4 cut)

- **Used or wanted:** 7 what it costs (Sam), 8 chapters on Patterns (Priya: "Chapters nailed it"), 9 what sets it off
  (Sam), 14 mood, food, training and urges (Marcus), 15 last week (Lena, Sue), 16 Call it (Lena), 17 your year (Ben),
  1 where Insights runs and 4 opening the page (six testers hit the hidden menu), 2 the sources (Sam).
- **Needed by a model:** 3 what Insights reads and when a day starts, 6 how a finding is judged, 19 what leaves the
  device.
- **Jack's calls:** 18 the calendar suggestion when tagging (Calendar kept), the plain descriptions sub-row
  ("description, not a finding"), plain comparison lines, self-logged moods in "mood the day after".

| Cut | What is lost | What still does the job |
| --- | --- | --- |
| 5 Last night against your usual | The finding on last night's heart rate (same feature as logging 22) | Training's readiness; the coach |
| 11 Daylight | Hours of daylight tested as a possible factor | Nothing direct. The catalogue says it "seldom joins"; seasons show on Trends |
| 12 Experiments, with their rule-day notification | Setting a rule for some weeks and getting a kept or missed verdict | Chapters' marked dates show what changed and when; the coach's commitments |
| 13 Copy as text | Copying findings as plain text | The one-page report's share sheet (Gareth's route to his GP) |

No tester used experiments or daylight. Experiments are the costliest Insights row: sealed device files carried by the
cutover handover (spine 3a, decision 19), a Need and a notification, and three actions (`experiment.start`,
`experiment.ruleDay`, `experiment.runOn`).

### Mood (18 built, 2 cut)

- **Used or wanted:** 2 the wheel (Ellie: "the nicest mood logger I've tried"; Ines), built changed: Jack could not find his words in
  the rings, so a field and word list replaces them, 12 the mood history (Ellie), 13
  the Journal (Ellie), 14 its calendar (Ellie hit the placeholder), 15 before and after, merged into findings
  (Marcus, both runs), 18 mood findings (Marcus), 6 mood on the dial (Ellie), 9 prompts at check-ins (Marcus).
- **Needed by a model:** 3 feeling words (ids are permanent), 4 tags merged with triggers, 5 notes in the Journal, 7
  mood with an entry, 8 prompts at habit logs, 10 unanswered prompts, 11 editing, 16 "your notes" through the coach,
  20 the coach's mood share in the one consent, 21 privacy.

| Cut | What is lost | What still does the job |
| --- | --- | --- |
| 17 Month in review | A coach-written month card for mood | The Monday card and the year letter |
| 19 State of Mind | Moods copied into Apple Health | Moods stay in Penchant and its export |

Later: 22, the next insights model. No port of today's patterns comes first (Jack, 2026-12-18); findings arrive
with it.

### Trends, history and reports (26 built, 3 cut)

- **Used or wanted:** 9 and 10 the Trends strip and page (Priya, Sue, Maya), 12 reading the chart (Priya), 14 the
  hour ring and 15 the weekday grid (praised), 16 compare (Priya, Sue), 17 spend and units (Gareth), 18 Health under
  the line (Marcus), 19 what set it off on Trends (Priya, Sam), 22 chapters (Priya), 24 search by words (Rosa), 26
  the report (Gareth), 27 export (Priya-2: "earns its place"), 35 App lock (Nadia), 1 places and 4 Settings.
- **Safety, accessibility or glue:** 29 "Export first" before deleting, 34 reduce motion, 11 your line on the
  chart, 13 open a day from the chart.
- **Jack's calls:** 30 Terminal and Neon, 31 one light theme, 32 light or dark, 33 the themes' decorations, 21 the
  year letter, 28 export columns renamed "habit" with a note.

| Cut | What is lost | What still does the job |
| --- | --- | --- |
| 3 Sync line | A standing "synced" line | The sync pill when something is waiting, and the refused-write banner (logging 49) |
| 23 Chapter names | Naming a chapter ("New job") and syncing the name | Chapters keep their marked dates and figures; a note on the day says the rest |
| 25 Search by meaning | Loose on-device search by meaning | Search by words, and asking the coach, which searches by meaning |

What set it off on Trends (19) is kept, because Priya and Sam used it, but it reads the same engine as Patterns' row,
so the two can no longer disagree (Sam saw them disagree).

Later: 5 to 8 and 20 (the Mac window, menus, quit wait, split view), with the Swift Mac build.

### Account, privacy and platform (19 built, 0 cut)

Nothing is cut here. Every kept row is a safety or cutover row (sign-in, the keys, recovery, backup, export, delete,
offline, App lock, crash reports, "what leaves the device") or is used by Nadia, Chris or Pat. 21 the Watch app
stays by first call 5; 15 households stays with food. Later: 20, the Mac app.

## 4. Kept only because Jack chose them

These rows show no tester use and no model need. Each is built because Jack kept it, not because the ranking would.

- Call it (insights 16): Lena was blocked on a Thursday, so it was never played. Kept with Jack's fixes.
- Food spend (food 14), kept small.
- Children and the milk ladder (food 17), made to act.
- Read a label (logging 32): no tester used it; kept by Jack. Built streamlined.
- Nutrition goals (food 19, the meal guide): the protein aim and the guide's other items, built whole.
- Calendar: as a tag suggestion (logging 14, insights 18) and as an Insights source.
- One light theme (trends 31), beside Terminal and Neon.
- Medals, owed sessions and streaks (training 18).
- The year letter (trends 21, insights 17); Ben wanted it, but his evidence is for the Letter, not the year page.
- Plain descriptions and comparison lines (insights 6 sub-row, logging 50).
- Clean day, which adds the `dayStates` collection.
- From the first five calls: the four Claude abilities no tester reached (Claude 3 to 6); the Watch app and Watch
  logging (account 21, logging 39 and 40), which the rig could not test.

## 5. What shrinks

Each figure is inferred: the share of a milestone's parts in `build-order.md` section 5 that the cuts remove, not a
measured estimate.

| Milestone | What leaves | Shrinks by about |
| --- | --- | --- |
| M1 | The one-time handover, which every build from M1 carries, no longer moves experiments' device files (guests, by Jack's answer, also take out the guest sign-in path) | under 5% |
| M2 | The sync line | under 5% |
| M3 | Nothing | 0 |
| M4 | Health writes for habits and State of Mind, Night out, the Last week widget, the Siri coach phrase | 30% |
| M5 | Nothing | 0 |
| M6 | Experiments and their Need and notification, daylight, the last-night finding and line, the heavy-day question, copy as text, chapter names, search by meaning, the month card. M6 is the new statistics model, not a port of today's patterns (Jack, 2026-12-18) | 25% |
| M7 | Meal photos, the usual food link, batches, the buying level, the Cookbook | 15% |
| M8 | The scheduled-workout route, the standing widget, "Tell my coach" from Siri | 10% |
| M9 | Nothing: erase, backup and export coverage stays whole | 0 |

On the server, the food step (S3) loses meal-photo reading and the batch, cookbook and budget actions; it keeps
reading a label photo the phone could not. No collection
falls away: chapters keep `dateMarkers` for their dates, and the cut features' old data stays readable in backup and
export. M0 keeps its probe of the journal key in a background handler: Jack allowed check-in answers from the Lock
Screen and the Watch (2026-12-18), which need it. The widget-button probe stays.

## 6. What Jack decided

Decided (Jack, 2026-12-18): the line is accepted, with the label reader and nutrition goals moved above it. The
checklist in `build-order.md` section 7 has taken each cut row out of its cell and lists it as "Cut".
