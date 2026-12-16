# Recovery steps are judged as a plain range, without the rest-extension gate

**Severity:** low

The evidence table gives recovery steps a rest-extension gate. The device judges recovery as a plain range over its window, so a slow recovery is treated as a breach rather than as a reason to rest longer.

## Evidence

- `lib/train/bounds_watch.dart:59` and `:267` — the kind's window, no extension
