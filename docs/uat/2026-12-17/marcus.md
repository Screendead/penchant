# Marcus: Mood

**Persona:** Marcus (habit tracker user logging wine, beer and mood)
**Patience:** medium
**Goal:** See whether his mood relates to how he feels the day after drinking.
**Outcome:** gave up
**Actions taken:** 36
**Simulator UAT pilot**

## Verdict

"It clearly knows the question I'm asking, 'mood the day after wine', and then tells me my three weeks of moods count for nothing and the page I need is 'coming later'. Fine for counting glasses, useless for the one thing I wanted."

Would keep using: Maybe as a drinks counter, since the wine trends are decent. For the mood question, no. I'd stop logging moods, because the app shows no sign of doing anything with them.

## Journey

1. Opened the app on the Today screen: a clock-face dial, a Wine count and a Beer count, a 'Calm' mood under the dial, and a small Trends card for Wine.
2. Tapped Trends. Good, clear wine stats (47 glasses, 1.6 a day, peak 4 on Fri 20 Nov) and a line chart. Nothing about mood.
3. Tapped '+ Compare' hoping to put mood next to drinking. It only offered Beer. Mood isn't an option.
4. Scrolled down Trends: time of day and day of week heatmaps for wine. Nice, but still no mood.
5. Tapped '+ Health'. It said 'Connect Health in Insights to draw it here'. I had no idea where Insights was.
6. Closed Trends and found Insights hidden behind the little coloured logo at top left, in a dropdown with Search.
7. Insights opens with four big 'Connect Apple Health / Calendar / Reminders / Places' cards. I didn't want to connect anything, so I scrolled past them.
8. Under 'Mood, food, training and urges' it said 'Nothing to show yet... once there are enough days'. After three weeks of logging mood, that's annoying.
9. Opened Insights > Mood. Week strip of mood drops, a pleasant/energy scatter chart, and a link called 'Before and after: what follows each habit', which is my exact question.
10. Tapped 'Before and after'. It said 'Coming in a later build'. The one feature I need is just a placeholder.
11. Back on the Mood page, 'Before your habits' shows feelings in the two hours BEFORE a drink (Wine: Calm 2, Lonely 2, Excited 1). That's the opposite of what I want to know.
12. Went back to Insights and tapped 'What isn't shown, and why (47)'. Found 'Mood the day after Wine: too few days with a mood at a check-in yet: 0 of 14'. So the app does work this out, but says I have zero usable days, as if my three weeks of mood entries don't count. No explanation of what a 'check-in' is or how to do one.
13. Tried the Coach tab to just ask it. 'Your coach can't be reached from this build'. Also a long list of everything it would send off, which put me off anyway.
14. Tapped the big + button looking for a 'check-in'. Only Food, Mood, Wine, Beer. Mood is what I've been using all along. Gave up.

## What worked

- The Trends sheet for wine is clear and honest: totals, average, peak day, units, and a readable chart.
- The time of day ring and the 'Most on Fridays' heatmap told me something true about myself in two seconds.
- Logging is quick: the + button fan with Wine/Beer/Mood is simple.
- I like that it keeps saying the numbers are worked out on the phone and sent nowhere, and that a pattern doesn't prove cause. That's the right tone for a sceptic.
- The 'What isn't shown, and why' list is at least honest that it's holding back, rather than making something up.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| blocker | Insights > Mood > Before and after | 'Before and after: what follows each habit' sounds exactly like my question, but opening it just says 'Coming in a later build'. A dead end that shouldn't be on the menu. | [shot](shots/marcus-04-before-after-coming-later.jpg) |
| blocker | Insights > What isn't shown, and why | 'Mood the day after Wine' exists, but says 0 of 14 days 'with a mood at a check-in', even though I've logged moods almost every day for three weeks. Nothing explains what a check-in is, how it differs from logging a mood, or how to start doing them. My data seems to be ignored for no reason I can see. | [shot](shots/marcus-06-day-after-0-of-14-checkin.jpg) |
| major | Insights > Mood, food, training and urges | Insights says 'Nothing to show yet' for mood after three weeks of entries, with no hint about what's missing or how long it'll take. | [shot](shots/marcus-03-mood-nothing-to-show-yet.jpg) |
| major | Insights > Mood > Before your habits | The only mood/drink link the app does show is feelings in the two hours BEFORE a drink. That's the wrong direction for my question, and it's easy to mistake for an answer. | [shot](shots/marcus-05-only-before-not-after.jpg) |
| major | Trends > + Compare | Compare in Trends only lets me put Beer next to Wine. I can't put mood on the chart, which is the obvious way to eyeball this. | [shot](shots/marcus-01-compare-no-mood.jpg) |
| major | Today screen, top-left logo menu | Insights, where all the useful stuff lives, is hidden behind the small logo at top left. Trends even tells you to 'go to Insights' with no clue where that is. | [shot](shots/marcus-02-insights-hidden-in-logo-menu.jpg) |
| minor | Coach tab | Coach tab is switched off, so I couldn't just ask the question. | [shot](shots/marcus-07-coach-off.jpg) |
| minor | Insights page top | Insights opens with four big 'Connect Health / Calendar / Reminders / Places' cards before any actual insight. It feels like being upsold on handing over data. | none |
| minor | Insights > Mood list | Mood drop colours are confusing: 'Stressed' and 'Anxious' show as green drops, which I'd read as good. | none |
| minor | Insights > What isn't shown, and why | The 'What isn't shown' list runs to 47 rows, mostly about food, kcal, training and sleep I've never tracked. My one relevant line is buried in it. | none |

## Confusing words

- check-in (vs. logging a mood)
- Insights (not visible anywhere until you tap the logo)
- Before and after
- taps (in the Coach text)
- Units vs Count

## Suggestions

- Make 'Mood the day after Wine/Beer' use ordinary mood entries, or say plainly what a check-in is and put a button right there to start doing them.
- Either build 'Before and after' or take it off the menu until it exists.
- Let Compare in Trends add mood as a line, so I can eyeball the day after a heavy night myself.
- Put Insights somewhere visible, like its own tab or a clear link on the Trends sheet.
- When something says 'not enough yet', say how many more days or entries it needs.
- Show the actual insights above the 'Connect X' cards.

## Possibly the test setup

- Coach says 'can't be reached from this build'. Probably switched off in the test build rather than a real fault.
- The tool twice told me it had moved to another simulator ('UAT 3') and refused a tap until I repeated it. That's the test rig, not the app.
- '0 of 14 days with a mood at a check-in' might be because the test history has mood entries but no 'check-in' type entries. Even so, a real user with this history would hit the same wall.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with Wine 1 glass, Beer 0 pints, one entry on the dial and a 30-day Wine trends strip; no sign-in screen. Debug banner shown. prepare.sh ran first time, and the Health seed finished (SEED DONE) after Health access was granted.
