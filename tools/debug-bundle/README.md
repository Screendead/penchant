# Replaying a debug bundle

A debug bundle is the JSON file Settings > About > Diagnostics > Send a debug bundle makes on a phone or Mac
(`docs/architecture/diagnostics.md`). A **Full** bundle holds the person's journal, notes, food, training, Health
values and what Insights compared, all unencrypted. This folder holds code only.

## Where bundles live

- AirDrop the bundle to the Mac, then move it to `$HOME/development/tracker-tools/debug-bundles/`, outside this
  repository. The Mac's disk encryption is its only protection there.
- Never copy a bundle into the repository, a PR, an issue or a chat. `.gitignore` refuses `penchant-debug-*.json` and
  `*.debug.json` anywhere in the tree as a safety net.
- Delete the bundle when the investigation is over, and empty the Downloads copy AirDrop left.

## Running it

```bash
flutter test tools/debug-bundle/replay_test.dart \
  --dart-define=BUNDLE="$HOME/development/tracker-tools/debug-bundles/<file>.json"
```

Run it in the phone's time zone (`TZ=Europe/London flutter test ...`). Days are local midnights, and the report warns
when the Mac's offset differs from the bundle's `utcOffsetMinutes`. Without `BUNDLE` the test is skipped, so a plain
`flutter test` passes it by.

It prints:

- **Documents**: how many of each collection the bundle carries.
- **Insights**: the engine run again on exactly what the phone's engine was given (`full.insights`: the journal's uses,
  Health daily values and samples, calendar times, reminders, training, place stays, day tags and check-ins). The
  result is compared field by field with the report the phone made, and every difference is listed by its path. A
  difference with the same build means the engine is not deterministic. With a newer build it is what the change does
  to this person's page.
- **Insights trace**: the engine traced on the same inputs, against the trace the phone made (section `insights`):
  for each comparison (habit, measure, kind, lag, hours), every gate, verdict and number that differs. Said to be
  another run, not compared, when the phone traced a different run than `full.insights` holds.
- **Experiment suggestion**: what the phone suggested, beside what this build's `experimentSuggestionProvider` suggests
  from the replayed report, the bundle's plans and the journal.
- **Today**: each habit's total for the bundle's day, as Today's tiles count it.
- **Coach**: which parts the last coach request sent that launch carried.

`bundle_loader.dart` parses the documents with the app's own parsers (`Vice.fromJson`, `ViceActivity.fromJson`,
`DayNote.fromJson`), so a document that would not open on the phone parses as locked. `replay.dart` holds each replay as
a function, to call from a scratch test when digging further. `test/debug_bundle_replay_test.dart` proves the round trip
on a synthetic app: it seeds a fake journal, Health and calendar, makes a Full bundle through the real sections, and
replays it to the same report, the same gates and the same suggestion.
