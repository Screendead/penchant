# What the app needs from the user, and when

**Claude's proposal, not a decision.** This is inventory and a suggested grouping for the rebuild plan. Jack decides.

It lists every input that a feature or model depends on, and when that input is needed. For each one it says what the
input feeds, how often it is needed, what is lost if it is missed and for how long, how the app asks today, and what
the 17 December simulated user test (UAT) showed. The last section sorts the needs into three groups: the opening
"what I need from you today" checklist, notifications, and things that should never interrupt.

## How to read this

- Facts from code are cited as `path:line`. Facts that only a doc states say "doc only". Guesses say "inferred".
- UAT reports are linked as `[name](../../uat/2026-12-17/name.md)`. The test ran on a simulator with no Watch, no
  iCloud and seeded data (`docs/uat/2026-12-17/README.md`, "Limits of the evidence").
- **No UAT report shows a notification arriving.** Tom switched check-ins on but did not wait ([tom](../../uat/2026-12-17/tom.md)).
  Pat's notifications were off at the phone level ([pat](../../uat/2026-12-17/pat.md)). So "not tested" below means
  exactly that. It does not mean testers had no complaints.
- "Off by default" means the person must find a switch in Settings before the app asks at all.

### Five open calls this depends on

Where a row or group depends on one of Jack's open calls, it names the call in plain words:

- **Freeze**: whether the current app is frozen while the rebuild is made.
- **What the coach sees**: how much of the journal the coach may read. The recommendation is everything, after one consent.
- **One coach**: whether the eight separate Claude features become abilities of one coach. The recommendation is yes.
- **On-phone handling**: whether routine requests are handled on the phone, with Claude used only for open-ended
  ones. The recommendation is yes.
- **First platform**: what the first build runs on. The recommendation is iPhone and Watch on iOS 26 or later.

## 1. Logging and Today

| Need | Feeds | How often | Lost if missed, and for how long | How the app asks today | UAT | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| **Habit entries** (count or amount, time) | Everything: Today, Trends, Insights, weekly review, Call it scoring, heavy-day, readiness (alcohol), coach, Ask, letter, export | Each time it happens | Permanent unless backfilled. A day with no entries reads as zero (inferred: no "missed" state exists; "Clean day" writes nothing). Totals, findings and verdicts are wrong for that day | Nothing by default. Optional daily reminder, off by default, 21:00: "Anything to add to today?" | Logging was the one thing that worked from Today: + button and hold-to-log ([kev](../../uat/2026-12-17/kev.md), [liam](../../uat/2026-12-17/liam.md), [ines](../../uat/2026-12-17/ines.md)). Maya came to fix last night's missed wine and coffee ([maya](../../uat/2026-12-17/maya.md)) | `lib/reminder/daily_nudge.dart:23-26`; Clean day writes nothing (doc only, `docs/product/logging-and-today.md:241-251`); consumers `docs/rebuild/inputs-inventory.md:61` |
| **"Clean day"** (a day with none) | Nothing. The press is not saved | Daily, only from the reminder | Nothing is lost, because nothing is kept (inferred: the models cannot tell a clean day from a forgotten one) | Action on the daily reminder notification | Not tested | `lib/reminder/daily_nudge.dart:25,146`; doc only `logging-and-today.md:247-249` |
| **Urge strength and "What was going on?" on an entry** (1-5, tags) | Insights urge comparison; triggers; Ask `entries.urge`; weekly review's top triggers | With an entry, optional | Lost for that entry. Insights has fewer tagged days | Fields on the entry sheet; nothing asks later | Tom liked the 1-5 question ([tom](../../uat/2026-12-17/tom.md)) | `docs/rebuild/inputs-inventory.md:63`; `lib/insights/check_in_urges.dart:11` |
| **A stand-alone urge**, then its outcome (Passed, Still there, Had one) | Trends rings; Insights streams (Mood on) | When an urge happens; outcome 15 min later | The outcome stays blank. The urge is kept | Long press on a tile. Optional "Still there?" notification 15 min later, off by default per device | Tom could not note a beaten craving without logging a cigarette. Nothing on Today suggested the long press ([tom](../../uat/2026-12-17/tom.md)) | `lib/reminder/daily_nudge.dart:37-40,195`; `lib/reminder/urge_check_in.dart:14`; doc only `logging-and-today.md:201-219` |
| **Day note after a heavy day** | Insights day tags; Ask `day_notes`; letter; report | When a day is heavy (above the 90th percentile of the last 90 days' use days; needs 10 use days and a habit 30 days old) | The note for that day. **Day notes can only be started from the heavy-day prompt**, so a missed prompt means no note | "Ask about heavy days" notification, off by default, at a set time (default 21:00), or 09:00 next morning about yesterday | Testers found the switch name confusing ([tom](../../uat/2026-12-17/tom.md), [pat](../../uat/2026-12-17/pat.md)). Ben's letter quoted day notes back to him ([ben](../../uat/2026-12-17/ben.md)) | `lib/reminder/heavy_day.dart:7-16,33-53`; `lib/reminder/heavy_day_nudge.dart:69-72`; only entry point: doc only `logging-and-today.md:271-280` |
| **Backfilling a missed entry** | Same as entries | When something was forgotten | See entries | Nothing asks. Moving to an earlier day on Today and logging there | Maya managed it partly ([maya](../../uat/2026-12-17/maya.md), [maya-2](../../uat/2026-12-17/maya-2.md)) | `docs/uat/2026-12-17/README.md` (Maya row) |
| **Opening the app** (for logs made outside the app to count) | Heavy-day check, mood prompts and unanswered records, coach turns, notice redraws | At least daily (inferred) | Heavy-day prompts for logs made while the app is closed wait for the next open. Coach turns never happen without an open (see Training) | Nothing | Not tested | Doc only `logging-and-today.md:268`; `mood.md:173-175`; `docs/rebuild/today-coach-reach.md:180-181` |

## 2. Random check-ins and mood

| Need | Feeds | How often | Lost if missed, and for how long | How the app asks today | UAT | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| **Random check-in answer** ("Any urge right now?", 0-5) | Insights: urges at entries against urges at ordinary moments (needs 14 days); streams family | 1, 3 (default) or hourly a day, at random times in a window (default 09:00-21:00) | That moment's sample, for good. The times are drawn days ahead and **are never tied to app use**, so the app cannot ask for them on opening instead | Notification, **off by default**, per device, Settings > Reminder. Hold to answer 0-5, or tap for a sheet | Tom wanted exactly this and found it ([tom](../../uat/2026-12-17/tom.md)). He wanted it offered after logging, not in Settings. Arrival not tested | `lib/reminder/check_ins.dart:13-63`; `lib/insights/check_in_urges.dart:11`; doc only `logging-and-today.md:221-239` |
| **Mood at a check-in** (the wheel that opens after a check-in answer) | Every mood comparison: mood or energy the day after a habit, and the other mood links | Same as check-ins | **Only a mood answered within 60 minutes of the prompt counts.** The app keeps later answers until the day ends, but the models ignore them. Each link needs 14 days that hold such a mood before it shows anything | Opens after the check-in answer, with Mood on (a Preview switch). No separate notification | **Marcus gave up twice.** Insights said "0 of 14 days with a mood at a check-in" after three weeks of self-logged moods. Nothing explained a check-in or offered to start one ([marcus](../../uat/2026-12-17/marcus.md), [marcus-2](../../uat/2026-12-17/marcus-2.md)) | `lib/insights/links/link_streams.dart:66,69-72,78-81`; `lib/insights/links/mood_base.dart:27`; `lib/insights/links/mood_copy.dart:42`; doc only `mood.md:157-158` |
| **Mood after a habit log** | Mood with entries; Today petals; mood history | About 1 in 3 logs by default | That entry's mood. It does not feed the day-after models (source is not `checkIn`) | The wheel opens in the app after a log | Ellie and Ines liked the logger ([ellie](../../uat/2026-12-17/ellie.md), [ines](../../uat/2026-12-17/ines.md)) | `lib/insights/links/link_streams.dart:78-81`; doc only `mood.md:146-150` |
| **A self-logged mood** | Mood history, Journal, Today | Whenever | Nothing for the models: a self-logged mood is class `self` and is not counted | + button | Marcus logged moods almost daily and none counted ([marcus](../../uat/2026-12-17/marcus.md)) | `docs/rebuild/inputs-inventory.md:92` |
| **Unanswered prompts** (recorded, never asked) | Stage 3 mood model, to allow for moods that went unrecorded | Automatic | n/a. A prompt withdrawn by a switch is wrongly recorded as unanswered (debt) | Nothing | n/a | `tech-debt/insights-calibration/withdrawn-prompts-recorded-as-unanswered.md`; doc only `mood.md:167-183` |

What the coach may see changes these rows. Today the coach is never sent urges or check-ins (doc only,
`training-and-coach.md:537`). Under **what the coach sees** set to everything, the coach could explain check-ins to
someone like Marcus. Whether the coach's own check-ins and the random check-ins become one thing depends on **one coach**.

## 3. Training and the coach's inbox

The coach's inbox (`InboxKind`, `lib/train/home/home_model.dart:337-348`) is the nearest thing today to "what I need
from you today". It is worked out on the phone with no model call (`home_model.dart:389-551`), and it covers Training only.

| Need | Feeds | How often | Lost if missed, and for how long | How the app asks today | UAT | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| **Training setup** (days, time, kit, cardio, notifications) | The whole plan | Once | No plan | "Add a training plan" link on Today, then a setup of several steps | Dan, Alex and Bev found it fast ([dan](../../uat/2026-12-17/dan.md), [alex](../../uat/2026-12-17/alex.md), [bev](../../uat/2026-12-17/bev.md)). Habit-only users found it unwanted on Today ([zoe](../../uat/2026-12-17/zoe.md)) | `docs/rebuild/uat-against-the-vision.md:36-80` |
| **Placement**: "Where are you starting from?" | The start week of the programme | Once, until answered | The plan starts at the wrong level | Inbox row (top priority) | New plans started at "Week 3 of 16" or "Week 7 of 16" ([dan](../../uat/2026-12-17/dan.md), [alex](../../uat/2026-12-17/alex.md), [bev](../../uat/2026-12-17/bev.md)) | `lib/train/home/home_model.dart:406-416` |
| **Doing the session**, or logging it without the player | Plan progress (a week is clean at 80% done), standing, streaks, coach, Insights `trainMissed`, Call it | On each planned day | The session becomes owed or missed. Standing drops | Notification at the training time on each of the next 7 session days (on by default once set up). Today's session card | The player was liked ([dan](../../uat/2026-12-17/dan.md), [alex](../../uat/2026-12-17/alex.md), [bev](../../uat/2026-12-17/bev.md)). Bev's coach-added walk did not show on Today ([bev-2](../../uat/2026-12-17/bev-2.md)) | `lib/train/train_notices.dart:15-18`; doc only `training-and-coach.md:52-57,739-746` |
| **Finish a session left running** ("Still going?") | A correct session log and end time | During a session in the player | The session runs on with a wrong length until the person ends it (inferred) | Alert 30 minutes past the last step's planned end: "Finish in Penchant when you stop" (iPhone, through the Live Activity channel) | Not tested; listed as unproven on a device | `lib/train/player/player_cues.dart:39-46,249-253`; `tech-debt/unverified-on-device/notification-taps-and-actions.md` |
| **Feedback after a session** ("How did it go?") | The "bad check-in" rule that moves the plan back; the coach's debrief | After each session | Feedback is asked only for 48 hours. While the coach runs the plan, none of its own turns go while feedback waits | Inbox row; the player opens the debrief at the end | Not reached in UAT beyond the debrief page | `lib/train/debrief/debrief_facts.dart:21,60-66,139-144`; `home_model.dart:452-474`; doc only `training-and-coach.md:386-389` |
| **Next-morning check** ("How do you feel this morning?") | The bad check-in rule: some answers move the plan back a week | After each session that was done (not snacks or skips) | Asked only 12 to 48 hours after the session. **Unanswered counts as fine**, so a bad morning is lost for good | Inbox row and a 09:00 notification the next morning | Not tested | `lib/train/plan.dart:44-62`; `lib/train/train_notices.dart:35-46`; doc only `training-and-coach.md:57-61,390` |
| **Log a Watch workout** ("Finished on your Watch") | Session log, plan progress | After a Watch workout | Offered only for today and yesterday, which is as far back as the Watch reports | Inbox row | No Watch in UAT | `home_model.dart:441-451,553-556` |
| **Owed sessions**: make up or plan | Standing; owed count | After a full or light miss | Stays owed until made up or written off. Not lost | One inbox row and a Today line | Not reached | `home_model.dart:476-491`; doc only `training-and-coach.md:480-481` |
| **Commitments** ("You said: ...") | Standing (kept +20, broken -40); coach | Due within a day | Settled when the deadline's day closes; a broken one never reopens | Inbox row | Not reached | `lib/train/coach/coach_state.dart:137-141`; `home_model.dart:493-507`; doc only `training-and-coach.md:475-476` |
| **The intake** (120 questions, 15 sections, all skippable) | Plan defaults, bounds, what a miss costs, meal guide; the coach | Once, then a re-ask every 8 weeks, or when the coach marks answers out of date | Nothing breaks. The plan and meal guide use defaults. The coach keeps naming it | Inbox row ("Tell your coach about you"). One re-ask notification at the training time | Coach replies named "the intake" to people who had never seen it ([sam-2](../../uat/2026-12-17/sam-2.md), [raj-2](../../uat/2026-12-17/raj-2.md), [ben-2](../../uat/2026-12-17/ben-2.md), [marcus-2](../../uat/2026-12-17/marcus-2.md)) | `lib/train/coach/intake.dart:228,285-290`; `lib/train/intake/intake_card.dart:12-18`; `train_notices.dart:27-28`; doc only `training-and-coach.md:647-651` |
| **Week to start** ("Your week is not written yet") | The coach's written week | Weekly, while the coach runs the plan | The fixed programme serves the week instead | Inbox row | Not reached | `home_model.dart:530-539`; doc only `training-and-coach.md:684` |
| **Weekly verdict** (the coach's weekly grade, `verdictDue`): opening Training or Coach from Sunday 17:00 to Monday | A grade from A to F with a paragraph, kept for good on Progress | Weekly, while the coach runs the plan | **The grade is due only from Sunday 17:00 to the end of Monday, and only on an open or a tapped notice.** No open in that window means no grade for that week (inferred from the window) | Nothing asks | Not reached | `lib/train/coach/proactive.dart:60-69,155-158`; `today-coach-reach.md:180-181` |
| **Answer the coach's check-ins** (up to 3, set by the coach) | The coach's next turn | When the coach sets one, 15 min to 14 days ahead | The coach's turn waits until the next open | Notification, 07:00-21:59, while the coach runs the plan. A 48-hour "quiet" notice too | Bev's coach set a "Check-in for Thursday at 10:00". She was unsure whether it was a reminder or a check-in ([bev-2](../../uat/2026-12-17/bev-2.md)) | `lib/train/train_notices.dart:20-32,51-57`; doc only `training-and-coach.md:748-752` |
| **Re-test results** (a timed 5 km, a 5-rep max) | Block progress; Progress page; kept for good | On the dates in the coach's block (up to 8) | Nothing asks. The date passes. The result is recorded only when the person tells the coach (`record_retest`) | **Nothing**: no card, inbox row or notice found (inferred from a search of `lib/train/home` and `train_notices.dart`) | Dan's coach set dated check-ins ending in a 5k ([dan-2](../../uat/2026-12-17/dan-2.md)) | `lib/train/coach/block.dart:1-24,60-80`; `lib/train/coach/apply.dart:1547`; `lib/train/coach/chat_words.dart:62` |
| **Weigh-in** | The weight the whole app uses (meal guide, coach, readiness's alcohol scaling, 65 kg if none) | Weekly | The latest weight goes stale. Readiness falls back to 65 kg with no weight | Notification, on by default once Training is set up, Monday 08:00, skipped if logged that day. Log button wedge | No tester logged one. Alex wanted last weights carried into the player ([alex](../../uat/2026-12-17/alex.md)) | `lib/train/body/weigh_in_notice.dart:1-50`; doc only `food-and-kitchen.md:412-437`, `training-and-coach.md:92` |
| **Workout app permission** ("Sessions on your Apple Watch?") | Each day's session on the Watch | Once | No sessions on the Watch | Inbox row, counted on the Coach badge | **Dan, with no Watch, could clear the badge only by saying yes** ([dan](../../uat/2026-12-17/dan.md)) | `home_model.dart:541-549`; `uat-against-the-vision.md:318-319` |
| **Coach Health wording again** ("Share more with your coach?") | What the coach reads from Health | When the app can read more | The coach keeps reading at the old level | Inbox row | Not reached | `home_model.dart:417-425` |
| **"Let the coach run my plan"** and the coach's share switches (habits, Health, calendar, mood, Insights) | Everything the coach sees and does by itself | Once each | **Off by default.** The coach said "Nothing is logged" to people with months of entries. Without a training profile the switches are hidden | Coach settings, behind Train setup | Seven re-run testers were told nothing was logged or that the coach could not see their habits: Maya, Sam, Rosa, Ben, Marcus, Raj and Zoe ([README](../../uat/2026-12-17/README.md), "What the re-run shows"; [sam-2](../../uat/2026-12-17/sam-2.md), [raj-2](../../uat/2026-12-17/raj-2.md)). First-run coach failures were a test-build fault and are not counted | `lib/train/coach/talk.dart:460-462`; `lib/train/settings/coach_settings_page.dart:268-278,367` (checked on current master, after the coach-without-profile fix) |

The Watch rows depend on **first platform**. Whether the inbox becomes the opening checklist for the whole app, built
without a model call as `inboxOf` is today, depends on **on-phone handling**.

## 4. Insights, weekly review and Call it

| Need | Feeds | How often | Lost if missed, and for how long | How the app asks today | UAT | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| **Apple Health read access** (sleep, heart, HRV, steps, workouts, State of Mind and more) | Every Insights finding, Last night, recovery, readiness, the weekly review's findings, experiments, the coach's Health share | Once. Again when the app can read new types ("Allow new Health data") | No findings at all. Readiness never eases a day. Health can backfill history, so little is lost for good once granted (inferred) | A card at the top of Insights, only on a tap. Trends says "Connect Health in Insights" with no link | Sam's card still said "Connect" after he allowed, so he thought it failed ([sam](../../uat/2026-12-17/sam.md), [sam-2](../../uat/2026-12-17/sam-2.md)). Priya skipped it ([priya](../../uat/2026-12-17/priya.md)) | Doc only `insights.md:33-46`; Last night needs 14 of 28 nights `lib/insights/last_night.dart:6-9` |
| **Places (Always), Photos, Calendar, Reminders** | Places findings; calendar busy days; reminders timing | Once each | Places has no history before it is turned on, so every day without it is lost for good. Photos can backfill places | Cards on Insights, on a tap | No tester connected any ([priya](../../uat/2026-12-17/priya.md)) | Doc only `insights.md:47-61`; `inputs-inventory.md:257` |
| **Following an experiment's rule** on rule days | The experiment's result | Daily for 2 to 16 weeks | A broken rule day still counts as a rule day and is reported as missed. The result gets weaker | Today shows the day's rule. Optional notification ("Experiment, day 9 of 42"), asked for only when turned on | Not reached | Doc only `insights.md:285-323`; `lib/reminder/daily_nudge.dart:511-519` |
| **Reading the weekly review** | Nothing is collected; the person sees findings new or no longer clear | Weekly, Monday | Nothing is lost. The page stays readable | Notification, off by default, Monday 09:00: "Last week's review is ready." | Testers wanted verdicts on Today, not a page to find ([raj](../../uat/2026-12-17/raj.md), [sue](../../uat/2026-12-17/sue.md)) | `lib/reminder/daily_nudge.dart:32,246-247,483-488`; doc only `insights.md:347-363` |
| **Call it: the weekly guess** | The person's calibration score (needs 4 scored weeks) | Weekly | **The call can be made only on Monday and locks at midnight.** A missed Monday loses that week for good. Calls are device-only and not in backup | **Nothing.** No notification (the scheduler has no Call it method), no Today card. Preview switch, three menus deep | **Lena was blocked on both runs**: Thursday, so no game. She asked for a Monday nudge and a Today card ([lena](../../uat/2026-12-17/lena.md), [lena-2](../../uat/2026-12-17/lena-2.md)) | `lib/call_it/calls.dart:145-150` (`callLocksAt`, `callOpen`); scheduler list `lib/reminder/daily_nudge.dart:264-304`; doc only `insights.md:365-383` |

## 5. Food

| Need | Feeds | How often | Lost if missed, and for how long | How the app asks today | UAT | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| **Meals** | Food Day, Food Trends, "When you eat", the meal guide, the coach | Each meal | That meal, unless backfilled. "When you eat" has gaps | Nothing, except a coach food check-in if the coach sets one ("checking in on what you've eaten") | Jo logged meals by typing to the coach ([jo-2](../../uat/2026-12-17/jo-2.md)). Liam logged a takeaway at once ([liam](../../uat/2026-12-17/liam.md)) | `lib/train/train_notices.dart:51-56`; doc only `food-and-kitchen.md:25-48` |
| **Tonight's dinner** and "I had this" on planned meals | Kitchen stock; shopping list | Daily, when a plan exists | The kitchen drifts from what is really there (inferred) | `TonightCard` on Today | Jo could not plan dinners without the coach ([jo](../../uat/2026-12-17/jo.md)) | `lib/vice_tracker.dart:898`; doc only `food-and-kitchen.md:220-238,365-380` |
| **Food intake answers** (diet, buying level, budget) | Meal guide; shopping; coach | Once | Defaults are used | Intake sections; Settings > Food | Not mentioned | `inputs-inventory.md:106` |

## 6. Account, key and backup

| Need | Feeds | How often | Lost if missed, and for how long | How the app asks today | UAT | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| **Notification permission** | Every row above that uses a notification | Once, then only in system Settings | Every notification, for good, until the person changes it in system Settings | Asked when a switch is first turned on, and at the end of Training setup | Bev said Don't Allow at setup ([bev](../../uat/2026-12-17/bev.md)). Dan and Alex allowed ([dan](../../uat/2026-12-17/dan.md), [alex](../../uat/2026-12-17/alex.md)). Pat found notifications off at the phone level ([pat](../../uat/2026-12-17/pat.md)) | `lib/reminder/daily_nudge.dart:26-30`; doc only `logging-and-today.md:255` |
| **Other permissions**: microphone and speech (talking to the coach, Say it), camera (label reader, food photos), Face ID (App lock), photo library, Health write (strength entries, State of Mind), location, calendar, reminders | The feature that asks | Once each, at first use | Only that feature stops; the rest works | The system sheet when the feature is first used. Info.plist lists 14 usage descriptions | Nadia's App lock asked for the passcode on a simulator with no Face ID ([nadia-2](../../uat/2026-12-17/nadia-2.md)). Others not tested | `ios/Runner/Info.plist` (`NS*UsageDescription` keys) |
| **Save the recovery key** (and confirm the last group) | The one way back into the journal if every device and iCloud Keychain are lost | Once | **The whole journal, for good, if devices and Keychain are lost.** A backup is useless without its key | Today card "Save your recovery key", 7 days after the first entry, until saved or dismissed | Nadia and Chris praised the design. Nadia's correct check went silent. She could save a backup before ever seeing the key ([nadia](../../uat/2026-12-17/nadia.md), [chris](../../uat/2026-12-17/chris.md)) | `lib/journal_key/recovery_key_screens.dart:118`; doc only `account-privacy-and-platform.md:176-196` |
| **Save a backup** | A restorable copy of the journal | Monthly | Everything since the last backup, if the account is lost | Today card "Save a backup" once a month, only after the key has been saved for a month. **Never a notification** | Nadia saved to the same phone (no iCloud on the simulator). Chris wanted "new phone" guidance ([nadia-2](../../uat/2026-12-17/nadia-2.md), [chris](../../uat/2026-12-17/chris.md)) | `lib/backup/backup_page.dart:777`; doc only `account-privacy-and-platform.md:213-245` |
| **Enter the recovery key on a new device** (if iCloud Keychain does not deliver the journal key) | Opening the journal | On a new device | Nothing shows or saves until the key arrives or is typed | A full page: "Waiting for your journal key", with "enter your recovery key instead" | Not tested (no iCloud) | `lib/journal_key/recovery_key_screens.dart:761`; doc only `account-privacy-and-platform.md:156-174` |
| **Save a guest journal** (link Apple or email) | Keeping the journal at all | Once, within 30 days | **The whole guest journal**: the service may erase it after 30 days | Today banner from day 20; a sheet once a day in the last 3 days | Nadia saved a backup as a guest and only then learned restore needs an account ([nadia](../../uat/2026-12-17/nadia.md)) | `lib/account/guest_expiry.dart:1-25`; doc only `account-privacy-and-platform.md:52-72` |
| **Verify the email** | Every Claude feature (callables refuse an unverified email or a guest) | Once | No Claude feature works | A verification link on adding an email | Not reached | CLAUDE.md "Claude features" (`claudeAllowedProvider`, `verifiedCaller`); doc only `account-privacy-and-platform.md:62-63` |

## 7. Grouping proposal

Every row in sections 1 to 6 sits in exactly one group below, or under "Not an ask". The "Today" column says where the
proposal changes what the app does now.

### A. The opening checklist: "what I need from you today"

Things the app can ask for whenever the person opens it. Waiting a few hours costs little, and each is quick to answer.

| Item | Why here | Shows | Today | Evidence |
| --- | --- | --- | --- | --- |
| Next-morning check | Asked only 12 to 48 hours after; opening the app fits that window | Morning after a session | **Changes**: today it also has a 09:00 notification. Proposed: checklist only, because an unanswered check counts as fine anyway | Section 3; `lib/train/plan.dart:44-62` |
| Feedback after a session | Blocks the coach's own turns; asked only for 48 hours | After a session | Same (inbox row) | Section 3; `debrief_facts.dart:21` |
| Log a Watch workout | Reaches back only one day | Today and yesterday | Same | Section 3; `home_model.dart:553-556` |
| Owed sessions; commitments due | Settle by date | When due | Same | Section 3 |
| Placement; intake and its re-ask; week to start | One-off or slow-moving | Until done or dismissed | **Changes**: the re-ask notification goes; the row stays | Section 3; `train_notices.dart:27-28` |
| Weekly verdict (the coach's weekly grade) | Needs only an open from Sunday 17:00 to Monday. A checklist row on those days gives a reason to open | Sunday evening, Monday | **Changes**: today nothing asks, and a week with no open in the window gets no grade | Section 3; `proactive.dart:60-69` |
| Yesterday's gaps: "anything to add to yesterday?" | Backfilling is the only fix for a missed entry. Needs a rule for what counts as a gap (inferred, not built) | Morning | **New**; replaces the daily reminder notification | Section 1; [maya](../../uat/2026-12-17/maya.md) |
| Heavy-day note, as "anything different about yesterday?" | The only way to start a day note. A day late is acceptable (inferred trade-off) | Morning after a heavy day | **Changes**: today a notification, off by default | Section 1; `heavy_day.dart:33-53` |
| Weigh-in, on its day | Weekly; harmless a few hours late | The chosen weekday | **Changes**: today a notification, on by default once Train is set up | Section 3; `weigh_in_notice.dart:1-50` |
| Call it, on Monday | Locks at midnight; Lena asked for a Today card | Monday only | **New**: nothing asks today | Section 4; `calls.dart:145-150`; [lena](../../uat/2026-12-17/lena.md) |
| Re-test due | Nothing asks today; the result is lost unless the person tells the coach | On the block's date | **New** | Section 3; `block.dart:60-80` |
| Experiment: today's rule | Today already shows it | Each rule day | Same | Section 4; doc only `insights.md:313-314` |
| Tonight's dinner, "I had this" | Daily, when a plan exists | Evening | Same (`TonightCard`) | Section 5; `vice_tracker.dart:898` |
| Recovery key; monthly backup | Low frequency, high stakes; already Today cards | 7 days in; then monthly | Same. Backup stays never a notification | Section 6; `recovery_key_screens.dart:118`; `backup_page.dart:777` |
| Health access, "Allow new Health data", other sources (Places, Calendar, Reminders, Photos) | Insights is empty without them. Ask once, with a reason, beside what needs it | When the feature is first useful | **Changes**: today a card on Insights, only on a tap | Section 4; [sam](../../uat/2026-12-17/sam.md) |
| The coach's share switches, "Let the coach run my plan", coach Health wording again | The coach is blind without them | Once | **Changes**: today hidden in Coach settings, behind Train setup. Depends on **what the coach sees** | Section 3; `coach_settings_page.dart:268-278,367` |
| Workout app permission | Once, and only for someone with a Watch | Once, dismissible | **Changes**: today a badge that only yes clears | Section 3; [dan](../../uat/2026-12-17/dan.md) |
| Verify the email | Claude features refuse without it | Until done | **New** as a checklist row (inferred: no Today card today) | Section 6 |
| Save a guest journal | Loses the journal | From day 20 | Same (banner, then sheet) | Section 6; `guest_expiry.dart` |
| Answer a coach check-in that came while away | The coach's turn waits for an open | When due | Same in effect: the turn runs on open | Section 3; `proactive.dart:149-153` |

This group rests on **on-phone handling**: it can be worked out on the phone with no model call, as `inboxOf` is
today (`home_model.dart:389-551`). Whether the coach writes these items or only links to them depends on **one
coach**. Under **first platform** set to iPhone and Watch, the Watch rows stay and Mac-only rows wait.

### B. Notifications

The moment matters and cannot wait for an open.

| Item | Why it cannot wait | Today | Evidence |
| --- | --- | --- | --- |
| Random check-ins, with mood | Times are drawn at random and never tied to app use, so they are a fair sample. A mood counts only within 60 minutes. Self-logged moods do not count | Off, in Settings. Proposed: offered where a model waits for them (open question 3) | Section 2; `check_ins.dart:13-63`; `link_streams.dart:66,78-81`; [marcus](../../uat/2026-12-17/marcus.md) |
| Session at the training time | The session has a time | Same, on once Train is set up | Section 3; `train_notices.dart:15-18` |
| The coach's check-ins (up to 3) | The coach chose the moment | Same, while the coach runs the plan | Section 3; `train_notices.dart:20-32` |
| Urge "Still there?" | The answer is truest at 15 minutes. It can still be set later from Trends' day view, so less is lost than for a check-in | Same, off per device | Section 1; `daily_nudge.dart:195`; doc only `logging-and-today.md:214-216` |
| Experiment rule reminder | The rule has a time of day | Same, asked for when turned on | Section 4; `daily_nudge.dart:511-519` |
| "Still going?" during a session | The session is running now | Same | Section 3; `player_cues.dart:249-253` |

One limit binds this group: iOS keeps 64 pending notifications for the whole app (`lib/reminder/check_ins.dart:16-18`),
and check-ins alone may take 32 (`check_ins.dart:24`). Whether the coach's check-ins and random check-ins merge
depends on **one coach**. Whether the coach may read check-in answers depends on **what the coach sees**.

### C. Never interrupt

No notification and no blocking screen. These wait for the person.

| Item | Why | Today | Evidence |
| --- | --- | --- | --- |
| Weekly review "is ready" | Collects nothing; nothing lost by reading later. Testers wanted the verdict on Today instead | **Changes**: notification (off by default) goes | Section 4; `daily_nudge.dart:32,246-247`; [raj](../../uat/2026-12-17/raj.md), [sue](../../uat/2026-12-17/sue.md) |
| Daily "anything to add to today?" reminder | Replaced by "yesterday's gaps" in A. "Clean day" saves nothing | **Changes**: notification (off by default) goes | Section 1; `daily_nudge.dart:23-26`; [pat](../../uat/2026-12-17/pat.md) |
| Gone-quiet notice | Nags about the coach, not about anything a model needs (inferred) | **Changes**: notification goes | Section 3; `train_notices.dart:22,31-32` |
| Mood after a habit log | Shows in the app after a log | Same | Section 2 |

### Not an ask

These are inputs the person gives when they choose. The app should make them quick, not ask for them.

| Item | Why | Evidence |
| --- | --- | --- |
| Habit entries, urge and tags on an entry, stand-alone urges, self-logged moods, meals, food intake answers | The person's own moment. The checklist only catches gaps afterwards | Sections 1, 2, 5 |
| Unanswered prompts | Recorded by the app, never asked | Section 2 |
| Opening the app | A result of A, not a separate ask | Section 1 |
| Notification permission; other permissions | Asked by the system at first use of the thing that needs it. Group B items ask for it when turned on | Section 6; `ios/Runner/Info.plist` |
| Recovery key entry on a new device | A full-screen gate by necessity, not an interruption to design | Section 6; `recovery_key_screens.dart:761` |
| Training setup | Started by the person | Section 3 |

### Debt this inventory touches

- Notification taps and actions have never been seen working on a device (`tech-debt/unverified-on-device/notification-taps-and-actions.md`).
- Prompts withdrawn by a switch are recorded as unanswered (`tech-debt/insights-calibration/withdrawn-prompts-recorded-as-unanswered.md`).
- The day-after comparisons need a check-in before the habit on two days running, so a habit that starts the day is
  refused (`tech-debt/insights-calibration/day-after-comparisons-reach-and-shrink.md`).
- A new recovery key does not revoke the old one (`tech-debt/firebase-data-layer/a-new-recovery-key-does-not-revoke-the-old-one.md`).

## Open questions for the plan

1. Should the opening checklist be one list for the whole app, with the Training inbox folded into it?
2. Should mood answered late to a check-in (after 60 minutes, same day) count for the models, or should the app stop
   saying it does?
3. Should random check-ins be offered where a model is waiting for them, rather than only in Settings?
4. Should the coach's weekly grade and Call it keep a single-day window, or wait for the next open?
5. Should a re-test due date become a checklist item?
6. Should "Clean day" be saved, so the models can tell a day with none from a day not logged?
7. Should the Freeze call matter here? If the current app is not frozen, quick fixes (a Call it card, an explained
   check-in on Insights) could ship before the rebuild. That depends on **freeze**.
