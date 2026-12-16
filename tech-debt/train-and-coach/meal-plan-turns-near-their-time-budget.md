# Meal-plan turns run close to their time budget

**Severity:** medium

A week of meals has 330 s. A household week with a child took 135 to 248 s in trials, and a one-person plan about 55 s of the general budget's 110 s. A plan refused once or twice by the checks may not leave time for another full attempt, and the person then gets no plan from that turn.

## Evidence

- `functions/coach_talk.js:2443` — `budgetFor`
- `functions/index.js:335` — 110 s, or 330 s for a week of meals
- Merged PR #458 ("Left"); `HANDOVER.md:1490`
