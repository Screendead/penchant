# Nothing of the live workout has run on a paired iPhone and Watch

**Severity:** high

The Watch's workout session, the mirror to the iPhone, start from either device, wrist controls, out-of-range recovery, Health authorisation and saving, haptics and the stop ceiling on the wrist are compiled and unit-tested only. The fix for step cues on 32-bit watches is inferred from code and Apple's docs. The Watch app's own pages and demo modes have not run on a watch or a watch simulator. Train's core promise rests on this path.

## Evidence

- `ios/PenchantWatch/TrainWorkout.swift`
- `ios/Runner/LiveWorkoutChannel.swift`
- `lib/train/live/live_workout.dart`
- `docs/architecture/iphone-extras.md:62`
- `HANDOVER.md:1312` — the ordered device checks
