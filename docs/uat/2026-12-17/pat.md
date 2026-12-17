# Pat: Account and privacy

- **Persona:** Pat
- **Patience:** low
- **Goal:** Stop the reminders buzzing the phone
- **Outcome:** partly
- **Actions taken:** 8
- **Simulator UAT pilot:** yes

## Verdict

"Found the reminders in two taps, but they were all off already, and the settings page still says nine o'clock. So what's buzzing me?"

Would keep using: Probably yes for the whisky log, since it was all still there. But if the buzzing keeps up I'd just delete the app rather than go digging.

## Journey

1. Opened the phone and saw today's screen: one dram of whisky logged, and a 30-day chart.
2. Tapped the gear in the top right corner because that's where settings usually are. It took a moment to open.
3. Settings had a 'Reminder 21:00' line under Habits. That looked like what was bothering me, so I tapped it.
4. The Reminder page has four switches: Daily reminder, Weekly review, Ask about heavy days, Random check-ins. Every one of them was already off. A grey note under them says notifications are off for Penchant in the phone's own settings.
5. Scrolled down to make sure there wasn't another switch further down. There wasn't. All off.
6. Went back. The Settings page still says 'Reminder 21:00', as if it's on.
7. Went back to Today. My whisky log and the chart are all still there, so nothing was lost.
8. Stopped there. The app says everything is off, so I don't know what else I could switch off. If the phone is still buzzing, the app gave me nothing more to try.

## What worked

- Easy to find: gear, then 'Reminder', two taps and I was looking at the switches.
- All the reminder switches are on one page with plain names, and each has a short line saying what it does.
- It tells me plainly when notifications are off at the phone level.
- My whisky log wasn't touched. Nothing on the reminder page looked like it would delete anything.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| minor | Settings, Habits section, Reminder line | The Settings page shows 'Reminder 21:00' even though the daily reminder is switched off. It looks like it's still on and coming at nine o'clock. It should say 'Off'. | none |
| major | Settings > Reminder page | Every reminder switch was already off, so the app gave me no way to make the buzzing stop. If it really is this app buzzing me, I can't tell from the app why or what else to turn off. | [shot](shots/pat-01-all-switches-already-off.jpg) |
| minor | Gear button on the Today screen | The Settings button took a second tap's worth of waiting. Nothing happened at first, then it opened. | none |

## Confusing words

- Ask about heavy days
- Random check-ins

## Suggestions

- Show 'Off' next to Reminder on the Settings page when the daily reminder is off, not the time.
- Put one 'Turn off all reminders' switch at the top of the Reminder page.

## Possibly the test setup

- Notifications for Penchant were already off at the phone level, and all the in-app reminder switches were already off before I touched anything. The test setup may never have started with reminders on, so I couldn't test actually turning them off.
- No notifications showed up during the test, so I couldn't check whether any buzzing had stopped.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with 1 entry, a Whisky tile and a 30-day Whisky trend, no sign-in screen; prepare.sh and seed-health.sh (SEED DONE) both succeeded on the first attempt. It is a debug build, so the DEBUG ribbon shows.
