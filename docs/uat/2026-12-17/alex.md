# Alex: Training

- **Persona:** Alex
- **Patience:** medium
- **Goal:** Set up a training plan and do a lifting session
- **Outcome:** partly
- **Actions taken:** 42
- **Simulator UAT:** 3

## Verdict

"The workout player is slick, but the plan thinks my gym is a sofa and a towel, and it couldn't tell me how I did compared with last time."

Would keep using: Probably not for lifting as it is. I'd use the player if I could set up my real gym lifts, enter weights quickly, and see my past numbers next to today's. Right now I'd stick with what I already use.

## Journey

1. Opened the app on the Today screen (coffee and beer logged). Tapped 'Add a training plan', which took me to the Training tab with a big 'Set up your training' button.
2. Tapped 'Set up your training'. Nothing seemed to happen at first, so I tapped again. A second or two later the setup screens appeared.
3. Step 1: typed my birth year (2000). The keyboard closed and the Continue button moved to the bottom of the screen, so my first tap on Continue hit empty space. Tapped it again where it now was.
4. Step 2: picked 'A gym'. The equipment list was still home kit only: pull-up bar, dumbbells, kettlebells, band, bench. No barbell, rack, cables or machines. I ticked pull-up bar, dumbbells and bench. Then the step count changed from 'of 7' to 'of 8'.
5. Step 3: weights. Kept kilograms and left dumbbells on 'Any load'.
6. Step 4: cardio. Left it on walking.
7. Step 5: training days. Mon/Wed/Fri were already picked and I added Saturday to make my four days. The note under it says the first two weeks are 'a little every day instead', which put me off.
8. Step 6: time and length. Kept 18:00 and raised the length from 45 to 60 minutes in 5-minute steps. Notifications left on.
9. Step 7: picked 'I train most weeks'.
10. Step 8: should the coach run my plan. A long block of text about everything it sends to a server and to Claude. I kept 'Not now' and tapped Start training. Allowed notifications when asked.
11. The plan appeared as 'Week 7 of 16'. Monday's and Wednesday's sessions already showed as 'Not logged' even though I had only just set it up, and today (Thu) was a rest day.
12. Opened Monday's Strength A to do it today. It's a home workout: goblet squat, back foot 'on the sofa' for split squats, heels 'on a towel' for leg curls, push-ups. I'd said I train at a gym. There was also no Start button on it because it was in the past.
13. Opened Saturday's Strength C, which did have 'Start session'. Started it. The countdown screen and warm-up list look good. Tapped next, and it jumped to the first lift, dumbbell swing.
14. The weight started at 0 kg. I couldn't drag the ruler, tap the number to type, or hold + to make it speed up. I had to tap + eight times to get to 20 kg. It didn't remember any weight from before. Set the reps to 15.
15. Tapped Done. A clear rest timer came up with 'Set 1: 15 reps at 20 kg' and a Fix button. Skipped the rest. Set 2 kept 20 kg × 15, which was nice. Did sets 2 and 3 the same way.
16. Out of time, so I tapped X and chose 'End and save'. The summary said '3 sets done', 2 min, '853 Kg lifted'. That's wrong: 3 × 15 × 20 is 900. It also said '0 Standing · 100 to Showing up', which meant nothing to me. Nothing compared it with last time.
17. Back on the plan, the session was marked 'Partly done' on Sat 19, not today.
18. Progress tab: 'Since you started on 17 December', 1 session, 0.0 hours, Standing 0 'Unproven', medals 0 of 20 with 'First session' not lit. 'Your lifts' lists Dumbbell swing as '20 kg × 15 · Sat 19 Dec', a date that hasn't happened yet. None of my earlier lifting was there to compare with, so I stopped.

## What worked

- The session player is really good: big clear countdown, the warm-up laid out with times, simple animations of each move, and an obvious Done button.
- After set 1 it kept my weight and reps for the next sets, so I only had to tap Done.
- The rest screen is clean, with Skip rest and +15 s, and it shows what I just logged with a Fix button.
- Leaving mid-session gave clear choices (Discard / End and save / Keep going), and it saved my partial work without guilt-tripping: 'What you did counts.'
- Setup is short, one question per screen, with a progress bar. Easy to get through in a couple of minutes.
- It's upfront about what the coach would send to a server before you turn it on.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Setup step 2, 'Where do you train, and with what?' | I picked 'A gym' but the equipment list stayed home-only: no barbell, squat rack, cables or machines. Nothing in it matches how I actually train. | [shot](shots/alex-01-gym-no-barbell.jpg) |
| major | Strength A session details | The plan it built for a gym-goer is a home workout: 'back foot up on the sofa', 'heels on a towel on a hard floor', goblet squats and push-ups. It doesn't fit what I already do at all, which was the whole point of setting it up. | [shot](shots/alex-03-gym-plan-says-sofa-no-start.jpg) |
| major | Training > Plan, right after setup | The plan started at 'Week 7 of 16' and marked Monday's and Wednesday's sessions as 'Not logged' right after I set it up, so I'd 'missed' two days before I started. Past sessions have no Start button, so I can't just do Monday's workout today. | [shot](shots/alex-02-missed-before-start.jpg) |
| major | Plan list after the session, and Progress > Your lifts | Today was a rest day and I wanted to lift. The only way I found was to start Saturday's session early. Then the session was filed under Saturday, and my lift history shows it as 'Sat 19 Dec', a date that hasn't happened yet. | [shot](shots/alex-06-lift-dated-saturday-no-history.jpg) |
| major | Progress tab, Your lifts, and the session player | Couldn't see how I compare with last time. Progress only counts from today ('Since you started on 17 December'). My earlier lifting doesn't show up and nothing says 'last time you did X'. The weight also started at 0 kg with no suggestion from history. | [shot](shots/alex-06-lift-dated-saturday-no-history.jpg) |
| major | Session player, Load control | Setting the weight is slow: starts at 0 kg, + goes up 2.5 kg a tap, holding + does nothing, the ruler won't drag, and I can't type the number. Eight taps for 20 kg; for a real squat weight it would be 40+. | [shot](shots/alex-04-load-from-zero-tap-only.jpg) |
| minor | End-of-session summary | Summary said '853 Kg lifted' for 3 sets of 15 at 20 kg, which is 900. The number doesn't add up, so I don't trust it. | [shot](shots/alex-05-summary-853kg-standing.jpg) |
| minor | End-of-session summary and Progress tab | '0 Standing · 100 to Showing up' and 'Unproven' mean nothing to me, and the 'First session' medal stayed unlit after I finished and saved a session (medals 0 of 20). | [shot](shots/alex-05-summary-853kg-standing.jpg) |
| minor | Training tab, Set up your training button | 'Set up your training' didn't seem to respond. I had to tap twice and wait a second or two before anything happened. | none |
| minor | Setup steps 1-2 | After typing my birth year the keyboard closed and Continue jumped to the bottom, so my tap missed. The step count also changed from 7 to 8 halfway through. | none |
| minor | Setup step 8 | The coach screen is a big wall of small text that I didn't read. | none |

## Confusing words

- Standing
- Unproven
- 100 to Showing up
- Week 7 of 16 (on day one)
- Not logged (for days before I signed up)
- Log it without the player
- a full week borrows a free one
- effort 9–11 of 20
- sealed in your journal

## Suggestions

- When 'A gym' is picked, offer barbell, rack, cables and machines, and build gym exercises (back squat, bench, deadlift) instead of sofa and towel ones.
- Let me start any session today, past or future, and log it on the day I actually did it.
- Start a new plan on the current day; don't mark days before I signed up as not logged.
- Show 'last time: 20 kg × 15' on each lift, and fill in the weight from my history or Health.
- Make the weight faster to set: type it, drag the ruler, or speed up when + is held.
- Fix the kg-lifted total, and explain or drop 'Standing'. Light up the 'First session' medal when it's earned.
- Put the main point of the coach screen first and move the full details behind a 'more' link.

## Possibly the test setup

- The app was said to already hold my history, but Progress only showed today. Maybe the test data has no earlier lifting in it, or Health data isn't connected in the simulator.
- 'No Apple Watch paired, so heart rate isn't live' appears on every player screen. That's expected here because there's no Watch.
- The slow first tap on 'Set up your training' and the 2-second lag after taps in the player could be the simulator or debug build being slow.
- Holding the + button might not register as a hold in the simulator, so the missing speed-up when holding may be a test limit rather than the app.
- Starting at 'Week 7 of 16' and the past days showing 'Not logged' may come from the test data, not a fresh account.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with 3 entries (Coffee 2 cups, Beer 1 pint), a 30-day Trends chart and the bottom bar, no sign-in screen; it shows the DEBUG banner, and in the Day Dial the 00:29, 00:23 and 00:45 entry labels overlap near the top. prepare.sh and seed-health.sh (SEED DONE) both finished cleanly; the first swipe did not scroll the Health sheet, so I used touch_path instead.
