# Today and the Needs engine

**Approved by Jack with changes on 2026-12-18.** This section follows the spine (`README.md`) and owns seam 3 (Needs). It
covers Today, every Need, the strip, the day, navigation and places, and the whole notification policy.

Citations: "logging 19" is row 19 of `../feature-map/logging-and-today.md`; likewise training, insights, mood, food,
trends, account and claude for the other area maps. "needs §3" is a section of `../feature-map/what-the-app-needs.md`.
"merge table" is section 3 of `../feature-map/README.md`. "Question 5" is a question in section 6 of that page.
"Rule 6" is a rule in `../feature-map/debt-lessons.md`. Tester names link to `../../uat/2026-12-17/`.

## 1. What the person sees

Penchant follows Jack's design direction (spine section 1): one purpose per screen, generous negative space, detail
one step away. The prototype (`prototype/index.html`) shows this section's shape: `#launch/three`, `#launch/one` and
`#launch/none` open the app with three, one or no Needs; `#open/0` to `/5` is the walk-through (the cover, the
morning check, the check-in's urge, its mood field at `/3` and words at `/4`, the recovery key at `/5`), each page
with Not now; `#today/*` is Today.

**Where the app opens** (Jack, 2026-12-18, option C: the app opens in the conversation). Superseded on 2026-12-21: the app
opens on Today, the walk-through over it when something is needed, and the conversation opens from the coach row above
the bar.

- **When something is needed**, the app opens with the **walk-through** already open, so nothing is put off by
  default: a full-window flow, one Need per page, Closing first, each a flow page (`themes-and-design.md` 4a). With
  two or more Needs a cover says "3 things today" with `Start`; with one, its page opens directly. A Need that takes
  two inputs (the check-in: urge, then mood) is two pages under one progress step. The last page lands in the
  conversation.
- **"Not now"** is on every page. It closes the walk-through and lands in the conversation, whose first card is
  "2 things left" with `Start`, so the person can return from there. The rule for opening it again unasked: the
  walk-through opens at launch again at the next open at least two hours later, or at the next open after a new
  Closing Need appears, whichever is first. A Need answered elsewhere (the Watch, a notification) leaves it at once.
- **When nothing is needed**, the app opens in the conversation. Its top line is the **status line** for today so
  far (below). Today is one tap away in the bar.
- **At M1**, before the conversation and the Needs engine exist (`build-order.md`), the app opens on Today with no
  walk-through.

**The status line.** A few words at most, computed on the phone from the store with no Claude call. It never
praises (logging 50) and never states a finding. It is two parts, the second optional:

1. *The day so far*, the first that holds: a session done today, "Session done."; nothing logged today, "Nothing
   logged yet."; otherwise one habit's count in plain numbers: the habit furthest from its usual by now, else the one
   logged last. "3 vapes." with "Usually 4 by now." after it when the usual by now differs from the count.
   "Usually N by now" is the engine's `usualByNow` (`insights-and-models.md`, beside `usual`), never computed here.
   Never "on your usual", "above usual" or any comparison without its numbers (Jack's copy rules,
   `themes-and-design.md` 4a).
2. *What is next today*, the soonest scheduled moment still ahead (a session, a check-in window, a planned meal),
   as "Session at 18:00." or "Check-in before 21:00."; absent when nothing is scheduled.

Examples: "Nothing logged yet. Session at 18:00." "3 vapes. Usually 4 by now." "2 glasses of wine. Usually 1 by
now. Check-in before 21:00." "Session done." The same line shows in Today's Need slot when nothing is needed, on the Watch's Today glance and in
the "Next on your list" widget.

**Today** shows at most four things, top to bottom:

1. **The Need slot.** "2 things left" with `Start` while a walk-through is put off, or the status line. Never a list.
2. **The Day Dial.** A tap opens **The day** (section 4).
3. **The habit rows.** Full-width: mark, name, the day's count, +1. No tile grid, sparkline or unit text.
4. **The strip.** At most one line, the most useful fact today, shown only when no Need card is. It asks nothing.

Every row of the Need table (section 2) is a page of the walk-through, and its "Answered inline by" column is that
page's content. A page whose answer is a choice has no primary: tapping the answer advances.

Settings opens from a small round button at Today's top right. There is no day-switcher on Today; other days are
reached through The day and History.

### The most important second of the day: 07:00, three times

These three screens are fixtures for the engine's tests. Each uses only what the engine can honestly know by then.

**Day 1.** Signed up last night, chose habits only, picked Coffee and Wine, logged nothing.

| Part | Shows |
| --- | --- |
| Walk-through | One page, open at launch: "Log your first one." with `+1 Coffee` primary and the Log chooser one tap away. Nothing else: no key, no Health, no check-in offer, no training prompt (logging 3, logging 45; [zoe](../../uat/2026-12-17/zoe.md)). |
| Strip | Absent: nothing is logged, so there is nothing to count yet. |
| The conversation | Where the page lands: the status line "Nothing logged yet." |
| The day | On Today: the dial, empty, its hand at 07:00, with the kept words "A clear day so far" (logging 17). Two habit rows at 0, each with a +1. |
| Bar | Coach, Today, History, and the Log button. No Training or Food tab. |

The one consent was asked in first run (`logging-and-inputs.md` section 1a), so nothing else is asked on day 1. A
person who chose "Not now" there is not asked again by Today (decision 17).

**The first week.** Set-up rows come one at a time, and a new one no sooner than the day after the last was answered
or put away. The order: "Verify your email" if the consent was given in first run;
"Start check-ins" on day 3, or the moment the person asks something that needs them; "Connect Health" when a model or
the plan first waits for it; the recovery key on day 7. Until day 14 the strip counts toward the first patterns
(section 3, rank 7). Nothing in the first week notifies unless the person said yes to a check-in or a session time.

**Day 10.** Habits and Training. Check-ins on since day 3. A session done yesterday evening. A Watch, so Health holds
past nights. Recovery key not yet saved.

| Part | Shows |
| --- | --- |
| Walk-through | Cover "2 things today", then 1. "How do you feel this morning?", the plan's answers as one-tap choices (asked 12 to 48 hours after a session). 2. "Save your recovery key. It is the only way back in if you lose this phone." with `Save it` and `Later` (shown from 7 days after the first entry). Lands in the conversation on "Nothing logged yet. Session at 18:00." |
| Strip | "Patterns need 14 days with a check-in. You have 6.", a count against a threshold, never a finding (rule 11). The last-night line is cut (`cut-list.md`, approved 2026-12-18). |
| Today | The dial with the session marked in ink on the rim at 18:00, and the habit rows. |

Not on this screen, and why: no check-in row, because the window opens at 09:00 and a check-in is a Need only inside
its 60 minutes; no heavy-day question, which is cut (`cut-list.md`, approved 2026-12-18). No
session page: a session timed later today is the "next" line and its mark on the dial, and becomes a Need (a card with
`Start`) only from an hour before its time; it replaces the old Start, Mark done, Not today row at 07:00. A session
later today stays out of the morning walk-through (the plan's lean, approved with it on 2026-12-18). The prototype's clock is 09:12; at 07:00 this fixture holds the two pages above.

**Day 100, a Monday.** Habits, Training, Food. Coach consent given. Sunday was a heavy day.

| Part | Shows |
| --- | --- |
| Walk-through | Cover "3 things today", then in the engine's order: 1. "Today: lower body, 40 min, 07:30" with `Start` (within the hour). 2. "Weigh-in", a large stepper on last week's figure, `Skip this week` as the quiet secondary. 3. "Save a backup", the monthly backup, a set-up Need that joins because the walk-through held fewer than three. Call it's guess is due too; it is a page of the Monday card's flow, opened from the strip. The heavy-day question after Sunday is cut (`cut-list.md`, approved 2026-12-18). |
| Strip | Monday morning: "Your week is ready", which opens the weekly card (with last week's Call it score on it); the coach's Monday message carries the same card. Otherwise "Wine: 1.8 a day this month, up from 1.4." |
| Today | Dial, habit rows. "Tonight: salmon traybake" is the "next" line, and a Need card from 16:00. |

Plain comparisons with their numbers, such as "1.8 a day. Usually 1.4.", are allowed (Jack, 2026-12-17), so the day-100 strip's comparison
line is the usual fallback once the weekly card is opened. Call it stays (Jack, 2026-12-17): its guess and its score
are pages of the Monday card's flow (`insights-and-models.md` section 8).

## 2. The Needs engine (seam 3)

### The contract

One pure function. Same inputs, same list, on every surface.

```swift
func needs(store: StoreSnapshot, models: ModelOutputs, state: NeedState,
           device: DeviceFacts, now: Date, calendar: Calendar) -> NeedsResult

struct NeedsResult {
    var needs: [Need]                    // ordered, complete; surfaces cut it, never reorder it
    var strip: StripLine?                // at most one
    var nextUp: [ScheduledMoment]        // the status line's second part
    var statusLine: String               // section 1; phone-only, no Claude
    var notifications: [PlannedNotice]   // the whole plan for the next 7 days
}

struct Need: Identifiable {
    let id: NeedID                 // kind + the record id it is about + the local day; never a name (rule 2)
    let kind: NeedKind             // closed enum; one entry in the table below per case
    let tier: Tier                 // .closing, .today, .catchUp, .setUp
    let appears: Date
    let expires: Date?             // nil: stays until resolved or put away
    let subject: RecordRef?        // session log, habit, check-in prompt...
    let area: ConsentArea          // habits, food, training, mood, notes, health, calendar, findings, account
    let answers: [NeedAnswer]      // an action id (seam 1) and its preset input; one is always "nothing" or "later"
    let notice: NoticeRule?        // nil: never notifies
}
```

- `StoreSnapshot` is the store's typed read (seam 2). `ModelOutputs` is what `insights-and-models.md` publishes: the
  heavy-day verdict, new findings, what each model still waits for.
- `NeedState` is the only memory the engine has: which Needs were put away and until when. It is an input, so the
  function stays pure.
- `DeviceFacts` is what only this device knows: notification permission, a paired Watch, Health authorisation asked or
  not, "turn off all reminders".
- **Words come from the kind.** Each `NeedKind` defines its sentence, its reason, its answers and its discreet words
  (used by notifications, widgets and the Watch; they never name a habit or an amount). No surface writes its own
  copy for a Need (rule 1). Each answer's destination is a route constant checked by a test (rule 6).
- **Resolving.** A Need is resolved when its source fact changes (the weight exists, the feedback is saved), which
  only an action can do (seam 1). The engine never writes. An answer of "nothing" is an action too, so it survives a
  quit (rule 7) and can be undone.

### Where `NeedState` lives

In a sealed device file, not in the database. Reasons: the first build is one iPhone per person (decision 5), the
Watch gets its list from the phone, and a device file adds no field or collection for the frozen app to mishandle
(spine section 5; rule 9). Cost: a new phone asks once more about rows that were put away. Answers that are data (a
day note, a weight, feedback, a kept commitment) go to the store as today and sync. When a Swift Mac build exists,
`NeedState` moves to an optional synced document; that is `data-sync-and-sealing.md`'s to add then.

"Clean day" is saved (Jack, 2026-12-17: "Save it"): "Nothing to add" on yesterday's gaps runs `day.markClean`, which
writes a `dayStates/{uid}_{day}` document (`data-sync-and-sealing.md` section 8; never a field on `dayNotes`) naming
the habits the row covered, so the models can tell a day with none from a day not logged. It is data, so it syncs; the
row itself goes because the day now has an answer, not through `NeedState`.

### Order, and how much shows

Rows sort by tier, then by soonest `expires`, then by a fixed order of kinds. The tier is "what is lost if this is
missed, and how soon", taken from the "Lost if missed" column of `what-the-app-needs.md`.

| Tier | Meaning | In the walk-through |
| --- | --- | --- |
| **Closing** | Inside a window that shuts within a day, and the answer is lost for good after it. | First, always. |
| **Today** | Belongs to today by plan or by the person's own schedule. | After Closing. |
| **Catch-up** | About a day already past, or open all week; still fixable. | After Today. |
| **Set-up** | One-off or slow: permissions, the key, the consent, backups. | One at a time, oldest first, only when fewer than three pages show. |

**The walk-through holds every Closing Need and up to three in all**; the rest wait for the next open or for "N
more" on its last page (one tap, the same pages). A Closing Need is never cut, because its answer is lost within the
hour (in practice at most two at once, a check-in and "Still there?"; inferred). Today itself never lists Needs: it
shows the put-off walk-through's card or the status line. The journal key waiting on a new device is a
full-screen gate before any of this.
Only things the app needs in order to work, or the person scheduled, are Needs; news (the weekly card, the year, a
new finding) is the strip's.

**One owner per offer.** Every set-up offer (check-ins, the coach consent, Health, the Watch, letting the coach run
the plan) keeps its state in `NeedState`, and every surface that shows the offer (Today, the coach's thread, Patterns,
Settings) reads that state through the Needs engine. A declined offer is never raised again by the app; it appears
only when the person asks for the thing that needs it (asks a question that needs check-ins, asks something that
needs Claude), and Settings always holds the switch.

### Every Need

"Leaves" is when the row goes if unanswered. "Notifies" points at the policy in section 6.

| Need (kind) | Source | Appears, leaves | Answered inline by | Notifies | Rows honoured |
| --- | --- | --- | --- | --- | --- |
| **Closing** | | | | | |
| Check-in | The check-in schedule (`logging-and-inputs.md`) | At its drawn moment; leaves after 60 minutes | Two pages under one step: 0 to 5, then the mood field and its words | Yes: the check-in | logging 26, mood 9 (overruled in part, section 8), needs §2 |
| Urge follow-up, "Still there?" | An urge logged 15 minutes ago | 15 minutes after the urge; leaves at the day's end | `Passed`, `Still there`, `Had one` | If accepted at the first urge | logging 25 |
| Next-morning check | A session done 12 to 48 hours ago | From 12 hours after; leaves at 48 | The plan's answers as chips, `Fine` first | Yes, once, 09:00 | training 15, 27; merge table |
| Session feedback | A session finished, no feedback | From the session's end; leaves at 48 hours | `Nothing to report`, or `Say more` for the short form | No | training 15; rule 6 (feedback can say nothing) |
| Watch workout to log | A Health workout no session covers, today or yesterday | While the Watch still reports it | `Log as today's session`, `Count it for Wednesday`, `Not a session` | No | needs §3; training 26 |
| Commitment due | A coach commitment due within a day | Until its day closes | `Kept`, `Didn't` (`commitment.settle`) | No | needs §3 |
| The coach asked | A coach check-in that came due | From its time until answered or the next one | The coach's quick replies, or `Open` | Yes, at the time the person agreed | training 27 |
| **Today** | | | | | |
| Where are you starting from? | A plan with no placement | Until answered | A picker of the starting levels | No | needs §3; UAT theme 10 |
| Today's session | The plan, or the coach (a walk it set counts) | From an hour before its time (all day for an untimed one); leaves when done, logged or declined. Before that it is the "next" line | `Start` primary, `Not today` quiet; `Mark done` on the session's page; shows the readiness reason ("Eased: short sleep") | At the training time, if wanted | logging 45, training 3, 4; [bev-2](../../uat/2026-12-17/bev-2.md) |
| Owed session | A missed session still owed | Until made up or written off | `Do it today`, `Write it off` | No | training 4 |
| Experiment rule | Cut with experiments (insights 12; `cut-list.md`, approved 2026-12-18) | | | | |
| Tonight | A meal plan with a dinner today | 16:00 to the day's end (16:00 is my choice, inferred) | `I had this`, `Had something else`; who cooks, for households; "Use first: spinach" | No | food 16, 10, 8 (overrules logging 47) |
| Weigh-in | The person's chosen weekday; no weight today | That day | A number field with the last weight filled in, `Skip this week` | Only if asked | food 18 |
| Re-test due | A date in the coach's block | The date, then 7 days (inferred) | The result field, `Didn't do it` | No | needs §3, its question 5 |
| Week not written | The coach runs the plan and has no week | Until written | `Write my week` (a coach turn) | No | needs §3 |
| **Catch-up** | | | | | |
| Yesterday's gaps | A habit logged on 5 of the last 7 days has nothing yesterday, or nothing at all was logged (rule is mine, inferred; `insights-and-models.md` may replace it) | The next morning until that day ends; two or more empty days join one row | `+1` chips dated yesterday, `Type or say it`, `Nothing to add` | No | needs group A; logging 34; [maya](../../uat/2026-12-17/maya.md) |
| Anything different about yesterday? | Cut (logging 29; `cut-list.md`, approved 2026-12-18). The heavy-day test stays in the engine | | | | |
| Guess this week (Call it) | `callItOpen(week)` from the engine (`insights-and-models.md` section 8) | The first open on or after Monday, until a guess is made or Sunday ends; `Not this week` puts it away | A page of the Monday card's flow, one habit per page, low and high (`callIt.guess`); the first week shows the practice score from past weeks at once | No | insights 16 (Jack: kept with fixes) |
| Refused changes | Writes the server refused | Until fixed or dismissed | `Fix`, `Dismiss`, per change | No | account 13, logging 49 |
| **Set-up** | | | | | |
| Log your first one | No entry yet | Until the first entry | `+1` per chosen habit, `Something else` | No | logging 3 |
| Let your coach read your journal | Asked once, as a page of first run (`logging-and-inputs.md` 1a), never as a Today Need | After `Not now` the app never raises it; the thread shows the consent card only when the person asks something that needs Claude (`coach-brain.md` section 9) | `Enable`, `Choose what`, `Not now` | No | claude 1; decision 2 |
| Let your coach run your plan? | Training on, consent given, never answered | Once | `Yes`, `No`, with one line on what changes | No | needs §3 |
| Verify your email | Consent given, email unverified | Until verified | `Send the link again` | No | needs §6 |
| Start check-ins | A model is waiting for them, or the person asked a question that needs them | Once; `No thanks` ends it | `Start` (then the system's permission sheet), `No thanks`, with the reason in one line | No | logging 26, mood 9; [tom](../../uat/2026-12-17/tom.md), [marcus](../../uat/2026-12-17/marcus.md) |
| Connect Health | A model or the plan is waiting for sleep or heart data | Once per reason; `Don't ask` ends it | `Connect`, `Not now`, `Don't ask`; shows "Connected" at once | No | insights 2; [sam](../../uat/2026-12-17/sam.md) |
| Connect your calendar | A pattern or the coach waits for calendar busy times, or the person taps Add to calendar on a meal plan (Calendar is the one extra source, Jack, 2026-12-17) | Once per reason; `Don't ask` ends it | `Connect` (`source.connect`, then the system sheet for full access), `Not now`, `Don't ask`, under the consent's words: "Reads busy times only, never titles. Adds the meal blocks you choose." (`food-and-household.md` section 6) | No | insights 10 |
| Allow new Health data | The app can read types it could not before | Once per version of the list | `Allow`, `Not now` | No | needs §4 |
| Save your recovery key | 7 days after the first entry, or before the first backup | Until saved; `Later` puts it away for 7 days | `Save it` | No | account 9 |
| Save a backup | The key saved a month ago; then monthly | That month | `Save one`, `Not this month` | No, never | needs §6 |
| Sessions on your Apple Watch? | Cut with the scheduled-workout route (training 12; `cut-list.md`, approved 2026-12-18) | | | | |
| Anything changed? | 8 weeks since the profile's answers, or the coach marked some out of date | Once per cycle | `Nothing's changed`, `Update` | No | training 23 |
| When you miss a session, should you owe it? | The first missed session, training on, never answered (`training.md`, closing days) | Once | `Owe it`, `Let it go` (`intake.answer`) | No | training 4 |
| Reminders are off for Penchant | Something the person turned on needs notifications and the phone refuses them | Once | `Open iPhone Settings`, `Leave them off` | No | [pat](../../uat/2026-12-17/pat.md), [bev](../../uat/2026-12-17/bev.md) |

One row of needs group A has no Need: "Share more with your coach?" (the coach's Health wording). Under the one
consent, Health summaries are a ticked area, so new Health types reach the coach through "Allow new Health data"
alone; `coach-brain.md` owns asking again if the consent's own list changes.

A Need kind ships with its inline answer and its source, or it is not in that milestone (rule 5). Training and Food
Needs exist only for people who chose those areas; no Need outside training reads the training profile, and the
engine's tests run every other kind with no profile at all (rule 4).

**Weekly windows wait for the next open** (Jack, 2026-12-17). "Your week" waits on the strip from the first open after
Sunday 17:00 until opened or replaced by the next week's; the coach's grade is written on that open; the guess row
stays open all week and a week with no open is skipped, never scored as a miss (`insights-and-models.md` section 7).

**Self-logged moods count, adjusted** (Jack, 2026-12-17). The check-in row still leaves after 60 minutes, because a
drawn moment counts best within the hour; a later answer is kept and counts as a self-logged mood. "Start check-ins"
is still offered where a model waits, but a person who logs moods themselves is told what their own moods already give
("Your 23 moods count; check-ins make the answer firmer").

**No guest accounts** (Jack, 2026-12-17): there is no guest-expiry row.

**Calendar is the only extra source** (Jack, 2026-12-17: "Calendar only, for now"). It gets a set-up row shaped like
"Connect Health", "Connect your calendar", shown only when a pattern or the coach waits for it, once per reason;
`Don't ask` ends it. Reminders, Places and photo history are not read and have no row.

**No evening "Anything to add to today?" notification** (Jack, 2026-12-17: "Drop it"). "Yesterday's gaps" replaces it
the next morning.

## 3. The strip

One line, chosen by rank. Each candidate is the output of one named function in the insights engine; the strip never
computes a figure itself (rule 1), and a tap opens the place that explains it.

| Rank | Line | When | Opens | Rows |
| --- | --- | --- | --- | --- |
| 1 | "3 entries waiting to send" or "Offline" | Only while writes are waiting or failed | The sync detail | The sync pill; the standing sync line (trends 3) is cut |
| 2 | Cut: last night against the usual (logging 22, insights 5; `cut-list.md`, approved 2026-12-18) | | | |
| 3 | A new finding, or one no longer clear | Once, until seen | That finding | insights 1 |
| 3b | "Your week is ready" | From the first open after Sunday 17:00 until opened or replaced by the next week's | The weekly card | insights 15 (moved from Needs: news, not something the app needs; Call it's guess is a Need row instead) |
| 4 | The plain comparison ("Wine: 1.8 a day this month, up from 1.4") | When it differs from usual | The habit's page | trends 9 |
| 5 | What's still in you at bedtime | After noon on a day with caffeine or alcohol logged | The 24-hour view (`history-and-settings.md` 5a) | logging 48 |
| 6 | "Your 2026 is ready" | 1 December to 15 January | The year | insights 17, trends 21 (overruled: strip, not the list) |
| 7 | "Patterns need 14 days with a check-in. You have 6." | From the first entry, while a model is short of its threshold and nothing above applies | What the model needs | UAT theme 13 |

Rank 7 is the first-week state of the strip. It gives counts against thresholds the models already use; it claims
nothing (rule 11). Thresholds are read from the models, never typed into copy (rule 1).

Insights shows plain descriptions with no test behind them, labelled "Description, not a finding" (Jack,
2026-12-17; `insights-and-models.md` section 4a). The plain comparison at rank 4 is itself one of these; when a habit
has nothing above its usual band, a labelled description from the catalogue may take rank 4 instead, at most once a
day and never marked "New".

## 4. The day

**The day** is one page, opened by a tap on the Day Dial. Everything Today no longer carries lives here, one step
away. It is pushed inside Today, so the bar stays live.

- **Day navigation** (logging 18, Keep). Arrows, a sideways swipe, and a date that opens the calendar. No future
  days. Log opened from here starts on the day shown, and the confirmation names it (logging 10, 11;
  [maya](../../uat/2026-12-17/maya.md)).
- **The Day Dial** (logging 23, Improve; logging 24 and mood 6), large. The 24-hour face stays Penchant's face. Time
  labels group when beads are close. Meals and sessions sit on the rim in ink; colour means habits only. Mood petals
  sit outside the rim, and the centre line says a mood counted. The screen-reader summary and the reduce-motion fade
  stay. Drawing belongs to `themes-and-design.md`; geometry rules to `logging-and-inputs.md`.
- **The day's entries**, each opening its edit flow, then **meals** with energy and protein (logging 44, food 5;
  absent when Food was not chosen), then **the session** with its length once done (logging 45, Merge: no separate
  session card, no "Add a training plan" prompt), then **"Add a note about this day"** (logging 30, Improve).
- **On Today**, the session and tonight's dinner appear only as the "next" line or as a Need card. Habit rows show
  the day's count and a +1 (Jack, 2026-12-17: "Yes, a +1 on each tile"); a tap elsewhere on the row opens the
  habit's page, where "3 urges this week, 2 passed" sits beside the total with no praise word.
- **The Trends strip at the foot of Today goes** (logging 46 and trends 9, form changed; section 8). Its job is done
  by the strip's comparison line and the labelled History place.

## 5. Navigation and places

### The bar

One bar on every place: up to five tabs, and the Log button above them. The Log button stays in the bar on every place,
Coach included, not beside Coach's message box (Jack, 2026-12-19, `logbutton-1`).

- **Coach**: everyone, first in the bar. It is the conversation, and the place the app opens on (section 1).
- **Today** and **History**: everyone.
- **Training** and **Food**: only people who chose them.
- **Log**: one round button at the bar's trailing edge on every place but Coach, where the composer carries it; it
  opens the full-window Log chooser (`logging-and-inputs.md` section 1).

A person with habits only has three tabs, and never sees a training or food surface they did not ask for (rule 4;
[zoe](../../uat/2026-12-17/zoe.md)). Areas are added from Settings or by asking the coach, and the tab appears then.

**The coach sits first and opens the app** (Jack, 2026-12-18, option C). The conversation's composer carries Log and
"type or say it". A card's link opens the named route in its place, and the Coach tab returns to the thread where it
was (UAT theme 2; trends 1).

**How it is built.** One custom bar in every theme, drawn by the design system (`themes-and-design.md`), over a
plain `TabView` whose own bar is hidden (spine 3a, decision 10). It does not use the iOS 26 tab view bottom accessory,
which Apple's developer forums report misbehaving across 26.0 and 26.1 (visibility that cannot be controlled, an
empty gap when hidden). The bar is still seen working on a device before anything is built on it (rule 10).

### Flows and pages

- **A task is a flow** (`themes-and-design.md` 4a): logging, the check-in, a Need's page, set-up, consent. It takes
  the whole window, one question per page, and holds nothing to browse. There are no sheets of controls; a sheet is
  kept only for a system picker and the share sheet.
- **Everything browsable is a page pushed inside its place**, so the bar stays live above it. Trends becomes a page
  in History, not a sheet over Today; the dead tab bar four testers hit cannot occur (UAT theme 9).
- **Each place keeps its own stack and scroll** (trends 1). Selecting the tab already shown returns to its root.
- **Every destination is a route constant**: each place, a day, a habit page, a finding, a session, a Need, a
  Settings row. Screens, coach cards, notifications, widgets and Siri all open routes; copy that names a place uses
  the same constant (rule 6).
- **A running session is not in the view tree** (rule 8). While one runs, the bar shows its step and clock above
  the tabs; a tap opens the player. No route, notification tap or intent can end it; a test opens every route
  during a session and checks the session is intact. The session's state is `watch-and-system.md`'s.

### How the places nest

| Place | Root | Inside |
| --- | --- | --- |
| Coach | The conversation, the status line or the put-off walk-through's card at its top | The walk-through; a card's flow |
| Today | The Need slot, the dial, habit rows, the strip | The day; a habit's page; a Need's flow; the walk-through |
| History | Trends, one habit at a time, then rows: Patterns, Journal (search at its top, trends 24), Look back, Report and export | Each habit's page; a finding; a day opened from a chart; the year and the Letter |
| Training | This week's plan | The player; progress; a session's record; the profile |
| Food | Today's nutrient day | Foods; kitchen; the week's meals; shopping; when you eat; weight; household |
| Settings | Opened from the small round button at Today's top right; one page of eight rows | `history-and-settings.md` 7.1 |

The logo menu is gone (trends 2, Drop): every item it held has a labelled home above. Settings is not a tab, because
it is visited rarely and every non-security setting can also be changed by asking the coach (trends 4, account 16). Wide
windows, the rail and split view wait for the iPad and Mac builds (logging 21, trends 20; decision 5).

## 6. Notifications, in full

Penchant notifies for two reasons only: a model needs an answer at a moment it chose, or the person scheduled the
moment. Everything else waits in Needs for the next open.

### The notifications that exist

| Notification | Why it cannot wait | On when | Time | Daily limit |
| --- | --- | --- | --- | --- |
| The check-in ("Any urge right now?", then a feeling) | A fair sample needs moments the person did not pick; the answer counts for 60 minutes | The person accepted "Start check-ins" | Random moments in their window (default 09:00 to 21:00) | Off, 1 or 3; starts at 1, rising to 3 only when a pattern needs it and the person agrees |
| The coach's check-in | The person and the coach agreed the moment | The person asked the coach, or agreed in a confirm card | The agreed time, outside quiet hours | 1 a day, 3 pending; outside the check-in budget, never within 30 minutes of a random moment |
| Session time | The session has a time | The person said yes when the first one was due | Their training time | 1 per session |
| Next-morning check | Unanswered counts as fine, so a bad morning is lost to the plan for good | Training on; off with one switch | 09:00 the morning after a done session | 1 |
| "Still there?" | The answer is truest at 15 minutes | Accepted at the first urge logged ("Ask me in 15 minutes?") | 15 minutes after an urge | 1 per urge |
| "Still going?" | A session is running now | Always, while a session runs past its end | 30 minutes past the last step's planned end | 1 per session |
| Step alerts, in-session cues | The next step starts now and the phone is locked with no Watch (`watch-and-system.md` section 5) | Only while a session runs, phone locked, no Watch | Each step change in the next 15 minutes, re-planned as the session moves | At most 12 pending; see the ceiling below |
| Weigh-in | The person asked to be told | Only if asked (off by default) | Their weekday, 08:00 | 1 a week |

Gone: weekly review ready (now Monday's strip line); the experiment rule and the heavy-day prompt, cut with their
features (`cut-list.md`, approved 2026-12-18); and, each replaced by a Need on the next open, the intake re-ask, the
coach's 48-hour "gone quiet" notice and the default weigh-in reminder. Gone outright: the guest-expiry sheet (no
guests) and the evening "Anything to add to today?" reminder (Jack, 2026-12-17: dropped). A backup is never a notification.

### Rules that hold for every one

- **Local only.** Every notification is scheduled on the phone. The server sends none and holds no device token.
  Checked in `ios/` and `pubspec.yaml`: no push dependency, no push entitlement, and both Live Activities are
  started with no push type. "Your reply is ready" (training 21) becomes a ninth kind only if the M0 probe shows the
  app stays alive long enough to post it locally; otherwise the reply waits as a strip line. No remote push (spine
  3a, decision 7).
- **Nothing off the device.** A notification's text is the kind's discreet words. It never names a habit, an amount,
  a food, a feeling or anything the coach said (logging 28, Keep). The coach's check-in shows "Your coach has a
  question", not the question.
- **No sound, ever, and none marked Time Sensitive.** All are delivered at the ordinary (`active`) level, as the
  session alerts are today, so a Focus or a scheduled summary may hold them. No capability is added.
- **Check-ins are answered where they arrive** (Jack, 2026-12-18: Lock Screen and Watch answers allowed, both). A
  check-in's buttons answer it from the Lock Screen or the Watch without opening the app, sealed at once with the
  key, once M0's background key probe passes (`data-sync-and-sealing.md` section 4). Every other notification's
  buttons bring Penchant to the front on that Need with its answer ready.
- **Permission is asked once, at the first yes.** Never at launch or in set-up (training 1). If refused, nothing is
  scheduled, nothing is recorded as unanswered, the Needs still appear on open, and one row says reminders are off
  with a link to iPhone Settings.
- **No badge on the app icon.** Inside the app, the Today tab carries a dot only while a Closing Need exists; every
  such Need can be answered "nothing", so the dot can always be cleared ([dan](../../uat/2026-12-17/dan.md)).

### Caps and quiet hours

- **A ceiling of 6 a day**, everything included, "Still there?" and "Still going?" among them (Jack, 2026-12-18). A
  workout's step cues are not counted: they are part of a session the person started, and show on the Watch and the
  Lock Screen player, not as notifications. The one case where they reach a locked phone with no Watch as ordinary
  notifications (Jack, 2026-12-18) is still not counted: step alerts during a workout the person started are cues of that session (Claude's decision). If a day's plan would
  pass 6, the planner drops the farthest-down item in the table's
  order and its Need still shows on open.
- **No hourly check-ins.** Today's third choice, hourly, cannot fit the ceiling or the 64-request limit, and the
  debt register already finds it over-reports (`insights-calibration/mood-before-moment-hourly-prompts`). The choice
  is off, 1 or up to 3 a day, starting at 1 (Jack, 2026-12-18; spine 3a, decision 1).
- **The coach's check-ins sit outside the budget** (spine 3a, decision 2). At most one a day, on top of the person's
  chosen number of random check-ins, never within 30 minutes of a random moment. They never take or remove a random
  moment, so the drawn sample stays as drawn.
- **Quiet hours**, one setting, default 22:00 to 07:00. Nothing the app or the coach chose fires inside them: the
  check-in window is clipped to them, and a coach check-in proposed inside them is refused with the nearest allowed
  time offered (rule 3). Times the person set themselves (training time, the weigh-in) fire when
  set, because they chose them. The two follow-ups fire when due.

### One switch

**Settings › Reminders › Turn off all reminders.** One switch at the top of the section. When on:

- every pending notification is removed and none is scheduled;
- check-in moments already drawn are marked withdrawn in the phone's sealed prompt file, so the models do not read
  them as ignored; nothing is written to the server (rule 6; the debt item on withdrawn prompts; spine 3a,
  decision 3);
- every row under it reads "Off", never a time (logging 28; [pat](../../uat/2026-12-17/pat.md));
- Needs still appear on open, and the coach still answers;
- switching it off restores exactly the earlier choices.

Each row under it is one line: the notification's name, its state, its time. The coach can change any of them, and
the switch, with a confirm card (account 16).

### How scheduling works

The engine returns the whole plan for the next 7 days. A planner makes the system's pending requests match it, keyed
by Need id, so re-planning never duplicates. It re-plans when the app comes to the front, when any input changes,
after any answer, and at the day's turn. A person who does not open the app for a week stops getting check-ins, which
is correct: the moments are drawn on the device.

At most 50 requests are pending at once: 21 check-ins (the most, 3 a day for 7 days), 7 session times, 3
coach check-ins, 3 "Still there?", 2 next-morning checks, one each for "Still going?" and the weigh-in, and 12 step
alerts while a session runs locked with no Watch.

iOS allows 64 pending requests per app (confirmed by an Apple engineer on the developer forums). Reports disagree on
which requests survive past 64, so the planner never passes 60: it sorts by fire time and cuts from the far end.
The current app lets check-ins alone take 32 (`lib/reminder/check_ins.dart:24`); 7 days at 3 a day is enough.

Before this is called done, each notification is seen arriving, tapped, and answered from its buttons, on the
iPhone and Watch Simulators until a phone switches and on Jack's iPhone and Watch after (`build-order.md` section 4),
and the run is recorded (rule 10; the debt item on notification taps and actions).

**Decided (Jack, 2026-12-18):** a ceiling of 6 a day; check-ins start once a day, rising to three only when a pattern
needs them and the person agrees.

Training has no standing score (Jack, 2026-12-17), so an owed-session row says only "Owed" and offers its two
answers, never a cost.

## 7. How the coach reads the same list

The coach has no list of its own. It reads `NeedsResult`.

- **Phone tier** (decision 4). "What do you need from me?", "what's next?", "anything due?" are answered on the phone
  with one calm card, "3 things today" and `Start`, which runs the same walk-through as Today (seam 5). Answering
  there clears it on Today, because both read one store.
- **Claude tier.** Each request carries a short summary of open Needs: kind, tier, when it expires, and the action
  ids it offers. The words stay on the phone; the server knows the fixed vocabulary of kinds.
- **What leaves the device.** Only that summary, only on a request the person sent, and only for areas ticked on the
  consent: a Need whose `area` is unticked is left out, and its absence is not mentioned. Subject ids are sent only
  where the coach must act on the record (a session id, a habit id). The engine itself sends nothing, and with no
  consent nothing about Needs leaves at all. The reply's "what I read" line counts Needs as read under their areas.
- **The coach resolves Needs through their actions**, with the same checks, confirm card and undo as a tap (rule 3).
- **The coach creates Needs only by creating their sources**: a session for today, a check-in, a commitment, a
  re-test date. Bev's walk appears on Today because it is a session in the store, not because the
  coach wrote a row. Nothing can put a row in the list except a fact in the store or the models.
- **The same words.** When the coach names a Need it uses the kind's own sentence and links the row's route, so the
  coach never says "the intake" to someone whose screen says "Anything changed?" (rule 6; UAT, coach replies naming
  things people had never seen).

### Proactive coach turns

Some coach turns start without a message from the person: the after-session debrief, the Monday weekly read, a
coach check-in that came due, and the coach writing a week while it runs the plan. Owned here, because they compete
with Needs for the first second:

- **They fire on open, never in the background.** The app makes no Claude call while closed (no background task,
  no push); a due turn runs when the app comes to the front, after the Needs engine has run.
- **Needs first.** The opening screen is the Needs walk-through when something is needed, otherwise the
  conversation. A proactive turn's result lands in the thread and, if it carries something to do, as the Need it
  resolves (a written week clears "Week not written"). It never covers the walk-through.
- **Order when several are due:** the debrief, then the coach's check-in, then the week, then the weekly read; one
  per open, the rest on the next open or when the person opens the coach. Each needs consent and counts against the
  allowance; with either missing, nothing runs and nothing is said.

## 8. Verdicts overruled

| Verdict | Overruled by | Reason |
| --- | --- | --- |
| logging 22: "Last night" as a checklist card | Cut (`cut-list.md`, approved 2026-12-18) | Was: strip, rank 2, since it asks nothing. |
| trends 21: "Your year is ready" as a checklist item | Strip, rank 6 | Same rule. |
| trends 3: sync line at the top of the checklist | Cut (`cut-list.md`, approved 2026-12-18); the sync pill is strip rank 1, refused changes are the Need | Waiting writes need nothing from the person; refused ones do. |
| logging 47: Tonight for households only | Everyone with a meal plan | Food 16; food testers found nothing about food on Today. |
| mood 9: a due check-in stays to the end of its day | Leaves after 60 minutes | A later answer does not count, and a row that cannot count contradicts state (rule 6). Flips with question 13. |
| needs group A: next-morning check loses its notification | Keeps one, 09:00 | Training 15 and 27: a missed bad morning is lost to the plan for good. |
| training 27: the 48-hour quiet notice stays while the coach runs the plan | Dropped | It serves no model (merge table). |
| logging 26: an hourly check-in choice | Off, 1 or 3 a day | It cannot fit the daily ceiling or the pending limit, and the register finds it over-reports. |
| training 21: a slow reply can notify when ready | A ninth kind only if M0 proves a local post works | Every notification here is local; no remote push. Otherwise the reply waits as a strip line (spine 3a, decision 7). |
| logging 18: day navigation on Today | On The day, one tap on the dial | Jack's design direction (spine section 1): Today shows what matters now; other days are one step away. |
| logging 19: tiles with a spark and the person's line | Full-width habit rows: mark, name, count, +1 | Same direction: no tile grid; the trend and the line are on the habit's page. |
| logging 44 and 30: the meals line and the day note on Today | On The day | Same direction: detail one step away. |
| logging 46, trends 9 and 10: the Trends strip at Today's foot, Trends as a sheet | The strip's comparison line, Trends as a History page | Kept in substance. Found "by chance" by one tester, and the sheet killed the tab bar for four. |

## Seams I assumed

- **Actions** (`coach-kit-and-actions.md`): every answer in the Need table is an action with undo, the "nothing"
  answers included, plus a put-away action that writes `NeedState` (`need.putAway`, now a catalogue row). Each Need is a page of the
  walk-through, built from the kit's flow page.
- **The store** (`data-sync-and-sealing.md`): a typed snapshot the engine reads synchronously; a sealed device file
  for `NeedState`; refused writes listed as records; a withdrawn prompt writes nothing to the server, and the
  phone's sealed prompt file keeps each prompt's drawn moment, odds and state (spine 3a, decision 3); the journal key is readable by a check-in's background action after first unlock, once M0's probe passes.
  No phone holds both apps; the handover cancels the old app's pending notifications.
- **Models** (`insights-and-models.md`): `ModelOutputs` carries the heavy-day verdict, new findings, the
  plain comparison, body load at bedtime and each model's threshold and progress. It confirms or replaces two rules
  of mine: what counts as a gap yesterday. The late-night window to 05:00 ("last night") is the engine DayModel's rule
  (spine 3a, decision 4).
- **Logging** (`logging-and-inputs.md`): the check-in's content and schedule (off, or 1 rising to 3 a day), the Log chooser, the logging flows
  opening on the shown day, the dial's geometry, and first run (logging 1 and 2), which asks "What do you want to
  track?" and so sets the tabs and which Needs can exist, and holds the one consent.
- **Coach pipeline** (`coach-brain.md`): requests carry the Needs summary filtered by consent area; the phone tier
  recognises the "what's next" family; the consent's areas match `ConsentArea`.
- **Watch and system** (`watch-and-system.md`): the session's state outside the view tree; the "next on your list"
  widget (training 19) and the Watch show the first Need's discreet words from a file the phone writes; a paired
  Watch is a `DeviceFacts` field.
- **Design** (`themes-and-design.md`): the walk-through, the Need card, the strip line and the bar are kit components in Terminal and
  Neon, tested at the largest text size.

## Questions for Jack

None open. Decided on 2026-12-18 (Jack): the app opens in the conversation (option C), with the walk-through open at
launch when something is needed; check-ins never break through a Focus; no number on the app icon, a dot on Today
only while something is about to expire.
