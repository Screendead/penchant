# A mood prompt withdrawn by a switch is recorded as unanswered

**Severity:** low

When check-ins or Mood are turned off, prompts still open are closed and written as unanswered, though the person was never asked to answer them. Sign-out drops prompts still waiting, since the list is on the device only. The stage 3 model will read these records to hold non-response fixed.

## Evidence

- `lib/mood/mood_prompts.dart:342` — closed now when `withdrawn`
- `docs/design/mood/stage-3.md` §13
