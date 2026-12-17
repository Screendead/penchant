# Marcus: Mood (re-run with the coach answering)

**Persona:** Marcus, a sceptic who logs wine and beer and has also logged his mood for three weeks.
**Patience:** medium
**Goal:** Find out whether he feels worse the day after he drinks, using Mood and Trends.
**Outcome:** gave up
**Actions taken:** 36
**Simulator UAT:** 2

## Verdict

"Three weeks of logging and every corner of the app tells me it can't answer the one question I actually had. The coach even told me I'd logged nothing."

Would keep using: Probably not, at least not for this. The drink tracking is decent, but I started logging moods to get this answer. If it won't use them, or won't tell me what a 'check-in' is so they count, I'll stop bothering with moods.

## Journey

1. Opened the app on Today: a dial with my wine, a mood (Calm), Wine/Beer counters and a Trends card. Tapped Trends, which only nudged up. Dragged it up to open it fully.
2. Trends showed wine totals, average, peak, a 30-day line, time-of-day and day-of-week patterns. Good stuff, but nothing about mood.
3. Tapped 'Compare' hoping to put mood next to drinking. The only thing it offered was Beer.
4. Tapped 'Health'. It said 'Connect Health in Insights to draw it here'. There's no Insights tab at the bottom, so I didn't know where that was.
5. Went to Coach. It's all about training plans. Went back to look for Insights instead.
6. Found Insights hidden behind the little logo with a down arrow at the top left of Today.
7. Insights opened with four 'Connect' cards (Health, Calendar, Reminders, Places), which I skipped. Further down, 'Mood, food, training and urges' said 'Nothing to show yet'.
8. Opened 'What isn't shown, and why' (47). It listed exactly my question, 'Mood the day after Wine', and said 'too few days with a mood at a check-in yet: 0 of 14'. I've logged moods for three weeks, so 0 made no sense to me.
9. Went back and opened 'Mood'. It does show my moods: a drop on every day this week, a journal, and a chart of feelings.
10. Tapped 'Before and after: what follows each habit'. It said 'Coming in a later build.'
11. Scrolled the Mood page. There's a 'Before your habits' section (how I felt in the two hours before drinking), which is the opposite of what I asked. Then a list of my moods.
12. Gave the Coach one go and typed 'Do I feel worse the day after I drink?'. It said it can't see any of my drinking, sleep or mood data and that nothing is logged. Then it told me to log drinks for a few weeks and rate how I feel next morning, which is exactly what I've done. The reply also showed a price, [cost].
13. Stopped there. Three routes all told me the app can't answer my question yet.

## What worked

- The Trends sheet for wine is genuinely good. Total, average, peak day, units, and the 'Mostly 20:00-23:00' and 'Most on Fridays' cards told me something true about myself straight away.
- The Mood page clearly shows I've been logging. A drop for every day this week and a readable list of feelings.
- 'What isn't shown, and why' is honest. It names the exact question I care about ('Mood the day after Wine') instead of pretending to have an answer.
- It says plainly that it works out results on the phone and sends nothing anywhere. That matters to a sceptic like me.
- The 'Before your habits' note is careful to say 'nothing here says one led to the other'. I respect that.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| blocker | Insights > Mood, food, training and urges | The app can't answer 'do I feel worse the day after I drink'. Insights says 'Nothing to show yet' for mood, even though I've logged moods for three weeks. | [shots/marcus-2-02-mood-nothing-to-show.jpg](shots/marcus-2-02-mood-nothing-to-show.jpg) |
| major | Insights > What isn't shown, and why | It says 0 of 14 days have 'a mood at a check-in', yet my moods are clearly logged nearly every day. It never says what a 'check-in' is or how to make my moods count. I'd have to guess I've been logging moods the 'wrong' way. | [shots/marcus-2-03-zero-of-14-checkin.jpg](shots/marcus-2-03-zero-of-14-checkin.jpg) |
| major | Insights > Mood > Before and after | The one screen whose description promises what I want ('what follows each habit') just says 'Coming in a later build'. Don't put it in the menu if it isn't there. | [shots/marcus-2-04-before-after-coming-later.jpg](shots/marcus-2-04-before-after-coming-later.jpg) |
| major | Coach tab | The coach said it can't see any of my drinking or mood data and that 'nothing is logged'. That's flatly wrong, since the rest of the app shows weeks of both. It then told me to do what I've already been doing for three weeks. It also showed a cost ([cost]) on the reply, which I didn't expect or understand. | [shots/marcus-2-05-coach-says-nothing-logged.jpg](shots/marcus-2-05-coach-says-nothing-logged.jpg) |
| major | Today > Trends > Compare | Compare on Trends only lets me compare wine with beer. Mood isn't an option, so I can't put my drinking and my mood on the same chart. | [shots/marcus-2-01-trends-no-mood.jpg](shots/marcus-2-01-trends-no-mood.jpg) |
| minor | Today > top-left logo menu | Trends told me to 'Connect Health in Insights', but there's no Insights tab. It's hidden behind an unlabelled logo with a small arrow at the top left of Today. I found it by poking around. | none |
| minor | Insights > Mood > Before your habits | Mood has a 'Before your habits' section but nothing for after. It shows how I felt before drinking, not the next day, which is the bit that matters to me. | none |

## Confusing words

- check-in (as in 'a mood at a check-in')
- Insights (named on Trends, but not a visible tab)
- Before and after (says 'what follows each habit', then 'coming in a later build')
- Units vs Count
- Train ('If you set up Train in the app')
- intake ('your intake isn't finished')

## Suggestions

- Count the moods I already log for 'mood the day after a drink', or say exactly what a 'check-in' is and give a button to start doing it.
- Add mood (and energy) as an option under Compare on Trends, so drinks and mood can sit on one chart.
- Hide 'Before and after' until it works, or at least show the simple next-day comparison now.
- Make Insights easy to find: a labelled button, a tab, or a link from Trends, not an unlabelled logo menu.
- Fix the coach so it can see my logs, or have it say plainly that it can't instead of 'Nothing is logged'.
- Don't show a per-message price to users without explaining it.

## Possibly the test setup

- The coach said it could see no drinking, sleep or mood data and 'Nothing is logged'. In a test build the coach may not be wired to the local seeded data, or may be talking to a separate test backend. Still, as a user I saw a wrong answer.
- The coach reply showed a price ('[cost]'). That may be a debug-only display.
- The 'Coming in a later build' screen may be expected for this test build rather than a shipping bug.
- Insights showed '0 of 14' days with a mood at a check-in despite moods every day. The seeded test history may log moods as plain mood entries rather than whatever the app counts as a 'check-in'.

## Setup

Not set up: prepare.sh for marcus on UAT 2 (pid 16102) is still running after about 25 minutes. It has erased and booted the simulator, but it is queued on the shared build lock (build/.uat-seed.lock), which other UAT prepare runs (lena, now raj) keep taking. No marcus log exists yet and Penchant is not installed, so seed-health and the relaunch were not run. Leave pid 16102 running, or kill it and re-run once the lock queue clears.
