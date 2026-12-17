# Today and the Needs engine

**Claude's proposal, not a decision.** This section follows the spine (`README.md`) and owns seam 3 (Needs). It
covers Today, every Need, the strip, the day, navigation and places, and the whole notification policy.

Citations: "logging 19" is row 19 of `../feature-map/logging-and-today.md`; likewise training, insights, mood, food,
trends, account and claude for the other area maps. "needs §3" is a section of `../feature-map/what-the-app-needs.md`.
"merge table" is section 3 of `../feature-map/README.md`. "Question 5" is a question in section 6 of that page.
"Rule 6" is a rule in `../feature-map/debt-lessons.md`. Tester names link to `../../uat/2026-12-17/`.

## 1. What the person sees

Opening Penchant lands on **Today**. From the top:

1. **Needs.** A short list of what the app needs from the person now. Each row is one sentence, one reason where the
   reason is not obvious, and its answer in the row itself: chips, a stepper, a number field or one button. Most rows
   are answered without leaving Today. Every row can be answered "nothing" or put away (rule 6).
2. **The strip.** At most one line: the most useful fact today. It asks nothing and cannot be ticked. When there is no
   fact worth a line, there is no strip.
3. **The day.** The Day Dial, the habit tiles, the day's meals and protein, and the day's session.

When Needs is empty it does not vanish. It becomes one quiet line that says what is scheduled next: "Nothing needed.
A check-in will come before 21:00. Session at 18:00." That line is the promise in the spine: once the list is empty,
nothing the person cares about will be missed. It never praises (logging 50).

Under every place sits the same bar: the places, the **coach bar** ("Ask or tell your coach") and the **Log** button.

### The most important second of the day: 07:00, three times

These three screens are fixtures for the engine's tests. Each uses only what the engine can honestly know by then.

**Day 1.** Signed up last night, chose habits only, picked Coffee and Wine, logged nothing.

| Part | Shows |
| --- | --- |
| Needs | One row: "Log your first one." with `+1 Coffee`, `+1 Wine`, `Something else`. Nothing else: no key, no Health, no check-in offer, no training prompt (logging 3, logging 45; [zoe](../../uat/2026-12-17/zoe.md)). |
| Strip | Absent: nothing is logged, so there is nothing to count yet. |
| The day | The dial, empty, its hand at 07:00, with the kept words "A clear day so far" (logging 17). Two tiles at 0, each with a +1. No meals line and no session, because neither was chosen. |
| Bar | Today, History, the coach bar, Log. No Training or Food tab. |

After the first log the row is replaced, the same day, by the one consent: "Let your coach read your journal?" with
`Yes`, `Choose what` and `No` (decision 2). Nothing else is asked on day 1.

**The first week.** Set-up rows come one at a time, and a new one no sooner than the day after the last was answered
or put away. The order: the consent (day 1, after the first log); "Verify your email" if the consent was given;
"Start check-ins" on day 3, or the moment the person asks something that needs them; "Connect Health" when a model or
the plan first waits for it; the recovery key on day 7. Until day 14 the strip counts toward the first patterns
(section 3, rank 7). Nothing in the first week notifies unless the person said yes to a check-in or a session time.

**Day 10.** Habits and Training. Check-ins on since day 3. A session done yesterday evening. A Watch, so Health holds
past nights. Recovery key not yet saved.

| Part | Shows |
| --- | --- |
| Needs | 1. "How do you feel this morning?" with the plan's answers as chips (asked 12 to 48 hours after a session). 2. "Today: run-walk, 25 min, 18:00" with `Start`, `Mark done`, `Not today`. 3. "Save your recovery key. It is the only way back in if you lose this phone." with `Save it` and `Later` (shown from 7 days after the first entry). |
| Strip | "Last night: sleeping heart rate 4 above your usual." Possible on day 10 only because Health already holds 14 of the last 28 nights. Without that history: "Patterns need 14 days with a check-in. You have 6.", a count against a threshold, never a finding (rule 11). |
| The day | The dial with the session marked in ink on the rim at 18:00, and the tiles. |

Not on this screen, and why: no check-in row, because the window opens at 09:00 and a check-in is a Need only inside
its 60 minutes; no heavy-day question, because that test needs a habit 30 days old and 10 use days (needs §1).

**Day 100, a Monday.** Habits, Training, Food. Coach consent given. Sunday was a heavy day.

| Part | Shows |
| --- | --- |
| Needs | In the engine's order, three rows. Today tier: 1. "Today: lower body, 40 min, 07:30" with `Start`. 2. "Weigh-in" with last week's figure filled in and `Skip this week`. Catch-up tier: 3. "Anything different about yesterday?" with a text field and `Nothing different`. The monthly backup is due too, but a set-up row shows only when fewer than three rows do; it comes on a lighter day. The strip and the top of the dial stay on screen on the smallest phone iOS 26 supports (a test asserts it). |
| Strip | Monday morning: "Your week is ready" (with the guessing game inside it, if it stays), which opens the weekly card; the coach's Monday message carries the same card. Otherwise "Wine: 1.8 a day this month, up from 1.4." |
| The day | Dial, tiles. "Tonight: salmon traybake" joins Needs at 16:00, not at 07:00. |

**Waits on Jack:** whether Penchant may show a plain comparison such as "a bit above your usual" (question 5). If no,
the day-100 strip falls back to the last-night line or a new finding, and is often absent.

**Waits on Jack:** whether "Call it" stays (question 12). If cut, the guess and its scoring inside "Your week" go.

## 2. The Needs engine (seam 3)

### The contract

One pure function. Same inputs, same list, on every surface.

```swift
func needs(store: StoreSnapshot, models: ModelOutputs, state: NeedState,
           device: DeviceFacts, now: Date, calendar: Calendar) -> NeedsResult

struct NeedsResult {
    var needs: [Need]                    // ordered, complete; surfaces cut it, never reorder it
    var strip: StripLine?                // at most one
    var nextUp: [ScheduledMoment]        // for the "Nothing needed" line
    var notifications: [PlannedNotice]   // the whole plan for the next 7 days
}

struct Need: Identifiable {
    let id: NeedID                 // kind + the record id it is about + the local day; never a name (rule 2)
    let kind: NeedKind             // closed enum; one entry in the table below per case
    let tier: Tier                 // .closing, .today, .catchUp, .setUp
    let appears: Date
    let expires: Date?             // nil: stays until resolved or put away
    let subject: RecordRef?        // session log, habit, experiment, check-in prompt...
    let area: ConsentArea          // habits, food, training, mood, notes, health, calendar, findings, account
    let answers: [NeedAnswer]      // an action id (seam 1) and its preset input; one is always "nothing" or "later"
    let notice: NoticeRule?        // nil: never notifies
}
```

- `StoreSnapshot` is the store's typed read (seam 2). `ModelOutputs` is what `insights-and-models.md` publishes: the
  heavy-day verdict, last night, new findings, experiments, what each model still waits for.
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

**Waits on Jack:** whether "Clean day" is saved (question 17). If yes, "Nothing to add" on yesterday's gaps runs
`day.markClean`, which writes a `dayStates/{uid}_{day}` document (`data-sync-and-sealing.md` section 8; never a field
on `dayNotes`), so the models can tell a day with none from a day not logged. If no, it only puts the row
away in `NeedState` and forgotten days keep reading as zero.

### Order, and how much shows

Rows sort by tier, then by soonest `expires`, then by a fixed order of kinds. The tier is "what is lost if this is
missed, and how soon", taken from the "Lost if missed" column of `what-the-app-needs.md`.

| Tier | Meaning | Shown on Today |
| --- | --- | --- |
| **Closing** | Inside a window that shuts within a day, and the answer is lost for good after it. | All, even past the cap. |
| **Today** | Belongs to today by plan or by the person's own schedule. | Within the cap, after Closing. |
| **Catch-up** | About a day already past, or open all week; still fixable. | Within the cap. |
| **Set-up** | One-off or slow: permissions, the key, the consent, backups. | One at a time, oldest first, only when fewer than three rows show. |

**At most three rows show on open**; the rest fold under "N more", one tap. Closing rows come first, then Today,
then Catch-up. The one exception: every Closing row shows even past three, because its answer is lost within the
hour (in practice at most two at once, a check-in and "Still there?"; inferred). A new person never opens to a wall
of rows, and the day stays partly in view. The journal key waiting on a new device is a full-screen gate, not a row.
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
| Check-in | The check-in schedule (`logging-and-inputs.md`) | At its drawn moment; leaves after 60 minutes | 0 to 5 chips, then the feeling wheel in the row | Yes: the check-in | logging 26, mood 9 (overruled in part, section 8), needs §2 |
| Urge follow-up, "Still there?" | An urge logged 15 minutes ago | 15 minutes after the urge; leaves at the day's end | `Passed`, `Still there`, `Had one` | If accepted at the first urge | logging 25 |
| Next-morning check | A session done 12 to 48 hours ago | From 12 hours after; leaves at 48 | The plan's answers as chips, `Fine` first | Yes, once, 09:00 | training 15, 27; merge table |
| Session feedback | A session finished, no feedback | From the session's end; leaves at 48 hours | `Nothing to report`, or `Say more` for the short form | No | training 15; rule 6 (feedback can say nothing) |
| Watch workout to log | A Health workout no session covers, today or yesterday | While the Watch still reports it | `Log as today's session`, `Count it for Wednesday`, `Not a session` | No | needs §3; training 26 |
| Commitment due | A coach commitment due within a day | Until its day closes | `Kept`, `Didn't` (`commitment.settle`) | No | needs §3 |
| The coach asked | A coach check-in that came due | From its time until answered or the next one | The coach's quick replies, or `Open` | Yes, at the time the person agreed | training 27 |
| **Today** | | | | | |
| Where are you starting from? | A plan with no placement | Until answered | A picker of the starting levels | No | needs §3; UAT theme 10 |
| Today's session | The plan, or the coach (a walk it set counts) | The session's day; leaves when done, logged or declined | `Start`, `Mark done`, `Not today`; shows the readiness reason ("Eased: short sleep") | At the training time, if wanted | logging 45, training 3, 4; [bev-2](../../uat/2026-12-17/bev-2.md) |
| Owed session | A missed session still owed | Until made up or written off | `Do it today`, `Write it off` | No | training 4 |
| Experiment rule | A running experiment, on a rule day | The rule day | `Got it`; the day's entries decide kept or missed, as today | If asked for at the start | insights 12 |
| Tonight | A meal plan with a dinner today | 16:00 to the day's end (16:00 is my choice, inferred) | `I had this`, `Had something else`; who cooks, for households; "Use first: spinach" | No | food 16, 10, 8 (overrules logging 47) |
| Weigh-in | The person's chosen weekday; no weight today | That day | A number field with the last weight filled in, `Skip this week` | Only if asked | food 18 |
| Re-test due | A date in the coach's block | The date, then 7 days (inferred) | The result field, `Didn't do it` | No | needs §3, its question 5 |
| Week not written | The coach runs the plan and has no week | Until written | `Write my week` (a coach turn) | No | needs §3 |
| **Catch-up** | | | | | |
| Yesterday's gaps | A habit logged on 5 of the last 7 days has nothing yesterday, or nothing at all was logged (rule is mine, inferred; `insights-and-models.md` may replace it) | The next morning until that day ends; two or more empty days join one row | `+1` chips dated yesterday, `Type or say it`, `Nothing to add` | No | needs group A; logging 34; [maya](../../uat/2026-12-17/maya.md) |
| Anything different about yesterday? | The heavy-day test, unchanged | The next open after a heavy day, for 2 days | A text field that saves a day note, `Nothing different` | No | logging 29, 30 |
| Refused changes | Writes the server refused | Until fixed or dismissed | `Fix`, `Dismiss`, per change | No | account 13, logging 49 |
| **Set-up** | | | | | |
| Log your first one | No entry yet | Until the first entry | `+1` per chosen habit, `Something else` | No | logging 3 |
| Let your coach read your journal | Consent never answered, first entry made | Once; after `No` the app never raises it, and the thread shows the consent card only when the person asks something that needs Claude (`coach-brain.md` section 9) | `Yes`, `Choose what`, `No` | No | claude 1; decision 2 |
| Let your coach run your plan? | Training on, consent given, never answered | Once | `Yes`, `No`, with one line on what changes | No | needs §3 |
| Verify your email | Consent given, email unverified | Until verified | `Send the link again` | No | needs §6 |
| Start check-ins | A model is waiting for them, or the person asked a question that needs them | Once; `No thanks` ends it | `Start` (then the system's permission sheet), `No thanks`, with the reason in one line | No | logging 26, mood 9; [tom](../../uat/2026-12-17/tom.md), [marcus](../../uat/2026-12-17/marcus.md) |
| Connect Health | A model or the plan is waiting for sleep or heart data | Once per reason; `Don't ask` ends it | `Connect`, `Not now`, `Don't ask`; shows "Connected" at once | No | insights 2; [sam](../../uat/2026-12-17/sam.md) |
| Allow new Health data | The app can read types it could not before | Once per version of the list | `Allow`, `Not now` | No | needs §4 |
| Save your recovery key | 7 days after the first entry, or before the first backup | Until saved; `Later` puts it away for 7 days | `Save it` | No | account 9 |
| Save a backup | The key saved a month ago; then monthly | That month | `Save one`, `Not this month` | No, never | needs §6 |
| Sessions on your Apple Watch? | Training on and a Watch paired | Once | `Allow`, `No` | No | training 12, account 21; [dan](../../uat/2026-12-17/dan.md) |
| Anything changed? | 8 weeks since the profile's answers, or the coach marked some out of date | Once per cycle | `Nothing's changed`, `Update` | No | training 23 |
| When you miss a session, should you owe it? | The first missed session, training on, never answered (`training.md`, closing days) | Once | `Owe it`, `Let it go` (`intake.answer`) | No | training 4 |
| Guest journal expiring | A guest account at day 20 | Until an account is linked; in the last 3 days it moves to Closing and cannot be put away | `Keep this journal` | No | logging 20 |
| Reminders are off for Penchant | Something the person turned on needs notifications and the phone refuses them | Once | `Open iPhone Settings`, `Leave them off` | No | [pat](../../uat/2026-12-17/pat.md), [bev](../../uat/2026-12-17/bev.md) |

One row of needs group A has no Need: "Share more with your coach?" (the coach's Health wording). Under the one
consent, Health summaries are a ticked area, so new Health types reach the coach through "Allow new Health data"
alone; `coach-brain.md` owns asking again if the consent's own list changes.

A Need kind ships with its inline answer and its source, or it is not in that milestone (rule 5). Training and Food
Needs exist only for people who chose those areas; no Need outside training reads the training profile, and the
engine's tests run every other kind with no profile at all (rule 4).

**Waits on Jack:** whether the coach's weekly grade and the weekly guess wait for the next open instead of closing
after one day (question 18). Written on the lean: "Your week" waits on the strip until opened and the guess inside it
stays open all week. If the one-day window stays, the strip line and the guess last Monday only; neither becomes a
Need.

**Waits on Jack:** whether moods a person logs themselves count (question 13). If they do, the check-in row no longer
has to leave after 60 minutes, and "Start check-ins" is offered less urgently.

**Waits on Jack:** whether guest accounts exist (question 1). If dropped, the guest row goes.

**Waits on Jack:** whether Calendar, Reminders, Places and photo history stay inputs (question 10). Each one kept
gets a set-up row shaped like "Connect Health", shown only when a model waits for it. Written on the lean: none.

**Waits on Jack:** whether the daily "Anything to add to today?" notification stays (question 4). Written on the
lean: it goes, and "Yesterday's gaps" replaces it. The logging owner leaned the other way (logging 27); if it stays,
it is one more opt-in row in section 6 and counts toward the daily ceiling.

## 3. The strip

One line, chosen by rank. Each candidate is the output of one named function in the insights engine; the strip never
computes a figure itself (rule 1), and a tap opens the place that explains it.

| Rank | Line | When | Opens | Rows |
| --- | --- | --- | --- | --- |
| 1 | "3 entries waiting to send" or "Offline" | Only while writes are waiting or failed | The sync detail | trends 3 (overruled: strip, not the list) |
| 2 | Last night against the usual, joined with readiness | Mornings until noon, with 14 of the last 28 nights in Health | Patterns | logging 22, insights 5 |
| 3 | A new finding, or one no longer clear | Once, until seen | That finding | insights 1 |
| 3b | "Your week is ready" (with Call it's guess inside, if it stays) | Monday until opened | The weekly card | insights 15, 16 (moved from Needs: news, not something the app needs) |
| 4 | The plain comparison ("Wine: 1.8 a day this month, up from 1.4") | When it differs from usual | The habit's page | trends 9 |
| 5 | What's still in you at bedtime | After noon on a day with caffeine or alcohol logged | The 24-hour view (`history-and-settings.md` 5a) | logging 48 |
| 6 | "Your 2026 is ready" | 1 December to 15 January | The year | insights 17, trends 21 (overruled: strip, not the list) |
| 7 | "Patterns need 14 days with a check-in. You have 6." | From the first entry, while a model is short of its threshold and nothing above applies | What the model needs | UAT theme 13 |

Rank 7 is the first-week state of the strip. It gives counts against thresholds the models already use; it claims
nothing (rule 11). Thresholds are read from the models, never typed into copy (rule 1).

**Waits on Jack:** whether Insights may show plain descriptions with no test behind them (question 11). If yes, a
labelled description may take rank 4 when no tested comparison exists. If no, rank 4 is tested comparisons only.

## 4. The day

- **Day navigation** (logging 18, Keep). Arrows, a sideways swipe, and a date that looks tappable and opens the
  calendar. No future days. While another day is shown, Needs and the strip fold to one line ("Back to today. 2
  things waiting"), because Needs are about now. The Log fan and the amount sheet start on the day being shown, and
  the confirmation names it (logging 10, 11; [maya](../../uat/2026-12-17/maya.md)).
- **The Day Dial** (logging 23, Improve; logging 24 and mood 6). The 24-hour face stays Penchant's face. Time labels
  group when beads are close. Meals and sessions sit on the rim in ink; colour means habits only. Mood petals sit
  outside the rim, and the centre line says a mood counted. The screen-reader summary and the reduce-motion fade stay.
  Drawing belongs to `themes-and-design.md`; geometry rules to `logging-and-inputs.md`.
- **Habit tiles** (logging 19, Improve; logging 43). Each tile shows today's total, the person's line if set, a small
  7-day spark, and a visible +1. A tap on the tile opens the **habit page**: the day's entries, log and urge
  buttons, "Start a night out" (logging 31), the habit's trend and its whole history. The tile flashes on a log.
- **Meals** (logging 44, food 5). One line: the day's meals, energy and protein. A tap opens the full nutrient day in
  Food. Absent when Food was not chosen or nothing is logged.
- **The session.** On a training day it is a Need at the top and a mark on the dial; once done it stays in the day as
  one line with its length, which opens the session's record. There is no separate session card and no "Add a
  training plan" prompt (logging 45, Merge).
- **Day note** (logging 30, Improve). "Add a note about this day" is always present under the tiles, on any day.
- **The Trends strip at the foot of Today goes** (logging 46 and trends 9, form changed; section 8). Its job is done
  by each tile's spark, the strip's comparison line and the labelled History place.

**Waits on Jack:** whether a tile may carry a visible +1 that logs one (question 6). If no, the +1 leaves the tile
and stays on the habit page and in the Log fan; day 1's first-log row still has its own +1 chips.

**Waits on Jack:** whether resisted urges are shown back (question 5). If yes, the habit page shows the count of
urges passed beside the total. Today's tiles show totals only either way.

## 5. Navigation and places

### The bar

One bar on every place: up to four tabs, then the coach bar and the Log button above them.

- **Today** and **History**: everyone.
- **Training** and **Food**: only people who chose them.
- **The coach bar**: a one-line field, "Ask or tell your coach", always above the tabs.
- **Log**: one round button at the bar's trailing edge; it opens the Log fan.

A person with habits only has two tabs, and never sees a training or food surface they did not ask for (rule 4;
[zoe](../../uat/2026-12-17/zoe.md)). Areas are added from Settings or by asking the coach, and the tab appears then.

**The Coach is not a tab.** Tapping the coach bar raises the conversation over wherever the person is, keeping that
place and its scroll underneath. Its composer carries the Log button and "type or say it", so logging stays one tap
away inside it. A card's link closes the conversation and opens the named route. This makes the Coach the front door
without making it look like a training tab (UAT theme 2; trends 1).

**How it is built.** One custom bar in every theme, drawn by the design system (`themes-and-design.md`), over a
plain `TabView` whose own bar is hidden (spine 3a, decision 10). It does not use the iOS 26 tab view bottom accessory,
which Apple's developer forums report misbehaving across 26.0 and 26.1 (visibility that cannot be controlled, an
empty gap when hidden). The bar is still seen working on Jack's iPhone before anything is built on it (rule 10).

### Sheets and pages

- **Sheets are for one short task**: the amount sheet, the urge sheet, the mood wheel, a picker, a Need's longer
  form. A sheet never holds something to browse.
- **Everything browsable is a page pushed inside its place**, so the bar stays live above it. Trends becomes a page
  in History, not a sheet over Today; the dead tab bar four testers hit cannot occur (UAT theme 9).
- **Each place keeps its own stack and scroll** (trends 1). Selecting the tab already shown returns to its root.
- **Every destination is a route constant**: each place, a day, a habit page, a finding, a session, a Need, a
  Settings row. Screens, coach cards, notifications, widgets and Siri all open routes; copy that names a place uses
  the same constant (rule 6).
- **A running session is not in the view tree** (rule 8). While one runs, the coach bar shows its step and clock at
  the leading edge; a tap opens the player. No route, notification tap or intent can end it; a test opens every route
  during a session and checks the session is intact. The session's state is `watch-and-system.md`'s.

### How the places nest

| Place | Root | Inside |
| --- | --- | --- |
| Today | Needs, strip, the day | Habit page; the day note; a Need's form |
| History | A search field at the top (trends 24), then Trends, Patterns, Journal, Look back, Report and export | Each habit's page; a finding; an experiment; a day opened from a chart; the year and the Letter |
| Training | This week's plan | The player; progress; a session's record; the profile |
| Food | Today's nutrient day | Foods; kitchen; the week's meals; shopping; when you eat; weight; household |
| Settings | Opened from the person button at the top of Today; one page | Account; Habits; Reminders; Coach and privacy (the consent, "What leaves the device"); Training; Food; Appearance; App lock; About |

The logo menu is gone (trends 2, Drop): every item it held has a labelled home above. Settings is not a tab, because
it is visited rarely and every non-security setting can also be changed by asking the coach (trends 4, account 16). Wide
windows, the rail and split view wait for the iPad and Mac builds (logging 21, trends 20; decision 5).

## 6. Notifications, in full

Penchant notifies for two reasons only: a model needs an answer at a moment it chose, or the person scheduled the
moment. Everything else waits in Needs for the next open.

### The notifications that exist

| Notification | Why it cannot wait | On when | Time | Daily limit |
| --- | --- | --- | --- | --- |
| The check-in ("Any urge right now?", then a feeling) | A fair sample needs moments the person did not pick; the answer counts for 60 minutes | The person accepted "Start check-ins" | Random moments in their window (default 09:00 to 21:00) | Off, 1 or 3, their choice; default 3 |
| The coach's check-in | The person and the coach agreed the moment | The person asked the coach, or agreed in a confirm card | The agreed time, outside quiet hours | 1 a day, 3 pending; outside the check-in budget, never within 30 minutes of a random moment |
| Session time | The session has a time | The person said yes when the first one was due | Their training time | 1 per session |
| Next-morning check | Unanswered counts as fine, so a bad morning is lost to the plan for good | Training on; off with one switch | 09:00 the morning after a done session | 1 |
| "Still there?" | The answer is truest at 15 minutes | Accepted at the first urge logged ("Ask me in 15 minutes?") | 15 minutes after an urge | 1 per urge |
| Experiment rule | The rule has a time of day | Asked for when starting the experiment | The time the person set | 1 |
| "Still going?" | A session is running now | Always, while a session runs past its end | 30 minutes past the last step's planned end | 1 per session |
| Step alerts, in-session cues | The next step starts now and the phone is locked with no Watch (`watch-and-system.md` section 5) | Only while a session runs, phone locked, no Watch | Each step change in the next 15 minutes, re-planned as the session moves | At most 12 pending; outside the ceiling, like "Still going?", because the person started the session |
| Weigh-in | The person asked to be told | Only if asked (off by default) | Their weekday, 08:00 | 1 a week |

Gone: weekly review ready (now Monday's strip line), and, each replaced by a Need on the next open, the heavy-day prompt, the intake re-ask, the
coach's 48-hour "gone quiet" notice, the default weigh-in reminder, the guest-expiry sheet, and (on the lean) the
daily reminder. A backup is never a notification.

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
- **Actions open the app.** A notification's buttons bring Penchant to the front on that Need with its answer ready;
  nothing is written in the background, because the journal key is not available there today (seam assumed).
- **Permission is asked once, at the first yes.** Never at launch or in set-up (training 1). If refused, nothing is
  scheduled, nothing is recorded as unanswered, the Needs still appear on open, and one row says reminders are off
  with a link to iPhone Settings.
- **No badge on the app icon.** Inside the app, the Today tab carries a dot only while a Closing Need exists; every
  such Need can be answered "nothing", so the dot can always be cleared ([dan](../../uat/2026-12-17/dan.md)).

### Caps and quiet hours

- **A ceiling of 6 a day**, everything included except "Still there?", "Still going?" and step alerts, which answer
  something the person did minutes ago or is doing now. If a day's plan would pass 6, the planner drops the farthest-down item in the table's
  order and its Need still shows on open.
- **No hourly check-ins.** Today's third choice, hourly, cannot fit the ceiling or the 64-request limit, and the
  debt register already finds it over-reports (`insights-calibration/mood-before-moment-hourly-prompts`). The choice
  is off, 1 or 3 a day (spine 3a, decision 1).
- **The coach's check-ins sit outside the budget** (spine 3a, decision 2). At most one a day, on top of the person's
  chosen number of random check-ins, never within 30 minutes of a random moment. They never take or remove a random
  moment, so the drawn sample stays as drawn.
- **Quiet hours**, one setting, default 22:00 to 07:00. Nothing the app or the coach chose fires inside them: the
  check-in window is clipped to them, and a coach check-in proposed inside them is refused with the nearest allowed
  time offered (rule 3). Times the person set themselves (training time, an experiment's rule, the weigh-in) fire when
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

At most 57 requests are pending at once: 21 check-ins (3 a day for 7 days), 7 session times, 7 experiment rules, 3
coach check-ins, 3 "Still there?", 2 next-morning checks, one each for "Still going?" and the weigh-in, and 12 step
alerts while a session runs locked with no Watch.

iOS allows 64 pending requests per app (confirmed by an Apple engineer on the developer forums). Reports disagree on
which requests survive past 64, so the planner never passes 60: it sorts by fire time and cuts from the far end.
The current app lets check-ins alone take 32 (`lib/reminder/check_ins.dart:24`); 7 days at 3 a day is enough.

Before this is called done, each notification is seen arriving on Jack's iPhone and Watch, tapped, and answered from
its buttons, and the run is recorded (rule 10; the debt item on notification taps and actions).

**Waits on Jack:** the daily ceiling and the default check-in pace (collected question 24). On the lean the ceiling
falls to 4 and accepting check-ins starts at once a day, rising to three only when a model says it needs them and the
person agrees.

**Waits on Jack:** whether training keeps its standing score (question 7). It changes only words: an owed-session
row says what the miss costs in standing if the number stays, and says only "owed" if it goes.

## 7. How the coach reads the same list

The coach has no list of its own. It reads `NeedsResult`.

- **Phone tier** (decision 4). "What do you need from me?", "what's next?", "anything due?" are answered on the phone
  with a Needs card: the same row components as Today (seam 5), each answerable in the card through the same actions.
  Answering there ticks the row on Today, because both read one store.
- **Claude tier.** Each request carries a short summary of open Needs: kind, tier, when it expires, and the action
  ids it offers. The words stay on the phone; the server knows the fixed vocabulary of kinds.
- **What leaves the device.** Only that summary, only on a request the person sent, and only for areas ticked on the
  consent: a Need whose `area` is unticked is left out, and its absence is not mentioned. Subject ids are sent only
  where the coach must act on the record (a session id, a habit id). The engine itself sends nothing, and with no
  consent nothing about Needs leaves at all. The reply's "what I read" line counts Needs as read under their areas.
- **The coach resolves Needs through their actions**, with the same checks, confirm card and undo as a tap (rule 3).
- **The coach creates Needs only by creating their sources**: a session for today, a check-in, a commitment, a
  re-test date, an experiment. Bev's walk appears on Today because it is a session in the store, not because the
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
- **Needs first.** The opening screen is Needs; a proactive turn's result lands in the thread and, if it carries
  something to do, as the Need it resolves (a written week clears "Week not written"). It never covers Today.
- **Order when several are due:** the debrief, then the coach's check-in, then the week, then the weekly read; one
  per open, the rest on the next open or when the person opens the coach. Each needs consent and counts against the
  allowance; with either missing, nothing runs and nothing is said.

## 8. Verdicts overruled

| Verdict | Overruled by | Reason |
| --- | --- | --- |
| logging 22: "Last night" as a checklist card | Strip, rank 2 | It asks nothing, so it cannot be ticked (merge table, "One opening checklist"; insights 5 agrees). |
| trends 21: "Your year is ready" as a checklist item | Strip, rank 6 | Same rule. |
| trends 3: sync line at the top of the checklist | Strip, rank 1; refused changes are the Need | Waiting writes need nothing from the person; refused ones do. |
| logging 47: Tonight for households only | Everyone with a meal plan | Food 16; food testers found nothing about food on Today. |
| mood 9: a due check-in stays to the end of its day | Leaves after 60 minutes | A later answer does not count, and a row that cannot count contradicts state (rule 6). Flips with question 13. |
| needs group A: next-morning check loses its notification | Keeps one, 09:00 | Training 15 and 27: a missed bad morning is lost to the plan for good. |
| training 27: the 48-hour quiet notice stays while the coach runs the plan | Dropped | It serves no model (merge table). |
| logging 26: an hourly check-in choice | Off, 1 or 3 a day | It cannot fit the daily ceiling or the pending limit, and the register finds it over-reports. |
| training 21: a slow reply can notify when ready | A ninth kind only if M0 proves a local post works | Every notification here is local; no remote push. Otherwise the reply waits as a strip line (spine 3a, decision 7). |
| logging 46, trends 9 and 10: the Trends strip at Today's foot, Trends as a sheet | Tile sparks, the strip's comparison line, Trends as a History page | Kept in substance. Found "by chance" by one tester, and the sheet killed the tab bar for four. |

## Seams I assumed

- **Actions** (`coach-kit-and-actions.md`): every answer in the Need table is an action with undo, the "nothing"
  answers included, plus a put-away action that writes `NeedState` (`need.putAway`, now a catalogue row). The Needs card reuses Today's row component.
- **The store** (`data-sync-and-sealing.md`): a typed snapshot the engine reads synchronously; a sealed device file
  for `NeedState`; refused writes listed as records; a withdrawn prompt writes nothing to the server, and the
  phone's sealed prompt file keeps each prompt's drawn moment, odds and state (spine 3a, decision 3); the journal key is not available to background notification actions, as today.
  On a phone with both apps, the person switches the frozen app's reminders off; the Swift app cannot remove them.
- **Models** (`insights-and-models.md`): `ModelOutputs` carries the heavy-day verdict, last night, new findings, the
  plain comparison, body load at bedtime and each model's threshold and progress. It confirms or replaces two rules
  of mine: what counts as a gap yesterday. The late-night window to 05:00 ("last night") is the engine DayModel's rule
  (spine 3a, decision 4).
- **Logging** (`logging-and-inputs.md`): the check-in's content and schedule (off, 1 or 3 a day), the Log fan, the amount
  sheet opening on the shown day, the dial's geometry, and first run (logging 1 and 2), which asks what the person
  wants to keep and so sets the tabs and which Needs can exist.
- **Coach pipeline** (`coach-brain.md`): requests carry the Needs summary filtered by consent area; the phone tier
  recognises the "what's next" family; the consent's areas match `ConsentArea`.
- **Watch and system** (`watch-and-system.md`): the session's state outside the view tree; the "next on your list"
  widget (training 19) and the Watch show the first Need's discreet words from a file the phone writes; a paired
  Watch is a `DeviceFacts` field.
- **Design** (`themes-and-design.md`): the Need row, the strip line and the bar are kit components in Terminal and
  Neon, tested at the largest text size.
- **The spine.** Not broken, with one reading to confirm: the spine counts Settings as a place; here it is a page
  opened from Today, not a tab. A grep of the other section files found no conflicting bar or push design.

## New questions for Jack

1. **Should the Coach be a field that is always on screen, or a tab?** Today the Coach is one tab of four and reads
   as a training page; eight testers were unsure it was the place to ask about habits or food. Option A: a one-line
   "Ask or tell your coach" field sits above the tabs on every screen, and tapping it raises the conversation over
   where you are. It costs a strip of screen height everywhere and a bar of our own, proven on your phone first.
   Option B: the Coach is a tab. Simpler and certain to work, but
   it is one of several equals again and leaving it loses your place. Lean: A, with B as the fallback if the field
   fails on a device. If you do nothing: A is designed.
2. **May a check-in break through a Focus?** A check-in's answer counts for 60 minutes. If your phone is in a Focus
   or holds notifications for a summary, an ordinary notification arrives late and that sample is lost. Option A:
   ordinary delivery; some check-ins are missed, and Penchant never overrides your Focus. Option B: mark check-ins
   Time Sensitive; more are answered in time, but Penchant interrupts a Focus up to three times a day, and iOS will
   periodically ask whether you still want that. Lean: A. Nothing else in the app would use B. If you do nothing: A.
3. **Should Penchant ever put a number on its app icon?** Today the Coach tab carries a count that one tester could
   clear only by saying yes to something he did not have. Option A: no badge on the icon at all; a dot on the Today
   tab only while something is about to expire. Option B: the icon shows the number of expiring items; more pull to
   open, and a red number on a habit journal. Lean: A. If you do nothing: A.
