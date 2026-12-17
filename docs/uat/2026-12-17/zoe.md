# Zoe: Claude features

**Persona:** Zoe
**Patience:** low
**Goal:** Log coffee and cigarettes by typing or saying what she did, rather than tapping
**Outcome:** gave up
**Actions taken:** 17
**Simulator UAT:** 3

## Verdict

"I typed exactly what I did today and it just said something went wrong, twice. So back to tapping buttons I guess, or not."

Would keep using: Maybe, just for the one-tap + buttons. The type-it-in thing I actually wanted didn't work, so I wouldn't bother with it again unless someone told me it's fixed and it actually logs my coffee and cigs.

## Journey

1. Opened the app on Today. Saw the clock thing with 17 entries, plus Coffee 3, Cigarettes 5 and Social media 364 min. No place to type anything.
2. Tapped the big + because that's where you add stuff. It opened a diamond with four buttons (Food, Coffee, Social media, Cigarettes) and a hint saying tap to log now, hold for amount and time. Still all tapping, no place to type.
3. Tried to close it with the X. It didn't close the first time, or at least it looked like it stayed open. Tapping the blurry background got me out. Entries stayed at 17, so nothing got logged by accident.
4. Tapped Coach because the speech bubble looked like a chat. The first tap did nothing and the second one opened it.
5. Coach is all about training ('Changes your plan when you ask', 'I can't train on Friday', 'I want to get stronger'). It isn't really meant for my stuff, but there's a 'Tell your coach' box, so I typed it in anyway: 'had 2 coffees this morning, smoked 3 cigs and was on tiktok like an hour'.
6. The screen took a while to show my text, and there was an extra 'x' on the end that I had to delete. Then I hit send.
7. Got a red box: 'Your coach didn't answer. Something went wrong. Try again.' My message said NOT SENT.
8. Tapped 'Try again'. Same error. Pressed return to get rid of the keyboard and it just made a new line in the box.
9. Gave up. Two tries, didn't work, and I still don't know if this chat would even log coffee or cigarettes if it did work.

## What worked

- The Today screen shows my coffee, cigarettes and social media totals straight away. Easy to read.
- The + diamond is quick if I'm OK with tapping. One tap logs a coffee or a cig.
- There IS a text box in Coach with a Talk (voice) button, which is what I actually want. Nice idea.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | + button on Today, and the Coach tab | No obvious way to just type or say what I did. The + button only gives me tap buttons. The only text box I could find is inside Coach, which says it's for training plans, so I wasn't sure it would log coffee or cigarettes at all. | [shot](shots/zoe-01-plus-only-buttons.jpg) |
| blocker | Coach tab after sending a message | Sent my message to Coach and got "Your coach didn't answer. Something went wrong. Try again." and NOT SENT. Try again failed too. The error doesn't say what's wrong or what I can do about it. | [shot](shots/zoe-02-coach-didnt-answer.jpg) |
| minor | + menu close button, Coach tab, Coach text box | Taps felt laggy or got ignored. The X on the + menu didn't close it, my first tap on Coach did nothing, and the text box looked empty after I typed until I tapped it again. | none |
| minor | Coach text box | Pressing return in the Coach box adds a new line. It doesn't send and doesn't hide the keyboard, and there was no other obvious way to get rid of the keyboard. | none |

## Confusing words

- Coach (sounds like a gym thing, not somewhere to log coffee or cigarettes)
- Changes your plan when you ask (what plan? I don't have one)
- NOT SENT
- Add a training plan

## Suggestions

- Put a 'type or say what you did' box right on Today or in the + menu, not hidden in a training coach.
- If Coach is meant to log habits too, say so (e.g. 'Tell me what you had today'), and show what it logged.
- When sending fails, say why (offline? service down?) and maybe still pick out the coffees and cigs from what I typed.
- Make return send the message, or give an easy way to hide the keyboard.

## Possibly the test setup

- The Coach error ('Your coach didn't answer. Something went wrong.') probably means the test build can't reach the AI or chat service (no network, or a backend or emulator missing). It may not be an app bug, but the error message is still vague.
- Lagging taps and a screen slow to update (typed text not showing, X not closing at first) could be the simulator being slow rather than the app.
- The stray 'x' at the end of my typed text was probably the simulator keyboard or autocorrect, not the app.

## Setup

Penchant is signed in on Today, 01:56 Thu 17 Dec, with 17 entries on the dial, tiles for Coffee 3, Cigarettes 5 and Social media 364, a 30-day coffee trend, and no sign-in screen. Nothing odd; the app is a DEBUG build.
