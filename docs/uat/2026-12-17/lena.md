# Lena: Insights

**Persona:** Lena
**Patience:** medium
**Goal:** Find the game my friend mentioned and play it.
**Outcome:** Blocked. No guess possible this week; stopped after about 22 actions.
**Actions taken:** 22
**Simulator UAT:** 3

## Verdict

"My friend said there's a game. There is, sort of, if you dig through Settings and Insights to find it, and then it tells you to come back next Monday."

Would keep using: For the tracking and Trends, yes. For the game, only if it shows up on the Today screen and nudges me on Monday. Otherwise I'll forget it exists.

## Journey

1. Opened the app on Today (Thu 17 Dec). Saw the clock dial, my four habits and a Trends card. Nothing said "game", "guess" or "call".
2. Pulled up the Trends card and scrolled all the way down. It had good charts but no game.
3. Tried the Coach tab. It said the coach is off and can't be reached from this build. No game there.
4. Opened Settings from the gear and scrolled to the bottom. Under "try before they are finished" I found "Call it", "Guess your week on Monday; the weekly review scores how it went". It was already on, so the game existed but I still didn't know where it was.
5. Opened the date picker and tapped Monday 14 Dec, thinking the guess might sit on Mondays. It just showed that day's dial. Nothing about a guess.
6. Opened the menu under the little logo at top left and picked Insights. Scrolled down past four "Connect..." cards and found "Last week".
7. Opened "Last week". At the top, under "This week's call": "No call this week. The next opens Monday 21 December and locks that night." So I can't guess this week at all, and I only get a guess on the Monday itself.
8. Scrolled down hoping for past scores or a record of how good my guesses were. There were only last week's totals, busiest hours, triggers and a Health prompt. No scores. I stopped there, after about 22 actions.

## What worked

- Once I found the "Last week" page, it told me plainly why I couldn't play and when the next go opens. No guessing on that point.
- Last week's totals with "Usually X a week" next to each habit are really nice. You can see at a glance if a week was high or low.
- The Trends sheet is lovely: the time-of-day ring and the week heat map ("Most on Tuesdays") told me things about my coffee I didn't know.
- The calendar with a coloured dot for each habit logged that day is a nice touch.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Settings > the "try before they are finished" list | The game I came for is nowhere on the main screens. I only learned it was called "Call it" from a switch near the bottom of Settings, in a list of unfinished features. Even that didn't say where to play it. | [link](shots/lena-01-call-it-buried-in-settings.jpg) |
| major | Logo menu > Insights > Last week | The game lives three levels deep: the small logo menu, then Insights, then scroll past four "Connect" cards, then "Last week". I would never have looked under "Last week" for a guess about this week. | [link](shots/lena-02-no-call-this-week.jpg) |
| blocker | Last week page, "This week's call" | I can't play. You can only make a guess on Monday and it locks that night. It's Thursday, so I have to wait four days, and if I forget to open this hidden page on Monday I miss another week. Nothing on Today warned me or offered a reminder. | [link](shots/lena-02-no-call-this-week.jpg) |
| major | Last week page | There's no score or history to show how good I am at judging myself, even with four months of data. There's nothing to look at until I've played a whole week. | [link](shots/lena-02-no-call-this-week.jpg) |
| minor | Today > date picker > Mon 14 Dec | Tapping Monday in the calendar didn't show anything about the weekly guess. I thought it might, since the game is a Monday thing. | none |

## Confusing words

- "Call it" (didn't mean "game" or "guess" to me until I read the small print)
- "This week's call"
- "Locks that night"
- "Last week" (the game sits under this, not under something about this week)
- "Insights" (felt like a page about connecting Health, not where my game is)

## Suggestions

- Put a "Call it" card on the Today screen: on Monday to make the guess, and on other days to show when the next one opens.
- Let people make a late guess, or a first practice guess against a week that has already happened, so a new player gets a result right away.
- Use the four months of history to show a first score or an example straight away.
- Offer a Monday reminder for the guess.
- Give the game a clearer name or subtitle, like "Guess your week".

## Possibly the test setup

- The test date is a Thursday (17 Dec), so the Monday-only guess was always going to be closed. A tester starting on a Monday might have been able to play.
- The Coach tab says it can't be reached from this build. That's likely the test build, not the app.

## Setup

Penchant (debug build) is signed in on Today with 6 entries on the dial, tiles for Coffee, Wine, Cigarettes and Chocolate, and a Trends strip. No sign-in screen. Oddities: prepare.sh took about 13 minutes against the 2-6 estimate (seeding 926 entries took 5 min, with other personas' prepare runs alive at the same time), and the Health sheet's first swipe did not scroll, so I scrolled with touch_path instead. Health seed finished (SEED DONE, 120 days).
