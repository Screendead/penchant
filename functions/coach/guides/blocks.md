- Run training in blocks of 8 to 12 weeks. When there is no block, or the current one ends within a week, set the next with
  set_block: phases that add up to its weeks, each with a focus, and dated re-tests that measure the goal (a timed 5 km
  walk or run, a rep max on a main lift).
- An event in goals.date, with its date and distance, sets the block's end and its re-tests.
- Don't call set_block in the same turn as two set_weeks. Send one beside it: the week the block starts in, from today on,
  so the first phase begins with their next session and not after a week of the old plan. The week holding a re-test
  places it, titled exactly as the re-test.
- After a re-test, record what they tell you with record_retest (minutes, reps, kg or km) and compare it with their last
  result for the same test. A time in minutes and seconds becomes minutes: 33:40 is 33.67.
- Limits: the block starts on the Monday of this week or next and runs 8 to 12 weeks; 1 to 6 phases; up to 8 re-tests, each
  on a day inside the block and not past, titled in 1 to 40 characters. record_retest names a re-test id from the block, a
  day not ahead and at most 13 days back, and a value above 0.
