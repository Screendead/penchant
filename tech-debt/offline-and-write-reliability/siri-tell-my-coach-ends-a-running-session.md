# "Tell my coach" from Siri during a session closes the player and loses the session

**Severity:** high

When words reach the coach from Siri, the app pops every screen above Train's home to open the chat. A pop of that kind does not ask the player first, so a session in progress is closed without its End step and nothing of it is saved. The person loses the workout they are doing. Reported on 2026-12-10 (#414); confirmed here by reading the code, not on a device.

## Evidence

- `lib/train/coach/siri.dart:189` — `openCoachWords` calls `navigator.popUntil` to reach Train's home
- `lib/train/player/session_player.dart:1031` — the player's `PopScope` guards only pops that ask (`canPop`); `popUntil` does not ask
- `lib/train/player/session_player.dart:283` — `dispose` closes the engine with `save: false`
