# A kilogram rack shown in pounds reads as converted plates

**Severity:** low

Loads are stored in kilograms to 0.01. A kilogram rack shown in pounds reads as odd figures (2.75 lb, say), and a pound rack's stored loads can hold near-duplicates.

## Evidence

- `lib/train/loads.dart`
- `lib/train/settings/loads_draft.dart`
