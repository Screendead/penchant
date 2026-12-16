# The `fan-food` render scene taps an ambiguous "Food"

**Severity:** low

Since the bar gained a Food place, the scene's tap on "Food" can match two widgets, so the render may not show the fan it names.

## Evidence

- `test/one_today_render_test.dart:744`
