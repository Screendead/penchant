# Health reads and writes are unproven on a device

**Severity:** medium

Health-fed readiness, VO2max's permission and reads (read by Insights and Train's settings), the Health write of a strength habit's entries, and the coach's read of workouts recorded elsewhere have not been confirmed on a device. The cause of the coach missing a synced walk is not confirmed (#523 added logging to find it).

## Evidence

- `lib/train/readiness.dart`
- `lib/train/coach/coach_health.dart`
- Merged PR #523
