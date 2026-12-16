# The shopping list and kitchen match items by name only

**Severity:** low

Items are matched on a normalised name. Two names for one food stay separate, and one name for two foods merges.

## Evidence

- `lib/train/kitchen/kitchen_item.dart:54` — the key is the trimmed, lower-cased name
