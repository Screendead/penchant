# Quit on the Mac waiting for sync is unproven against AppKit's second ask

**Severity:** low

Quit waits up to 3 s for pending writes. Whether AppKit asks the delegate a second time, and the wait behaves, is unproven on a device.

## Evidence

- `lib/writes/quit_when_synced.dart:11`
