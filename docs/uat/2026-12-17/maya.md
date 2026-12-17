# Maya: Logging and Today

| | |
|---|---|
| **Persona** | Maya |
| **Patience** | medium |
| **Goal** | Fix yesterday's missing entries, then check caffeine and bedtime |
| **Outcome** | partly |
| **Actions taken** | 42 |
| **Session** | simulator UAT pilot |

## Verdict

"Fixing yesterday was pleasant once I spotted the date switch, and the caffeine curve is lovely, but it's working from coffees I never drank, so I still don't really know about bedtime."

Would keep using: Yes. Logging and the weekly trends are good enough that I'd keep it. But I want the log sheet to follow the day I'm looking at, and a clear 'at your bedtime' answer for caffeine, with a bedtime I can set.

## Journey

1. Opened the app. The phone said 00:15 on Thursday 17 Dec. The Today dial already showed 3 coffees, 1 wine and 4 waters, all bunched up just after midnight. I hadn't drunk any of that.
2. Tapped the back arrow to get to Yesterday (Wed 16 Dec). It showed 1 coffee at 09:04 and no wine, so last night's wine and the second coffee were clearly missing.
3. Tapped the big + button. A diamond menu came up with a clear hint: 'Tap to log now, hold for amount and time'. I held Wine.
4. The wine sheet opened set to TODAY, even though I'd been looking at Yesterday. I tapped the underlined 'Today' and a calendar opened, and I picked the 16th. Then I pressed + to make it 2 glasses and dragged the handle on the dial to 20:00. The button read 'Log 2 glasses at 20:00'. I tapped it and got 'Activity recorded' with an Undo option. Yesterday now showed 2 glasses.
5. Did the same for coffee: held Coffee, and it was back on Today again. On my first try, picking the day didn't stick (the calendar seemed to close before my tap counted), so I did it again. Then I dragged the dial to 11:00 and logged it. Yesterday now showed 2 coffees and 2 wines. Journal fixed.
6. Pulled up the Trends card. Switched to Week. Coffee: this week 16 cups, average 16.0 a week, so a normal week.
7. Switched to Wine: this week 11 glasses, average 10.5 a week, peak 11. So a bit heavier than usual, tied with my heaviest week. I had to compare the numbers myself; nothing just says 'this week is above your usual'.
8. Scrolled down and my swipe started on the chart, so it moved the week marker to 27 Nov. After that the label at the top showed that old week instead of this one. Easy to misread.
9. Went back to Today and tapped 'Coffee · about 180 mg in you now, 15 mg at 23:00'. A sheet called 'Coffee still in you' showed a curve with a shaded range and a plain explanation (half gone in 3 to 7 hours). Really nice.
10. But the curve shoots up at midnight because of those three coffees logged at 00:05 and 00:06 today, so 'in you now' is mostly made of drinks I didn't have. And '23:00' isn't called bedtime anywhere. Is it my bedtime or just a time it picked?
11. Tried Coach to ask directly about an afternoon coffee and bedtime. It said the coach can't be reached from this build.
12. Looked in Settings > Your habits > Coffee > Edit for a bedtime setting or a 'what if' for an afternoon coffee. Found none. Stopped there.

## What worked

- Hold-to-log is great once you read the hint: count, time on the dial and date all on one sheet, and the button spells out exactly what will be saved ('Log 2 glasses at 20:00').
- Dragging the dial handle to set the time is quick and satisfying, and the times snap to round numbers.
- The calendar dots for each day help you spot gaps.
- Undo right after logging is reassuring.
- Trends in Week mode answers 'is this week heavier' with real numbers: this week vs average vs peak.
- The 'Coffee still in you' sheet is excellent: an honest range instead of a fake-precise number, explained in plain words.
- The Wine line on Today ('about 18 g to clear, by about 02:30') is a useful idea.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
|---|---|---|---|
| major | Hold-to-log sheet, after pressing + while viewing Yesterday | I opened the logging sheet while looking at Yesterday, but it defaulted to Today. I had to change the date by hand both times. An easy way to log on the wrong day. | [shot](shots/maya-01-logsheet-defaults-to-today.jpg) |
| major | Today dial and the 'Coffee still in you' sheet | Today already holds 3 coffees at 00:05/00:06, plus a wine and waters around midnight, that I never drank. They throw off 'in you now' and the caffeine curve (a big spike at midnight), so I can't trust the bedtime answer. | [shot](shots/maya-02-caffeine-midnight-spike.jpg) |
| major | Coffee still in you sheet / Settings / Edit Habit | There's no way to ask 'if I have a coffee at 3pm, how much is left at bedtime?'. And '23:00' isn't called bedtime, and I couldn't find anywhere to set my bedtime. So my afternoon-coffee question only got half an answer: by the app's maths, 15 mg is left at 23:00. | none |
| minor | Coach tab | Coach, the obvious place to ask a question in plain words, says it can't be reached from this build. | [shot](shots/maya-03-coach-off.jpg) |
| minor | Trends sheet, Week view | Trends doesn't say outright whether this week is above or below my usual. I had to compare 11 against an average of 10.5 myself. And once my scroll moved the chart marker, the label switched to an old week (27 Nov) and stayed there. | none |
| minor | Date calendar in the log sheet; day arrows on Today | On my first try at changing the date on the coffee sheet, picking a day in the calendar didn't take. Taps right after a sheet opens or closes sometimes seem to get lost (same thing when switching days on Today). | none |
| minor | Wine line on Today | After logging the wine, the alcohol line went only from 17 g to 18 g, though I'd just added two glasses at 20:00, about four hours earlier. It didn't feel like my entry counted. | none |
| minor | Pop-up after logging | The pop-up after logging a coffee offered 'Add food', which is an odd nudge for a drink. | none |
| minor | Trends, Coffee | The 'Caffeine, last 7 days 1,520 mg' tile has a small '95 mg' under it with no label. I couldn't tell what it meant. | none |

## Confusing words

- Today · later today · Now (under the dial; it wasn't clear 'Today' was tappable to change the date)
- 15 mg at 23:00 (is 23:00 my bedtime?)
- 95 mg (unlabelled, under the caffeine total in Trends)
- Average over 4 weeks
- Activity recorded / Add food

## Suggestions

- When I open the logger from a past day, start it on that day.
- Let me set a bedtime and label the projection 'at bedtime (23:00)'.
- Add a 'what if' to the caffeine sheet: drop in a coffee at a time I choose and see what's left at bedtime.
- In Week view, add one plain line like 'This week: 11 glasses, a little above your usual 10.5'.
- Reset the chart marker to this week when Trends opens, or make it obvious when an old week is selected.
- Don't offer 'Add food' after logging a drink, or explain why it's there.

## Possibly the test setup

- The simulator clock reads 00:15 on Thu 17 Dec, so 'this morning's second coffee' doesn't match. I logged it on Wednesday at 11:00 as the morning before I went to bed.
- Today has 3 coffees at 00:05/00:06 plus wine and waters around midnight that look like they came from setting up the test, not from Maya. They skew 'in you now' and the caffeine curve.
- Coach says it can't be reached from this build; probably the test build, not the app.
- Some taps right after sheets opened or closed were lost; this may be the simulator's timing rather than the app.

## Setup

Final screenshot shows Penchant signed in on Today (Thu 17 Dec) with 8 entries, tally tiles for Coffee, Wine and Water, and Trends strip; no sign-in screen. Odd: the debug banner shows; the first swipe did not scroll the Health sheet, so a touch_path was used instead; seed-health finished with SEED DONE.
