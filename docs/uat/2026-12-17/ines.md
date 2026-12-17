# Ines: Mood

**Persona:** Ines
**Patience:** low
**Goal:** not recorded in the session result
**Outcome:** achieved
**Actions taken:** 4
**Simulator UAT:** 3

## Verdict

"Honestly, that was quicker than I thought. Plus, Mood, tap, done. I might actually keep doing this."

Would keep using: Probably yes for quick moods, since it took four taps and saved straight away. The wheel is busier than I need, but it doesn't get in the way.

## Journey

1. Opened the app and landed on Today, a big clock face with my coffees on it. The big black plus at the bottom was the obvious thing to press.
2. Tapped the plus. Four big diamond buttons popped up: Food, Wine, Coffee, Mood. A hint said tap to log now, hold for amount and time. Easy.
3. Tapped Mood. A 'How do you feel?' sheet came up with a colourful wheel (Joy, Love, Flat, Sadness and so on) and a line saying touch where you are, lifting saves. There were optional bits below (a word, what it's about, a note) but I didn't need them.
4. Tapped Flat, about halfway out. It saved straight away and showed 'Saved: Flat, quite' with an Undo button. It also offered 'Tired' as a word, which I skipped.
5. Tapped Done. Back on Today, '02:09 Flat' now shows under the clock next to an earlier 'Proud' entry, with a little marker on the clock. Finished in four taps, well under a minute.

## What worked

- Four taps from opening the app to a saved mood. The plus button is exactly where my thumb goes.
- It saves as soon as I lift my finger, and the 'Saved' bar with Undo told me it worked without making me press anything else.
- All the extra stuff (words, topics, a note) is clearly marked optional, so I could skip it without feeling I was doing it wrong.
- Wine and coffee sit right next to Mood on the same plus menu, which suits how I'd actually use this.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| minor | How do you feel? sheet | The mood sheet is a lot to look at the first time: a big wheel, rings, 'Out is stronger', then three sections underneath. I only got past it because 'Touch where you are' told me what to do. I didn't really get what the rings meant until after I'd tapped, when it said 'quite' and '3/5'. | none |
| minor | Today screen, clock face near the top | On the Today clock, the time labels (01:14, 01:05) are printed on top of the coffee dots, so they're a bit hard to read. | [shot](shots/ines-01-mood-logged.jpg) |

## Confusing words

- Out is stronger
- + Mixed
- Today overall vs Right now (I didn't need it, but I wasn't sure which one I was supposed to pick)
- Can't say

## Suggestions

- Maybe show a smaller, simpler mood picker by default the first time and keep the wheel detail for people who want it.
- Move the time labels on the clock off the dots so they don't overlap.

## Possibly the test setup

None reported.

## Setup

Final screenshot shows Penchant signed in on Today (Thu 17 Dec) with the day dial, 2 entries (coffee), Wine and Coffee tiles and a 30-day Trends card, no sign-in screen. Debug banner is visible, and the dial's two entry labels (01:14, 01:05) overlap slightly. prepare.sh and seed-health (SEED DONE) both succeeded on the first try.
