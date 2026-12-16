# The table programme's strength sessions have no cool-down step

**Severity:** low

Strength sessions end on their last exercise. Only the cardio templates carry a cool-down.

## Evidence

- `lib/train/programme.dart:1582` — `_strengthPlan` sets a warm-up only
- `lib/train/programme.dart:208` — cardio templates' cool-down
