# Nothing sends the coach the person's country

**Severity:** low

The coach may ask where the person lives before it suggests a shop or a product, because the request carries no country or region.

## Evidence

- `lib/train/coach/turn.dart` and `functions/coach_talk.js` — no country field
