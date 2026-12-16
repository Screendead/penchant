# After "It was another", the coach's own Undo for that meal is refused

**Severity:** low

When a tap and a drink told to the coach are split with "It was another", the coach can no longer undo the meal it logged. The person must delete it on the Food page instead.

## Evidence

- `lib/train/coach/apply.dart:665` and `:672` — the undo is refused as `changed` once the desk's entry has moved
- `HANDOVER.md:1414` — listed as a known gap of #413
