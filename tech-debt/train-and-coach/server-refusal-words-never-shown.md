# The coach's refusal words from the server never reach the person

**Severity:** medium

When the server refuses a coach turn (for example `needs_update`, an app too old for a field), it sends words that say why. The device reads the reply only when the reason is `ok`, so the person sees a general failure line and is not told to update.

## Evidence

- `lib/train/coach/talk.dart:740` — the reply is read only when `reason == 'ok'`
- `functions/coach_talk.js:1582` — one of the `needs_update` refusals
