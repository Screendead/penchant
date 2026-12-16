# Deleting an old entry, or a habit for good, leaves the food the coach logged for it

**Severity:** medium

A habit entry and the meal the coach logged for the same drink are linked. Deleting the entry removes the linked meal only while that meal is among the meals the app has loaded, which is the last 100 days. Deleting a habit for good removes its entries and keeps their food. Either way the Food log keeps meals for drinks that no longer exist.

## Evidence

- `docs/architecture/app-structure.md:128` — Today follows the last 100 days of meals
- Recorded in merged PR #413 ("Known limits"); the deletion path itself was not re-traced in code
