# Bev: Training (re-run with the coach answering)

**Persona:** Bev
**Patience:** low
**Goal:** Get a gentle, easy activity for today, given doctor's advice to exercise more and dislike of gyms.
**Outcome:** achieved
**Actions taken:** 14
**Simulator UAT pilot**

## Verdict

"It gave me a walk and a reminder without making me feel like a gym bunny, which is more than my GP managed. But what's that 35p-ish price tag doing on every message?"

Would keep using: Maybe. I'd use the Coach bit again for a nudge, as long as I'm sure I'm not paying per message and the walk shows up next to my wine on Today.

## Journey

1. Opened the app and saw my wine on a big clock, plus a wine trend. Down the bottom there was Training, Food and Coach. 'Training' sounded like the gym, so I didn't touch it, or the 'Add a training plan' link either.
2. Tapped Coach. It had a few ready-made buttons, but none of them said 'easy' or 'gentle', so I typed my own: doctor says exercise more, I hate gyms, something easy and gentle today?
3. Sent it. 'Your coach is writing...' came up and an answer arrived in a few seconds.
4. The answer started off saying training isn't set up so it can't put anything in my plan, which put me off a bit. Then it said go for a 20 to 30 minute walk at a chatting pace, or pace round the house if it's wet. That's what I wanted. It was long, though, and I had to scroll up to find the start because the keyboard was covering half the screen.
5. Noticed '[cost]' printed next to 'Your coach'. Worried I was paying per message.
6. It asked what kind of exercise I like, so I said walking, and asked it to remind me to walk today.
7. It said it set a reminder for 10:00 this morning and made a note that I prefer walking and hate gyms. There were little boxes with Undo buttons, one saying 'Check-in set for Thursday at 10:00' and one with the note.
8. Went back to Today to check, but the walk isn't on there. It's only my wine and 'Add a training plan'. I stopped there because I have my walk and a reminder.

## What worked

- Coach let me just type it how I'd say it. No forms and no menus to dig through.
- The suggestion was spot on for me: a gentle walk where I can still talk, and pacing round the house counts. No gym and no lecture.
- It remembered I hate gyms and like walking, and said so. I didn't have to fill anything in.
- Setting a reminder just by asking was easy, and the Undo button means I'm not stuck with it.
- The reply came quickly.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Coach chat, the label above each reply | A dollar amount ([cost], then [cost]) shows next to every coach reply. To me that looks like I'm being charged per message, and it nearly made me stop. | [shot](shots/bev-2-01-cost-on-coach-reply.jpg) |
| minor | Today screen after the coach set the reminder | I asked for the walk, but it doesn't show up on my Today screen. I can't see it there or tick it off, and the only thing on offer is 'Add a training plan', which sounds like a gym thing. | [shot](shots/bev-2-02-walk-not-on-today.jpg) |
| minor | Coach chat, first reply | The first reply opened with 'Training isn't set up for you yet, so I can't put a session in your plan', and later told me to 'set up Train'. That made it sound like I'd failed a step before getting anything. It was also a long reply to read. | none |
| minor | Coach chat after sending a message | The keyboard stays up after sending and covers half the screen, so I had to scroll and tap away to read the answer. | none |
| minor | Coach chat, box under the second reply | The coach said 'a reminder for 10:00 this morning' but the box says 'Check-in set for Thursday at 10:00'. Is it a reminder or a check-in? It made me wonder if it was the same thing. | none |

## Confusing words

- [cost] / [cost]
- Check-in
- Train (as in 'set up Train')
- Training plan
- Changes your plan when you ask (I don't have a plan)

## Suggestions

- Hide the dollar amounts from ordinary users, or make it clear they aren't being charged.
- When the coach suggests something for today, put it on the Today screen so I can see it and tick it off.
- Lead with the suggestion, not 'Training isn't set up'. Keep the first answer short.
- Add a ready-made button like 'Something easy today' on the Coach screen.
- Use one word, either reminder or check-in, not both.

## Possibly the test setup

- The clock says 03:56 in the morning, so a '10:00 this morning' reminder hasn't come due. I couldn't check whether the reminder actually arrives, and notifications may not work in this test setup anyway.
- The dollar amounts on coach replies might be a test-only display of running costs and not something real users would see.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with 1 Wine entry at 03:22 and a 30-day Trends chart (1.9 glasses a day); no sign-in screen. Prepare and Health seed both finished (SEED DONE, 60/60 days). The only oddity is the Debug banner, which is expected for a debug build.
