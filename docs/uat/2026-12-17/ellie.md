# Ellie: Mood

**Persona:** Ellie
**Patience:** medium
**Goal:** Log how I feel and look back over it.
**Outcome:** partly
**Actions taken:** 30
**Simulator UAT:** 2

## Verdict

> "Logging how I felt was lovely and quick. But when I went to look back, half the doors were painted on."

Would keep using: Yes for the daily check-in. It's the nicest mood logger I've tried. For looking back I'd only get something from "Before your habits" and the Journal until the other views are actually built.

## Journey

1. Opened the app on the Today screen. Saw my earlier moods from tonight (Calm, Tired) in a row under the clock.
2. Tapped the big + button. A five-sided menu came up with Food, Coffee, Wine, Water and Mood. Tapped Mood.
3. Got a "How do you feel?" wheel with families like Fear, Joy and Sadness. It said "Touch where you are. Lifting saves." I tapped the middle of the Fear wedge.
4. It saved straight away ("Saved: Fear, quite" with Undo) and stayed open, which I was glad about. It offered "Anxious" as a word, so I picked that, then tagged it "Work".
5. Tapped the note box. The iPhone keyboard tip popped up first, which I dismissed. Then I typed: "Big presentation tomorrow and I still haven't finished the slides. Can't switch off." Tapped Done.
6. Back on Today, "01:20 Anxious" was in the mood row. The middle of the clock still said "9 entries", the same as before.
7. Tapped the little arrow at the end of the mood row and got a Mood page: this week's coloured drops, a Journal link, "More views", and a "Last 30 days" section.
8. The 30-day section is a dot chart (pleasant/unpleasant against energy). The dots have no names and nothing happened when I tapped them. There's a caption, but I still couldn't tell which feeling was which.
9. Below that, "Before your habits" was the most useful part. Before wine I'd felt Anxious 2 times and Stressed once. That stood out to me.
10. Tried Calendar ("Two months at a glance"). It just says "Coming in a later build".
11. Tried "Your notes". Also "Coming in a later build", with a link to the Journal.
12. The Journal works. It showed my new note at the top with older ones below. I searched "anxious" and only got today's entry, even though the mood page said I'd felt anxious more than once.
13. Tried "Before and after". Also "Coming in a later build". I stopped there.

## What worked

- Logging a mood was quick and gentle: + then Mood, tap the wheel, pick "Anxious", tag Work, write a note. Under a minute.
- It saved the moment I touched the wheel and showed Undo, but didn't close on me, so I could still add a word, a tag and a note.
- The suggested words for Fear ("Stressed", "Anxious") were exactly what I'd have said.
- The note prompt "What was going on? For you to read later." felt kind, not clinical.
- My new mood showed up right away on Today, on the Mood page and in the Journal.
- "Before your habits" actually showed me something: I'm often anxious or stressed before I have wine. I liked that it says plainly it's only counting, not saying one caused the other.
- The Journal search is handy and easy to find.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Mood page > More views > Calendar / Before and after / Your notes | Three of the four "More views" on the Mood page (Calendar, Before and after, Your notes) only say "Coming in a later build". They look like real options and sound like exactly what I wanted for looking back over two weeks, so tapping each one and hitting an empty page was disheartening. | [shots/ellie-02-calendar-coming-later.jpg](shots/ellie-02-calendar-coming-later.jpg) |
| major | Mood page > Before and after | Before and after is another unfinished page. This is the one that sounded most like "see if anything stands out". | [shots/ellie-05-before-after-coming-later.jpg](shots/ellie-05-before-after-coming-later.jpg) |
| minor | Mood page > Your notes | Your notes is unfinished too, though at least it sends you on to the Journal. | [shots/ellie-03-your-notes-coming-later.jpg](shots/ellie-03-your-notes-coming-later.jpg) |
| major | Mood page > The last 30 days chart | The "last 30 days" dot chart has no labels on the dots, and tapping a dot does nothing. I could see clumps but couldn't tell which feeling each clump was without matching colours myself. | [shots/ellie-01-unlabelled-dot-chart.jpg](shots/ellie-01-unlabelled-dot-chart.jpg) |
| minor | Journal search | The search box says "Search your notes and feelings", but searching "anxious" only found today's entry, even though the mood page counted anxious feelings before water and wine. It seems moods without a note don't show up, so the search doesn't really search feelings. | [shots/ellie-04-search-anxious-one-result.jpg](shots/ellie-04-search-anxious-one-result.jpg) |
| minor | Mood page > This week, and the habit lists | The coloured drops for this week have no key. And the olive drops (Proud, Excited) and green drops (Anxious, Stressed) look almost the same, so I can't read good days from bad days at a glance. | none |
| minor | Today screen, centre of the clock | After I logged my mood, the middle of the clock on Today still said "9 entries". My mood didn't seem to count, which made me wonder for a second whether it had saved. | none |

## Confusing words

- "Lifting saves"
- "Out is stronger"
- "+ Mixed"
- "Before 13 of 109 entries"
- "Today overall vs Right now"
- "Can't say"

## Suggestions

- Hide or clearly mark the "Coming in a later build" views so they don't look like working options. Or put the one working thing, "Before your habits", at the top of More views.
- Put names on the 30-day dot chart, or let me tap a dot to see the feeling and how many times.
- Add a colour key for the drops, and make the "pleasant" and "unpleasant" greens easier to tell apart.
- Let the Journal search find moods even when they have no note, or change the placeholder so it doesn't promise "feelings".
- Give a simple two-week summary in plain words, like "You felt anxious 4 times, mostly about work, mostly in the evening".

## Possibly the test setup

- The "Speed up your typing by sliding your finger" pop-up when I first tapped the note box is the iPhone keyboard's own first-time tip, not the app.
- My first tap on "Month in review" seemed to do nothing. It came right after going back from Calendar, so the tap may have landed mid-transition on the simulator. I didn't retry it.

## Setup

Penchant (debug build) is signed in and showing Today for Thu 17 Dec with 9 entries on the dial, Coffee 2, Wine 1 and Water 6 tiles, two mood marks and the Trends strip; no sign-in screen. prepare.sh and seed-health.sh both finished (SEED DONE) and the Health permission was granted, with nothing odd.
