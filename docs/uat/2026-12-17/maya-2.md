# Maya: Logging and Today (re-run with the coach answering)

**Persona:** Maya
**Patience:** medium
**Goal:** Log today's and yesterday's drinks and coffee, check the caffeine and alcohol figures, and see whether this week is heavier than usual.
**Outcome:** partly
**Actions taken:** 33
**Simulator UAT pilot:** yes

## Verdict

"Logging the wine I forgot was a joy and the caffeine curve answered my bedtime question. But the coach told me I've never logged a drink, and the 2am clock made 'this morning' impossible."

Would keep using: Yes for logging and the caffeine and alcohol estimates, which are quick and clear. I wouldn't trust Coach for anything about my habits until it can see them, and I'd want Trends to just tell me 'heavier than usual or not'.

## Journey

1. Opened the app on the Today screen. The phone said 02:42 on Thu 17 Dec, and the dial already showed 8 entries today (3 coffees, 1 wine, 4 waters), all bunched between midnight and 3am. That threw me straight away because it isn't what my day looks like.
2. Tapped the big + button. A diamond with Food, Coffee, Wine and Water appeared, with a clear hint: 'Tap to log now, hold for amount and time'. Nice.
3. Held Wine and got a full logging sheet. Pressed + to make it 2 glasses, tapped 'Today' and got a month calendar with dots on logged days, then picked Wed 16. The label changed to 'Yesterday, Wed 16 Dec'.
4. Dragged the clock hand round to 21:00. That was smooth and it showed the time in the middle. Scrolled down, tapped 'Log 2 glasses at 21:00' and got an 'Activity recorded' message with Undo.
5. Went back a day to check. Yesterday shows Wine 2 glasses with a dot at about 21:00. Wine fixed.
6. For the second coffee: tapping the Coffee card on Today did nothing. Held Coffee from the + menu instead. I tried to drag the hand to a morning time, but it wouldn't move past now ('later today' is greyed out). It's only 02:43 on the phone, so there's no 'this morning' yet. I logged the cup at 02:43 just to get it in. Today now shows 4 cups.
7. Tapped the line 'Coffee · about 250 mg in you now, 20 mg at 23:00'. It opens 'Coffee still in you' with a curve and a plain explanation (half of it is gone in about 3 to 7 hours). So by 23:00 I'd have about 20 mg left. That answers my bedtime question, though the chart cuts off around 09:00, so I can't actually see 23:00 on it.
8. Pulled up the Trends panel. For Coffee I switched to Week: this week (11 to 17 Dec) is 16 cups against an average of 16.0, so normal. For Wine: 11 glasses against an average of 10.5, so a bit above usual and level with my busiest week. I had to do that comparison myself; nothing says 'heavier than usual' outright. The day-and-hour heatmap and the 'Mostly 18:00 to 21:00' card were nice extras.
9. While scrolling Trends I accidentally moved the chart's week marker, so the summary at the top changed to 27 Nov to 3 Dec without me meaning to.
10. Tapped Coach in the bottom bar while Trends was open. Nothing seemed to happen. When I swiped Trends away, Coach was already sitting underneath.
11. Asked Coach 'Is my wine and coffee heavier than usual this week?'. Pressing Return just added a new line, so I tapped the pink send button. Coach answered that my habits aren't shared with it and that I 'haven't logged any meals or drinks', so it has nothing to compare. That's flatly wrong: I have two months of drinks logged. I stopped there.

## What worked

- Hold-to-log is great: one press gets me amount, day and time on one sheet, and the hint tells me it exists.
- The calendar day picker with a dot per habit shows at a glance which days have entries. Picking yesterday took one tap.
- Dragging the clock hand to set a time is pleasant and precise, and the button repeats the time back ('Log 2 glasses at 21:00').
- 'Coffee still in you' is exactly what I wanted: a number for now, a number for 23:00, and an honest note that people clear caffeine at different speeds.
- Trends Week view puts this week next to my average in one pill ('11 glasses avg 10.5'). The 'Most on Fridays' heatmap is a lovely touch.
- Undo on the 'Activity recorded' message is reassuring.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Coach tab, after asking 'Is my wine and coffee heavier than usual this week?' | Coach says I haven't logged any meals or drinks and can't compare this week to normal, even though the app clearly holds two months of my coffee and wine. The one place that should give me a straight answer gave me a wrong one. | [shots/maya-2-03-coach-says-no-drinks-logged.jpg](shots/maya-2-03-coach-says-no-drinks-logged.jpg) |
| major | Today screen and the Coffee logging sheet | Today already showed 3 coffees, 1 wine and 4 waters, all between midnight and 3am. With the clock at 02:42, 'this morning's coffee' can't be logged at a morning time because the time can't go past now. I had to log it at 02:43, which isn't when I drank it. | [shots/maya-2-01-clock-says-2am-today-already-3-coffees.jpg](shots/maya-2-01-clock-says-2am-today-already-3-coffees.jpg) |
| minor | Trends panel | Nothing tells me in plain words whether this week is heavier than usual. I have to switch to Week view and compare '11 glasses' with 'avg 10.5' myself. | none |
| minor | Bottom tab bar with Trends pulled up | Tapping Coach in the bottom bar while Trends was open looked like it did nothing. The tab had changed underneath and only showed once I closed Trends. | [shots/maya-2-02-tab-bar-dead-while-trends-open.jpg](shots/maya-2-02-tab-bar-dead-while-trends-open.jpg) |
| minor | Trends chart, Wine, Week view | Scrolling the Trends panel moved the chart's week marker by accident, which changed the summary at the top to another week. | none |
| minor | Today screen habit cards | Tapping the Coffee or Wine card on Today does nothing. I expected it to show or add entries. | none |
| minor | Wine logging sheet and confirmation | When I logged yesterday's wine, the button and confirmation didn't say which day ('Log 2 glasses at 21:00', then 'Activity recorded'). I had to go and check that it landed on Wednesday. | none |
| minor | Coffee still in you sheet | The 'Coffee still in you' chart stops around 09:00, so the 23:00 figure it quotes isn't on the chart. | none |
| minor | Coach text box | In the Coach box, pressing Return adds a new line instead of sending. | none |

## Confusing words

- 'Caffeine, last 7 days 1,520 mg' with '95 mg' underneath: it's not clear what that 95 mg refers to
- 'Count / Units' toggle
- 'Average over 4 weeks' with - and + buttons
- 'Add food' on the confirmation after logging a drink
- Coach subtitle 'Changes your plan when you ask': it reads as training-only, not about my drinks

## Suggestions

- Give Coach access to my logged habits, or have it say plainly that it can't see them, instead of claiming I've logged nothing.
- Put a one-line verdict on Trends, e.g. 'Wine this week: 11 glasses, a bit above your usual 10.5'.
- Show the day in the log button and confirmation when it isn't today, e.g. 'Log 2 glasses yesterday at 21:00'.
- Let tapping a habit card on Today open that day's entries so I can check or edit them.
- Stretch the 'Coffee still in you' chart to cover bedtime, and mark bedtime on it.
- Make tab taps close any open panel so the switch is visible.
- Stop vertical scrolling from moving the chart's week marker in Trends.

## Possibly the test setup

- The phone clock reads about 02:42, and today's seeded entries are all bunched between midnight and 3am. It looks like the test clock or time zone is out of step with the history, which made 'this morning' impossible to log properly.
- Coach may be cut off from habit data in this test build (it says habits and Health data aren't shared with it), so its 'no drinks logged' answer could be a setup limit, not the real product.
- A 'slide to type' keyboard tip from iOS popped up over the screen. That's the simulator, not the app.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with 8 entries on the dial, coffee, wine and water tiles and Trends below, no sign-in screen. The prepare step ran about 24 minutes (another prepare for sam ran concurrently), and the Health seed finished cleanly (SEED DONE, 60/60 days).
