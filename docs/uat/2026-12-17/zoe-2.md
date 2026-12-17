# Zoe: Claude features (re-run with the coach answering)

**Persona:** Zoe
**Patience:** low
**Goal:** Log what she did (two coffees, cigarettes, an hour of TikTok) by typing it in one sentence.
**Outcome:** partly
**Actions taken:** 17
**Simulator UAT pilot:** yes

## Verdict

"I told it three things and it logged half of one, then told me to go dig through training settings. I'll just keep tapping the plus button."

Would keep using: Not the chat for logging, unless it can take cigs and screen time without me changing settings. I'd keep using the + button for quick taps.

## Journey

1. Opened the app on Today. My coffee, cigs and social media counts are there. Nothing says I can just type what I did.
2. Tapped the big + button. It's a diamond of tap buttons (Food, Coffee, Cigarettes, Social media). Fine, but it's still tapping. No text box. Closed it.
3. Tapped Coach at the bottom because the icon looks like a chat. It says "Talk to your coach" with a "Tell your coach" box. It's all about training, but there's a box, so I typed in it anyway.
4. Typed "had 2 coffees this morning and like 3 cigs, plus maybe an hour on tiktok" and hit the pink arrow. It showed "Your coach is writing..." for a few seconds.
5. The coach said it logged the two coffees as one 500 ml coffee. Then it said it can't log the cigarettes or TikTok because my habits aren't shared with it yet. It also lectured me about caffeine and sleep and brought up a training plan I never asked for.
6. Asked "ok how do i share my habits with you then". The keyboard Return key just made a new line, so I had to tap the arrow again.
7. The coach said it can't see the steps, so it can't walk me through the menus, and I should look in the "Train settings" for sharing options. I'm not digging through settings for that.
8. Checked Today. Coffee went from 3 to 4, not 5. Cigarettes still 5, social media still 364. So out of three things I said, it got half of one. Stopped here.

## What worked

- Typing a normal sentence and having something actually get logged is exactly what I want. The coffee part sort of worked.
- The "Logged Coffee" card under the reply, with Change and Undo right there, is clear. I can see what it did.
- It was honest that it hadn't logged the cigs and TikTok, so I didn't think they'd been saved when they hadn't.
- The + diamond is quick when I don't mind tapping: one tap per thing.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| blocker | Coach chat, first reply | The chat refused to log cigarettes and social media time, which are two of my three things. It said my habits "aren't shared with me yet". It's the same app and those counters are on the home screen, so why can't the chat see them? | [shot](shots/zoe-2-01-cant-log-cigs-tiktok.jpg) |
| major | Coach chat, second reply | When I asked how to turn sharing on, the coach said it couldn't walk me through it and told me to go look in "Train settings". I don't do training, and I'm not hunting through settings. Give me a button right there in the chat. | [shot](shots/zoe-2-02-go-find-it-in-settings.jpg) |
| major | Coach chat log card and Today coffee count | I said 2 coffees and the coach's message even said "the two coffees", but only one got counted. Today went from 3 to 4 cups. The card says "1 Coffee, 500 ml". | [shot](shots/zoe-2-03-only-one-coffee-counted.jpg) |
| major | Coach tab, empty screen | Nothing tells you that typing what you did is even possible. The only text box is on a screen called "Coach" that says "Changes your plan when you ask", with suggestions about training. I only found it by guessing. | none |
| minor | Coach chat replies | The replies are long and preachy, with a caffeine and sleep lecture and two pushes to set up a training plan. I just wanted "got it". | none |
| minor | Coach text box | Pressing Return on the keyboard made a new line instead of sending. I had to reach up and tap the arrow. | none |
| minor | Coach chat | The keyboard covers half the screen, so I had to keep scrolling to read the replies. | none |

## Confusing words

- Coach
- "Changes your plan when you ask"
- "Your habits aren't shared with me yet"
- "Train settings"
- "Train isn't set up yet"
- "[cost] / [cost]" next to the coach's name
- "estimate"

## Suggestions

- Let the chat log every tracker shown on Today (cigarettes, social media) by default, or show a one-tap "Let coach log these" button right in the reply.
- If two coffees are mentioned, count two, and say clearly "2 coffees logged".
- Make it obvious you can type what you did: put a "Just tell me what you did" box on Today or in the + menu, not only on a training-themed Coach screen.
- Keep logging replies short, like "Logged 2 coffees, 3 cigs, 60 min social", with no unasked health or training advice.
- Make Return send the message.

## Possibly the test setup

- A cost ([cost], [cost]) shows next to each coach reply. That may be a debug or test build setting rather than something real users would see.
- The clock shows 03:46 with lots of entries already logged today. The seeded test data may be what made the coach assume I was up all night.

## Setup

Penchant (debug build) is signed in on Today with 17 entries on the dial, Coffee 3 cups, Cigarettes 5 items, Social media 364 minutes and a 30-day Trends strip. There was no sign-in screen. Prepare finished in 420s and seed-health printed SEED DONE after I granted Health access. Nothing odd beyond the DEBUG banner.
