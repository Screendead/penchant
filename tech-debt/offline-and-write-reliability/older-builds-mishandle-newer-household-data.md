# An older build can drop or refuse newer household data

**Severity:** low

Two phones in one household may run different builds. An older build that rewrites a household plan's shopping ticks drops kitchen changes still pending in them. A plan that holds children cannot be read by a build from before children, since meals refuse unknown keys. Both phones need the same build to be safe.

## Evidence

- `lib/train/kitchen/meal_plan.dart` — meals parse a fixed key set
- Merged PR #457 ("Known limits") and #458 ("Left")
