# Dan: Training (re-run with the coach answering)

**Persona:** Dan
**Patience:** high
**Goal:** Start a training plan that gets me running a 5k in a few months.
**Outcome:** achieved
**Actions taken:** 45
**Simulator UAT pilot:** yes

## Verdict

> "Took me typing to the coach to find out my 'running' plan was all walking. Once I did, it sorted me out properly. Setup should just ask me what I'm training for."

Would keep using: Probably yes. The session player and the coach's fix to my plan were good. But if I hadn't gone digging I'd have quit after a couple of weeks of walking with no sign of running. I'd want the goal asked up front and the 5k date shown on the Training screen.

## Journey

1. Opened the app on the Today screen, which shows my beer log. Spotted "Add a training plan" under it and tapped it.
2. Landed on a Training intro card, "Training that fits you", and tapped "Set up your training".
3. Step 1: typed my birth year, 1996. Easy.
4. Step 2: where I train. Picked Home with no kit. There's no "outdoors" or "just running" choice, which felt odd because I want to run outside.
5. Step 3: cardio type. Picked Running. The small print says sessions "run as on your Watch", but I don't have a Watch.
6. Step 4: training days. Mon/Wed/Fri were already picked. I added Thursday so I could start today. Didn't understand "a full week borrows a free one".
7. Step 5: time 18:00, 45 min, notifications on. Fine.
8. Step 6: picked "I walk, but don't exercise".
9. Step 7: "Should your coach run your plan?" Kept "Not now". A long paragraph lists everything it would send to a server and to Claude. I noticed it never asked my goal (a 5k).
10. Tapped Start training and allowed notifications. The button went grey for about 10 seconds with nothing to show it was working, then my plan appeared.
11. Plan said "Week 3 of 16", even though I'd just started. Monday and Wednesday were marked "Not logged" as if I'd skipped them. Everything was walking, often two sessions a day, with no running and no mention of a 5k.
12. Opened today's "Brisk walk 2x5": a clear layout with warm-up, work, rest and cool-down. Tapped Start session, then Start. There was a 3-2-1 countdown, then the timer and walking figure ran. "How to do it" had nothing under it.
13. Left the session ("Leave this session?" dialog, clear) to look for a way to tell it about my 5k goal. Tapped "Ask for changes", which took me to Coach. A stray tap opened an "Add a photo" sheet, which I closed.
14. Typed: I want to run 5k in a few months, my plan is all walking, will it get me running? The coach took about 30-40 seconds. Its answer was frank: "No, not as it stood." It set a 12-week block from Monday with run-walk sessions (1 min run / 2 min walk x6) and check-ins in Jan and Feb, ending in a 5k time trial on 12 March. It had Undo buttons.
15. Noticed a "[cost]" price next to the coach's reply. Also a "Tell your coach about you" questionnaire waiting, separate from the 7 setup steps.
16. Back on Training, "Next week" now shows run-walk sessions. But the header still says "Week 3 of 16", not the 12 weeks the coach described, and nothing on the Training screen mentions the 5k goal.
17. Opened today's brisk walk again, tapped Start, got the countdown and the session started. Goal reached.

## What worked

- Setup is short and friendly: 7 steps with big buttons, a progress bar, and sensible defaults.
- The session page is very clear: total time, coloured blocks for warm-up, work, rest and cool-down, and plain effort descriptions like "breathing harder, still able to talk".
- The session player looks great: big countdown, a walking figure, a 3-2-1 "Get ready", and an honest note that there's no Watch so heart rate isn't live.
- The coach gave a straight answer ("No, not as it stood"), fixed my plan to include run-walks, and set dated check-ins ending in a 5k on 12 March. That was exactly what I wanted.
- Changes come with Undo, and it says they can be taken back until midnight. Reassuring.
- The "Leave this session?" dialog is clear: nothing done, nothing to save.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Training setup, steps 1-7 | Setup never asks what my goal is. I wanted to run a 5k and got a walking-only plan. I only got running into the plan by finding the coach and typing it myself. Someone less curious would have just walked for weeks wondering when the running starts. | [shots/dan-2-02-coach-wall-of-text-no-goal.jpg](shots/dan-2-02-coach-wall-of-text-no-goal.jpg) |
| major | Training > Plan, This week / Next week | The plan has no running and nothing about a 5k, even though I picked Running as my cardio. Mostly two walking sessions a day on four days, which looks a lot for a beginner. | [shots/dan-2-04-plan-no-running-no-5k.jpg](shots/dan-2-04-plan-no-running-no-5k.jpg) |
| minor | Training > Plan header and This week list | My brand-new plan starts at "Week 3 of 16", and Monday and Wednesday already show "Not logged". It feels like I've failed before starting. | [shots/dan-2-04-plan-no-running-no-5k.jpg](shots/dan-2-04-plan-no-running-no-5k.jpg) |
| minor | Training > The programme card, after the coach change | The coach said it set a 12-week block, but the Training screen still says "Week 3 of 16". The 5k test date doesn't show anywhere on the Training screen. I can't tell which plan is real. | [shots/dan-2-07-week3of16-vs-12wk-block.jpg](shots/dan-2-07-week3of16-vs-12wk-block.jpg) |
| minor | Coach chat, reply header | A dollar amount ([cost]) shows next to the coach's reply. Nothing told me messages cost money. It made me nervous about asking more. | [shots/dan-2-06-coach-price-tag.jpg](shots/dan-2-06-coach-price-tag.jpg) |
| minor | Setup step 7, Start training button | After tapping Start training, the button went grey for around 10 seconds with no spinner or message. I thought it had frozen. | [shots/dan-2-03-start-training-greyed.jpg](shots/dan-2-03-start-training-greyed.jpg) |
| minor | Setup steps 3 and 4 | The text mentions a Watch I don't have ("run as on your Watch"), and "a full week borrows a free one" made no sense to me. | [shots/dan-2-01-watch-wording.jpg](shots/dan-2-01-watch-wording.jpg) |
| minor | Session player, warm-up walk | "How to do it" heading in the session player has nothing under it. | [shots/dan-2-05-session-running-empty-how-to.jpg](shots/dan-2-05-session-running-empty-how-to.jpg) |
| minor | Setup step 7 | The coach step shows a huge paragraph listing all the data it sends. It's honest, but it's a wall of text right before you start. | [shots/dan-2-02-coach-wall-of-text-no-goal.jpg](shots/dan-2-02-coach-wall-of-text-no-goal.jpg) |
| minor | Coach tab, Waiting on you | After the 7 setup questions there's another "Tell your coach about you, a few questions so the plan fits" waiting in the Coach tab. Why wasn't that part of setup? | none |
| minor | Setup step 2 | No outdoor or "no kit, just running" choice for where I train, only Home or A gym. | none |

## Confusing words

- "a full week borrows a free one"
- "run as on your Watch"
- "effort 12-14 of 20"
- "A hard check-in holds the week, or eases it back"
- "Week 3 of 16 (on day one)"
- "[cost]"
- "Movement snacks"

## Suggestions

- Ask my goal (for example, a 5k) during setup, and build the plan from it.
- Show the goal and any test date (the 5k on 12 March) on the Training screen.
- Offer an outdoors or "just running" option for where I train.
- Make the start-up state visible: a spinner or message while the plan is being made after Start training.
- Show the plan's own week count from day one, and don't mark days "Not logged" before they have happened.
- Fill the "How to do it" heading in the session player, or hide it when empty.
- Explain what the $ amount on a coach reply means, or hide it.
- Move the "Tell your coach about you" questions into setup, or say why they come later.
- Only mention a Watch when one is paired.

## Possibly the test setup

- No Apple Watch is paired, so "heart rate isn't live" in the player is expected here.
- The coach reply took about 30-40 seconds; that may be test-server speed.
- The roughly 10 second grey "Start training" button may be slow test servers rather than the app.
- The "[cost]" price on the coach message may be a debug-only display.
- "Week 3 of 16" with Mon/Wed "Not logged" may come from the seeded history on this test phone rather than a fresh account.

## Setup

Penchant (debug build) is signed in on Today: Beer habit with 1 pint, 1 entry on the Day Dial, and a 30-day Trends chart. No sign-in screen. Odd: the first prepare.sh run hit the 10-minute tool timeout and finished in the background, and the log showed a second prepare pass before it exited 0. The Health seed completed (SEED DONE, 30/30 days).
