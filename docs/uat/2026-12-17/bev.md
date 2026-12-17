# Bev: Training

**Persona:** Bev, a beginner who wants something easy and gentle; not a gym person; her doctor has told her to exercise more.
**Patience:** low
**Goal:** Find something easy and gentle to do today.
**Outcome:** Achieved. She reached a 10-minute breathing and stretch session and started its timer.
**Actions taken:** 27
**Simulator UAT:** 2

## Verdict

"The coach wouldn't talk to me, but once I found it, ten minutes of breathing and stretching is something even I can manage."

Would keep using: Maybe. A 10-minute "very easy" stretch is the right size for me, and I'd open the app if it said so the minute I opened it. But if the coach keeps saying "something went wrong", or it starts asking me for 45 minutes, I'll be back to just logging the wine.

## Journey

1. Opened the app and landed on Today. There's a big clock with my one glass of wine on it and a wine trend. Down the bottom it says "Training", which sounds like the gym, and "Coach", which sounds like someone who'll just tell me what to do.
2. Tapped Coach. The ready-made buttons were things like "I can't train on Friday" and "I want to get stronger", none of which is me, so I typed: my doctor says I should exercise more, I hate gyms, something easy and gentle today?
3. I pressed send and got a pink box: "Your coach didn't answer. Something went wrong. Try again." My message was marked NOT SENT. I pressed Try again and got the same thing.
4. Gave up on the coach. Remembered the Today screen said "Add a training plan", so I went back and tapped it. It took me to Training: "Training that fits you", with little stick-figure drawings and a big pink "Set up your training" button. One of the figures was walking, which made me willing to try.
5. That was 7 steps of questions. Year of birth was easy, though my first tap on Continue only closed the keyboard because the button jumped down the screen. Then where I train: Home was already picked and it said having no equipment is fine. Good. Then cardio: Walking was already picked. Days: Mon, Wed and Fri were picked, and I left them. Length: it started at 45 minutes, which is far too much, so I tapped minus five times to get it to 20. Starting level: I picked "Starting from little".
6. Step 7 asked if the coach should run my plan, with a huge block of small print under it. I didn't read it. "Not now" was already ticked, so I pressed Start training and said Don't Allow to notifications.
7. I got a week plan, and every day says "Breathe and stretch, 10 min". Today, Thursday, is highlighted. Odd that Monday to Wednesday already said "Not logged" when I'd only just signed up.
8. Tapped today's session. It says 10 minutes and "It should feel very easy", with a list of 8 gentle moves like shoulder rolls and arm circles. Pressed Start session, got another screen with another Start button, pressed that.
9. The timer started: "Breathe, in through your nose for four, out slowly for six", with a little moving figure and a countdown. That's something easy and gentle I can do today, so I stopped there.

## What worked

- Once I found it, "Breathe and stretch, 10 minutes, it should feel very easy" is exactly what I asked for. It didn't make me feel like I had to go to a gym.
- "Starting from little: new to exercise" was a choice I could pick without feeling bad.
- Home and no equipment was already picked, with "None is fine". Walking was already picked too. That saved me effort.
- The session screen is clear and calm: one move at a time, a big countdown, a little figure showing what to do, and plain instructions for the breathing.
- Telling me plainly that no Apple Watch means no live heart rate, rather than showing an error, was fine.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Coach tab, after sending my first message and again after pressing Try again | I asked the Coach in my own words for something easy and gentle. It said "Your coach didn't answer. Something went wrong. Try again." Try again failed as well. That was the first thing I tried, and it nearly made me give up there. | [shot](shots/bev-01-coach-didnt-answer.jpg) |
| minor | Coach tab, empty screen with the "Start with" buttons | Every ready-made button on the Coach screen is about training sessions and getting stronger. Nothing like "I'm new and want something gentle", so it didn't feel meant for me. | none |
| minor | Training, "Set up your training" questions | Setting up took seven screens of questions before I saw anything to actually do. I nearly quit at "Step 1 of 7". | none |
| minor | Set-up step 5, "When, and for how long?" | Session length started at 45 minutes even though I'm a beginner. I had to tap minus five times to get it to 20. | none |
| minor | Set-up step 1, year of birth | The first time I tapped Continue it only closed the keyboard, because the button jumped to the bottom of the screen. I had to tap it again. | none |
| minor | Set-up step 7, "Should your coach run your plan?" | A huge block of small print about what gets sent where. I didn't read any of it. It felt like a contract. | [shot](shots/bev-02-wall-of-text-step7.jpg) |
| minor | Training plan, This week list | As soon as I joined, Monday to Wednesday were marked "Not logged", as if I'd already missed three days. Not a nice welcome. | [shot](shots/bev-03-not-logged-days-before-signup.jpg) |
| minor | Session screen, then the player | I had to press Start twice: "Start session", then another "Start" on the next screen. | none |

## Confusing words

- "effort 6–8 of 20"
- "Log it without the player"
- "cardio"
- "a full week borrows a free one"
- "sealed in your journal"
- "heart-rate targets"

## Suggestions

- When the coach can't answer, offer a way forward, such as a button for today's gentle session, instead of only "Try again".
- Put a beginner option on the Coach screen, such as "I'm new, give me something gentle".
- On the Today screen, show a plain "Try a 10-minute stretch today" button instead of only the small "Add a training plan" link.
- Start beginners at a shorter length, such as 10 to 20 minutes, not 45.
- Don't mark days before sign-up as "Not logged".
- Shorten the step 7 text to one line, with a "more" link for people who want the detail.
- Go straight from "Start session" into the timer, without a second Start button.

## Possibly the test setup

- The Coach failing to answer ("Something went wrong") may be because the test setup has no connection to the coach service, not a fault in the app itself. A real user would still see it as broken.
- The "No Apple Watch paired" note during the session is expected, because there is no Watch in this test.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with a Wine habit tile (1 glass, 1 entry on the dial) and a 30-day Trends strip showing 1.9 glasses a day; no sign-in screen. Odd: prepare.sh took 901s (a parallel prepare for another device was contending for the build), and the app showed a spinner for a few seconds after relaunch before Today appeared.
