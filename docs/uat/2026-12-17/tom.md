# Tom: Logging and Today

**Persona:** Tom
**Patience:** low
**Goal:** Note a craving he beat without logging a cigarette, and set up check-in nudges during the day.
**Outcome:** partly
**Actions taken:** 14
**Simulator UAT pilot:** yes

## Verdict

"Getting nudged was easy, fair enough. But I beat a craving and there was nowhere to put it down without it saying I'd had a fag, and that's the bit I'm proud of."

Would keep using: Maybe. I'd keep it for the check-ins and for counting, but if it can't record the times I said no, it only shows my failures, and that won't keep me going.

## Journey

1. Opened the app and saw today's clock with my cigarettes (4), beer and gum. Tapped the big plus button at the bottom.
2. A diamond with Food, Cigarettes, Beer and Nicotine gum came up. It said tap to log now, hold for amount and time. Tapping Cigarettes would put down a cigarette I didn't smoke, so I held it down.
3. Got a Cigarettes page with a number set to 1, a clock, "How strong was the urge?" 1 to 5, a note box, and a big "Log 1 item" button. The urge question was close to what I wanted, but the button would still log a cigarette.
4. Tapped the minus to get it to 0. Nothing happened, it stayed at 1.
5. Tried "What was going on?" in case there was an "I didn't smoke" choice. Got a long list of tags (Feeling, Body, Place, Cue and so on). Nothing about resisting. Too much to read. Pressed Done and closed it with the X. Checked the home screen: still 4 cigarettes, so nothing was logged by mistake. I gave up on noting the craving.
6. For the nudges I tapped the gear at the top right. Settings had "Reminder - Off" under Habits, which was easy to spot.
7. The Reminder page had four switches. "Random check-ins" from 09:00 sounded right. Switched it on and the phone asked about notifications. I said Allow.
8. Scrolled down and read that it asks "Any urge right now?" three times a day between 9:00 and 21:00. That's what I wanted. Stopped there.

## What worked

- The plus button is big and obvious, and the four choices come up straight away with my own habits on them.
- The "How strong was the urge?" 1 to 5 buttons are a good idea and easy to understand.
- Reminders were easy to find: gear, then "Reminder", and it said "Off" so I knew it wasn't on yet.
- Random check-ins do exactly what I wanted: a few quiet nudges during the day asking about urges. Turning it on was one switch and one Allow.
- Nothing got logged by accident when I backed out.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| blocker | Plus button > hold Cigarettes > the logging page (count, urge 1-5, "Log 1 item" button) | I wanted to note a craving I beat, but there's no way to do it. The only way to note an urge is on a page that also logs a cigarette, and the count won't go below 1. Minus does nothing. I didn't want it to look like I smoked, so I gave up. This was half of why I opened the app. | [shots/tom-01-cant-log-zero-cigarettes.jpg](shots/tom-01-cant-log-zero-cigarettes.jpg) |
| major | Cigarettes logging page > "What was going on?" | I hoped "What was going on?" would have a "didn't smoke" or "resisted" choice. It's a long list of categories with nothing like that. Too much to read for someone like me. | [shots/tom-02-no-resisted-option-in-tags.jpg](shots/tom-02-no-resisted-option-in-tags.jpg) |
| minor | Plus button menu | I only found the urge question and the extra options by holding the button down. The little hint helped, but I nearly just tapped, and that would have logged a cigarette I never had. | none |
| minor | Settings > Reminder | The Reminder page has four switches, each with a paragraph under it. I had to read a fair bit to work out which one meant "check on me during the day". "Ask about heavy days" and the long text under it confused me. | none |

## Confusing words

- items (for cigarettes)
- Ask about heavy days
- nine in ten of your days with it in the last 90
- sealed in your journal
- Training plan
- Claude in your journal

## Suggestions

- Add a plain "Had a craving, didn't smoke" button, either in the plus menu or on the Cigarettes page, so I can log an urge with no cigarette.
- Let the count go to 0 so the urge rating can be saved on its own.
- Put the "check on me during the day" reminder somewhere I'd see it without going into settings, maybe offer it after I log something.
- Cut down the text under each reminder switch.

## Possibly the test setup

- Notifications were allowed but I didn't wait for a check-in to arrive, so I don't know if they actually come on this test phone.
- My first scroll on the Reminder page did nothing and the second one worked. Could be the simulator swipe and not the app.

## Setup

Final screenshot: Penchant signed in on Today (Thu 17 Dec, 9 entries on the dial, Cigarettes 4, Nicotine gum 5, Beer 0, Trends 30-day chart), no sign-in screen; prepare.sh took about 19 min (slow, first call timed out into background) and another session was concurrently preparing persona raj on a different simulator.
