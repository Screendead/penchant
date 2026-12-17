# Raj: Insights (re-run with the coach answering)

- **Persona:** Raj
- **Patience:** low
- **Goal:** Find something useful about my habits in Insights.
- **Outcome:** gave up
- **Actions taken:** 11
- **Simulator UAT pilot:** Yes

Setup: Penchant is signed in on Today (Thu 17 Dec) with Coffee 4 cups, Beer 0, Run 0, 4 entries on the dial and a 30-day Coffee trend; there is no sign-in screen. Odd: the DEBUG banner shows, and dial labels overlap near 01:00. Prepare ran 516s, the Health seed finished (SEED DONE, 180/200 days), and Health access was granted.

## Verdict

"It's got months of my coffee and beer and the coach still says it can't see my habits. Set up a training plan just to hear about my coffee? No thanks."

Would keep using: Yes for quick logging, since that part is fine. No for insights: I won't go looking for them again unless the app just tells me something on the main screen.

## Journey

1. Opened the app. The Today screen shows a clock dial with my 4 coffees today, plus tiles for coffee, beer and runs. At the bottom a Trends card says 3.3 cups a day for the last 30 days.
2. Tapped the Trends card. A big sheet came up with filters (7D/30D/90D/1Y, Day/Week, Count/Units), tiles (99 cups, 3.3 a day, peak 5, caffeine 2,185 mg last 7 days, 9,405 mg in all) and a zigzag chart. Lots of numbers, but nothing tells me what they mean or if any of it matters.
3. Tapped Coach at the bottom, since 'coach' sounded like the thing that would tell me something. Nothing seemed to happen, the Trends sheet stayed up.
4. Tapped the arrow at the top right to close the sheet and somehow ended up in Settings. Tapped back and that put me on the Coach screen, so I think my Coach tap did work, just late, and my next tap hit the settings gear underneath.
5. The Coach screen says it changes my training plan, and the suggested questions are all about training. I typed 'tell me one useful thing about my habits' anyway. An iPhone keyboard tip popped up halfway through, I tapped Continue, then sent it.
6. The coach answered quickly, but said it can't see any of my habits: Train isn't set up and my habit data isn't shared with it. Then it gave a generic tip about tying habits to a coffee or brushing my teeth, and told me to set up Train and do an intake.
7. I don't train, I just log coffee, beer and runs. I wasn't going to set up a training plan to get one sentence about my coffee, so I stopped.

## What worked

- Logging looks easy. The Today screen shows my coffee count right away, and the dial is a nice touch.
- The '3.3 cups a day' number on the Trends card is the closest thing to a useful fact I got, and I could see it without doing anything.
- The coach replied fast and was honest that it couldn't see my data, rather than making something up.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| blocker | Coach tab, reply to my question | The coach says it can't see any of my habits, even though the app has months of my coffee, beer and runs. To get anything personal I'm told to set up Train and do an intake, which has nothing to do with what I log. This was the one thing I came for and it didn't deliver. | [raj-2-03-coach-cant-see-habits](shots/raj-2-03-coach-cant-see-habits.jpg) |
| major | Trends sheet | Trends is a wall of numbers, filters and a jagged chart with no plain sentence like 'you drink more coffee on days you don't run' or 'beer is up this month'. I'm left to work it out myself. One tile says '2,185 mg' with '95 mg' under it and I have no idea what the 95 means. | [raj-2-01-trends-just-numbers](shots/raj-2-01-trends-just-numbers.jpg) |
| minor | Trends sheet over the bottom tab bar | With Trends open, tapping Coach at the bottom seemed to do nothing. My next tap then landed in Settings by mistake. It felt broken and wasted my time. | [raj-2-02-coach-tab-dead-under-trends](shots/raj-2-02-coach-tab-dead-under-trends.jpg) |
| minor | Coach tab | The Coach screen is all about training plans ('I can't train on Friday', 'I want to get stronger'), so it isn't clear it's the place to ask about habits. And the reply shows a price ('[cost]'), which is odd, and makes me wonder if I'm being charged. | none |

## Confusing words

- Train (as something to 'set up')
- intake
- Units vs Count
- Caffeine in all
- [cost] next to the coach's name
- 'Changes your plan when you ask' (I have no plan)

## Suggestions

- Let the coach read my habit logs (coffee, beer, runs) without needing Train, or at least ask me once 'can I look at your logs?' with a yes button right there.
- Put one plain-English takeaway at the top of Trends or Today, e.g. 'Your coffee is steady at about 3 a day; you peaked on Thu 19 Nov.'
- Make the bottom tabs work straight away even when the Trends sheet is open.
- Offer a starter question on Coach about habits, not just training.
- Hide the per-message price, or explain what it is.

## Possibly the test setup

- An iPhone keyboard tip ('Speed up your typing by sliding your finger...') popped up while I was typing in Coach and cut off my text for a moment. That's the phone's first-run keyboard tip, not the app.
- The coach's 'can't see your habits' reply might be because this test account has no Train setup or habit-sharing turned on, but a real user with months of logs would hit the same thing.
