# Lena: Insights (re-run with the coach answering)

- **Persona:** Lena
- **Patience:** medium
- **Goal:** Find the guessing game her friend described and play it.
- **Outcome:** blocked
- **Actions taken:** 24
- **Simulator UAT:** 3

## Verdict

"I finally dug the game out from under Insights, only to be told to come back Monday. Not exactly the fun my friend promised."

Would keep using: Yes for logging and the trends, which are nice. For the game, maybe I'll try on Monday if I remember, but nothing in the app will remind me, so honestly probably not.

## Journey

1. Opened the app on Today: a clock dial with today's 6 entries, four cards (Coffee, Wine, Cigarettes, Chocolate) and a Trends card. Nothing on this screen says 'game' or 'guess'.
2. Scrolled down. That pulled the Trends panel up: charts, averages, time of day, a heatmap by weekday. Nice, but no game.
3. Tapped Coach in the bottom bar while Trends was up. The screen didn't seem to change. Once I pulled Trends down, the Coach page was there. Coach is about training plans ('What's my week?' means workouts), so no game there either.
4. Went back to Today. Trends was still pulled up, so I had to scroll up and press the down arrow to close it.
5. Tapped the little colourful logo at top left. A menu came up with Insights and Search. Opened Insights.
6. Insights is mostly 'Connect Apple Health / Calendar / Reminders / Places'. At the very bottom I found 'Your 2026' and 'Last week'. I opened Last week because my friend said it was about guessing your week.
7. At the top of Last week there's a box called 'This week's call' that says there's no call this week, and the next one opens Monday 21 December and locks that night. I think this is the game. Today is Thursday, so I can't play.
8. Tapped the box in case it let me sign up or set a reminder. Nothing happened. Scrolled the page: last week's totals against my usual, busiest hours, no triggers, 'Findings need Apple Health'. No score, no past guesses, nothing about how good I am at judging myself.
9. Checked Settings for a reminder for the call. Only a general habit reminder (Off). Nothing about the game. Stopped there.

## What worked

- Once I found it, the 'Last week' page is clear and honest: each habit's total next to 'usually X a week', with little bars. I could see at once that coffee was low (16 against 18.5) and cigarettes a bit high.
- The game box does at least tell me plainly when the next round opens and when it closes, so I'm not left guessing whether it's broken.
- Trends is lovely to look at. The 'Mostly 09:00 to 12:00' clock and the 'Most on Tuesdays' heatmap feel like real insight into my habits.
- I like the privacy wording ('kept sealed on this iPhone', 'sends none of it anywhere').

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| blocker | Insights > Last week > 'This week's call' | I couldn't play at all. The guessing game only opens on Mondays and closes the same night. I turned up on a Thursday and was just told 'No call this week'. No way to play now, no practice round, and no button to remind me on Monday. Someone who hears about the game midweek is shut out for days. | [shot](shots/lena-2-02-no-call-this-week.jpg) |
| major | Today screen logo menu > Insights > Last week | The game is very hard to find. It sits at the top of a page called 'Last week', at the bottom of Insights, which you reach through an unlabelled logo menu at top left. Nothing on Today, Trends or Coach mentions it, and the word 'game' or 'guess' never appears anywhere. | none |
| major | Insights > Last week | I couldn't find out 'how good I am at judging myself'. There's no score, no past guesses and no explanation of how a guess is scored, just one small line saying each finished week is scored against its totals. | none |
| minor | Insights > Last week | 'This week's call' is a confusing name. 'Call' sounded like a phone call or a coaching call. I only guessed it was the game because of what my friend told me. It also sits on a page titled 'Last week', which doesn't fit a guess about this week. | none |
| minor | Today screen with the Trends panel pulled up, bottom bar | Tapping Coach in the bottom bar while Trends was pulled up seemed to do nothing until I pulled Trends down. Then when I went back to Today, Trends was still covering the screen and I had to close it by hand. | [shot](shots/lena-2-01-tabs-dead-under-trends.jpg) |
| minor | Insights > Last week > This week's call | Tapping the 'No call this week' box does nothing, so there's no way to ask to be reminded or to read how the game works. | none |

## Confusing words

- "This week's call"
- "locks that night"
- "Kept sealed on this iPhone"
- "Last week" (as the home of a game about this week)

## Suggestions

- Put the game somewhere visible, like a card on Today, and call it something clear such as 'Guess your week'.
- When the round is closed, offer 'Remind me Monday' and a short 'how it works', or let me guess the rest of the current week.
- Show a running score or history of past guesses so I can see how good I am at judging myself, even before my first round (e.g. 'no guesses yet').
- Rename 'This week's call', or explain it in a line underneath.

## Possibly the test setup

- The fake clock says Thursday 17 December at 03:30, so the Monday-only game window is closed. On a Monday this would probably have worked, so whether I could play may come down to the test date, not the app. Even so, a real user turning up midweek would hit the same wall.
- Tab taps right after a swipe sometimes didn't seem to land until the next action. That could be the simulator's touch timing and not the app.

## Setup

Penchant is signed in on Today (Thu 17 Dec, 03:29) with 6 entries on the dial, four habit tiles (Coffee, Wine, Cigarettes, Chocolate) and a 30-day Trends strip. Odd: prepare.sh took about 21 minutes (it seeded twice, shared with other parallel UAT setups), and the app shows a DEBUG banner.
