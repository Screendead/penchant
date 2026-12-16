# The coach never sees the nearest loads when the device refuses one

**Severity:** low

When the device refuses a load the kit cannot make, the refusal sent back to the coach carries only its type and reason. The coach does not see the two nearest loads the kit can make, so its next try is a guess.

## Evidence

- `lib/train/coach/turn.dart:781` — each refusal is `{type, reason}`
