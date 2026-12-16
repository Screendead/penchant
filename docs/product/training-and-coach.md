# Training and the coach

Penchant has a training area. It gives the person a plan that starts at their own level and a session player on the
iPhone or Mac, with the Apple Watch alongside. It also has a coach the person talks to in plain words. The coach can
run the plan for them. After each session the app records what happened, asks how it went and keeps the score. That
score is a standing, streaks, sessions owed, and medals that are never taken away. There is no health screen, doctor
step or gate before training starts.

The area lives in three places of the app beside Today: **Training** (Plan and Progress), **Food**, and **Coach**.
The coach's chat is at the bottom of Coach, and its inbox is at the top. Food, the meal guide, the kitchen and
weigh-ins are other areas' features. They are named here only where training connects to them.

State marks used below: **Shipped**. **Preview** (behind a switch in Settings > Preview, named). **Partly built** (it
works, but a part is missing or not yet proven on a device).

## Setting up

**Shipped.** The first time the person opens Training, Plan offers to set it up. Setup asks one question a screen,
with a step count. Only the year of birth must be answered. Every other screen can be passed with "I'll set this
later", and the answer then takes its default. The plan starts when the person finishes.

Rules:
- Questions, in order:
  1. Year of birth.
  2. Where they train (home or a gym) and with what. The kit choices are a pull-up bar, dumbbells, a kettlebell, a
     band and a bench.
  3. What weights they have. This is asked only with dumbbells or a kettlebell, and can be skipped. Loads, below,
     says how weights work.
  4. Cardio activity: walking, running, cycling, elliptical, rowing or stairs.
  5. Training days.
  6. Time of day, session length and whether to get notifications.
  7. Where they are starting from:
     - "Starting from little" (new, or back after a long break) starts at week 1.
     - "I walk, but don't exercise" starts at week 3.
     - "I'm active" starts at week 5.
     - "I train most weeks" starts at week 7.
  8. Whether the coach runs the plan. This is asked only where the coach is available (Coach, below).
- Defaults: Monday, Wednesday and Friday at 18:00. Walking. Notifications on. No kit. Week 1.
- Setup saves once, at the end.
- Setup asks no weight. The weight comes from the intake or from weigh-ins.
- Someone who set up before the start-week question existed is asked it once, on Today. Nothing is scheduled until
  they answer.
- The maximum heart rate for all targets is worked out from age: 208 − 0.7 × age. Age comes from the year of birth.

## The programme and where it starts

**Shipped.** Without the coach running it, the plan is a fixed programme of 16 weeks. Weeks 1 to 4 rebuild from very
little. Week 5 is the base. Week 7 adds intervals. Weeks 8, 12 and 16 are lighter weeks, with less work. After week
16, weeks 13 to 16 repeat. The plan moves on only when the person does the work. A clean week moves them up a week. A
hard check-in holds them back. The calendar alone never moves the plan.

Rules:
- A week is clean when, over its 7 days, all of these hold:
  - no check-in says the session was too hard;
  - at least 80% of the week's sessions are done;
  - readiness eased no more than 2 days.
  An eased session that was done counts as done. An unanswered next-morning check counts as fine.
- A check-in is bad in any of these cases. Each one moves the plan back one week, from the day after the session:
  - the person's feedback calls the whole session too hard;
  - an older log says they felt unwell or wiped out straight after;
  - the next morning they answer "More tired than I'd expect from it" or "More exhausted, foggy, unwell, or sore all
    over".
  Ordinary tiredness and soreness in the trained muscles do not count.
- The plan moves back at most once in 7 days. It never moves below the chosen start week. In a lighter week it stays
  where it is.
- Nothing pauses or stops the plan.
- The person can move to any week from Settings (Programme). Logs are kept, and the plan carries on from the week
  they pick. "Start the programme again" (with a confirmation) does the same from week 1.
- On Plan, "Too easy? Move up a week" shows only while the fixed programme is in use.
- Sessions go on the chosen weekdays, at most two a day, with lifting first. If a week needs more days, it borrows the
  free days furthest from the chosen ones.
- Hard sessions are intervals and strength. They are placed so that:
  - two interval days never come in a row;
  - no interval day comes after a leg-heavy strength day;
  - strength and intervals fall on different days where possible;
  - as few hard days as possible are back to back, counting Sunday to Monday.
- The earliest weeks are daily by design. They do not use the chosen weekdays.
- Some weeks add movement snacks (two-minute bouts, and brisk stair snacks in some weeks). Plan mentions them, and the
  Log button's Workout choice can play one.

## Readiness: easing a day after a poor night

**Shipped (iPhone, with Health).** Each morning the app reads overnight recovery signals from Health on the device. It
also reads last evening's alcohol from the journal. These can only ever make today easier, never harder. When today
is eased, the session says why in plain sentences.

Rules:
- Signals:
  - Heart rate variability below the person's usual range, or falling two days running.
  - Resting heart rate above their usual range and at least 5 bpm over their mean.
  - Under six hours' sleep.
  - Alcohol logged from noon the day before, scaled to body weight. With no weight, 65 kg is used.
- Each heart signal needs 10 days of history first.
- One signal makes an easy day. Two signals, or heavy drinking, make a rest day.
- An easy day turns intervals into steady cardio of the same length.
- A rest day turns intervals into 20 steady minutes, and the person may rest instead. Strength on a rest day loses one
  set per move and stops each set 2 reps further from failure.
- Walks, easy sessions and snacks are never changed.
- While the coach runs the plan, readiness leaves the coach's own sessions alone. The coach is told the level and
  decides.
- Only the level leaves the device (for the coach), never the reasons or the figures.

## Today's session

**Shipped.** Today has one training card. It shows the day's sessions: done, still to do, or left undone earlier
this week. Under them is one line from the coach. A session still to do shows its time and length, Start, and why it
was eased, if it was. Tapping it opens a preview of every step. The preview shows each step's planned weight, with
Start session, "Log it without the player" and "Send to Watch".

Rules:
- A planned weight is the coach's figure. Failing that, it is the last weight logged for that exercise, moved to the
  nearest weight the kit can make.
- With nothing to do today, the card shows one of these: a rest day and what comes next, an owed session to make up,
  where to start, or nothing planned.
- A session done today opens its debrief. Its line is the debrief's words, or what the debrief is waiting for.
- "Log it without the player" asks "How much of it did you do?": All of it, Part of it, or Skipped it. A skipped
  session stays owed until it is made up or the coach is told why. A skipped session has no debrief.
- The Log button's Workout choice offers:
  - for each of today's sessions, Start and "Mark done" (done without the player);
  - an owed session to make up;
  - a movement snack, in weeks that have them;
  - with nothing planned today, "Log a workout done", which opens the coach to tell it.
- Launching the app into Today never sends anything to the coach and never counts as talking to it.

## Plan

**Shipped.** Plan shows the week and what is owed. It also shows today's changes, which can be undone, and next week.
The person can move a session or ask the coach for changes.

Rules:
- A past day shows what was logged and what the score holds against it. With neither, it shows what the plan had
  that day, as not logged.
- Moving a session: to any of the next seven days, at most two sessions a day. This works whether or not the coach
  runs the plan. The coach is told of the move in the chat.
- Every change to the plan can be undone until midnight. Plan lists these changes under "Changed today", each with
  Undo.
- Next week shows the coach's sessions where it wrote them. Otherwise it shows the programme's days at this week's
  level. While the coach runs the plan, it writes next week from Sunday evening.
- The programme card says "The block" once the coach has set a multi-week block (Coach running the plan, below), with
  its phase.
- Open commitments show under "You said". A link opens the meal guide ("Eating to match").

## Sessions and the player

**Shipped.** Start plays the session step by step: warm-up, each exercise's sets and rounds with rests between, and
the cool-down. It shows a ring counting each timed step down, the next step, and the step's figure and cue. Timed
steps, rests and intervals move on by the clock, so a locked phone never stalls a session. A strength set waits until
the person confirms its weight and reps.

Rules:
- Session kinds: walk, easy cardio, intervals, strength, and the movement snack.
- A strength set opens on the coach's planned weight, else on last time's, else on none. The weight steps through what
  the kit can make. With no kit list it steps 2.5 kg or 5 lb.
- Reps open on what was entered, else on today's last set of that exercise, else on last time's, else on the plan.
- A confirmed set can be changed or struck while the session runs.
- A hold records its seconds.
- Pause stops every countdown. Elapsed time includes pauses.
- **The last step runs on.** When the session's last step is timed, its planned end does not end the session. The
  player counts the time over until the person finishes: by Finish, Next, Done on the wrist, or End. Each of these
  ends the session as done at that moment. Nothing limits the time over. Snacks do not run on.
- Leaving mid-session asks: Keep going, End and save, or Discard.
- A session ended early with no set confirmed and under a minute gone is discarded, not saved.
- At the end the session is saved, and the player opens the debrief with a celebration. A snack closes with a line
  instead, and asks no feedback, debrief or next-morning check.
- Units: weights show in kg or lb (Settings > Training > Units) and are always stored in kg.
- From wide screens up, the ring sits left and the controls right.
- With very large text on a phone, a set's ring shrinks so the weight and reps move up the screen.
- Light and dark, large text and reduce motion are all supported.

## The coach in a session

**Shipped.** Where the coach is available, a sheet over the running session holds this session's part of the chat.
It has quick replies ("Too heavy", "Too easy", "Add a set", "Something hurts"), a composer and hands-free talk. The
timers keep running under it. The coach can swap an exercise, change a dose, or end the session. A change touches
only the steps still ahead. Steps done stay done, and the person keeps their place.

Rules:
- A mid-session reply is at most 200 characters and is read aloud while talk is on.
- The coach is told:
  - the session as served (with changes);
  - the current step, set, round and state;
  - the time since Start;
  - the confirmed sets;
  - the heart rate (now, the last 30 s, peak, and the last ten minutes), only while Health sharing includes live heart
    rate.
- These changes go to the running session only. The plan is not rewritten. The saved log keeps the session as it
  ended.

## Bounds and breaches

**Shipped (needs a Watch for heart rate).** Each step of a running session has bounds: a heart-rate range, and for
strength a weight range and a rep range. Each session also has a heart-rate stop ceiling. When a bound breaks, the
session holds and a full-screen panel shows the measured value against its range. The coach decides what happens.
If the coach cannot, the app decides. The person always sees who decided, the decision and the reason, with one main
button that carries it out and a quiet "End session".

Rules:
- Bounds come from the coach. Without them, these defaults apply:
  - A step with its own heart-rate target is held to it.
  - Other cardio is held to its kind's range, as a percentage of maximum heart rate: warm-up 50–70, easy 57–70, steady
    64–76, tempo 77–87, interval work 80–95, recovery up to 70, cool-down up to 65.
  - Breathing, mobility and stretching have only an upper limit, and only in a warm-up or cool-down.
  - Strength has no heart-rate range. Reps may go 2 either side of the planned range. Weight may go 10% either side of
    a planned weight.
  - The stop ceiling is 105% of maximum.
- Intake answers change the defaults:
  - Pregnant: no heart-rate ranges, and the stop is at 90%.
  - A medicine that holds the heart rate down: no heart-rate ranges and no default stop.
  - Pregnancy wins over the medicine.
- Heart rate is judged over a window, never on one reading:
  - Readings that jump more than 30 bpm within 5 s are ignored.
  - A step's range is not judged in its first 30 s (60 s for the top of interval work).
  - A range breaks when every reading stays outside it for a window: warm-up and easy 90 s, steady and tempo 60 s,
    interval work 20 s, recovery 30 s, cool-down 120 s, a coach's range on strength 60 s.
  - The window needs at least 3 readings with no gap over 20 s.
- A range breaks at most once per step and kind.
- The stop breaks after 20 s at or over the ceiling, on any step. It can break again only after a reading 10 bpm
  under. The Watch checks the same ceiling, and a stop from either device counts once.
- Weight and reps are judged when the set is confirmed, and break at most once per set. The person first gets 8 s of
  "Wrong number? Fix it". A fixed number was never a breach.
- Nothing is judged while paused. A breach on the session's very last set is ignored.
- The coach has 30 s to answer.
- The app decides instead when the coach can't be reached, isn't sent heart rate, or has answered six times this
  session. It says which of these happened.
- The app's own decisions:
  - Above the range: rest 60 s. The second time: go to the cool-down.
  - Over the stop ceiling: go to the cool-down. The second time: end the session.
  - Anything else: carry on.
- The coach's possible decisions:
  - **Carry on.** The broken bound moves to the measured value, for this session only.
  - **Rest** for 15–600 s.
  - **Ease** or **push**, with changes to the steps ahead.
  - **Skip** the rest of this exercise, in every remaining round.
  - **Cool down.** The session becomes partly done. With no cool-down left, the session ends.
  - **End.** The session is marked "Ended early" and cannot be resumed.
- The stop ceiling never moves. Carry on or push over the stop is refused.
- A coach answer arriving after the app decided is ignored.
- Each answered breach is kept on the session's log: what broke, the value, the decision and who made it.

## Exercises, figures and how-tos

**Shipped.** Every exercise has a name, an animated stick figure looping through it at its own pace, a one-line cue
and two to four how-to lines. The figures show the right kit (dumbbell, kettlebell, band, bench, bike, rower and so
on). A step that is a sequence of moves shows each move's figure in turn.

Rules:
- The exercise menu depends on the kit:
  - strength moves the kit allows;
  - home accessories (bridges, wall sit, push-up variants, lateral raise, curl, plank, dead bug and others);
  - 17 gym lifts when the person trains at a gym (a gym does not imply home kit);
  - every timed cardio and mobility move, except a bike, rower or elliptical that is not the person's own activity.
- The fixed programme never serves the home accessories.
- Warm-ups, cool-downs and "Breathe and stretch" are sequences of moves. A step the coach writes without moves gets a
  default sequence, with up to 8 moves of at least 30 s each.
- Held positions breathe on a slow loop.
- With reduce motion or animations off, each figure shows its most telling pose.
- Exercises are known by stable identities. An exercise from a newer or older version is drawn by matching its name.
  No figure shows when nothing matches.

## Step cues

**Shipped (iPhone and Watch).** The app cues each step without the person looking at the screen. Each cue is a switch
under Settings > Training > During a session, kept on this device.

Rules:
- **Watch taps** (on): three rising taps as each step begins. Two light taps 5 s before a timed step of 15 s or more
  ends. The pattern is short on purpose, because a tap pauses the heart sensor.
- **Sounds** (on): two rising notes as a step begins and one soft note before it ends.
- **Spoken cues** (on):
  - Words before a step, for example "Goblet squat next, set 1 of 3, 8 to 12 reps".
  - Words as it begins, for example "Goblet squat, set 1 of 3".
  - "Nearly done" before the end, and "Session done" at the end.
  - Spoken only through headphones, unless **Speak without headphones** (off) is on.
- Music and podcasts dip under each cue and carry on.
- The Sounds switch is the control. The phone's silent switch is not.
- A breach always sounds.
- Whichever device is awake cues the step:
  - The phone player in front cues it.
  - With the phone locked and a Watch following, the Watch taps and tells the phone, which speaks the words.
  - With the phone locked and no Watch, the phone's step alerts sound, without words.

## The player outside the app

**Shipped (iPhone; Lock Screen needs iOS 17).** While a session runs, the Lock Screen and Dynamic Island show the
step, its label (round, set, side, "Get ready", "Paused") and what comes next. A countdown ticks without the app
running. In the background the phone sets alerts for the step changes the clock will make. A last step that runs on
gets a "Still going?" reminder.

Rules:
- Step alerts cover the next 15 minutes, up to 12. They stop at a set, which waits for Done. None are set while
  paused.
- Step alerts are skipped while a following Watch taps the steps itself.
- Alerts are cancelled when the app comes back.
- A last step that runs on alerts "Time's up: keep going" at its planned end, not "Session done".
- On the Lock Screen it counts down, then up, under "Over time".
- 30 minutes past the planned end comes one "Still going?" alert ("Finish in Penchant when you stop"). A pause
  cancels it.
- Past its stale time the Lock Screen shows the current step and "open Penchant".
- Notifications and the Lock Screen carry exercise names and counts only.
- The screen stays on while the player is open.

## Apple Watch: scheduled workouts

**Shipped (iPhone with Watch, iOS 17+).** The coming week's sessions appear in the Watch's Workout app, ready to
start. Each has steps by name and heart-rate ranges. "Send to Watch" on a session's preview opens the system's
preview sheet.

Rules:
- The Workout app's set follows the coming sessions. It updates when they change. Snacks are never sent.
- The app asks for Workout permission once, from the Coach inbox. At launch it only reads the answer.
- The Watch settings page says how many sessions the iPhone's scheduler took. It does not claim they reached the
  Watch. A week the scheduler did not fully take is tried again at the next change.
- After the preview sheet closes, the app says "If you tapped Add, look for it in the Workout app on your Watch". It
  never says "Sent".
- Signing out clears the scheduled week.

## Apple Watch: live workout and heart rate

**Partly built (iPhone and Watch, iOS and watchOS 17+; not yet proven on a device).** A session can run as a live
workout on the Watch. Either device can start it, and each follows the other. The Watch measures heart rate and
saves the workout to Health. The phone shows the live rate, its zone and the step's range. The Watch shows:
- the step;
- a large countdown;
- what comes next;
- heart rate against the range.

Rules:
- Starting from the phone first asks Health for workout and heart-rate access. This is asked at the first start from
  Train, never at launch.
- A start never hangs. Within about 30 s it either runs or says why it failed:
  - the Watch is off or out of reach;
  - the Watch app didn't open;
  - Health access was refused on either device;
  - no answer came.
- With no Watch, or a failed start, the session runs the same. One quiet line says why there is no live heart rate.
  If the workout comes up on the Watch later, the phone follows it from then.
- A workout started on the wrist opens the player on the phone at that point in the session.
- The Watch checks the stop ceiling itself. It fills its screen and taps the wrist, but never ends the workout by
  itself.
- A pause on the Watch holds the step. The Watch never moves through steps the phone has not reached.
- Past the last step's end the Watch shows "Over time", counts up and offers Done.
- An end at the wrist under 60 s is taken as a mis-tap and discarded.
- The Watch holds today's sessions (title, kind, length, time, stop ceiling, maximum heart rate). It holds no journal
  content.

## Race last time

**Preview: Settings > Preview > Race last time** (off by default). In a session with a live heart rate, the chart
also shows, dashed, the heart rate from the last time the person did this session, lined up step by step. A chip
compares now with then. Its sheet explains which earlier run was picked.

Rules:
- The earlier run is the latest player run of a session with the same title. Failing that, it is the latest run of
  the same kind and the same number of steps.
- Repeated rounds and skipped steps line up step by step.
- The chip compares only with a live rate and a reading from last time within 15 s. It says, for example, "Level with
  last time".
- When last time's heart rate is missing, the chip says why: it is on the iPhone, Health gave none, none was recorded,
  or the workout holds none.
- Nothing new is stored or sent.

## After a session: celebration, feedback and debrief

**Shipped.** The debrief page has three parts:
- **Done.** The first time a session is shown after it ends, the ring closes, a burst plays and the figures count up.
  Average and peak heart rate join when they can be found. New bests and medals are shown.
- **Feedback.** Six optional questions and a free line.
- **Debrief.** The coach's words on the session. Any plan changes it made are shown as was-and-now rows, with "Undo
  these changes".

Rules:
- The celebration plays once per session and app launch. A partly done session gets a part-closed ring and one
  neutral line.
- A best counts only against earlier sessions of that exercise, never on a first go.
- The feedback questions:
  - the whole session: easy, right or hard;
  - enjoyment, 1–5;
  - each exercise: easy, right, hard or pain, for up to 12 exercises;
  - where it hurt: up to 6 of neck, shoulder, elbow, wrist, upper back, lower back, hip, knee, ankle and foot;
  - what got in the way: up to 6 of time, energy, sleep, stress, kit, space, motivation, soreness, illness and
    weather;
  - next time: more, same or less.
  The free line takes up to 300 characters.
- Feedback cannot say "nothing hurt". Once given, it cannot be cleared.
- Calling the whole session hard counts as a bad check-in (The programme, above).
- While the coach runs the plan, the debrief is asked for once. It goes when the answers are saved or the page is
  left, so the coach gets the answers. Otherwise the page offers "Ask for your debrief".
- Today asks for feedback while a session is under 48 hours old, nothing has been said and the coach has not written
  since. Once feedback is given and the coach has not answered, Today asks for the debrief.
- The next-morning check comes 12 to 48 hours after a session done, from the Coach inbox or a 09:00 notification. It
  asks "How do you feel after yesterday's session?" with four answers, from "Fresh, ready for more" to "More
  exhausted, foggy, unwell, or sore all over".

## Heart rate against target

**Shipped (iPhone, with Health).** For each session that happened, the app finds the matching workout in Health. It
counts the minutes spent below, in and above each step's target, and keeps that summary with the average and peak on
the session's private log.

Rules:
- The match is a workout on the planned day, started no later than 30 minutes after the session was saved, nearest
  the planned length. The Watch app's own workout for that session comes first.
- Sessions from the last 2 days without a summary are filled in, retrying when things change.
- Snacks are left out.
- The summary goes to the coach only while Health sharing includes it.

## Progress and the record

**Shipped.** Progress shows:
- standing;
- totals: sessions, hours, and distance once Health has any;
- weekly trends;
- lift trends;
- medals;
- the full history.
The standing and medal cards open the record. The record holds the standing chart and its rule, streaks, the block
and its re-tests, the medal cabinet, commendations, weekly grades and settled commitments.

Rules:
- Totals count sessions done or partly done. Their minutes are Health's where known, else the plan's.
- Weekly trends show sessions and minutes per completed week, up to 8 weeks, once two whole weeks exist.
- Lift trends cover the 3 weighted exercises logged most. Each needs at least two sessions, and up to 12 sessions are
  shown.
- "All lifts" lists every exercise. Each lift's page offers 3 months, 6 months, 1 year or all. It shows one measure
  across its whole history, so units never mix:
  - the estimated one-rep max (weight × (1 + reps ÷ 30), on the best set) once any set has a weight;
  - otherwise the most reps in a set;
  - otherwise the longest hold.
  The page warns that past about 15 reps the estimate overstates.
- History lists every log, newest first, by week. It also lists sessions that were owed, excused or written off and
  never logged. More weeks load while scrolling.
- A session's detail shows:
  - its heart rate over time, shaded by step, from Health (nothing read is stored);
  - breaches placed on the line;
  - the stop line;
  - the coach's debrief.
- When heart data is missing, the detail says which of four reasons applies.
- On a session's detail, sets can be corrected or removed ("I didn't do this set"). Timed steps cannot be changed. A
  session can be deleted after a confirmation.
- Snacks show in history but count toward nothing else.

## Standing, streaks, sessions owed and medals

**Shipped.** Each scheduled session leaves a record once its day closes. Standing is a score from 0 to 1000 with
named levels. Streaks count kept weeks. A missed session can become owed, depending on what the person asked for.
Medals reward milestones and are never taken away. These run whether or not the coach runs the plan, from the first
day the coach's record exists.

Rules:
- A day closes at the next app open after it. Each session the plan had that day gets its status:
  - kept (done), or partly kept;
  - excused (skipped with the coach's agreement);
  - made up later;
  - written off by the coach;
  - missed at no cost;
  - owed.
- What a miss costs comes from the intake, and is fixed when the miss happens:
  - "Make me owe it" costs in full.
  - "Let it go, and help me get back to it" costs nothing.
  - Otherwise, a yes to "no excuses", or asking to be told it's an excuse, costs in full.
  - Anything else costs lightly, including no answer.
- Standing points:

  | Event | Points |
  | --- | --- |
  | Session kept | +20 |
  | Partly kept | +5 |
  | Missed, full cost | −40 |
  | Missed, light cost | −10 |
  | Missed at no cost, or excused | 0 |
  | Made up later (the miss stands) | +10 |
  | Full kept week | +20 |
  | Workout outside the plan of 20 minutes or more (at most 3 a week) | +10 |
  | Coach's bonus credit | +20 |
  | Commitment kept | +20 |
  | Commitment broken (whatever the miss cost) | −40 |

- Levels: Unproven 0, Showing up 100, Regular 200, Committed 350, Consistent 500, Disciplined 650, Relentless 800,
  Unbreakable 950.
- A full or light miss is owed. Owed sessions stay until made up or written off.
- Today and the inbox show one row for owed sessions, with "Make it up". Making one up plays the owed session and
  counts it as made up.
- A week (Monday to Sunday) is kept when it has sessions and every one was kept, partly kept, excused, or made up
  within that week. A week with no sessions, only excused ones, or only misses at no cost neither breaks nor extends
  the streak.
- The longest streak and the best level are kept for good.
- Medals:
  - first session;
  - first full week;
  - streaks of 4, 12, 26 and 52 weeks;
  - 10, 50 and 100 sessions;
  - 10, 25, 50 and 100 hours (half credit for partly done sessions);
  - 50, 100, 250 and 500 km of walking, running and cycling. This distance is read from Health on the device and
    never sent;
  - each 4-week block with at least 75% kept;
  - a personal best on a lift, after at least two sessions of it;
  - "Made good" for 5 owed sessions made up.
- Medals, commendations, weekly grades, the longest streak and the best level are never taken away. Standing can
  fall and streaks can reset. There are no money stakes.
- A new medal appears the next time the person opens Training or Coach, not on Today.

## The standing widget

**Shipped (iPhone Home Screen widget; not yet seen rendered on a device).** The widget shows:
- the standing level and progress bar;
- what is needed for the next level;
- the week streak;
- the owed count;
- the next session's title, time and length.

Rules:
- The widget holds only those derived figures, because widget data is not encrypted.
- It refreshes when they change and at midnight.
- It is emptied when there is no coach record, or on sign-out.

## The coach: who it is and what it may see

**Shipped (needs a verified email; not in a guest account).** The coach is Claude. The person talks to it in plain
words in Coach, by typing, by voice, or from Siri. It answers plainly, with no doctor caveats. It pushes as hard as
the person asked, and holds them to their word as firmly as they asked. It can change the plan, log meals, weigh-ins
and habits, set reminders, grade weeks and suggest purchases. It does all of this by actions the app checks before
applying.

Rules:
- Nothing goes to the coach until the person sends a message or turns on "Let the coach run my plan".
- Every request carries:
  - age, weight, training days, time, kit and loads, cardio activity;
  - intake answers that still apply;
  - the coach's notes;
  - the next two weeks' plan and readiness level;
  - the last 28 days' sessions, with feedback, results and breaches;
  - the score;
  - the last 7 days' meals and the meal guide;
  - the last 20 messages;
  - commitments;
  - the exercise menu.
- Never sent: name, email, account id, urges, check-ins, day notes, readiness reasons, a session's timeline.
- Four switches widen what goes. Each is in Settings > Coach, off by default, and each says exactly what goes before
  it turns on:
  - **Share Health with your coach**:
    - heart rate variability, resting heart rate and sleep trends;
    - VO2max;
    - 14 days of steps and workout minutes;
    - each workout of 14 days (type, start, length, distance, average heart rate);
    - each session's heart rate against its target;
    - 12 weeks of weekly weight;
    - live heart rate when a bound breaks or the person talks to the coach mid-session;
    - a scale's latest body fat.
    When the wording widens, the person agrees again before more goes. Until then the inbox and the switch ask once,
    and the older, narrower share continues.
  - **Share habits with your coach**: each habit's name, unit and daily totals for 28 days. With the newer wording it
    also sends what Insights found about habits and sleep, heart and skipped sessions. Health-based findings go only
    with Health shared too. Never times, notes, tags, triggers, urges or check-ins.
  - **Share calendar busy times with your coach** (iPhone): the start and end of busy stretches over 14 days, with
    overlaps joined. Never titles, places or attendees.
  - **Share my mood and what drives it**: shown while Settings > Preview > Mood is on, or while the switch is on. For
    each of the last 14 days with a mood log, it sends how pleasant and energetic the day was on average, the top
    three feeling words, and how many logs the app asked for.
- Distance for medals never leaves the device.
- Habit names never appear in a notification.
- Settings > Coach also shows how the coach talks, how hard it pushes, and a link to all intake answers ("Your
  answers").
- What is sent is not used for training by Anthropic and is deleted within 30 days.
- There is a daily limit of 60 coach turns, shared between the person's messages and the coach's own turns.
- A failed turn keeps the person's words, marked "Not sent", with Try again (not at the daily limit). Offline, Send is
  disabled.
- Without a verified email, the chat ends in a card that says what talking to the coach would send.

## The coach chat

**Shipped.** Coach shows the conversation, newest at the bottom, grouped by day, loading older messages in pages.
Each coach message lists what it did in plain words. A change shows the old value struck through, then the new one.
Undo is offered while it applies. A purchase suggestion has Copy link. A refused action says why. Questions the coach
asks can be answered in place.

Rules:
- Quick replies: "Skipping today", "Too easy", "Too hard" send at once. "Log a meal" fills the composer.
- Photos: the camera or library on iPhone, and open, paste or drop on the Mac, up to 6 a message. Photo metadata is
  removed. Quick replies hide while photos are attached.
- A photo that fails to load says "Didn't load".
- The thread also shows the person's own feedback as what they said, at each session's time. It shows each breach the
  app decided by itself. A debrief message links to its session.
- Each coach message shows the turn's cost beside the time. The coach is never told it.
- A logged habit from the coach reads, for example, "Matched to your 23:10 Late nights", with "It was another" and
  Undo.
- The coach's inbox at the top of Coach shows the two most pressing items, with the rest behind a tap. Items, in
  order:
  1. where to start;
  2. Health wording to agree to again;
  3. the next-morning check;
  4. a finished Watch workout;
  5. a session waiting for feedback;
  6. owed sessions;
  7. commitments due within a day;
  8. the intake;
  9. a week for the coach to start;
  10. Workout app permission.
  Coach's badge on the bar counts what Today's card is not already asking.

## Talking to the coach and "Tell my coach" from Siri

**Shipped (voice needs on-device speech recognition; Siri needs iPhone, iOS 17+).** A microphone fills the composer
with live words. Nothing is sent until Send. "Talk" is hands-free: after 1.5 s of silence it sends what was said, and
reads the coach's reply aloud. Saying "Tell my coach in Penchant" to Siri takes up to 1000 characters and opens the
app, which sends them as if typed.

Rules:
- Only the transcript is sent, never audio.
- While talk speaks a reply it keeps listening. Words that echo the reply are ignored. Any other word stops the voice
  and starts the next message.
- On a Mac without on-device recognition, talk reads replies aloud and the person types.
- Siri's words wait in memory until the app is unlocked and the journal key is ready. If a turn is running, they stay
  in the composer.
- Without a verified email, Siri's words open Account Settings. Without Training set up, they open Training. Each
  says nothing was sent.
- Siri's words are never logged.

## The intake

**Shipped.** The intake is a long, optional questionnaire, one section to a page. It covers goals, history, health,
body, activity, strength, diet, sleep, habits, schedule, kit, how hard to push, coaching style, motivation and how
things are now. There are 120 questions in 15 sections. Every question can be skipped. "Save and finish later" keeps
what was given. A last page lists every answer, with the "Let the coach run my plan" switch.

Rules:
- Questions show only when they apply:
  - pregnancy, menopause and cycle are never asked of someone who answered male;
  - pregnancy only at 55 or under;
  - menopause from 35, and not while pregnant;
  - the cycle not while pregnant or past menopause;
  - feeding and the baby's age only after "I had a baby in the last year".
  An unanswered sex hides nothing.
- An answer whose question no longer applies stays on the device but is not sent or used.
- **Suggested answers.** Each time the intake opens, it reads Health and the last 4 weeks of habits on the device and
  suggests answers, with the source shown. Health includes weight, height, resting heart rate, steps, sleep and two
  years of workouts.
  - A suggestion is saved only when accepted.
  - Touching a question drops its suggestion.
  - The answers page shows the data beside an answer it clearly differs from, with "Use this".
  - Nothing is kept or sent unless accepted.
- What answers change in the app:
  - weight, resting heart rate, kit, days and time update the training settings;
  - pregnancy and heart-rate medicine change the default bounds;
  - the coaching-style answers set what a miss costs;
  - goal, height, meals, way of eating, pregnancy, breastfeeding and menopause shape the meal guide.
  Everything else is for the coach alone.
- **Re-ask every 8 weeks.** The "where you are now" questions come back, and the coach can mark answers out of date
  too. A card ("A few answers to bring up to date") opens a short round of only those questions.
- One notification ("A few of your answers are due for an update.") comes at the training time. It comes on the day
  the 8-week questions fall due, or an hour or more after the coach marks answers out of date. It comes once and
  names nothing.
- The coach may add its own questions, up to 3 a reply, asked in the chat and listed in the intake under "From your
  coach". They are never re-asked.
- Choices save at once. Typed answers save shortly after typing stops, or on leaving the page. Offline edits are held
  and retried.

## Coach running the plan

**Shipped.** With "Let the coach run my plan" on, the coach acts on its own. It writes each week's sessions, debriefs
sessions, grades each week, chases the person when they go quiet, and sets reminders. With it off, the plan is the
fixed programme and the coach answers only when messaged. Turning the switch on is the consent for these turns.

Rules:
- The coach's own turns happen only when the person opens Training or Coach, or taps a coach notification. A turn can
  be due for any of these reasons:
  - a session logged since the coach last spoke;
  - the first open of the week without a written week (and from Sunday 17:00 for next week);
  - the Sunday 17:00 to Monday weekly grade;
  - a finished intake or re-ask;
  - a check-in whose time came;
  - 48 hours of quiet.
- At most 6 of the coach's own turns a day, each covering up to 4 reasons.
- No turn of its own goes while a session still waits for the person's feedback.
- The coach writes only this week and next. It writes a week from the person's days, time, kit and history.
- A week holds at most 2 sessions a day, of 5 to 240 minutes, each with its why, bounds and stop ceiling.
- Exercises come only from the menu the kit allows. Weights must be ones the kit can make. Otherwise the app refuses
  and names the two nearest.
- The coach can set a **block**: 8 to 12 weeks in 1 to 6 phases, with up to 8 dated re-tests whose results are kept
  for good.
- Past days and a session already logged today are never changed.
- If the coach does not write a week, the fixed programme serves it.
- The coach is told the readiness level and decides how to use it.

## What the coach can do

**Shipped.** Each change is an action the app checks before applying. A refused action is shown with its reason, and
the coach is told next turn.

Rules:
- Plan actions:
  - write a week;
  - move a session (within 13 days, at most 2 a day);
  - skip a session, as owed or excused;
  - swap an exercise for another of the same class;
  - change a step's dose (sets, reps, rest, length, effort, rounds, weight, bounds);
  - set a block and record re-test results.
- Record actions:
  - log a meal, a weigh-in or a habit entry (within the last 7 days; habits only while shared);
  - remember or forget a note (up to 80 notes);
  - mark intake answers out of date;
  - ask an intake question.
- Score actions:
  - commend the person (once a week);
  - grade a week A to F with a paragraph (once per week, after it ends);
  - write off an owed session;
  - credit an outside workout to a session, or as a bonus;
  - make a commitment.
- Other actions:
  - suggest a purchase (at most 2 a week, with a cost range and the data it rests on, from a real shop link);
  - set a notification;
  - kitchen and meal-plan actions (Food's features);
  - in a session, end it or decide a breach.
- No action touches a day before today.
- At most 12 actions a reply.
- **Undo.** Every applied action except a grade, a commendation or a breach decision can be undone, if nothing it made
  has changed since. A plan change can be undone until midnight, anything else for 7 days. Undoing tells the coach
  next turn. Kitchen, meal-plan and weigh-in actions have no undo; they are edited where they live.
- **Commitments.** The coach can set up to 5 open commitments at once, each due within 28 days. A commitment counts
  sessions, sessions plus outside workouts, minutes or km. It is kept as soon as the target is met, and broken the day
  after its date if not. A settled commitment never flips.
- **Purchase suggestions** show Bought it and No. Bought it asks which kit it adds.

## Workouts outside the plan

**Shipped (iPhone, with Health).** Workouts in Health that no session covers are noticed and scored.

Rules:
- Health's workouts are recorded at each open and before each message, going back at most 60 days.
- A workout is part of the plan when a session was saved from 15 minutes before its start to 3 hours after its end.
  Otherwise it is outside the plan.
- An outside workout of 20 minutes or more adds +10 standing, at most 3 a week.
- The coach can credit an outside workout to a session within 6 days. The session then counts as done, or as made up
  when the workout came later. The coach can also credit it as a bonus, for +20.
- A workout cannot be credited twice. A session that was logged, excused or written off cannot take a credit.

## Notifications

**Shipped.** Training sends:
- a reminder at the training time on each of the next 7 sessions' days;
- a 09:00 next-morning check after a session done;
- the coach's notifications;
- the intake re-ask;
- the weekly weigh-in reminder (iPhone; weigh-ins are another area's feature).

Rules:
- A session reminder says the session's title and length, for example "Strength A · 40 min". Sessions already logged
  and snacks get none.
- The coach's notifications:
  - one quiet notice 48 hours after the last contact, at the training time, in the coach's words or "Your coach is
    waiting to hear from you.";
  - up to 3 check-ins the coach sets, 15 minutes to 14 days ahead, between 07:00 and 21:59.
  These exist only while the coach runs the plan. Their words are one line with no digits, links or habit names.
- Tapping a notification opens Training. A check opens the next-morning question. A coach notification opens Coach
  and starts the coach's turn. The re-ask opens the re-ask.
- No notification carries a Health figure, an amount or a habit.
- Notifications off in Training settings schedules none of these.
- Sign-out and account deletion cancel them all.

## Training settings

**Shipped.** Settings > Training holds pages that save as they change:
- **Kit and loads**: home or gym, the kit, the weights, cardio.
- **Schedule**: days, a time in quarter hours, session length, notifications, the weekly weigh-in reminder.
- **Units**: weights in pounds.
- **Watch.**
- **During a session**: step cues.
- **About you.**
- **Programme**: move to a week, and start the programme again.
Settings > Coach holds the coach's switches and answers.

Rules:
- **Loads.** Each of the dumbbells and the kettlebell is set up in one of three ways, without typing:
  - Adjustable: lightest, heaviest and step, up to 40 settings.
  - Plates on handles: a handle weight, one or two handles, and how many of each plate size, added in pairs.
  - A set of fixed weights.
  The editor shows "Loads you can make".
- "Use any load instead" clears a rack. Removing the kit keeps its loads for when it returns.
- Weights are stored to 0.01 kg, whatever unit is shown.
- Step-cue settings stay on this device. Everything else follows the account.
- Changing the start week or restarting never deletes logs.

## Private by design

**Shipped.** The training profile, every session log, the coach's record and every coach message are end-to-end
encrypted with the person's journal key. Only the owner and creation time are readable on the server.

Rules:
- Exported, backed up, restored and deleted with the account.
- "Start a new journal" deletes the coach's record and messages.
- Two devices editing the coach's record never silently merge. A stale write is refused and redone.
- An older app version can read the coach's plan but will not overwrite a newer record.
