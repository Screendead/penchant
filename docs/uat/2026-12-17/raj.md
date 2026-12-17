# Raj: Insights

- **Persona:** Habit tracker user who logs coffee and beer and wants to understand the pattern
- **Patience:** low
- **Goal:** Learn one useful thing about his habits
- **Outcome:** partly
- **Actions taken:** 9
- **Simulator UAT:** 3

## Verdict

"It told me I drink 3.3 coffees a day, which I knew, and when I actually asked it something, the coach was broken."

Would keep using: Maybe for logging, since it's quick. But it doesn't give him any insight. If the coach worked and could answer "what should I know about my habits", he would keep it. As it stands he would probably stop opening it.

## Journey

1. Opened the app and landed on Today: a big clock dial with 4 coffees today, tiles for Coffee 4 cups, Beer 0, Run 0, and a "Trends" card at the bottom saying Coffee, 3.3 cups a day over the last 30 days.
2. That 3.3 cups a day was the first thing he took away. Fine, but he already knows he drinks a lot of coffee.
3. Tapped the Trends card. A sheet came up with Coffee/Beer/Run chips, 7D/30D/90D/1Y, Day/Week, Count/Units, then boxes: Total 99 cups, Average 3.3, Peak 5 on Thu 19 Nov, Caffeine last 7 days 2,185 mg (with "95 mg" under it, no idea what that means), Caffeine in all 9,405 mg, plus a spiky line chart. Lots of numbers, but nothing actually telling him anything.
4. Saw a "Coach" tab and hoped it would just tell him something. It opened a page all about changing his training plan, which he doesn't have. He typed "tell me one useful thing about my habits" and sent it.
5. Got a red box: "Your coach didn't answer. Something went wrong. Try again." Message marked NOT SENT.
6. Tapped Try again once. Same error. Gave up after about 9 actions and 2 minutes.

## What worked

- The Today screen loads straight away with his data. Coffee count and a 30-day average are there without tapping anything.
- The Trends card on Today is the nearest thing to an answer: "3.3 cups a day" in big type is quick to read.
- Typing to the coach was easy, and the error said clearly that it failed instead of sitting there spinning.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
|---|---|---|---|
| blocker | Coach tab, after sending a typed message and after tapping Try again | Coach failed twice with "Your coach didn't answer. Something went wrong. Try again." The message stayed NOT SENT. This was his one real hope of the app just telling him something, and it gave him nothing. | [raj-02](shots/raj-02-coach-didnt-answer.jpg) |
| major | Trends sheet (opened from the Trends card on Today) | Trends is a wall of numbers and toggles with no plain takeaway. Nothing like "you drink more coffee on weekdays" or "you run less in weeks you drink more beer". He has to work it out himself, and won't. | [raj-01](shots/raj-01-trends-wall-of-numbers.jpg) |
| minor | Trends sheet, caffeine box | The box says "Caffeine, last 7 days 2,185 mg" with "95 mg" underneath and no label. He couldn't tell what the 95 means. | [raj-01](shots/raj-01-trends-wall-of-numbers.jpg) |
| minor | Coach tab, empty screen | The Coach page only talks about training plans ("Changes your plan when you ask", "I can't train on Friday"). Nothing suggests it can talk about coffee or beer, so he wasn't sure it was the right place. | none |
| minor | Today screen, clock dial | The coffee times (00:39, 00:37, 00:42, 01:04) sit on top of each other and are hard to read. | none |
| minor | Trends card and sheet | Trends only ever shows one habit at a time. Nothing links coffee, beer and running, even though that's the interesting part. | none |

## Confusing words

- 95 mg (unlabelled, under Caffeine last 7 days)
- Count / Units
- Changes your plan when you ask

## Suggestions

- Put one plain-English insight at the top of Today, e.g. "You have more coffee the day after beer" or "You ran 30% less this month".
- Let the coach answer general questions about logged habits, not only training-plan changes, and say so on its empty screen with a starter like "What stands out in my habits?".
- Label or remove the unexplained "95 mg" under the 7-day caffeine figure.
- Space out or group the time labels on the clock dial when entries are close together.
- When the coach fails, say why (offline? not set up?) instead of only "Something went wrong".

## Possibly the test setup

- The coach failing ("Your coach didn't answer", NOT SENT) may be the test setup, with no network or AI backend reachable from the simulator, rather than a bug in the app. It still blocked his goal.

## Setup

Penchant is signed in on Today (Thu 17 Dec, 4 entries on the dial, Coffee 4 cups, 30-day Trends chart), no sign-in screen. Odd: the first prepare.sh run took about 10 min (over the 2-6 min estimate) and finished in the background; the DEBUG banner shows, and the dial's timestamp labels overlap near 00:40.
