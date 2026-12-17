# Kemi: Food

**Persona:** Kemi
**Patience:** medium
**Goal:** Find out when I eat, and whether that is changing.
**Outcome:** achieved
**Actions taken:** 14
**Simulator UAT:** 3

## Verdict

"Three sentences and a chart told me more about my eating than six weeks of logging. It just needs to make up its mind whether 1 a.m. pasta counts as yesterday or today."

Would keep using: Yes. The 'When you eat' page is genuinely useful and I'd check it every week or so. I'd like it more if it called out my late nights itself instead of leaving me to spot them on the chart.

## Journey

1. Opened the app and landed on Today. It shows a clock dial with coffee and beer, nothing about meals, so I went to the Food tab at the bottom.
2. Food opened on Day. It listed three meals for 'Today Thu 17 Dec' at 00:25, 00:47 and 01:02. Those were really last night's late snacks, but the page counts them as today.
3. Looked along the row of tabs (Day, Meals, Kitchen, Spend, Tre...). I tapped the cut-off 'Tre...' tab on the right edge and nothing happened. I swiped the row sideways, found 'Trends' and tapped it.
4. At the top of Trends was a card called 'When you eat - Your eating window, day by day'. That was exactly what I wanted, so I tapped it.
5. The top of the page answered my questions in plain sentences: usually 09:55 to 20:40, a 10 h 25 window; weekends run 1 h 25 later than weekdays (between 50 min and 2 h 05, 90% sure); my first meal moves about 2 h 20 from day to day.
6. Scrolled down to the 'Every day' chart: one line per day from first to last meal, a mark for each meal, my usual window shaded yellow and weekends shaded grey. There's a key at the bottom. I could see at a glance that most days sit inside the window and a few run late.
7. Tapped the top row, labelled 'Today'. It opened as 'Wednesday 16 December, 15 h 15 from first to last': yoghurt at 09:47 all the way through to pasta at 01:02. So that row is yesterday, not today, and the Food Day page put the after-midnight meals on the 17th. The two screens don't agree.
8. Tried tapping the three summary sentences to see more. Nothing happens, they're just text.
9. Tapped a grey weekend row. It opened as Sunday 13 December with soup at 15:09 and stir fry at 20:52. That confirmed the grey bands really are weekends.
10. Stopped there. I got my answers.

## What worked

- 'When you eat' answers my exact question in three plain sentences at the top: my usual window, how much later weekends are, and how much my first meal moves around.
- The weekend line gives a range and how sure it is ('90% sure'). It feels honest, not made up.
- The every-day chart is easy to read. The yellow usual window, grey weekend rows and meal marks made the pattern clear quickly, and there's a key.
- Tapping a day opens it right there with the date, how long I was eating that day and every meal with its time. Lovely for checking 'was that really me?'
- Late-night meals are counted with the evening they belong to on this screen, so last night shows as a 15 h day. That's honest about me eating late.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| minor | Food > Trends > When you eat, top row of the Every day chart, compared with Food > Day | The top row of the chart says 'Today', but when I tap it, it's Wednesday 16 December. Meanwhile the Food Day page lists the same after-midnight meals (00:25, 00:47, 01:02) under Today, Thu 17 Dec. The two screens disagree about which day my late-night eating belongs to, and I had to stop and work it out. | none |
| minor | Food tab, row of tabs at the top | The Trends tab was cut off at the edge of the tab row ('Tre...'). Tapping the visible part did nothing, so I had to swipe the row before I could find it. Mildly hidden for the screen that had everything I wanted. | none |
| minor | Food > Trends > When you eat, summary card | Nothing tells me straight out whether I'm eating later than I think. The window says I usually finish by 20:40, but last night I ate until 01:02 and the summary doesn't mention late nights at all, e.g. how many nights I ate after 22:00. I had to read it off the chart myself. | none |
| minor | Today tab, Food tab | The meal-times page is tucked inside Food > Trends. From the home screen (coffee and beer dial) nothing hints that it exists. | none |

## Confusing words

- 'the middle of your last 28 days' (middle of what? It took me a second to get that it means the typical day)
- 'The middle of the day's eating' (I think it means the midpoint between first and last meal, but it's not obvious)
- 'Its usual spread'

## Suggestions

- Label the top chart row with its real date (or 'Yesterday / last night'), and use the same day rule on the Food Day page.
- Add a line to the summary about late eating, e.g. 'You ate after 22:00 on 4 of the last 28 nights, latest 01:02.'
- Let me tap a summary sentence to highlight the matching days on the chart (e.g. tap the weekend line to light up the weekends).
- Show the Trends tab fully, or put a 'When you eat' shortcut on the home screen or Food Day page.

## Possibly the test setup

- The fake clock shows 01:23, and the seed data has meals at 00:25 to 01:02 'today'. That may be why the 'Today' row on the chart is really 16 December. It's still a real labelling mismatch between the two screens.
- I didn't save any screenshots: this session runs read-only and isn't allowed to create files, so the screenshot fields have no files.

## Setup

Penchant is signed in on Today (Thu 17 Dec, 01:22) with 3 entries on the dial, Coffee 3 cups and Beer 0 pints tiles, and a 30-day coffee Trends card, with no sign-in screen. Odd: the DEBUG banner is showing, and the 3 entries are bunched at 00:41-00:55 because it is after midnight. Seeding finished (prepare 327s; Health seeded with the permission granted via tap).
