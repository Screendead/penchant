# Liam: Food

**Persona:** Liam
**Patience:** low
**Goal:** log food
**Outcome:** achieved
**Actions taken:** 2
**Simulator UAT:** 2

## Verdict

> "Plus, Takeaway, done. That's all I want from it, fair play."

Would keep using: Yes. Logging a takeaway takes two taps, so even I'd actually bother doing it.

## Journey

1. Opened the app. It showed today with a clock, a Takeaway card at 0 items and a Beer card at 1 pint.
2. Tapped the big black plus button at the bottom middle, the obvious thing to press.
3. A wheel popped up with Food, Takeaway (+1 item) and Beer (+1 pint), and a hint: 'Tap to log now · hold for amount and time'.
4. Tapped Takeaway. The wheel closed, the Takeaway card went to 1 item, an orange dot appeared on the clock at 02:13, and a black bar at the bottom said 'Logged 1 item of Takeaway at 02:13' with an Undo button and options 'What was going on?' and 'Add food'.
5. I ignored the extra options. It was logged, so I stopped.

## What worked

- Two taps and it was logged: plus, then Takeaway. Couldn't be quicker.
- The plus button is huge and right in the middle, so you can't miss it.
- The wheel is big and colourful, and Takeaway is clearly labelled with what it adds (+1 item).
- The confirmation bar said exactly what got logged and when, and had an Undo in case I hit the wrong thing.
- The extra prompts ('What was going on?', 'Add food') are optional and don't get in the way.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| minor | Today screen, clock face, right after logging | After logging, the time labels on the clock ('02:00' for the beer and '02:13' for the takeaway) are drawn on top of each other, so they're hard to read. It didn't stop me, it just looks messy. | [liam-01](shots/liam-01-overlapping-time-labels.jpg) |

## Confusing words

None.

## Suggestions

- Space out or hide time labels on the clock when two entries are close together, so they don't overlap.

## Possibly the test setup

None.

## Setup

Penchant is signed in on Today (Thu 17 Dec, 02:13) with a Beer entry (1 pint), a Takeaway tile (0 items), a Takeaway trends chart and the bottom tab bar, with no sign-in screen; prepare.sh and seed-health.sh both finished (SEED DONE), and the only oddity is that Today has just 1 entry for today, which is plausible since it is 02:13.
