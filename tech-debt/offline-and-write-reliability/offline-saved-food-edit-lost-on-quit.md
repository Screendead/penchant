# A saved-food edit made offline is lost if the app quits first

**Severity:** medium

An edit to a saved food made while offline is held in memory only. If the app quits before it reaches the server, the edit is gone. The page says so as the edit is made, so the person is warned, but the change does not survive.

## Evidence

- `lib/train/food/ui/event_flow.dart:424` — `IntakeSave.offline` maps to the `FoodEdits.offline` warning
- `lib/writes/rejected_writes.dart:201` — `heldEditRefused`
- `docs/architecture/food-and-kitchen.md:87` — states the loss
