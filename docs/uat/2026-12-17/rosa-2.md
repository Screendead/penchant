# Rosa: Claude features (re-run with the coach answering)

**Persona:** Rosa
**Patience:** high
**Goal:** Find out what was going on in the weeks she drank the most wine, using the app's Claude features.
**Outcome:** achieved
**Actions taken:** 66
**Simulator UAT:** 2

## Verdict

> "Once I dug it out from behind that little logo, it gave me a proper answer, stress and all. But the Coach tab told me I'd never logged a drink, and that nearly made me give up."

Would keep using: Yes, for Ask your journal and Investigate. Now that I know where they are, that's the feature I'd come back for. I'd stop asking Coach about anything other than training. I'd use it more if I could read my full notes from the answers and if Ask were easier to find.

## Journey

1. Opened the app on Today. I could see my wine (3 glasses), coffee, run, social media and today's note. The bottom bar had Today, Training, Food and Coach. Coach looked like the only place to talk to the app, so I went there.
2. Coach is all about a training plan ('Changes your plan when you ask'), but it has a chat box, so I asked "What was going on in the weeks I drank the most wine?"
3. The coach said I haven't logged any drinks and told me to "log my wine", which is plainly wrong: I can see 3 glasses on Today. Each reply also had a price on it ([cost], [cost]).
4. I pushed back. It then explained that my habits and notes "aren't shared" with it, a "sharing limit". It offered to log wine if I typed it in, or to read notes if I pasted them into the chat. I'm not pasting in eight months of notes.
5. Tapped the gear on Coach and found Settings > Claude > "Claude in your journal (Notes, Ask, Letter, Say it)". Inside, "Ask your journal" was switched off. I turned it on. A clear message explained what leaves the phone (my question and habit names) and what stays on it (entries and notes). I agreed.
6. Also turned on "Investigate", after another clear message saying my note text is never sent.
7. Then I had to find where Ask actually is. I checked Today and the Trends sheet (nice charts, but no question box). Eventually I tapped the little logo in the top left. Its menu had Insights, Search and Ask your journal.
8. Asked "Which weeks did I drink the most wine?". After a pretty animation I got a chart of my heaviest wine weeks: week of 23 Nov, 11 glasses. There's a button to open that week in Today. A real answer.
9. Asked the follow-up "What was going on in those weeks?". I got a chart of tags from those weeks (Couldn't sleep 78, Stressed 64, ... Kids around 5), a table of my other habits, and a list of my day notes from those weeks. The notes are cut off and I couldn't open any of them.
10. Tapped "Investigate this question" with the box empty and nothing happened. Typed "Why did I drink more in my heaviest wine weeks than usual?" and tapped it again. A permission message came up, and after a second tap on "Yes, investigate" it ran in steps, showing what it was doing.
11. After about 30 seconds I got a written answer: in my heaviest weeks "Stressed" was tagged on 45% of wine entries against 23% in other weeks, and my other habits stayed about the same. It said plainly that this shows what tends to go with heavy weeks, not what causes them. This is what I came for.
12. Stopped there, satisfied but a bit puzzled that the written answer never mentions sleep, even though "Couldn't sleep" was the top tag one step earlier.

## What worked

- Once I found it, "Ask your journal" gave me a straight answer in seconds: the heaviest week, how many glasses, and a chart of all of them.
- The Investigate answer is what I hoped for. It compares the heavy weeks with my normal weeks in plain sentences, and it doesn't claim one thing causes another.
- The privacy messages before turning things on are clear and honest about what leaves my phone and what doesn't. That made me comfortable saying yes.
- While it works, it shows step by step what it's doing ("Ran 3 queries on this phone and sent back what they found") plus a timer and a Stop button, so I never wondered whether it had frozen.
- The "Open week of 23 Nov 2026 in Today" button is a lovely touch, so I can go and look at that week myself.
- Seeing my own day notes listed for the heavy weeks ("Awake at 4 again...", "Work was relentless...") is a good way to jog my memory.
- The Trends sheet on Today is lovely: time of day, day of week, peaks.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Coach tab, first reply | The Coach tab, the obvious place to ask a question, told me I haven't logged any drinks, which is flatly untrue (3 glasses on Today right now, eight months of history). It never pointed me to "Ask your journal", which can answer exactly this. It only suggested I re-type my wine or paste my notes into the chat. | [shot](shots/rosa-2-01-coach-says-no-drinks-logged.jpg) |
| major | Coach tab, second reply | When pressed, Coach said my habits and notes "aren't shared" with it, but didn't say where to change that or that a separate Ask feature exists. I only found it by poking around in Settings. | [shot](shots/rosa-2-02-habits-notes-not-shared.jpg) |
| major | Settings > Claude in your journal; logo menu on Today | "Ask your journal" is switched off by default and buried two levels down in Settings. Once it's on, the Ask screen is hidden behind the small logo with a down arrow in the top-left corner of Today. Nothing on Today or in the tab bar hints that you can ask questions. | none |
| minor | Coach tab, above each reply | Each Coach reply shows a price (e.g. "[cost]"). I don't know whether that's being charged to me. It's unsettling. | [shot](shots/rosa-2-01-coach-says-no-drinks-logged.jpg) |
| minor | Ask your journal, "Tags in the heaviest wine weeks" chart | On the tag chart the big headline showed the smallest bar ("Kids around, 5 times") instead of the biggest, and most bars have no label underneath. I had to tap each bar to learn that one was "Stressed, 64". | [shot](shots/rosa-2-04-tag-bars-unlabelled.jpg) |
| major | Ask your journal, list of notes under the follow-up answer | My day notes from the heavy weeks are listed, but every line is cut off with "...". Swiping sideways hides the dates and the notes are still cut off. Tapping a note does nothing, so I can't read what I actually wrote. | [shot](shots/rosa-2-05-notes-truncated.jpg) |
| minor | Ask your journal, Investigate link and its confirmation | Tapping "Investigate this question" with an empty box does nothing at all, with no message. It worked only after I typed a question. Then "Yes, investigate" needed two taps before it started. | none |
| minor | Ask your journal and Coach | The keyboard keeps popping up over the answer after each reply, and in Coach it was hard to get rid of because it covered the tab bar. | none |
| minor | Ask your journal follow-up vs Investigation result | The answers don't quite agree. The tag chart said "Couldn't sleep" was by far the most common tag in my heavy weeks, but the written Investigate answer never mentions sleep, only Stressed and Partner. One answer said 9.2 glasses a week in the heaviest weeks, the other 8.3. That makes me less sure which to trust. | [shot](shots/rosa-2-06-investigation-answer.jpg) |
| minor | Investigation charts; "Heaviest wine weeks" chart | Some labels read like a spreadsheet: "Pct heavy 17 / Pct other 19.8", dates like "2026-11-09". The first chart says "highest first" but the bars are in date order. | [shot](shots/rosa-2-07-pct-heavy-labels.jpg) |

## Confusing words

- Coach ("Changes your plan when you ask"): I don't have a training plan, so I wasn't sure what it's for
- Train is not set up yet
- Investigate (vs Ask: the difference isn't obvious until you try both)
- Claude / Claude Opus (who or what is that, from a normal person's view?)
- query / Show query / Claude is writing a query
- Counted on this device
- Claude's reading of figures counted on this device, not a finding
- Pct heavy / Pct other
- Insights, which tests it

## Suggestions

- When someone asks Coach a question about their journal, point them to Ask your journal (or answer it), instead of saying nothing is logged.
- Put Ask your journal somewhere visible on Today or in the tab bar, not only behind the logo menu, and consider having it on by default or offering to switch it on the first time someone asks.
- Let me tap a note in the results to read it in full, or show the full text wrapped instead of cut off.
- Label every bar on the tag chart, and make the headline show the biggest bar first.
- Make the Investigate answer cover the top tags from the step before (e.g. Couldn't sleep), or explain why it left them out, and keep the numbers consistent between answers.
- Use plain labels ("In heavy weeks 17% / Other weeks 20%") and friendly dates ("9 Nov").
- If "Investigate this question" needs a typed question, say so instead of doing nothing.
- Hide or explain the price shown on Coach replies.

## Possibly the test setup

- Red DEBUG ribbon in the corner (ignored, as instructed).
- The price shown on each Coach reply ([cost], [cost]) might be a debug or test display rather than something real users would see.
- The first tap on "Yes, investigate" and the first tap on the logo menu seemed lost. That may be simulator tap timing during animations rather than the app.

## Setup

Final screenshot shows Penchant (debug build) signed in on Today, Thu 17 Dec, with 9 entries on the dial, tiles for Coffee, Wine, Run and Social media, and a note; no sign-in screen. Odd: prepare.sh took about 10 minutes (it ran past the 600 s timeout, I waited for it to finish); the first Health-sheet swipe did not scroll, a retry with a longer duration worked.
