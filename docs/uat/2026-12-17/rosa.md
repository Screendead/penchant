# Rosa: Claude features

**Persona:** Rosa
**Patience:** high
**Goal:** Ask her journal questions in plain English and get useful answers about her wine habit and her notes.
**Outcome:** Achieved
**Actions taken:** 68
**Simulator UAT:** 3

## Verdict

"Once I found it, it actually told me my heaviest wine weeks were my most stressed ones, which is true. But I had to dig for the button, half my questions got chopped, and I still couldn't read my own notes in full."

Would keep using: Yes, probably. The answers were real and useful, and the manager search was great. But I'd want it easier to find, questions sent whole, and notes I can read in full. As it is, I'd use it now and then rather than every week.

## Journey

1. Opened the app on Today: a clock dial, habit cards for Coffee, Wine, Run and Social media, a note and a Trends card. I couldn't see anywhere to ask a question.
2. Tapped Coach in the bottom bar because it looked like a chat. The first tap did nothing. The second opened a card saying 'Your coach is off / can't be reached from this build', with a very long paragraph about what gets sent.
3. Tapped 'Coach settings' on that card. It opened a nearly empty page that only said 'Train is not set up yet.' A dead end, so I went back.
4. Tapped the gear on the Coach page (the first tap didn't register) and got the main Settings. Under 'Claude' I found 'Claude in your journal – Notes, Ask, Letter, Say it'.
5. Inside, 'Ask your journal' was switched off. I turned it on. A pop-up explained that only my question and habit names leave the phone and my notes stay on it. I tapped Turn on.
6. Also turned on 'Investigate'. Its pop-up said my note text is never sent to Claude, which worried me a bit, because my notes are where 'what was going on' lives.
7. Went back and still couldn't find an Ask box. I checked Coach again, then Today, then opened the Trends panel (nice charts, but no ask box) and scrolled its chips sideways.
8. Finally tapped the little coloured logo at the top left of Today. A small menu appeared with Insights, Search and 'Ask your journal'. That's where it was hiding.
9. Asked 'Which weeks did I drink the most wine?'. A pretty dotted animation ran with 'Claude is writing a query', then I got a bar chart of my ten heaviest wine weeks. Tapping a bar showed its week and number of glasses. Good.
10. The keyboard covered the answer and wouldn't go away when I scrolled. I had to tap an empty spot.
11. Asked a follow-up: 'What was going on in those weeks? What did I write in my notes?'. The app sent only 'What was going on in those'. The rest stayed in the box, and the answer flashed up with yellow double underlines for a moment.
12. That answer showed my top tags in those weeks (Stressed, then Partner), which helped. But 'Notes from those weeks' said 'No rows'.
13. Deleting the leftover text was fiddly: select-all didn't work and I had to backspace a lot.
14. Asked 'Show my day notes from those weeks' and got a table of my own day notes by date. Every note was cut off at the edge. Tapping and long-pressing did nothing. Sliding sideways cut the dates down to one digit, and the notes still ended in '…'.
15. Typed 'What was going on in the weeks I drank the most?' and pressed 'Investigate this question'. I confirmed, then watched 'Step 1 of at most 6' with a timer for about 40 seconds.
16. Got a proper written answer: in my heaviest weeks about half my wine was tagged Stressed against under a third in other weeks, more days tagged 'Couldn't sleep', more drinking on Mondays and Saturdays, and other habits about the same. It came with supporting charts and tables.
17. Noticed the paragraph mixes 'weeks with 9 or more glasses' (34 stressed entries) with 'the five heaviest weeks' (a table says 29). That confused me.
18. Asked 'How many days did I mention my manager?'. Again only 'How many days' was sent the first time. I pressed Ask again and it searched my notes: 27 days. But the new answer was buried in the middle of the page under the investigation, not at the top.

## What worked

- Once I found it, Ask your journal really does answer plain-English questions. 'Which weeks did I drink the most wine?' gave me a clear chart straight away.
- The Investigate answer was a real answer in sentences: stress and bad sleep in my heavy weeks, and that the other habits weren't different. That's what I wanted to know.
- Follow-ups remember what 'those weeks' means. I didn't have to repeat myself.
- The privacy pop-ups are honest and clear that my notes stay on my phone. That made me comfortable switching it on.
- The waiting screen is lovely to look at. The 'Step 1 of at most 6' and the timer told me it was working and roughly how long it would take.
- Tapping a bar to see its week and glasses works nicely, and there's a link to open that week in Today.
- Searching my own notes for 'manager' and getting a count (27 days) felt like magic.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
|---|---|---|---|
| major | Coach tab | The Coach tab, the obvious place to talk to the app, just says the coach is off for this build and shows a wall of small print. Nothing there points to Ask your journal. | [rosa-01-coach-off](shots/rosa-01-coach-off.jpg) |
| minor | Coach tab > Coach settings | The 'Coach settings' button on that card opens a page that only says 'Train is not set up yet.' A dead end. | [rosa-02-coach-settings-train-not-set-up](shots/rosa-02-coach-settings-train-not-set-up.jpg) |
| major | Settings > Claude in your journal, and the logo menu on Today | Ask your journal is off by default and buried two levels deep in Settings. Even after switching it on, I had to hunt again to find where to use it. The entry point is hidden behind the small logo at the top left of Today, which I'd never have guessed was a menu. | none |
| major | Ask your journal, follow-up box | My question got chopped twice. Only 'What was going on in those' and 'How many days' were sent, while the rest of my words stayed in the box. I got an answer to half a question. (Both times I pressed Ask straight after typing.) | [rosa-03-question-cut-off-yellow-underlines](shots/rosa-03-question-cut-off-yellow-underlines.jpg) |
| minor | Ask your journal answer card | The first answer briefly showed with ugly yellow double underlines under all the text, as if the page had broken. | [rosa-03-question-cut-off-yellow-underlines](shots/rosa-03-question-cut-off-yellow-underlines.jpg) |
| major | Ask your journal answer | 'Notes from those weeks: No rows'. I write notes most days, and it only looked at notes on wine entries. 'No rows' means nothing to me. | [rosa-04-notes-no-rows](shots/rosa-04-notes-no-rows.jpg) |
| major | Ask your journal, day notes table | The day notes table cuts every note off at the edge. Tapping and long-pressing do nothing. Sliding sideways hides the dates and the notes still end in '…'. I couldn't read a single whole note. | [rosa-05-notes-table-cut-off](shots/rosa-05-notes-table-cut-off.jpg) |
| minor | Ask your journal | The keyboard covered the answer and didn't go away when I scrolled. I had to tap an empty spot to dismiss it. | none |
| minor | Ask your journal input box | Clearing the box was fiddly: select-all didn't work and I had to delete the text a letter at a time. | none |
| minor | Investigation result | The written investigation mixes two different groups of weeks ('9 or more glasses' and 'five heaviest weeks'), and the numbers don't match the table below (34 vs 29 stressed entries). It made me doubt the figures. It's also very number-heavy, with percentages to one decimal place. | [rosa-06-liked-investigation-answer](shots/rosa-06-liked-investigation-answer.jpg) |
| major | Investigate | The investigation can't read what I actually wrote. It can say I was 'Stressed' but not that my manager kept changing the brief, even though Ask can search notes on the phone. So the 'what was going on' part still needed me to dig through the cut-off table. | none |
| minor | Ask your journal page order | New answers don't appear at the top. The investigation stays pinned there, and my newest answer was halfway down the page. I thought it hadn't worked. | [rosa-08-newest-answer-buried](shots/rosa-08-newest-answer-buried.jpg) |
| minor | Bottom bar and gear button | Some first taps did nothing (the Coach tab, the gear) and I had to tap twice. | none |

## Confusing words

- database query
- Claude is writing a query
- Show query
- No rows
- Counted on this device
- Claude's reading of figures counted on this device, not a finding
- Area label
- Investigate (vs Ask: what's the difference?)
- Train is not set up yet
- this build
- w/c
- urge ratings
- Test it in Insights

## Suggestions

- Put 'Ask your journal' somewhere obvious, like its own tab, a box on Today, or the Coach tab while the coach is off. Don't hide it behind the logo.
- When I tap Ask with the feature switched off, offer to turn it on right there, rather than making me find it in Settings.
- Let me tap a note in the table to read it in full, or wrap the text so whole notes show.
- When I ask about 'notes', include day notes, not just notes on wine entries. Replace 'No rows' with something like 'No notes found on wine entries in those weeks.'
- Let the written answer use what my notes say (counted on the phone, as with the manager search), so it can tell me what was going on in my own words.
- Keep one definition of 'heaviest weeks' within an answer, and round the percentages.
- Put the newest answer at the top, or scroll to it automatically.
- Use plain words instead of 'query', 'rows' and 'area label'.

## Possibly the test setup

- The Coach being 'off / can't be reached from this build' is probably a test build setting, not the real app.
- The chopped questions happened only when I pressed Ask right after typing. The automated typing may still have been arriving, so a real person typing slower might not see it. When I paused before pressing Ask, the full question went through.
- First taps that didn't register (Coach tab, gear) may be the simulator rather than the app.
- Select-all in the text box may be a simulator keyboard limitation.
- Ignored the red DEBUG ribbon as instructed.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with 9 entries, habit tiles (Coffee, Wine, Run, Social media), a note and the Trends card, and no sign-in screen. Health access was granted and SEED DONE printed. Odd: prepare.sh took about 17 minutes, partly because a parallel prepare for another device ran at the same time. The app is a DEBUG build.
