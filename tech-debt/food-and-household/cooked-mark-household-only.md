# The coach sees the cooked mark only on a household plan

**Severity:** low

On a one-person plan the server schema does not take `cooked`, so the coach learns a meal is out of the kitchen only from the draft's words and the kitchen it sees.

## Evidence

- `functions/coach_talk.js:427` — the `cooked` action
- Merged PR #475 ("Known gap")
