# Jo: Food

**Persona:** Jo
**Patience:** medium
**Goal:** Log meals and plan the week's dinners and shopping in Food.
**Outcome:** Partly. Logging a repeat meal worked. Planning dinners and the shopping list did not.
**Actions taken:** 26
**Simulator UAT pilot:** yes

## Verdict

"Logging yesterday's soup took one tap, lovely. But everything about planning the week just says 'ask your coach', and the coach isn't there."

Would keep using: Yes for logging meals, because the one-tap repeat is really handy. No for planning the week or the shopping. I'd go back to my notes app for that unless the coach actually works.

## Journey

1. Opened the app on the Today screen. It's 00:56 and it shows a clock face with coffee and tea dots. Nothing about meals there, so I went to the Food tab.
2. My first tap on Food did nothing. The second one worked.
3. Food > Day showed today's meals already in: toast and jam, salad bowl, curry and rice, about 1,400 kcal. All of them are timed between 00:15 and 00:42, which is odd for breakfast, lunch and dinner.
4. Tapped the big + button. A diamond came up with Food / Coffee / Tea / Wine. Picked Food and got a sheet with Photo, 'Say or type it', 'Log a shop', and a one-tap 'Soup, Bread roll (as yesterday)'.
5. Tapped 'Say or type it' to type what I had. It sent me to the Coach page, which says 'Your coach can't be reached from this build', with a long paragraph about what data gets sent. I couldn't type anything.
6. Went back. Opened the Food sheet again, but tapped too soon and the sheet closed without adding anything.
7. Third try: tapped + on 'Soup, Bread roll'. It logged straight away with a clear 'Logged' message, Undo and Change. The total went up to ~1,800 kcal. Good.
8. For dinners I tried Food > Meals: 'No meal plan yet' and a button 'Ask your coach for one'. Tapped it and landed on the same 'coach is off' page.
9. Tapped 'Coach settings' to see if I could switch the coach on. All it says is 'Train is not set up yet.' I have no idea what that means for food.
10. Back on Meals I tried Cookbook: 'No recipes yet', and the only button is to ask the coach again.
11. Kitchen: 'Nothing recorded yet', send photos to your coach. Same dead end.
12. Scrolled the tabs along and found Spend, Trends and Saved foods. Spend is only for logging shops you've already done. I couldn't find a shopping list anywhere.
13. Stopped there. I couldn't plan a single dinner or make a shopping list without the coach, and the coach is off.

## What worked

- Logging a repeat meal with one tap is brilliant. One press and it's in, with Undo and Change right there.
- The Food > Day page is clear: a big calorie and protein total, and each meal with an edit pencil.
- The + diamond is quick, and the hint 'Tap to log now, hold for amount and time' is useful.
- Empty pages tell you plainly what would go there.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
|---|---|---|---|
| blocker | Food > Meals / Cookbook / Kitchen | I can't plan dinners on my own. Every route (Meals, Cookbook, Kitchen) only offers 'Ask your coach', and the coach is off. There is no way to pick or add dinners myself. | none |
| blocker | Food tabs (Spend, Kitchen) | I couldn't find a shopping list anywhere. Spend only records shops you've already done. | none |
| major | + > Food > Say or type it | 'Say or type it' doesn't let me type. It throws me onto a 'coach can't be reached' page, so the only way to log something new is a photo or a meal I've had before. | none |
| major | Coach > Coach settings | Coach settings only says 'Train is not set up yet.' It doesn't explain how to switch the coach on, and 'Train' means nothing to me when I'm trying to sort food. | none |
| minor | Coach tab | The 'coach is off' page is a wall of small text about what data gets sent. It doesn't tell me what I can do instead. | none |
| minor | Bottom tab bar, Food | Tapping the Food tab sometimes did nothing the first time and I had to tap again. | none |
| minor | + > Food sheet | If you tap a meal too soon after the Food sheet opens, the sheet just closes and nothing gets logged. | none |

## Confusing words

- "Train is not set up yet"
- "this build"
- "Taps can be switched off there, habit by habit"
- "Penchant (the logo menu top left)"
- "~ marks an estimate, or a total with one in it"

## Suggestions

- Let me plan dinners by hand without the coach: pick from saved foods or past meals onto a week view.
- Add a simple shopping list I can add to myself, and one that fills in from the meal plan.
- Make 'Say or type it' let me type a meal even when the coach is off, or at least save it as plain text.
- When the coach is off, say in one plain line what still works and how to turn it on.

## Possibly the test setup

- The Coach says 'can't be reached from this build'. That looks like a test build with the AI coach switched off, which blocks meal planning, kitchen photos and typed logging. It may work in the real app.
- The clock reads 00:56, so today's earlier meals are all timed 00:15 to 00:42. That's probably test data, not a real problem.
- Screenshots were not saved to ~/Library/Caches/penchant-uat/shots because I am running in read-only mode, which doesn't allow creating files. So the frustrations have no screenshot file names.
- The missed first taps on the Food tab may be the simulator's tap timing rather than the app.

## Setup

Final screenshot: Penchant (debug build) signed in on Today, Thu 17 Dec, with the Day Dial showing 4 entries, Coffee 2 / Wine 0 / Tea 2 tiles and a 30-day Coffee trend; no sign-in screen. Odd: the dial's 00:24, 00:27, 00:38 and 25 time labels overlap near the top, because entries are clustered around midnight.
