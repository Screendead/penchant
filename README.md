# Penchant

Habit journal & sleep insights: a journal for logging what you do, seeing the trends and learning about yourself. You
define a habit (a name and a unit), log activities against it, and read the trends: Today's Day Dial, a 24-hour face
of the day's entries, and the Trends sheet for one habit over a date range.

On this branch (`rebuild`), the Swift app for iPhone and Apple Watch that replaces the Flutter app in place, over
Firebase Auth and Cloud Firestore, with Cloud Functions in `functions/`. The Flutter app stays on `master` until the
switch. The plan is in `docs/rebuild/plan/`.

## Run it

```bash
xcodegen generate
open Penchant.xcodeproj
```

Commands, CI and the layout are in `CLAUDE.md`.

## Where things are

- `CLAUDE.md`: the hard rules, the commands and the layout; `docs/architecture/`: how the Flutter app works.
- `HANDOVER.md`: the current task queue and the calls waiting on the owner.
- `tech-debt/`: the debt register; `ideas/`: the product backlog. Both burn down by deletion (their READMEs).
- `CHANGELOG.md`: user-visible changes per release.
- `firestore.rules`, `firestore.indexes.json`: backend rules and indexes, which CI deploys to production on merge to
  `master`.

The code is proprietary; all rights reserved. See [LICENSE](LICENSE).
