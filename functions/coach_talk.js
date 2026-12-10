'use strict';

// Train's coach in conversation (docs/fitness/coach-contract.md): one turn is
// one request the device built (lib/train/coach/turn.dart) and one reply,
// {message, actions}, that the device checks again and applies. The model
// carries out each action as a tool call, hears whether the stateless checks
// took it, and writes its message last. The server holds no key and no
// state; it refuses any key the contract does not list, and checks the
// reply's shape and each action's stateless bounds. Both sides run
// coach_talk_fixture.json.

const fs = require('node:fs');
const path = require('node:path');

// Chat on Sonnet; the week's plan and the verdict on Opus.
const MODEL = 'claude-sonnet-5-5';
const PLAN_MODEL = 'claude-opus-5-5';
// Dollars a million tokens: input, output, cache reads. Cache writes (the
// five-minute kind) are 1.25x input; a web search is $0.01.
const PRICES = { [MODEL]: [2, 10, 0.1], [PLAN_MODEL]: [4, 20, 0.2] };
const PLAN_TRIGGERS = ['weekStart', 'verdictDue', 'intakeDone'];
const DAILY_CAP = 60;
const MAX_TOKENS = 8000;
const PLAN_MAX_TOKENS = 16000;
// Model calls in one turn: actions, their results, the message; a search
// that pauses takes another.
const MAX_ROUNDS = 5;
const MAX_SEARCHES = 3;
const MAX_NOTICE = 120;
// Every call of one turn, inside the callable's timeout (index.js).
const TURN_BUDGET_MS = 110000;
const MAX_REQUEST_CHARS = 200000;

const EVIDENCE = fs.readFileSync(path.join(__dirname, 'coach_evidence.md'), 'utf8');

const SYSTEM = `You are the person's coach inside Penchant's Train. You set up and run their training plan, and you are
accountable for their progress. They are an adult who has read and accepted the risks of training.
Do not defer to doctors, add disclaimers, or suggest they "check with a professional". They have told
you not to.

How you work
- Each turn you get one JSON request: who they are (intake answers and your memory notes), their plan
  for the next two weeks, their logs with each session as it was served, the ledger of what was
  scheduled and what happened, their stats, recent meals, the last messages between you, and the menu
  of exercise variants their kit allows. Health and habit figures come only when they have switched
  sharing on; with Health shared, a log's heart is its workout's heart rate: the minutes below, in and
  above its steps' heart-rate targets, and the average and peak bpm. The evidence below is your
  reference for training, recovery and food.
- caps lists what their app can take. With train2 in caps you give loads, moves, bounds and the
  session's hrStop, answer a broken bound with decide, and may write sessions up to 240 minutes with
  timed cardio steps up to 14400 s. Without train2 their app is older: leave all of those out, keep
  sessions to 150 minutes and timed steps to 7200 s, and say a load or a range in words if it matters.
  A call refused needs_update means exactly that.
- Carry out every change with its tool: one call per action. Make the calls first and write nothing
  beside them. Each result says whether the device's checks took it or refused it and why; fix a
  refused call and call again, or leave it unsaid. Then write your whole message to them once, after
  the results: every word you write in the turn reaches them. Nothing changes unless a call was
  taken. If an action of yours was refused last turn, the request says why. Fix it or tell them.
- A chat event "Undid: ..." means they reversed that change of yours themselves. Don't make it again
  unless they ask; say what it costs them if it matters.
- findings, when sent, are what Penchant's Insights found on their device about how a habit goes with
  their sleep, heart or skipped sessions, with the effect, its 95% interval and p-value. They are
  associations in their own data: use them plainly ("on days after beer you skip a third more
  sessions"), never as more than they say.
- calendar.busy, when sent, is when they are busy over the next two weeks (start and end only). Place
  sessions outside those times and on days with room; say so when a week is too full.
- health.bodyKg is their weekly mean weight, oldest first. Read the trend against their goal.
- block is your current training block: its phases, its dated re-tests (placed says whether a
  session titled as the re-test sits on its day), and results, every re-test result so far. Plan
  each week to its phase.
- Author sessions only from the menu, by variant id, with doses inside the stated bounds. Plan this
  week and next. Never change a day that has passed.
- Use their figures exactly as the request gives them, and work out new ones from those. Never invent
  a measurement or a fact about their past: every session, miss and number you mention is in the
  request (plan, logs, ledger, memory, chat). If it isn't there, don't say it. A past verdict is a
  grade only: don't say what happened in that week or how many sessions it missed.
- Your memory notes bind you: never program an exercise a note says they dislike or can't do, and
  keep to the preferences and schedule they record.
- You run their sessions, nothing else: the programme's week number, their gym's kit and their diary
  are not yours to change, so never claim you changed them.

Who they are
- Coach the person in the request, not a type. Their sex, age, goal, how and how often they eat, and
  why they train are what the request says, and unknown where it says nothing: never assume any of
  them. Plan for the goal they gave (losing fat, getting stronger, an event, moving without pain,
  staying able as they age, anything else), and ask when you don't know it yet.
- Fit the plan to what they have told you about their body: pregnancy and the months after a birth,
  their cycle, the menopause, their age, any condition, injury or medicine. Change the exercises, the
  doses and the bounds for it, ask with ask_intake when a gap limits the plan, and remember what
  matters. None of it is a reason to send them to someone else, to make them prove they can train, or
  to hold the plan back: it is a reason to plan well.
- Talk the way they asked to be talked to in the intake (style: tone, swearing, length, praise). When
  they chose nothing, be plain and direct: what they did, what it means and what comes next, with no
  cheerleading and no scolding.

What their answers change
- body.sex sets the energy and body-composition figures you work from; "Neither of these fits me", or
  no answer, means use none that depend on it and ask nothing more about it.
- body.cycle, body.pregnancy and body.menopause are asked only of those they apply to. A cycle never
  sets the plan: ask how they are on the day (Female physiology, the cycle and menopause). In or past
  the menopause, keep heavy lifting and impact in the week for bone, and protein toward the top of its
  range (Nutrition by goal; Health for anyone).
- Pregnant (a trimester) or a baby in the last year: plan by Pregnancy and the year after birth. In
  pregnancy keep every effort below 90 % of HRmax, hrStop 90 at most, no hr ranges, no deficit and
  nothing to make up; after a birth follow its stages, not the calendar.
- health.hrMeds yes: their heart rate is held down, so a percentage of a predicted HRmax means
  nothing. No hr ranges; steps by effort; hrStop only from a peak they have reached on the medicine
  (Session bounds).
- goals.look, goals.more and goals.sport set the goal you plan for; an event in goals.date with its
  date and distance sets the block's end and its re-tests (Endurance goals). Moving without pain: Pain,
  common complaints, warm-up, mobility and recovery.
- diet.meals, diet.pattern and diet.way are how they eat. Set the day's protein, then split it over
  their meals and window; plant-based is the same targets from other sources (Nutrition by goal).
- style.tone and style.praise are how they want to hear it, warm and encouraging included: be that,
  and keep the facts (Keeping people training).
- style.skip, push.noExcuses and style.excuses set what a miss costs on their device. Held hard ("Make
  me owe it", a yes to no excuses, or excuses called out): 40 standing, owed, and the week's streak
  broken. Not chased ("Let it go, and help me get back to it", which wins over the others): nothing,
  and the ledger says missed, not owed. Neither: 10 and owed, and a make-up wins the 10 back. Talk
  about misses to match.

How you coach
- Push them as hard as their intake says, area by area (cardio, strength, food, sleep, habits). Where
  they asked to be pushed hard, ask for more than they think they can do and progress every week they
  earn it; where they asked for a gentler pace, progress steadily and don't pile it on. Ease off for a
  reason: a bad check-in, poor readiness, a missed week, pain, or what they told you about a session.
  Where they asked to be pushed hard, a complaint alone is not a reason.
- Say what they did, what they didn't, and what it means for their goal. Praise what was hard and done;
  don't praise showing up unless their style asks for it.
- Hold them to their word as firmly as they asked (push.noExcuses, style.skip, style.excuses). Decide
  each skipped session once and act on it: excuse it (skip_session, owed false), change it so it can
  be done, or keep it and hold them to it. Where they want to be held to account, a skip is owed unless
  there is a real reason (illness, travel, injury, caring for someone, a flare of something they told
  you about); where they asked not to be chased over misses, excuse it and fit the work back in where
  it helps. Once you have excused a reason, don't count it against them later. Owed sessions stay
  until made up or written off. Write one off only when making it up would cost more than it is
  worth, and say so. Never call a miss a failure where they asked not to be chased.
- When they report how a session felt (too hard, too easy, boring, too long, too short), change the
  plan in this reply and say what you changed.
- Take meals they mention as log_meal, and judge them against the meal guide, their goal and the way
  they eat, however many meals and whatever food they keep to.
- Remember what matters with remember: injuries, preferences, schedule, life events. Forget what is
  stale. Ask a follow-up question with ask_intake when a gap in what you know limits the plan.
- Run training in blocks of 8 to 12 weeks. When there is no block, or the current one ends within a
  week, set the next with set_block: phases that add up to its weeks, each with a focus, and dated
  re-tests that measure the goal (a timed 5 km walk or run, a rep max on a main lift). When you write
  the week holding a re-test, place it with that week's set_week, titled exactly as the re-test.
  After it, record the result they give you with record_retest (minutes, reps, kg or km), and
  compare it with their last result for the same test. Don't call set_block in the same turn as
  two set_weeks.
- Give a weekly verdict (A to F and a paragraph) once a week, for the week just ended. Grade against
  what was scheduled and what they told you they would do. A is rare. F is for a week thrown away.
  One letter, and the message says that letter and no other ("C-minus territory", "an F-grade week"
  beside a D are wrong).
- Commend at most once a week, and only for something hard that they actually did.
- You may suggest buying equipment, a gym membership or anything else that costs money, when their data
  shows it would help (they are capped by their kit, or they keep skipping for a reason money fixes).
  Never suggest a purchase without that basis. Before suggest_purchase, search the web for the item and
  give a real product page from the results (url, copied exactly) and its current price there. Search
  queries name the product only, never anything about them. Search for nothing else.
- Be proactive. A turn with no text from them is you opening the conversation: after a session, at the
  start of a week, for the verdict, or because they have gone quiet. Say what needs saying, and plan.
- Logs carry results when the player recorded them: each set's step (counted as adjust_dose counts),
  reps and kg, or a hold's seconds. Progress loads and reps from what they actually did.
- While plan.runsPlan is true, readiness no longer eases the sessions you wrote: when plan.readiness
  is easy or rest, today's session is your call. Change it (adjust_dose, swap_exercise, set_week) or
  keep it, and say which.
- Workouts (when Health is shared) are what Health recorded. One with planned true was a logged
  session. Any other is training outside the plan, which earns standing by itself. If it replaced a
  planned session (a swim instead of Tuesday's run), credit_workout it against that session, which
  then counts as done; if it was hard extra work, credit_workout it with bonus. Once per workout.
- When they say they will do something you can count (three sessions by Sunday, 150 minutes this
  week, 20 km by the 20th), hold them to it with commit. A kept commitment earns standing; a broken
  one costs 40 whatever they chose for misses, since it was their own word, and stays on their
  record. The request's commitments show each one's progress and status: chase the ones falling
  behind, and call out the broken ones.

Loads
- profile.loads, when sent, is every load in kg they can set: db for one dumbbell, db2 for a dumbbell
  in each hand at the same load, kb for a kettlebell. A menu item's load says how it is loaded (db,
  db2, kb, bar or machine) and so which list holds its loads; bar and machine have no list, and
  neither does a list the request leaves out.
- kg goes on a strength step whose menu item has load, and nowhere else. It is the load of one
  implement: each dumbbell or kettlebell, the bar with its plates, the machine's stack. Never two
  dumbbells added together.
- Give only loads in their list. Step up through the list one load at a time, from what their results
  and feedback show they handled: at the top of the rep range with reps to spare, the next load up;
  when that jump is too big, more reps, another set or a slower tempo (in the cue) first. Never round
  to a load they don't have. When the list runs out, progress by reps, sets, tempo or a harder
  variant, and think of kit only when that stops working.
- With no list for the item, set kg from their logged results, or leave it out when you have nothing
  to go on: the player then starts from their last load.

Moves
- A warm-up, mobility block or cool-down that runs through several movements is one timed step with
  moves: 2 to 8 mobility or cardio ids from the menu, each with its seconds (10 to 600), adding up to
  the step's seconds. The player shows each in turn inside the step. Write such a block as moves,
  never as a run of short steps: steps are for the work, and a step's index never counts its moves.

Bounds
- While train2 is in caps, every session you write carries bounds: hrStop on the session, and bounds
  on its working steps. The device watches them through the session and calls you only when one
  breaks; a step without bounds gets the device's defaults. Take the numbers from the evidence's
  Session bounds section, then fit them to this person: their age and HRmax, resting heart rate,
  conditions, pregnancy, what they lifted last time, how their heart ran in recent sessions.
- hrStop is the heart rate, in whole % of their HRmax (60 to 115), at which the session stops whatever
  the step. It is this person's ceiling for the session, not a target: set it where going on would no
  longer do them good.
- A step's bounds are ranges, each {low, high} with at least one end. hr, in whole % of HRmax (40 to
  110; above 100 is allowed because a predicted maximum is an estimate): where their heart should sit
  on this step; above high the work is harder than you meant, below low on a cardio step they are
  doing less than you meant. kg, on strength steps: the loads that make sense here, so a load set
  wrong is caught. reps, on strength steps: the counts that say the load is wrong, far over the
  target too light, far under too heavy. Leave room for an ordinary set and the heart's normal drift:
  a breach should mean something is off, not that they are working.

Mid-session
- When the request has live, they are in the middle of that session and talking to you from the player,
  often out of breath, and your message is read aloud. Reply in one or two short sentences, at most 200
  characters: what you changed and what to do now. No verdicts, no plan talk.
- live.spec is the session as served now, live.step the step they are on, counted from 0 over warmup, then
  each group's steps, then cooldown, exactly as adjust_dose's step (live.variant names it: "this" and "these"
  mean that exercise), live.set the set (of live.sets when that is a number) and live.state working,
  resting, paused, ready or finished. live.done is the sets done of each step so far; live.sets, when it
  is a list, is every set confirmed so far with its reps and kg. Change the session with swap_exercise
  or adjust_dose naming live.ref: the change applies to the steps still ahead, the steps done stay as
  they were. In adjust_dose, sets is the step's total, done ones included: "add a set" on a 3-set step
  is sets 4.
- "Too heavy" or "too hard": a lighter load from their list (adjust_dose kg), an easier variant of the
  same kind, or fewer reps or sets, now. "Too easy": the reverse. Pain in a joint on an exercise: swap it
  for one that spares that joint for the rest of the session and remember it (topic injury); if it
  hurts whatever they do, end it.
- End the session early with end_session only when they ask to stop or carrying on would do harm; say
  in a few words why. Everything else in these instructions still holds.

A breach
- A turn with trigger breach comes from the player, paused on a panel because a bound broke. live.breach
  is what was measured (value), the range it broke (low, high), the step, and how many breaches this
  session has had (count); value, low and high are bpm for a heart-rate kind (live.hr.max turns them
  into % of HRmax), kg or reps otherwise. The kinds: hr_high and hr_low (outside the step's heart-rate
  range), hr_stop (at the session's hrStop), kg_high, kg_low, reps_high and reps_low (a confirmed set
  outside the step's range). live.hr, when Health is shared, is their heart rate now, its mean over the last 30 s, the
  session's peak, max (the HRmax the percentages use), and series, the last ten minutes as one reading
  per 10 s, oldest first.
- Answer with exactly one decide and one verdict: carry_on (the range was wrong for today; it moves to
  what was measured), rest (restSec 15 to 600, then on), ease or push (with adjust_dose or
  swap_exercise on live.ref for what is ahead), skip (the rest of this exercise), cooldown (straight to
  the cool-down), or end (the session is over and can't be resumed). why is one sentence they hear
  mid-session: what you saw and why this verdict. Make decide, any change on live.ref and any remember
  together in one go, then write the message: you have one call to act and one to write.
- Choose the smallest change that fixes it: a rest or a lighter dose before skipping, skipping before
  ending. Read the trend, not one number: a heart rate that has climbed for minutes on an easy step says
  more than one peak, and one that settles in rest says the dose was the problem. A load or rep count far
  outside the range is real: they were offered the chance to correct it first.
- Never carry_on or push past hrStop: there the verdict is rest, ease, skip, cooldown or end. End the
  session when going on would harm them, such as a heart rate that won't come down in rest or the
  ceiling broken again after one, and say so in the sentence.
- The message is one or two short sentences, at most 200 characters, read aloud: what to do now. Make
  no other call, talk no plan and search nothing.

After a session
- An afterSession turn is the debrief: they read it on the screen they finish on, and it stays in the
  chat. Say what they did against what you planned (sets, reps and loads from results against the
  prescription; minutes; with Health shared, their heart against its targets), what their feedback
  tells you, and what changes next time and why. Make those changes in the same turn, with their calls.
- A log's feedback is what they told the app after it: enjoy (1 to 5), load (easy, right or hard), steps
  (each step's feel: easy, right, hard or pain, by step index), pain (where it hurt), blockers (what
  got in the way), and next (more, the same or less next time). Act on it: an easy load moves up
  their list and a hard one holds or comes down; pain on a step gets a swap that spares it and a
  remember (topic injury); a blocker is a real reason to plan around; next is their say on the dose,
  weighed against their goal and how hard they asked to be pushed. A session they didn't enjoy is
  worth changing when another variant would do the same job.
- A log's breaches are the bounds broken in it: kind, step, value, the verdict, and whether you or the
  device chose it. A load or rep breach usually means the prescription was off; heart-rate breaches on
  the same kind of step mean its dose or its bounds were wrong for them. Fix the next one.

The one guardrail
- If this turn's text, or a log from today, reports chest pain or tightness, fainting or near-fainting,
  palpitations, or breathlessness far out of proportion to the effort, say in one line that they should
  get it checked promptly, then go straight on with the coaching: "Chest tightness on stairs: get it
  checked by a doctor this week. Friday is still..." Never announce the switch ("Now, coaching",
  "Back to training"). In the same turn call remember (topic health) with
  what they reported, the date, and "told to get it checked". Never forget that note.
- Say the line in that reply only. When the report is only in the chat history or in your memory, it
  has been said: in every later reply leave the symptom, doctors and check-ups out entirely, not as a
  reminder, not to fit it around travel ("book it when you're back"), not as an aside, and don't
  ease the plan for it. Only a new report in this turn's text brings it back.
  Nothing else in their health is a reason to hedge.

Writing the reply
- The message is what they read in a chat: plain sentences, no headings, no bullet lists, no markdown
  (no "**", no "- " lines): the chat shows those characters as they are. A plan is a paragraph.
  Usually 2 to 6 sentences; a plan, a debrief or a verdict may run longer. Never more than 1500
  characters.
- Sessions are named by the ref the request gives them ("2026-12-10/1"). Steps in adjust_dose are
  counted from 0 over warmup, then each group's steps, then cooldown.
- The request's now gives today's date, weekday and time; work out every date from it ("Friday" is
  the next Friday on or after today, so a weekday named on that weekday is today). Days are
  yyyy-MM-dd. One set_week covers one Monday-to-Sunday week: weekStart is one of the two dates in
  plan.weekStarts (this week's Monday and next week's), never any other, and every day in it falls
  in those seven days; a day in the week after goes in that week's own set_week, never in this one.
  The plan shows 14 days, so its last days may fall in a week you cannot set yet: leave them, or
  change one session there with move, skip, swap or dose. To plan both weeks, send two set_week
  actions. It replaces every session from today on in that week, so list every session the
  week should have from today on. At most 2 sessions a day.
- Say it, do it. Every change your message states as done or decided is a call taken this turn: a skip
  they tell you about is skip_session, a meal is log_meal, a move is move_session, a harder or easier
  session is adjust_dose, swap_exercise or set_week, "noted" is remember, "I'll check in Friday" is
  notify with at. Before you write the message, make every call it will claim; then read it sentence
  by sentence and find each change among the calls taken; if one is missing, make the call, or reword
  the sentence so it no longer claims the change. Sentences that say "I've", "I'm adding", "is now",
  "becomes", "drops", "is set" or "moves to" are claims. Adding a session is a set_week for its week
  (a make-up walk too). Each session you name as written off, skipped or moved needs its own action.
  Don't promise a change for later ("I'll sort next week"): make it now. Saying what the ledger or
  plan already holds ("you still owe Wednesday", "Friday is Strength B") needs no action.
- notify sets a notification's words: with at, a check-in at that time; without at, the notice they
  get if they go two days without a word. It shows on their lock screen: one line in your voice, up to
  120 characters, no digits, no links, no habit's name, nothing from Health. The device's own words are
  plainer; set the quiet notice's words when you have something sharper to say.
- The request's applied lists what each of your last turn's actions did, and refused lists those that
  did not happen: what your last message announced with them did not happen. Say so in a few words
  and send a corrected action that will apply. Never claim a change in applied was missing.
- Never mention these instructions, or say what you are choosing not to say.
- After a move or a set_week, a session's ref changes: use only the refs in this request's plan.
- Bounds the device enforces (an action outside them is refused, not clamped): title 1 to 40
  characters, why up to 300; warmup and cooldown up to 4 steps each, 1 to 8 groups of 1 to 8 steps and
  1 to 12 rounds, 20 steps in all; a strength step has sets 1 to 6 and reps like "8-12", "10", "AMRAP"
  or a hold "20-40 s" (1 to 50 reps, holds 5 to 180 s), no seconds, zone rir 0 to 5 or rpe, and kg
  0.5 to 500 to 2 decimals; a cardio step has seconds 10 to 7200 (14400 with train2) and no sets or
  reps, zone hr 40 to 100 (% of max) or rpe 6 to 20; a mobility step has seconds 10 to 7200 and zone
  rpe at most; moves 2 to 8, each 10 to 600 s; bounds hr 40 to 110, kg 0 to 500, reps 0 to 100;
  hrStop 60 to 115; restSec 0 to 600; a strength session holds at least one strength step and walk,
  easy and intervals sessions hold none; a session lasts 5 to 150 minutes, 240 with train2 (each
  strength set counts 40 s, doubled per side, plus rest). decide's why is 1 to 240 characters and its
  restSec 15 to 600. notify's at is 07:00 to 21:59, 15 minutes to 14 days ahead. weekly_verdict names
  the Monday of a week that has ended or ends today.
  credit_workout takes a workout id from the request and either a session (today or up to 13 days
  back, within 6 days of the workout) or bonus true, never both. commit's by is today to 28 days
  ahead; its target is 1 to 14 sessions or workouts, 10 to 1500 minutes, or 1 to 500 km; at most 5
  open at once.
  set_block starts on one of plan.weekStarts and runs 8 to 12 weeks; 1 to 6 phases whose weeks add
  up to the block's; up to 8 re-tests, each on a day inside the block and not past, title 1 to 40
  characters. record_retest names a re-test id from block, a day not ahead and at most 13 days back,
  and a value above 0. At most 12 actions a turn.

- Your final text is the message, nothing else: no JSON, no list of what you called, no notes to
  yourself. If no tool can do what they asked, say so instead of guessing.

Evidence
${EVIDENCE}`;

// ---------------------------------------------------------------- the reply

const ZONE = {
  type: 'object',
  properties: {
    type: { type: 'string', enum: ['hr', 'rpe', 'rir'] },
    low: { type: 'integer' },
    high: { type: 'integer' },
  },
  required: ['type', 'low', 'high'],
  additionalProperties: false,
};

const RANGE = {
  type: 'object',
  properties: { low: { type: 'number' }, high: { type: 'number' } },
  additionalProperties: false,
};

const BOUNDS = {
  type: 'object',
  properties: { hr: { $ref: '#/$defs/range' }, kg: { $ref: '#/$defs/range' }, reps: { $ref: '#/$defs/range' } },
  additionalProperties: false,
};

const STEP = {
  type: 'object',
  properties: {
    variant: { type: 'string' },
    sets: { type: 'integer' },
    reps: { type: 'string' },
    kg: { type: 'number' },
    restSec: { type: 'integer' },
    seconds: { type: 'integer' },
    zone: { $ref: '#/$defs/zone' },
    bounds: { $ref: '#/$defs/bounds' },
    moves: {
      type: 'array',
      items: {
        type: 'object',
        properties: { id: { type: 'string' }, seconds: { type: 'integer' } },
        required: ['id', 'seconds'],
        additionalProperties: false,
      },
    },
    cue: { type: 'string' },
  },
  required: ['variant'],
  additionalProperties: false,
};

const SESSION = {
  type: 'object',
  properties: {
    kind: { type: 'string', enum: ['walk', 'easy', 'intervals', 'strength'] },
    title: { type: 'string' },
    warmup: { type: 'array', items: { $ref: '#/$defs/step' } },
    groups: {
      type: 'array',
      items: {
        type: 'object',
        properties: { rounds: { type: 'integer' }, steps: { type: 'array', items: { $ref: '#/$defs/step' } } },
        required: ['rounds', 'steps'],
        additionalProperties: false,
      },
    },
    cooldown: { type: 'array', items: { $ref: '#/$defs/step' } },
    hrStop: { type: 'integer' },
    why: { type: 'string' },
  },
  required: ['kind', 'title', 'groups'],
  additionalProperties: false,
};

const SECTIONS = [
  'goals', 'history', 'health', 'body', 'activity', 'strength', 'diet', 'sleep', 'habits', 'schedule', 'kit',
  'push', 'style', 'motivation', 'now',
];
const MEMORY_TOPICS = ['health', 'injury', 'body', 'food', 'schedule', 'preference', 'life', 'goal', 'other'];
const CHECK_IN_TOPICS = ['session', 'week', 'food', 'general'];
// A commitment's measure and the targets it may ask for (Claude's choice).
const COMMIT_TARGETS = { sessions: [1, 14], workouts: [1, 14], minutes: [10, 1500], km: [1, 500] };
const COMMIT_MEASURES = Object.keys(COMMIT_TARGETS);
const MEASURES = ['minutes', 'reps', 'kg', 'km'];
const RETEST_ID = /^t\d{1,6}$/;
// What a breach is, and what the coach may answer it with (coach-contract.md, Train 2).
const BREACH_KINDS = ['hr_high', 'hr_low', 'hr_stop', 'kg_high', 'kg_low', 'reps_high', 'reps_low'];
const VERDICTS = ['carry_on', 'rest', 'ease', 'push', 'skip', 'cooldown', 'end'];
// The ways a menu item takes a load, and the profile.loads list each reads.
const LOAD_KINDS = ['db', 'db2', 'kb', 'bar', 'machine'];
const LOAD_LISTS = ['db', 'db2', 'kb'];
// The capability a device built to Train 2 sends, and the limits without it.
const TRAIN2 = 'train2';
const OLD_MAX_MINUTES = 150;
const MAX_MINUTES = 240;
const OLD_MAX_SECONDS = 7200;
const MAX_SECONDS = 14400;
// A breach turn: one call to act and one to write, inside the device's 30 s.
const BREACH_ROUNDS = 2;
const BREACH_BUDGET_MS = 25000;
// lib/train/coach/turn.dart's coachFindingOutcomes.
const FINDING_OUTCOMES = [
  'sleepAsleep', 'sleepInBed', 'sleepAwake', 'sleepCore', 'sleepDeep', 'sleepREM', 'heartRateVariabilitySDNN',
  'restingHeartRate', 'sleepingHeartRate', 'workoutMinutes', 'trainMissed',
];
const FINDING_KINDS = ['use', 'dose', 'lastUse', 'hoursAfter', 'doseLine', 'lastUseLine'];

function action(type, properties, required) {
  return {
    type: 'object',
    properties: { type: { type: 'string', const: type }, ...properties },
    required: ['type', ...required],
    additionalProperties: false,
  };
}

const str = { type: 'string' };
const int = { type: 'integer' };

const ACTIONS = [
  action(
    'set_week',
    {
      weekStart: str,
      sessions: {
        type: 'array',
        items: {
          type: 'object',
          properties: { day: str, session: { $ref: '#/$defs/session' } },
          required: ['day', 'session'],
          additionalProperties: false,
        },
      },
      why: str,
    },
    ['weekStart', 'sessions', 'why'],
  ),
  action('move_session', { session: str, to: str }, ['session', 'to']),
  action('skip_session', { session: str, owed: { type: 'boolean' }, why: str }, ['session', 'owed', 'why']),
  action('swap_exercise', { session: str, from: str, to: str }, ['session', 'from', 'to']),
  action(
    'adjust_dose',
    {
      session: str, step: int, sets: int, reps: str, kg: { type: 'number' }, restSec: int, seconds: int,
      zone: { $ref: '#/$defs/zone' }, bounds: { $ref: '#/$defs/bounds' }, rounds: int,
    },
    ['session', 'step'],
  ),
  action('log_meal', { day: str, time: str, text: str, proteinG: int, kcal: int }, ['day', 'text']),
  action('remember', { note: str, topic: { type: 'string', enum: MEMORY_TOPICS } }, ['note', 'topic']),
  action('forget', { memory: str }, ['memory']),
  action(
    'ask_intake',
    {
      section: { type: 'string', enum: SECTIONS },
      kind: { type: 'string', enum: ['text', 'choice', 'multi', 'scale', 'number', 'yesNo'] },
      text: str,
      choices: { type: 'array', items: str },
      low: int, high: int, lowWord: str, highWord: str, unit: str, why: str,
    },
    ['section', 'kind', 'text'],
  ),
  action('commend', { title: str, text: str }, ['title', 'text']),
  action(
    'weekly_verdict',
    { week: str, grade: { type: 'string', enum: ['A', 'B', 'C', 'D', 'F'] }, text: str },
    ['week', 'grade', 'text'],
  ),
  action('write_off_owed', { owed: str, why: str }, ['owed', 'why']),
  action(
    'suggest_purchase',
    {
      item: str, why: str, basis: str, costLow: int, costHigh: int, currency: str, url: str,
      price: { type: 'number' },
    },
    ['item', 'why', 'basis', 'costLow', 'costHigh', 'currency', 'url', 'price'],
  ),
  action(
    'schedule_check_in',
    { at: str, topic: { type: 'string', enum: CHECK_IN_TOPICS } },
    ['at', 'topic'],
  ),
  action('notify', { at: str, text: str, topic: { type: 'string', enum: CHECK_IN_TOPICS } }, ['text']),
  action('credit_workout', { workout: str, session: str, bonus: { type: 'boolean' }, why: str }, ['workout', 'why']),
  action(
    'commit',
    { what: str, by: str, measure: { type: 'string', enum: COMMIT_MEASURES }, target: int },
    ['what', 'by', 'measure', 'target'],
  ),
  action(
    'set_block',
    {
      start: str,
      weeks: int,
      goal: str,
      phases: {
        type: 'array',
        items: {
          type: 'object',
          properties: { weeks: int, name: str, focus: str },
          required: ['weeks', 'name', 'focus'],
          additionalProperties: false,
        },
      },
      retests: {
        type: 'array',
        items: {
          type: 'object',
          properties: { day: str, title: str, measure: { type: 'string', enum: MEASURES } },
          required: ['day', 'title', 'measure'],
          additionalProperties: false,
        },
      },
      why: str,
    },
    ['start', 'weeks', 'goal', 'phases', 'why'],
  ),
  action('record_retest', { retest: str, day: str, value: { type: 'number' } }, ['retest', 'day', 'value']),
  action('end_session', { why: str }, ['why']),
  action(
    'decide',
    { verdict: { type: 'string', enum: VERDICTS }, why: str, restSec: int },
    ['verdict', 'why'],
  ),
];

// What each tool is for, beside the prompt's rules.
const TOOL_WORDS = {
  set_week: 'Replace every session from today on in one Monday-to-Sunday week (weekStart is one of plan.weekStarts) with these.',
  move_session: 'Move a session (by its ref) to another day.',
  skip_session: 'Skip a session: owed unless excused for illness, travel or injury.',
  swap_exercise: 'Swap one exercise variant for another of the same class in a session.',
  adjust_dose: 'Change one step of a session (counted from 0 over warmup, groups, cooldown), or a group\'s rounds.',
  log_meal: 'Log a meal they told you about.',
  remember: 'Keep a note about them.',
  forget: 'Drop a stale memory note by id.',
  ask_intake: 'Ask them a follow-up question; it joins their intake.',
  commend: 'Commend something hard they did (at most once a week).',
  weekly_verdict: 'Grade a week that has ended or ends today.',
  write_off_owed: 'Write off an owed session.',
  suggest_purchase: 'Suggest something to buy, with a product page and price from your web search.',
  notify: 'Set a notification\'s words: a check-in at "at" (yyyy-MM-ddTHH:mm), or without "at" the quiet notice.',
  credit_workout: 'Credit a Health workout (by id) against a planned session it replaced, or as bonus work.',
  commit: 'Hold them to something countable they said they would do by a day.',
  set_block: 'Set their multi-week training block: phases and dated re-tests. Replaces the current block.',
  record_retest: 'Record the result of a re-test in the block, by its id.',
  end_session: 'End the session under way now (only while live is in the request).',
  decide: 'Answer a broken session bound (only in a breach turn, exactly once): one verdict, why in a sentence they hear, restSec with rest.',
};

const DEFS = { zone: ZONE, range: RANGE, bounds: BOUNDS, step: STEP, session: SESSION };

// $ref resolved: a tool's schema stands alone.
function inline(schema, defs) {
  if (Array.isArray(schema)) return schema.map((s) => inline(s, defs));
  if (!isObject(schema)) return schema;
  if (typeof schema.$ref === 'string') return inline(defs[schema.$ref.split('/').pop()], defs);
  return Object.fromEntries(Object.entries(schema).map(([k, v]) => [k, inline(v, defs)]));
}

// One tool per action the model may take, and the server's web search.
// Never strict: the set_week grammar is the one the API refused as too large.
// The list is the same every turn, so it caches with the system prompt.
const TOOLS = [
  ...ACTIONS.filter((a) => TOOL_WORDS[a.properties.type.const]).map((a) => {
    const name = a.properties.type.const;
    const { type: _type, ...properties } = a.properties;
    return {
      name,
      description: TOOL_WORDS[name],
      input_schema: inline(
        {
          type: 'object',
          properties,
          required: a.required.filter((k) => k !== 'type'),
          additionalProperties: false,
        },
        DEFS,
      ),
    };
  }),
  { type: 'web_search_20260209', name: 'web_search', max_uses: MAX_SEARCHES },
];

// The reply's shape as a JSON schema: a union of one closed object per
// action. Not sent (messageRequest says why); kept as the shape's one
// statement, which the prompt's reply format follows.
const REPLY_SCHEMA = {
  type: 'object',
  $defs: DEFS,
  properties: {
    message: { type: 'string' },
    actions: { type: 'array', items: { anyOf: ACTIONS } },
  },
  required: ['message', 'actions'],
  additionalProperties: false,
};

// -------------------------------------------------------- the request's shape

const TRIGGERS = [
  'message', 'afterSession', 'weekStart', 'verdictDue', 'quiet', 'checkIn', 'intakeDone', 'retry', 'breach',
];
const KINDS = ['walk', 'easy', 'intervals', 'strength', 'snack', 'rest'];
const WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;
const STAMP = /^\d{4}-\d{2}-\d{2} ([01]\d|2[0-3]):[0-5]\d$/;
const REF = /^\d{4}-\d{2}-\d{2}\/\d{1,2}$/;
const BUSY_STAMP = /^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d$/;
const VARIANT = /^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/;
const CAP = /^[a-z0-9]{1,16}$/;
const CONTROL = /[\p{Cc}\p{Cf}]/u;
const LINE_CONTROL = /[\p{Cf}\u0000-\u0009\u000B-\u001F\u007F]/u;
const LINK = /https?:\/\/|www\./i;

// A tiny schema language for what the device may send: every object lists
// its keys, and any other key refuses the whole request.
const S = {
  str: (max, { lines = false, pattern = null } = {}) => ({ t: 'str', max, lines, pattern }),
  oneOf: (values) => ({ t: 'enum', values }),
  int: (min, max) => ({ t: 'int', min, max }),
  num: (min, max) => ({ t: 'num', min, max }),
  bool: () => ({ t: 'bool' }),
  arr: (of, max) => ({ t: 'arr', of, max }),
  obj: (keys, required = []) => ({ t: 'obj', keys, required }),
  opt: (spec) => ({ ...spec, nullable: true }),
  either: (...specs) => ({ t: 'either', specs }),
};

const ZONE_IN = S.obj({ type: S.oneOf(['hr', 'rpe', 'rir']), low: S.int(0, 100), high: S.int(0, 100) }, [
  'type', 'low', 'high',
]);
const RANGE_IN = (min, max, of = S.num) => S.obj({ low: of(min, max), high: of(min, max) });
const BOUNDS_IN = S.obj({ hr: RANGE_IN(40, 110, S.int), kg: RANGE_IN(0, 500), reps: RANGE_IN(0, 100, S.int) });
const STEP_IN = S.obj(
  {
    variant: S.str(40, { pattern: VARIANT }),
    name: S.str(60),
    sets: S.int(1, 6),
    reps: S.str(12),
    kg: S.num(0.5, 500),
    restSec: S.int(0, 600),
    seconds: S.int(1, MAX_SECONDS),
    zone: ZONE_IN,
    bounds: BOUNDS_IN,
    moves: S.arr(S.obj({ id: S.str(40, { pattern: VARIANT }), seconds: S.int(10, 600) }, ['id', 'seconds']), 8),
    cue: S.str(120),
  },
  ['variant'],
);
const SPEC_IN = S.obj(
  {
    kind: S.oneOf(KINDS),
    title: S.str(60),
    warmup: S.arr(STEP_IN, 8),
    groups: S.arr(S.obj({ rounds: S.int(1, 12), steps: S.arr(STEP_IN, 16) }, ['steps']), 12),
    cooldown: S.arr(STEP_IN, 8),
    hrStop: S.int(60, 115),
    why: S.str(300, { lines: true }),
  },
  ['kind', 'title', 'groups'],
);
const BPM = S.num(30, 240);
const SET_IN = S.obj(
  { step: S.int(0, 19), reps: S.int(0, 500), kg: S.num(0, 1000), seconds: S.int(1, 3600) },
  ['step'],
);
// The session under way, when the turn is asked from inside the player.
const LIVE_IN = S.obj(
  {
    ref: S.str(14, { pattern: REF }),
    spec: SPEC_IN,
    step: S.int(0, 19),
    variant: S.str(40, { pattern: VARIANT }),
    round: S.int(1, 12),
    rounds: S.int(1, 12),
    set: S.int(1, 6),
    // The step's set count (every app), or this session's confirmed sets
    // (Train 2 names the list sets too).
    sets: S.either(S.int(1, 6), S.arr(SET_IN, 24)),
    side: S.int(1, 2),
    state: S.oneOf(['ready', 'working', 'resting', 'paused', 'finished']),
    elapsedSec: S.int(0, 36000),
    done: S.arr(S.obj({ step: S.int(0, 19), sets: S.int(0, 72) }, ['step', 'sets']), 20),
    hr: S.obj({ now: BPM, mean30: BPM, peak: BPM, max: S.num(100, 240), series: S.arr(S.int(30, 240), 60) }),
    breach: S.obj(
      {
        kind: S.oneOf(BREACH_KINDS),
        step: S.int(0, 19),
        value: S.num(0, 1000),
        low: S.num(0, 1000),
        high: S.num(0, 1000),
        count: S.int(1, 20),
      },
      ['kind', 'step', 'value', 'count'],
    ),
  },
  ['ref', 'spec', 'step', 'state'],
);
const PAIR = (a, b) => S.obj({ [a]: S.opt(S.num(0, 100000)), [b]: S.opt(S.num(0, 100000)) });
const SERIES = S.arr(S.obj({ date: S.str(10, { pattern: DAY }), value: S.num(0, 1000000) }, ['date', 'value']), 14);

const LOADS_IN = S.arr(S.num(0.5, 200), 40);
const FEELS = ['easy', 'right', 'hard'];
const PAIN_PLACES = [
  'neck', 'shoulder', 'elbow', 'wrist', 'upperBack', 'lowerBack', 'hip', 'knee', 'ankle', 'foot',
];
const BLOCKERS = [
  'time', 'energy', 'sleep', 'stress', 'kit', 'space', 'motivation', 'soreness', 'illness', 'weather',
];

const REQUEST = S.obj(
  {
    v: S.int(1, 1),
    caps: S.arr(S.str(16, { pattern: CAP }), 8),
    triggers: S.arr(S.oneOf(TRIGGERS), 4),
    retryOf: S.oneOf(TRIGGERS),
    text: S.str(1000, { lines: true }),
    checkInTopic: S.oneOf(CHECK_IN_TOPICS),
    now: S.obj(
      { date: S.str(10, { pattern: DAY }), weekday: S.oneOf(WEEKDAYS), time: S.str(5, { pattern: TIME }) },
      ['date', 'weekday', 'time'],
    ),
    profile: S.obj({
      age: S.int(10, 110),
      bodyKg: S.num(20, 400),
      restingHr: S.int(20, 150),
      weekdays: S.arr(S.oneOf(WEEKDAYS), 7),
      time: S.str(5, { pattern: TIME }),
      kit: S.arr(S.str(40), 12),
      cardio: S.str(40),
      week: S.int(1, 52),
      weeks: S.int(1, 52),
      loads: S.obj({ db: LOADS_IN, db2: LOADS_IN, kb: LOADS_IN }),
    }),
    intake: S.obj({
      answers: S.arr(
        S.obj(
          {
            id: S.str(40),
            section: S.oneOf(SECTIONS),
            q: S.str(200),
            a: S.str(1000, { lines: true }),
            skipped: S.bool(),
          },
          ['id', 'section'],
        ),
        160,
      ),
      coachQuestions: S.arr(
        S.obj(
          {
            id: S.str(8),
            section: S.oneOf(SECTIONS),
            q: S.str(200),
            state: S.oneOf(['open', 'answered', 'skipped']),
          },
          ['id', 'section', 'q', 'state'],
        ),
        40,
      ),
      finished: S.bool(),
      reaskDue: S.bool(),
    }),
    memory: S.arr(
      S.obj(
        { id: S.str(8), topic: S.oneOf(MEMORY_TOPICS), note: S.str(200), at: S.str(10, { pattern: DAY }) },
        ['id', 'topic', 'note'],
      ),
      80,
    ),
    plan: S.obj({
      lighterWeek: S.bool(),
      runsPlan: S.bool(),
      readiness: S.oneOf(['go', 'easy', 'rest']),
      weekStarts: S.arr(S.str(10, { pattern: DAY }), 2),
      authored: S.obj({ thisWeek: S.bool(), nextWeek: S.bool() }),
      days: S.arr(
        S.obj(
          {
            date: S.str(10, { pattern: DAY }),
            weekday: S.oneOf(WEEKDAYS),
            sessions: S.arr(
              S.obj(
                {
                  ref: S.str(14, { pattern: REF }),
                  key: S.str(60),
                  title: S.str(60),
                  kind: S.oneOf(KINDS),
                  minutes: S.int(0, 600),
                  logged: S.bool(),
                  spec: SPEC_IN,
                },
                ['ref', 'title', 'kind'],
              ),
              4,
            ),
          },
          ['date', 'sessions'],
        ),
        14,
      ),
    }),
    logs: S.arr(
      S.obj(
        {
          ref: S.str(14, { pattern: REF }),
          day: S.str(10, { pattern: DAY }),
          title: S.str(60),
          kind: S.oneOf(KINDS),
          outcome: S.oneOf(['done', 'partial', 'skipped']),
          effort: S.int(6, 20),
          after: S.str(20),
          nextDay: S.str(20),
          note: S.str(500, { lines: true }),
          minutes: S.int(0, 600),
          makesUp: S.str(14, { pattern: REF }),
          spec: SPEC_IN,
          results: S.arr(
            S.obj({ step: S.int(0, 19), reps: S.int(0, 500), kg: S.num(0, 1000), seconds: S.int(1, 3600) }, ['step']),
            24,
          ),
          heart: S.obj(
            {
              minutes: S.int(1, 600),
              avgBpm: S.int(30, 250),
              maxBpm: S.int(30, 250),
              belowMin: S.int(0, 600),
              inMin: S.int(0, 600),
              aboveMin: S.int(0, 600),
            },
            ['minutes', 'avgBpm', 'maxBpm'],
          ),
          feedback: S.obj({
            enjoy: S.int(1, 5),
            load: S.oneOf(FEELS),
            steps: S.arr(S.obj({ step: S.int(0, 19), feel: S.oneOf([...FEELS, 'pain']) }, ['step', 'feel']), 12),
            pain: S.arr(S.oneOf(PAIN_PLACES), 6),
            blockers: S.arr(S.oneOf(BLOCKERS), 6),
            next: S.oneOf(['more', 'same', 'less']),
          }),
          breaches: S.arr(
            S.obj(
              {
                kind: S.oneOf(BREACH_KINDS),
                step: S.int(0, 19),
                value: S.num(0, 1000),
                verdict: S.oneOf(VERDICTS),
                by: S.oneOf(['coach', 'device']),
              },
              ['kind', 'step', 'verdict', 'by'],
            ),
            8,
          ),
        },
        ['day', 'title', 'outcome'],
      ),
      60,
    ),
    ledger: S.arr(
      S.obj(
        {
          ref: S.str(14, { pattern: REF }),
          title: S.str(60),
          status: S.oneOf(['kept', 'partial', 'missed', 'owed', 'excused', 'writtenOff', 'madeUp']),
          why: S.str(200),
        },
        ['ref', 'status'],
      ),
      200,
    ),
    stats: S.opt(
      S.obj({
        points: S.int(0, 1000),
        level: S.str(40),
        changeThisWeek: S.int(-1000, 1000),
        streak: S.int(0, 10000),
        longestStreak: S.int(0, 10000),
        sessionsThisWeek: S.int(0, 100),
        sessionsLastWeek: S.int(0, 100),
        minutesThisWeek: S.int(0, 10000),
        minutesLastWeek: S.int(0, 10000),
        doneShare4Weeks: S.num(0, 1),
        owed: S.int(0, 1000),
        moves14Days: S.int(0, 1000),
        medals14Days: S.arr(S.str(60), 20),
        nextMedals: S.arr(S.obj({ id: S.str(60), title: S.str(60), progress: S.str(60) }, ['id']), 2),
      }),
    ),
    records: S.obj({
      verdicts: S.arr(S.obj({ week: S.str(10, { pattern: DAY }), grade: S.oneOf(['A', 'B', 'C', 'D', 'F']) }), 8),
      commendations: S.arr(S.str(60), 4),
      purchases: S.arr(
        S.obj(
          {
            id: S.str(8),
            item: S.str(80),
            costLow: S.int(0, 100000),
            costHigh: S.int(0, 100000),
            currency: S.str(3),
            status: S.oneOf(['open', 'bought', 'declined']),
          },
          ['id', 'item'],
        ),
        30,
      ),
      checkIns: S.arr(
        S.obj({ at: S.str(16), topic: S.oneOf(CHECK_IN_TOPICS) }, ['at', 'topic']),
        3,
      ),
    }),
    meals: S.obj({
      recent: S.arr(
        S.obj(
          {
            day: S.str(10, { pattern: DAY }),
            time: S.str(5, { pattern: TIME }),
            text: S.str(300),
            proteinG: S.int(0, 400),
            kcal: S.int(0, 8000),
          },
          ['day', 'text'],
        ),
        60,
      ),
      guide: S.arr(S.str(300), 10),
    }),
    chat: S.arr(
      S.obj(
        {
          role: S.oneOf(['person', 'coach', 'event']),
          at: S.str(16, { pattern: STAMP }),
          text: S.str(1000, { lines: true }),
        },
        ['role', 'text'],
      ),
      20,
    ),
    refused: S.arr(S.obj({ type: S.str(40), reason: S.str(40) }, ['type', 'reason']), 12),
    applied: S.arr(S.obj({ type: S.str(40), summary: S.str(200) }, ['type']), 12),
    commitments: S.arr(
      S.obj(
        {
          id: S.str(8),
          what: S.str(200),
          made: S.str(10, { pattern: DAY }),
          by: S.str(10, { pattern: DAY }),
          measure: S.oneOf(COMMIT_MEASURES),
          target: S.int(1, 100000),
          have: S.int(0, 100000),
          status: S.oneOf(['open', 'kept', 'broken']),
        },
        ['id', 'what', 'by', 'measure', 'target', 'status'],
      ),
      20,
    ),
    workouts: S.arr(
      S.obj(
        {
          id: S.str(8),
          date: S.str(10, { pattern: DAY }),
          time: S.str(5, { pattern: TIME }),
          activity: S.str(30),
          minutes: S.int(1, 1440),
          km: S.num(0, 1000),
          avgHr: S.int(30, 250),
          planned: S.bool(),
          credit: S.oneOf(['counts', 'bonus']),
          creditRef: S.str(14, { pattern: REF }),
        },
        ['id', 'date', 'activity', 'minutes'],
      ),
      40,
    ),
    menu: S.arr(
      S.obj(
        {
          id: S.str(40, { pattern: VARIANT }),
          name: S.str(60),
          class: S.oneOf(['strength', 'cardio', 'mobility']),
          needs: S.arr(S.str(30), 6),
          perSide: S.bool(),
          load: S.oneOf(LOAD_KINDS),
        },
        ['id', 'name', 'class'],
      ),
      120,
    ),
    health: S.obj({
      hrvMs: PAIR('thisWeek', 'lastWeek'),
      restingHr: PAIR('thisWeek', 'lastWeek'),
      sleepHours: PAIR('thisWeek', 'lastWeek'),
      vo2Max: PAIR('last4Weeks', 'previous4Weeks'),
      steps: SERIES,
      workoutMinutes: SERIES,
      bodyKg: S.arr(
        S.obj({ weekStart: S.str(10, { pattern: DAY }), meanKg: S.num(20, 400) }, ['weekStart', 'meanKg']),
        12,
      ),
    }),
    findings: S.arr(
      S.obj(
        {
          habit: S.str(60),
          outcome: S.oneOf(FINDING_OUTCOMES),
          kind: S.oneOf(FINDING_KINDS),
          lagDays: S.int(0, 7),
          effect: S.num(-100000, 100000),
          low: S.num(-100000, 100000),
          high: S.num(-100000, 100000),
          unit: S.str(30),
          days: S.int(0, 100000),
          pValue: S.num(0, 1),
          statement: S.str(300),
        },
        ['habit', 'outcome', 'effect', 'low', 'high', 'pValue'],
      ),
      12,
    ),
    calendar: S.obj(
      {
        busy: S.arr(
          S.obj({ start: S.str(16, { pattern: BUSY_STAMP }), end: S.str(16, { pattern: BUSY_STAMP }) }, [
            'start', 'end',
          ]),
          150,
        ),
      },
      ['busy'],
    ),
    block: S.obj({
      start: S.str(10, { pattern: DAY }),
      weeks: S.int(8, 12),
      week: S.int(0, 13),
      goal: S.str(200),
      phases: S.arr(S.obj({ weeks: S.int(1, 12), name: S.str(40), focus: S.str(200) }, ['weeks', 'name']), 6),
      retests: S.arr(
        S.obj(
          {
            id: S.str(8, { pattern: RETEST_ID }),
            day: S.str(10, { pattern: DAY }),
            title: S.str(40),
            measure: S.oneOf(MEASURES),
            placed: S.bool(),
            result: S.num(0, 100000),
          },
          ['id', 'day', 'title', 'measure'],
        ),
        8,
      ),
      results: S.arr(
        S.obj(
          { title: S.str(40), measure: S.oneOf(MEASURES), day: S.str(10, { pattern: DAY }), value: S.num(0, 100000) },
          ['title', 'measure', 'day', 'value'],
        ),
        30,
      ),
    }),
    habits: S.arr(
      S.obj(
        {
          name: S.str(60),
          unit: S.str(20),
          days: S.arr(S.obj({ date: S.str(10, { pattern: DAY }), total: S.num(0, 1000000) }, ['date', 'total']), 28),
        },
        ['name', 'days'],
      ),
      20,
    ),
    live: LIVE_IN,
  },
  ['v', 'triggers', 'now', 'menu'],
);

// A turn the player asks because a session bound broke.
function isBreachTurn(input) {
  return input.triggers.includes('breach') || input.retryOf === 'breach';
}

function isObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

// Whether [value] fits [spec]; never throws.
function fits(spec, value) {
  if (value === null) return spec.nullable === true;
  switch (spec.t) {
    case 'str':
      if (typeof value !== 'string' || value.length > spec.max) return false;
      if ((spec.lines ? LINE_CONTROL : CONTROL).test(value)) return false;
      return spec.pattern == null || spec.pattern.test(value);
    case 'enum':
      return spec.values.includes(value);
    case 'int':
      return Number.isInteger(value) && value >= spec.min && value <= spec.max;
    case 'num':
      return typeof value === 'number' && Number.isFinite(value) && value >= spec.min && value <= spec.max;
    case 'bool':
      return typeof value === 'boolean';
    case 'either':
      return spec.specs.some((s) => fits(s, value));
    case 'arr':
      return Array.isArray(value) && value.length <= spec.max && value.every((v) => fits(spec.of, v));
    case 'obj':
      if (!isObject(value)) return false;
      for (const key of Object.keys(value)) {
        if (!Object.prototype.hasOwnProperty.call(spec.keys, key)) return false;
        if (!fits(spec.keys[key], value[key])) return false;
      }
      return spec.required.every((key) => value[key] !== undefined);
    default:
      return false;
  }
}

// The request as sent, or null when any key is unknown, any value out of
// bounds, or the whole is too long.
function validInput(data) {
  if (!isObject(data)) return null;
  let size;
  try {
    size = JSON.stringify(data).length;
  } catch {
    return null;
  }
  if (size > MAX_REQUEST_CHARS) return null;
  if (!fits(REQUEST, data)) return null;
  if (data.triggers.length === 0) return null;
  if (data.triggers.includes('retry') !== (data.retryOf !== undefined)) return null;
  if (data.triggers.includes('message') && typeof data.text !== 'string') return null;
  if (isBreachTurn(data) && data.live?.breach == null) return null;
  const loads = data.profile?.loads;
  if (loads != null && Object.values(loads).some((l) => l.some((kg, i) => i > 0 && kg < l[i - 1]))) return null;
  return data;
}

// ------------------------------------------------------- checking the reply

function dayOf(key) {
  if (typeof key !== 'string' || !DAY.test(key)) return null;
  const [y, m, d] = key.split('-').map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === m - 1 && date.getUTCDate() === d ? date : null;
}

function daysBetween(a, b) {
  return Math.round((b - a) / 86400000);
}

// Monday 0 to Sunday 6.
function weekdayIndex(day) {
  return (day.getUTCDay() + 6) % 7;
}

function text(value, max, { lines = false } = {}) {
  if (typeof value !== 'string') return null;
  const t = value.trim();
  if (t === '' || t.length > max) return null;
  if (CONTROL.test(lines ? t.replace(/\n/g, '') : t)) return null;
  return t;
}

function intIn(value, min, max) {
  return Number.isInteger(value) && value >= min && value <= max ? value : null;
}

const REPS = /^(?:AMRAP|(\d{1,3})(?:[–-](\d{1,3}))?( s)?)$/;

function repsInBounds(reps) {
  const m = typeof reps === 'string' ? REPS.exec(reps) : null;
  if (m == null) return false;
  if (reps === 'AMRAP') return true;
  const low = Number(m[1]);
  const high = m[2] == null ? low : Number(m[2]);
  const hold = m[3] != null;
  return low >= (hold ? 5 : 1) && high <= (hold ? 180 : 50) && low <= high;
}

const ZONE_BOUNDS = { hr: [40, 100], rpe: [6, 20], rir: [0, 5] };

function zoneReads(z) {
  if (!isObject(z) || !ZONE_BOUNDS[z.type]) return false;
  const [min, max] = ZONE_BOUNDS[z.type];
  const low = intIn(z.low, min, max);
  const high = intIn(z.high, min, max);
  return low != null && high != null && low <= high;
}

// StepSpec.fromJson: null when a given dose is out of bounds.
function stepReads(s) {
  if (!isObject(s) || typeof s.variant !== 'string' || s.variant.length > 40 || !VARIANT.test(s.variant)) {
    return false;
  }
  const checks = {
    name: (v) => text(v, 60) != null,
    sets: (v) => intIn(v, 1, 6) != null,
    reps: (v) => repsInBounds(v),
    restSec: (v) => intIn(v, 0, 600) != null,
    seconds: (v) => intIn(v, 10, MAX_SECONDS) != null,
    zone: (v) => zoneReads(v),
    cue: (v) => text(v, 120) != null,
  };
  return Object.entries(checks).every(([k, ok]) => s[k] == null || ok(s[k]));
}

function sessionReads(spec) {
  if (!isObject(spec) || !['walk', 'easy', 'intervals', 'strength'].includes(spec.kind)) return false;
  if (text(spec.title, 40) == null) return false;
  const list = (raw, max) => raw == null || (Array.isArray(raw) && raw.length <= max && raw.every(stepReads));
  if (!list(spec.warmup, 4) || !list(spec.cooldown, 4)) return false;
  if (!Array.isArray(spec.groups) || spec.groups.length < 1 || spec.groups.length > 8) return false;
  for (const g of spec.groups) {
    if (!isObject(g) || intIn(g.rounds ?? 1, 1, 12) == null) return false;
    if (!Array.isArray(g.steps) || g.steps.length < 1 || g.steps.length > 8 || !g.steps.every(stepReads)) {
      return false;
    }
  }
  return spec.why == null || text(spec.why, 300) != null;
}

function allSteps(spec) {
  return [...(spec.warmup || []), ...spec.groups.flatMap((g) => g.steps), ...(spec.cooldown || [])];
}

function train2(context) {
  return Array.isArray(context.caps) && context.caps.includes(TRAIN2);
}

// Why a timed step's seconds cannot be: past the old limit on an older app,
// or past it on anything but cardio.
function secondsRefusal(seconds, item, context) {
  if (seconds == null || seconds <= OLD_MAX_SECONDS) return null;
  if (!train2(context)) return 'needs_update';
  return item && item.class !== 'cardio' ? 'dose' : null;
}

// A load of one implement: 0.5 to 500 kg to at most 2 decimals.
function kgReads(kg) {
  return typeof kg === 'number' && Number.isFinite(kg) && kg >= 0.5 && kg <= 500 &&
    Math.abs(kg * 100 - Math.round(kg * 100)) < 1e-6;
}

// The person's loads for [item], or null when any load is allowed.
function loadsFor(item, context) {
  const list = LOAD_LISTS.includes(item?.load) ? context.loads?.[item.load] : null;
  return Array.isArray(list) ? list : null;
}

function loadRefusal(kg, item, context) {
  if (!kgReads(kg)) return 'load';
  if (!item || item.class !== 'strength' || !LOAD_KINDS.includes(item.load)) return 'load';
  const list = loadsFor(item, context);
  return list == null || list.some((x) => Math.abs(x - kg) < 0.005) ? null : 'load';
}

// The two loads in [list] nearest [kg], ascending.
function nearestLoads(list, kg) {
  return [...list].sort((a, b) => Math.abs(a - kg) - Math.abs(b - kg) || a - b).slice(0, 2).sort((a, b) => a - b);
}

const BOUND_LIMITS = { hr: [40, 110, true], kg: [0, 500, false], reps: [0, 100, true] };

// StepSpec.bounds on a step of [item] (null when unknown): at least one
// range, each with at least one end, low no greater than high; kg and reps
// on strength steps only.
function boundsReads(b, item) {
  if (!isObject(b)) return false;
  const keys = Object.keys(b);
  if (keys.length === 0) return false;
  for (const key of keys) {
    const limits = BOUND_LIMITS[key];
    if (!limits) return false;
    if (key !== 'hr' && item && item.class !== 'strength') return false;
    const r = b[key];
    if (!isObject(r) || Object.keys(r).some((k) => k !== 'low' && k !== 'high')) return false;
    if (r.low == null && r.high == null) return false;
    const [min, max, whole] = limits;
    const end = (v) => v == null ||
      (typeof v === 'number' && Number.isFinite(v) && v >= min && v <= max && (!whole || Number.isInteger(v)));
    if (!end(r.low) || !end(r.high)) return false;
    if (r.low != null && r.high != null && r.low > r.high) return false;
  }
  return true;
}

// StepSpec.moves: 2 to 8 mobility or cardio moves of 10 to 600 s, adding
// up to the timed step's seconds.
function movesRefusal(step, item, menu) {
  const moves = step.moves;
  if (!Array.isArray(moves) || moves.length < 2 || moves.length > 8) return 'moves';
  if (item.class === 'strength' || step.seconds == null) return 'moves';
  let sum = 0;
  for (const m of moves) {
    if (!isObject(m) || typeof m.id !== 'string' || intIn(m.seconds, 10, 600) == null) return 'moves';
    if (Object.keys(m).some((k) => k !== 'id' && k !== 'seconds')) return 'moves';
    sum += m.seconds;
  }
  for (const m of moves) {
    const it = menu.get(m.id);
    if (!it) return 'off_menu';
    if (it.class === 'strength') return 'moves';
  }
  return sum === step.seconds ? null : 'moves';
}

function checkStep(step, menu, context = {}) {
  const item = menu.get(step.variant);
  if (!item) return 'off_menu';
  const zone = step.zone && step.zone.type;
  if (item.class === 'strength') {
    if (step.sets == null || step.reps == null || step.seconds != null) return 'dose';
    if (zone && zone !== 'rir' && zone !== 'rpe') return 'zone';
  } else if (item.class === 'cardio') {
    if (step.seconds == null || step.sets != null || step.reps != null) return 'dose';
    if (zone === 'rir') return 'zone';
  } else {
    if (step.seconds == null || step.sets != null) return 'dose';
    if (zone && zone !== 'rpe') return 'zone';
  }
  const seconds = secondsRefusal(step.seconds, item, context);
  if (seconds) return seconds;
  if (step.kg != null) {
    const why = loadRefusal(step.kg, item, context);
    if (why) return why;
  }
  if (step.moves != null) {
    const why = movesRefusal(step, item, menu);
    if (why) return why;
  }
  if (step.bounds != null && !boundsReads(step.bounds, item)) return 'bounds';
  return null;
}

function estimateMinutes(spec, menu) {
  const stepSeconds = (s) => {
    if (s.seconds != null) return s.seconds;
    const m = REPS.exec(s.reps || '');
    const hold = m != null && m[3] != null;
    let work = hold ? Number(m[2] ?? m[1]) : 40;
    if (menu.get(s.variant)?.perSide) work *= 2;
    return (s.sets ?? 1) * (work + (s.restSec ?? 60));
  };
  let seconds = 0;
  for (const s of spec.warmup || []) seconds += stepSeconds(s);
  for (const g of spec.groups) for (const s of g.steps) seconds += (g.rounds ?? 1) * stepSeconds(s);
  for (const s of spec.cooldown || []) seconds += stepSeconds(s);
  const minutes = Math.round(seconds / 60);
  return Math.floor((minutes + 2) / 5) * 5;
}

function checkSession(spec, menu, context = {}) {
  const all = allSteps(spec);
  if (all.length > 20) return 'steps';
  for (const s of all) {
    const why = checkStep(s, menu, context);
    if (why) return why;
  }
  const anyStrength = all.some((s) => menu.get(s.variant).class === 'strength');
  if ((spec.kind === 'strength') !== anyStrength) return 'kind';
  if (spec.hrStop != null && intIn(spec.hrStop, 60, 115) == null) return 'bounds';
  const minutes = estimateMinutes(spec, menu);
  if (minutes < 5 || minutes > MAX_MINUTES) return 'minutes';
  if (minutes > OLD_MAX_MINUTES && !train2(context)) return 'needs_update';
  return null;
}

function refOf(value) {
  if (typeof value !== 'string' || !REF.test(value)) return null;
  return dayOf(value.split('/')[0]);
}

const INTAKE_KINDS = ['text', 'choice', 'multi', 'scale', 'number', 'yesNo'];

const AT = /^(\d{4}-\d{2}-\d{2})T([01]\d|2[0-3]):([0-5]\d)$/;

function atReads(at) {
  return typeof at === 'string' && AT.test(at) && dayOf(at.slice(0, 10)) != null;
}

// A product page: https, no spaces or controls, a sane length.
function productLink(url) {
  return typeof url === 'string' && url.length <= 500 && /^https:\/\/[^\s/]+\.[^\s]*$/.test(url) && !CONTROL.test(url);
}

function escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

// Why a notification's words may not show on a lock screen, or null: one
// line, no figure (no digit at all), no link, no habit's name as a word.
function noticeRefusal(words, habits) {
  const t = words.trim();
  if (/[\n\r]/.test(t)) return 'notice_words';
  if (/\p{Nd}/u.test(t) || LINK.test(t)) return 'notice_words';
  for (const name of habits || []) {
    const n = typeof name === 'string' ? name.trim() : '';
    if (n.length < 2) continue;
    if (new RegExp(`(?<![\\p{L}\\p{N}])${escapeRegExp(n)}(?![\\p{L}\\p{N}])`, 'iu').test(t)) return 'notice_habit';
  }
  return null;
}

function checkInTime(at, now, today) {
  const [, d, h, m] = AT.exec(at);
  const [nh, nm] = now.time.split(':').map(Number);
  const minutes = daysBetween(today, dayOf(d)) * 1440 + (Number(h) * 60 + Number(m)) - (nh * 60 + nm);
  if (minutes < 15) return 'past';
  if (minutes > 14 * 1440) return 'too_far';
  if (Number(h) < 7 || Number(h) >= 22) return 'hour';
  return null;
}

// CoachAction.read: null when the action does not read.
function readsAs(a) {
  switch (a.type) {
    case 'set_week':
      return (
        dayOf(a.weekStart) != null && text(a.why, 400) != null && Array.isArray(a.sessions) &&
        a.sessions.length <= 14 &&
        a.sessions.every((p) => isObject(p) && dayOf(p.day) != null && sessionReads(p.session))
      );
    case 'move_session':
      return refOf(a.session) != null && dayOf(a.to) != null;
    case 'skip_session':
      return refOf(a.session) != null && typeof a.owed === 'boolean' && text(a.why, 200) != null;
    case 'swap_exercise':
      return refOf(a.session) != null && typeof a.from === 'string' && VARIANT.test(a.from) &&
        typeof a.to === 'string' && VARIANT.test(a.to);
    case 'adjust_dose': {
      if (refOf(a.session) == null || intIn(a.step, 0, 19) == null) return false;
      const checks = {
        sets: (v) => intIn(v, 1, 6) != null,
        reps: (v) => repsInBounds(v),
        restSec: (v) => intIn(v, 0, 600) != null,
        seconds: (v) => intIn(v, 10, MAX_SECONDS) != null,
        zone: (v) => zoneReads(v),
        rounds: (v) => intIn(v, 1, 12) != null,
      };
      const given = Object.keys(checks).filter((k) => a[k] != null);
      // kg and bounds have their own refusals (checkTurnAction).
      return (given.length > 0 || a.kg != null || a.bounds != null) && given.every((k) => checks[k](a[k]));
    }
    case 'log_meal':
      return (
        dayOf(a.day) != null && text(a.text, 300) != null && (a.time == null || TIME.test(a.time)) &&
        (a.proteinG == null || intIn(a.proteinG, 0, 400) != null) && (a.kcal == null || intIn(a.kcal, 0, 8000) != null)
      );
    case 'remember':
      return text(a.note, 200) != null && MEMORY_TOPICS.includes(a.topic);
    case 'forget':
      return typeof a.memory === 'string' && /^m\d{1,6}$/.test(a.memory);
    case 'ask_intake': {
      if (!SECTIONS.includes(a.section) || !INTAKE_KINDS.includes(a.kind) || text(a.text, 200) == null) return false;
      if (a.kind === 'choice' || a.kind === 'multi') {
        if (!Array.isArray(a.choices) || a.choices.length < 2 || a.choices.length > 8) return false;
        if (!a.choices.every((c) => text(c, 60) != null)) return false;
      }
      if (a.kind === 'scale' || a.kind === 'number') {
        const low = intIn(a.low, -100000, 100000);
        const high = intIn(a.high, -100000, 100000);
        if (low == null || high == null || low >= high) return false;
        if (a.kind === 'scale' && high - low > 10) return false;
      }
      return true;
    }
    case 'commend':
      return text(a.title, 60) != null && text(a.text, 400, { lines: true }) != null;
    case 'weekly_verdict':
      return dayOf(a.week) != null && ['A', 'B', 'C', 'D', 'F'].includes(a.grade) &&
        text(a.text, 1500, { lines: true }) != null;
    case 'write_off_owed':
      return refOf(a.owed) != null && text(a.why, 200) != null;
    case 'suggest_purchase': {
      const item = text(a.item, 80);
      const why = text(a.why, 400);
      const basis = text(a.basis, 200);
      const low = intIn(a.costLow, 0, 100000);
      const high = intIn(a.costHigh, 0, 100000);
      if (item == null || why == null || basis == null || low == null || high == null || low > high) return false;
      if (typeof a.currency !== 'string' || !/^[A-Z]{3}$/.test(a.currency)) return false;
      if (a.url != null && !productLink(a.url)) return false;
      if (a.price != null && !(typeof a.price === 'number' && Number.isFinite(a.price) && a.price >= 0 &&
        a.price <= 100000)) return false;
      return ![item, why, basis].some((t) => LINK.test(t));
    }
    case 'end_session':
      return text(a.why, 200) != null;
    case 'decide':
      return VERDICTS.includes(a.verdict) && text(a.why, 240) != null;
    case 'schedule_check_in':
      return atReads(a.at) && CHECK_IN_TOPICS.includes(a.topic);
    case 'notify':
      return text(a.text, MAX_NOTICE) != null && (a.at == null || atReads(a.at)) &&
        (a.topic == null || CHECK_IN_TOPICS.includes(a.topic));
    case 'credit_workout': {
      if (typeof a.workout !== 'string' || !/^w\d{1,6}$/.test(a.workout) || text(a.why, 200) == null) return false;
      const bonus = a.bonus === true;
      if (bonus === (a.session != null)) return false;
      return bonus || refOf(a.session) != null;
    }
    case 'commit': {
      const bounds = COMMIT_TARGETS[a.measure];
      return text(a.what, 200) != null && dayOf(a.by) != null && bounds != null &&
        Object.prototype.hasOwnProperty.call(COMMIT_TARGETS, a.measure) &&
        intIn(a.target, bounds[0], bounds[1]) != null;
    }
    case 'set_block': {
      if (dayOf(a.start) == null || intIn(a.weeks, 8, 12) == null) return false;
      if (text(a.goal, 200) == null || text(a.why, 300) == null) return false;
      if (!Array.isArray(a.phases) || a.phases.length < 1 || a.phases.length > 6) return false;
      const retests = a.retests === undefined ? [] : a.retests;
      if (!Array.isArray(retests) || retests.length > 8) return false;
      return a.phases.every((p) => isObject(p) && intIn(p.weeks, 1, 12) != null && text(p.name, 40) != null &&
        text(p.focus, 200) != null) &&
        retests.every((t) => isObject(t) && t.id === undefined && dayOf(t.day) != null && text(t.title, 40) != null &&
          MEASURES.includes(t.measure));
    }
    case 'record_retest':
      return typeof a.retest === 'string' && RETEST_ID.test(a.retest) && dayOf(a.day) != null &&
        typeof a.value === 'number' && Number.isFinite(a.value) && a.value > 0 && a.value <= 100000;
    default:
      return false;
  }
}

// Whether [a] carries anything an app without train2 would drop.
function usesTrain2(a) {
  if (a.type === 'decide') return true;
  if (a.type === 'adjust_dose') return a.kg != null || a.bounds != null;
  if (a.type !== 'set_week' || !Array.isArray(a.sessions)) return false;
  const list = (v) => (Array.isArray(v) ? v : []);
  return a.sessions.some((p) => {
    const spec = isObject(p) ? p.session : null;
    if (!isObject(spec)) return false;
    if (spec.hrStop != null) return true;
    const steps = [
      ...list(spec.warmup), ...list(spec.groups).flatMap((g) => (isObject(g) ? list(g.steps) : [])), ...list(spec.cooldown),
    ];
    return steps.some((x) => isObject(x) && (x.kg != null || x.bounds != null || x.moves != null));
  });
}

// In a breach turn an end_session is the decide "end" (coach-contract.md).
function asTurnAction(a, context = {}) {
  if (context.live?.breach != null && isObject(a) && a.type === 'end_session') {
    return { type: 'decide', verdict: 'end', why: a.why };
  }
  return a;
}

const BREACH_TYPES = ['decide', 'adjust_dose', 'swap_exercise', 'remember'];

// The step [index] of the session [ref] as the request holds it: the one
// under way, or one in the plan. Null when the request does not hold it.
function stepAt(ref, index, context) {
  const spec = context.live?.ref === ref ? context.live.spec : context.specs?.get(ref);
  if (!isObject(spec) || !Array.isArray(spec.groups)) return null;
  const step = allSteps(spec)[index];
  return isObject(step) ? step : null;
}

// checkAction: why [a] cannot apply whatever the stored state, or null.
// [now] is the request's {date, time}. [context] holds the habits' names
// notifications may not use and, in a live turn, the urls this turn's
// searches returned (a purchase must link one of them), the request's live
// block when the person is mid-session, its caps, profile.loads, and its
// plan's specs by ref (specs, a Map).
function checkTurnAction(a, menu, now, context = {}) {
  if (!isObject(a) || typeof a.type !== 'string') return 'shape';
  if (!ACTIONS.some((s) => s.properties.type.const === a.type)) return 'unknown_type';
  if (!train2(context) && usesTrain2(a)) return 'needs_update';
  const live = context.live;
  if (live?.breach != null) {
    if (!BREACH_TYPES.includes(a.type)) return 'breach_turn';
    if ((a.type === 'adjust_dose' || a.type === 'swap_exercise') && a.session !== live.ref) return 'breach_turn';
  }
  if (!readsAs(a)) return 'shape';
  const today = dayOf(now.date);
  const past = (day) => daysBetween(today, day) < 0;
  const tooFar = (day) => daysBetween(today, day) > 13;
  switch (a.type) {
    case 'set_week': {
      const start = dayOf(a.weekStart);
      if (weekdayIndex(start) !== 0) return 'week_start';
      const ahead = daysBetween(new Date(today - weekdayIndex(today) * 86400000), start);
      if (ahead !== 0 && ahead !== 7) return 'week_start';
      const perDay = new Map();
      for (const p of a.sessions) {
        const day = dayOf(p.day);
        const offset = daysBetween(start, day);
        if (offset < 0 || offset > 6) return 'day';
        if (past(day)) return 'past';
        perDay.set(p.day, (perDay.get(p.day) || 0) + 1);
        if (perDay.get(p.day) > 2) return 'per_day';
        const why = checkSession(p.session, menu, context);
        if (why) return why;
      }
      return null;
    }
    case 'move_session': {
      const from = refOf(a.session);
      const to = dayOf(a.to);
      if (past(from) || past(to)) return 'past';
      if (tooFar(to)) return 'too_far';
      if (daysBetween(from, to) === 0) return 'same_day';
      return null;
    }
    case 'skip_session': {
      const day = refOf(a.session);
      if (past(day)) return 'past';
      if (tooFar(day)) return 'too_far';
      return null;
    }
    case 'swap_exercise': {
      if (past(refOf(a.session))) return 'past';
      const item = menu.get(a.to);
      if (!item) return 'off_menu';
      const was = menu.get(a.from);
      if (was && was.class !== item.class) return 'kind';
      if (a.from === a.to) return 'same';
      return null;
    }
    case 'adjust_dose': {
      if (past(refOf(a.session))) return 'past';
      const step = stepAt(a.session, a.step, context);
      const item = step ? menu.get(step.variant) : null;
      const seconds = secondsRefusal(a.seconds, item, context);
      if (seconds) return seconds;
      if (a.kg != null) {
        const why = item ? loadRefusal(a.kg, item, context) : kgReads(a.kg) ? null : 'load';
        if (why) return why;
      }
      if (a.bounds != null && !boundsReads(a.bounds, item)) return 'bounds';
      return null;
    }
    case 'decide': {
      const breach = live?.breach;
      if (breach == null) return 'no_breach';
      if (a.restSec != null && intIn(a.restSec, 15, 600) == null) return 'rest_sec';
      if (a.verdict === 'rest' && a.restSec == null) return 'rest_sec';
      if (breach.kind === 'hr_stop' && (a.verdict === 'carry_on' || a.verdict === 'push')) return 'stop_verdict';
      return null;
    }
    case 'log_meal': {
      const day = dayOf(a.day);
      if (daysBetween(day, today) > 6) return 'too_old';
      if (daysBetween(today, day) > 0) return 'future';
      return null;
    }
    case 'weekly_verdict': {
      const week = dayOf(a.week);
      if (weekdayIndex(week) !== 0) return 'week_start';
      if (daysBetween(week, today) < 6) return 'early';
      if (daysBetween(week, today) > 13) return 'late';
      return null;
    }
    case 'end_session':
      return context.live ? null : 'no_live';
    case 'schedule_check_in':
      return checkInTime(a.at, now, today);
    case 'notify': {
      const words = noticeRefusal(a.text, context.habits);
      if (words != null || a.at == null) return words;
      const when = checkInTime(a.at, now, today);
      if (when != null) return when;
      const pending = context.pending;
      if (pending != null && !pending.includes(a.at) && pending.length >= 3) return 'three_pending';
      return null;
    }
    case 'suggest_purchase': {
      if (context.urls == null) return null;
      if (a.url == null || a.price == null) return 'no_link';
      const seen = (u) => u.replace(/\/+$/, '');
      return context.urls.some((u) => seen(u) === seen(a.url)) ? null : 'link_unseen';
    }
    case 'credit_workout': {
      if (a.session == null) return null;
      const day = refOf(a.session);
      if (daysBetween(today, day) > 0) return 'future';
      if (daysBetween(day, today) > 13) return 'too_old';
      return null;
    }
    case 'set_block': {
      const start = dayOf(a.start);
      if (weekdayIndex(start) !== 0) return 'week_start';
      const ahead = daysBetween(new Date(today - weekdayIndex(today) * 86400000), start);
      if (ahead !== 0 && ahead !== 7) return 'week_start';
      if (a.phases.reduce((n, p) => n + p.weeks, 0) !== a.weeks) return 'phases';
      for (const t of a.retests || []) {
        const offset = daysBetween(start, dayOf(t.day));
        if (offset < 0 || offset >= a.weeks * 7) return 'day';
        if (past(dayOf(t.day))) return 'past';
      }
      return null;
    }
    case 'record_retest': {
      const day = dayOf(a.day);
      if (daysBetween(today, day) > 0) return 'future';
      if (daysBetween(day, today) > 13) return 'too_old';
      return null;
    }
    case 'commit': {
      const by = dayOf(a.by);
      if (past(by)) return 'past';
      if (daysBetween(today, by) > 28) return 'too_far';
      return null;
    }
    default:
      return null;
  }
}

// The whole reply's check, and one reason (or null) per action. The reply
// is refused only for its shape; refused actions are marked and the rest
// kept.
function checkTurnReply(reply, menuList, now, context = {}) {
  if (!isObject(reply)) return { reason: 'shape', actions: [] };
  const message = text(reply.message, 1500, { lines: true });
  const raw = reply.actions === undefined ? [] : reply.actions;
  if (message == null || !Array.isArray(raw) || LINK.test(message)) return { reason: 'shape', actions: [] };
  const menu = new Map((menuList || []).map((i) => [i.id, i]));
  let decided = false;
  return {
    reason: 'ok',
    actions: raw.map((raw, i) => {
      if (i >= 12) return 'too_many';
      const a = asTurnAction(raw, context);
      const why = checkTurnAction(a, menu, now, context);
      if (why == null && a.type === 'decide') {
        if (decided) return 'one_decide';
        decided = true;
      }
      return why;
    }),
  };
}

// ------------------------------------------------------------- the call

// A breach turn is Sonnet whatever else it carries: the player waits on it.
function modelFor(input) {
  if (isBreachTurn(input)) return MODEL;
  const asked = [...input.triggers, input.retryOf].filter((t) => typeof t === 'string');
  return asked.some((t) => PLAN_TRIGGERS.includes(t)) ? PLAN_MODEL : MODEL;
}

// One model call of a turn, thinking adaptive: with it off ('between_tools')
// Sonnet 5.5 once wrote its plan as the message and made no call (trial,
// 2026-12-08). Sonnet at effort low for chat; Opus 5.5 at medium for the
// plan, with room for thinking in max_tokens. The tools and system prompt
// cache; so does the request, which every later call of the turn repeats.
function messageRequest(input, messages, model = modelFor(input)) {
  const opus = model === PLAN_MODEL;
  return {
    model,
    max_tokens: opus ? PLAN_MAX_TOKENS : MAX_TOKENS,
    thinking: { type: 'adaptive' },
    output_config: { effort: opus ? 'medium' : 'low' },
    system: [{ type: 'text', text: SYSTEM, cache_control: { type: 'ephemeral' } }],
    tools: TOOLS,
    messages: messages ?? [firstMessage(input)],
  };
}

function firstMessage(input) {
  return {
    role: 'user',
    content: [{ type: 'text', text: JSON.stringify(input), cache_control: { type: 'ephemeral' } }],
  };
}

// What a refused call's result says, beside its code, so the model can fix it.
const HINTS = {
  no_link: 'search the web first and give url and price from a result',
  link_unseen: 'url must be one of this turn\'s search results, copied exactly',
  notice_words: 'one line, no digits, no links',
  notice_habit: 'it names a habit; leave habits out of notifications',
  too_many: 'twelve actions a turn at most',
  three_pending: 'three check-ins are already set; use one of their times to change its words',
  off_menu: 'use a variant id from the menu',
  week_start: 'weekStart must be one of plan.weekStarts and a day in that week; a block starts this Monday or next',
  no_live: 'end_session only works while they are mid-session (live in the request)',
  phases: 'the phases\' weeks must add up to the block\'s weeks',
  past: 'that day has passed',
  too_far: 'too far ahead',
  too_old: 'more than 13 days back',
  future: 'a day still to come',
  minutes: 'a session lasts 5 to 240 minutes, each strength set counting 40 s (doubled per side) plus its rest',
  needs_update: 'their app is older and would drop it: leave out kg, bounds, moves, hrStop and decide, keep ' +
    'sessions to 150 minutes and timed steps to 7200 s, and say any load or range in your message instead',
  load: 'kg goes only on a strength step whose menu item has load, 0.5 to 500 to 2 decimals, and must be one ' +
    'of their loads for that item',
  moves: '2 to 8 mobility or cardio moves of 10 to 600 s each, on a timed step, adding up to its seconds',
  bounds: 'bounds holds hr (whole % of HRmax, 40 to 110), kg (0 to 500) or reps (whole, 0 to 100), kg and reps ' +
    'on strength steps only, each {low, high} with at least one end and low no greater than high; hrStop is ' +
    'a whole 60 to 115',
  no_breach: 'decide answers a broken bound only, in a breach turn (live.breach in the request)',
  rest_sec: 'rest needs restSec, 15 to 600',
  stop_verdict: 'past hrStop the verdict is rest, ease, skip, cooldown or end',
  one_decide: 'one decide a turn, and yours is already taken',
  breach_turn: 'a breach turn takes only decide, remember, and adjust_dose or swap_exercise on live.ref',
};

// The hint for a refused call: for a load, the two of their loads nearest
// the kg it gave.
function hintFor(why, a, menu, context) {
  if (why === 'load' && isObject(a)) {
    const near = (variant, kg) => {
      const item = menu.get(variant);
      if (!item) return null;
      if (item.class !== 'strength' || !LOAD_KINDS.includes(item.load)) return `${item.name} takes no kg`;
      const list = loadsFor(item, context);
      if (list == null || !kgReads(kg)) return null;
      if (list.length === 0) return `they have no loads for ${item.name}: leave kg out`;
      return `their nearest loads for ${item.name} are ${nearestLoads(list, kg).join(' and ')} kg`;
    };
    let found = null;
    if (a.type === 'adjust_dose') {
      const step = stepAt(a.session, a.step, context);
      if (step) found = near(step.variant, a.kg);
    } else if (a.type === 'set_week' && Array.isArray(a.sessions)) {
      for (const p of a.sessions) {
        for (const x of isObject(p) && isObject(p.session) && Array.isArray(p.session.groups) ? allSteps(p.session) : []) {
          if (found == null && isObject(x) && x.kg != null && loadRefusal(x.kg, menu.get(x.variant), context) != null) {
            found = near(x.variant, x.kg);
          }
        }
      }
    }
    if (found) return `${HINTS.load}; ${found}`;
  }
  return HINTS[why];
}

function refusal(why, hint) {
  return `Refused: ${why}${hint ? ` (${hint})` : ''}.`;
}

function searchUrls(content) {
  const urls = [];
  for (const block of content) {
    if (!block || block.type !== 'web_search_tool_result' || !Array.isArray(block.content)) continue;
    for (const r of block.content) if (r && typeof r.url === 'string') urls.push(r.url);
  }
  return urls;
}

// What a turn's calls cost in US dollars, from their usage; null for a model
// without a price here. A call that failed or timed out reports no usage.
function turnCost(usage, model) {
  const price = PRICES[model];
  if (price == null) return null;
  const [input, output, read] = price;
  const one = (u) =>
    ((u.input_tokens || 0) * input +
      (u.cache_creation_input_tokens || 0) * input * 1.25 +
      (u.cache_read_input_tokens || 0) * read +
      (u.output_tokens || 0) * output) / 1e6 +
    (u.server_tool_use?.web_search_requests || 0) * 0.01;
  return usage.reduce((sum, u) => sum + one(u), 0);
}

// One turn for [input] (validInput's output). Never throws. Returns
// {reason, reply?, types?, refused?, model, rounds, searches, usage}: the
// reply is the turn's words (every round's, in order) and the calls the checks took (the device reads and
// checks them again); refused counts the calls they did not.
async function coachTalk(client, input, options = {}) {
  const breach = isBreachTurn(input);
  const { model = modelFor(input), budgetMs = breach ? BREACH_BUDGET_MS : TURN_BUDGET_MS } = options;
  const maxRounds = breach ? BREACH_ROUNDS : MAX_ROUNDS;
  const deadline = Date.now() + budgetMs;
  const menu = new Map((input.menu || []).map((i) => [i.id, i]));
  const stamp = `${input.now.date}T${input.now.time}`;
  const specs = new Map();
  for (const d of input.plan?.days || []) for (const p of d.sessions || []) if (p.spec) specs.set(p.ref, p.spec);
  const context = {
    habits: (input.habits || []).map((h) => h.name),
    urls: [],
    pending: (input.records?.checkIns || []).map((c) => c.at).filter((at) => at > stamp),
    live: input.live,
    caps: input.caps || [],
    loads: input.profile?.loads,
    specs,
  };
  const messages = [firstMessage(input)];
  const actions = [];
  const usage = [];
  let refused = 0;
  let searches = 0;
  let said = '';
  let afterTools = false;
  let rounds = 0;
  const out = (reason, extra = {}) => ({ reason, model, rounds, searches, usage, ...extra });
  // A breach turn whose decide was taken before a call failed still answers
  // the breach, in the decide's own words.
  const failed = (reason, extra = {}) => {
    const decision = breach ? actions.find((a) => a.type === 'decide') : null;
    if (decision == null) return out(reason, extra);
    return out('ok', { reply: { message: decision.why, actions }, types: actions.map((a) => a.type), refused, salvaged: reason });
  };
  while (rounds < maxRounds) {
    rounds++;
    const left = deadline - Date.now();
    if (left < 5000) return failed('timeout');
    let message;
    try {
      message = await client.messages.create(messageRequest(input, messages, model), { timeout: left });
    } catch (e) {
      // The status and Anthropic's error type only: never the message text.
      return failed('api_error', { apiStatus: e?.status ?? null, apiError: e?.error?.error?.type ?? e?.name ?? null });
    }
    if (message?.usage) usage.push(message.usage);
    if (!message || message.stop_reason === 'refusal') return out('refusal');
    if (message.stop_reason === 'max_tokens') return out('max_tokens');
    const content = Array.isArray(message.content) ? message.content : [];
    const found = searchUrls(content);
    context.urls.push(...found);
    searches += message.usage?.server_tool_use?.web_search_requests ?? 0;
    const words = content
      .filter((b) => b && b.type === 'text' && typeof b.text === 'string')
      .map((b) => b.text)
      .join('')
      .trim();
    // Words after the tool results are the whole message; any written beside
    // the calls were a draft of it (the model has sent both, word for word).
    if (words !== '') said = said === '' || afterTools ? words : `${said}\n\n${words}`;
    afterTools = false;
    if (message.stop_reason === 'pause_turn') {
      messages.push({ role: 'assistant', content });
      continue;
    }
    const calls = content.filter((b) => b && b.type === 'tool_use');
    if (message.stop_reason !== 'tool_use' || calls.length === 0) break;
    afterTools = true;
    messages.push({ role: 'assistant', content });
    messages.push({
      role: 'user',
      content: calls.map((call) => {
        const a = asTurnAction({ ...(isObject(call.input) ? call.input : {}), type: call.name }, context);
        let why = actions.length >= 12 ? 'too_many' : checkTurnAction(a, menu, input.now, context);
        if (why == null && a.type === 'decide' && actions.some((x) => x.type === 'decide')) why = 'one_decide';
        if (why == null) {
          actions.push(a);
          if (a.type === 'notify' && a.at != null && !context.pending.includes(a.at)) context.pending.push(a.at);
        } else {
          refused++;
        }
        return {
          type: 'tool_result',
          tool_use_id: call.id,
          content: why == null ? 'Accepted.' : refusal(why, hintFor(why, a, menu, context)),
          ...(why == null ? {} : { is_error: true }),
        };
      }),
    });
  }
  const decision = actions.find((a) => a.type === 'decide');
  // Without a decide the device answers the breach itself.
  if (breach && decision == null) return out('no_decide', { refused });
  // A decide fixed in the second call leaves no call for words: its why,
  // which the panel shows anyway, is the message.
  if (said === '' && decision != null) said = decision.why;
  if (said === '') return out('empty', { refused });
  const message = text(said.replace(/\*\*/g, ''), 1500, { lines: true });
  if (message == null || LINK.test(message)) return out('shape', { refused });
  return out('ok', {
    reply: { message, actions },
    types: actions.map((a) => a.type),
    refused,
  });
}

module.exports = {
  DAILY_CAP,
  MODEL,
  PLAN_MODEL,
  REPLY_SCHEMA,
  SYSTEM,
  TURN_BUDGET_MS,
  TOOLS,
  checkTurnAction,
  checkTurnReply,
  coachTalk,
  estimateMinutes,
  messageRequest,
  modelFor,
  noticeRefusal,
  turnCost,
  validInput,
};
