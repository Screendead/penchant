# Kev: Logging and Today

- **Persona:** Kev
- **Patience:** low
- **Goal:** not stated in the session record
- **Outcome:** achieved
- **Actions taken:** 7
- **Simulator UAT pilot:** yes

## Verdict

"Tapped the vape box and got nowhere, but the plus button does it in one tap, so fine, it can stay for now."

Would keep using: Probably, but only because logging through the plus is one tap. If it had taken more than that I'd have deleted it. If the Vape card had been another dead end with no plus to fall back on, it would be gone.

## Journey

1. Opened the app. The home screen had a big clock and two cards, 'Energy drinks 0 cans' and 'Vape 0 puffs'.
2. Tapped the Vape card because I figured that's how you add one. It opened a Vape page saying 'Nothing logged for this habit yet', with only back, an archive-looking box and a pencil. There was no add or plus button, so I couldn't log anything from there.
3. Went back and pressed the big black plus at the bottom. The first press didn't seem to do anything (I'd only just come back from the Vape page). Pressed it again.
4. A wheel popped up with Food, Energy drinks (+1 can) and Vape (+1 puff), and a hint saying tap to log now, hold for amount and time.
5. Tapped Vape. It closed right away and said 'Logged 1 puff of Vape at 02:11' with an Undo button. The Vape card now said 1 puff and a red dot showed up on the clock.
6. It also asked 'What was going on?'. Ignored that. Done.

## What worked

- Once I found the plus, logging took one tap. Plus, Vape, done. That's about all the effort I'll put in.
- The wheel is big, coloured and easy to read, and it only showed my stuff (vape, energy drinks).
- The 'Logged 1 puff' message with Undo made it clear it worked, and the Vape card changed straight away.
- It didn't make me fill in a form or answer the 'what was going on' question.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
|---|---|---|---|
| major | Home screen Vape card, then the Vape detail page | I tapped the Vape card first because that seemed obvious. It opened a page about vaping with no way to log one, just 'Nothing logged for this habit yet'. Felt like a dead end and wasted a go. | [shot](shots/kev-01-vape-page-no-log-button.jpg) |
| minor | Big plus button on the home screen, just after going back | The first time I pressed the plus right after coming back from the Vape page, nothing happened. I had to press it again. | none |
| minor | Vape slice on the plus wheel ('+1 puff') | It logs '1 puff', but I had a vape, not one puff. Not sure if I'm meant to tap it loads of times. I'm not counting puffs. | none |

## Confusing words

- puffs (I don't count puffs, I just had a vape)
- What was going on?
- habit

## Suggestions

- Let me log straight from the Vape card, with a tap or a +1 on the card, or at least put a log button on the Vape page.
- Let vape be counted as 'sessions' or 'a vape' instead of puffs, or let me choose.

## Possibly the test setup

- The first plus press after going back from the Vape page may have been missed because the screen was still animating back, or because of how the test taps get sent, not the app itself.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with Energy drinks and Vape tiles and a 30-day Trends chart; the Health seed finished (SEED DONE). Today shows no entries yet ("A clear day so far", 0 cans, 0 puffs), which is expected, since the persona's 8 entries are earlier days and appear in the trend. There is a DEBUG banner and a "Add a training plan" prompt.
