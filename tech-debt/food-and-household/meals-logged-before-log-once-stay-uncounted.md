# Drinks the coach logged before "log once" still count nothing

**Severity:** low

Meals logged before #418 were not rewritten, so a drink told to the coach then never counts on its habit. An estimate logged while the habit list has not loaded also counts nothing.

## Evidence

- Merged PR #418 ("Not done")
- `lib/one_event/event_service.dart`
