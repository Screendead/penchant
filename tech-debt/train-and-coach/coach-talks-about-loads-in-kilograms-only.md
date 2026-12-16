# The coach writes and talks about loads in kilograms only

**Severity:** medium

The coach's request does not say whether the person lifts in pounds. A person who set pounds sees pounds on their own screens, but the coach's messages and the loads it writes use kilograms.

## Evidence

- `lib/train/coach/turn.dart:544` — the request is built here and carries no weight unit
- `functions/coach_talk.js` — no unit is read from the request
