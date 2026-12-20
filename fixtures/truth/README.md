# Made-up journals: the Dart generator's figures

The link model is judged on made-up people (`Packages/Engine/Sources/EngineTruth/TruthPerson.swift`), written in
Swift from the frozen app's generator (`test/insights/truth/truth_person.dart` on `master`). The two draw from
different random generators, so no journal matches seed for seed. `dart-summaries.json` holds what the Dart one
gives instead, and `TruthGeneratorCrossCheckTests` holds the Swift one to it on every `swift test`:

- **Tables, exactly.** Node order, phases, carry-over, the hidden driver's signs, and the `ci` and `wide` links.
- **Draws, by their figures.** Five cases (no links, `wide`, `ci`, `wide` with the hidden driver, and prompts
  missed when low with no Health), a hundred people of 180 days each. Per person: each habit's daily mean,
  variance, share of days and day-to-day correlation; moods, check-ins, urges, meals, weigh-ins, Health values and
  sessions; and the planted links as the rendered streams carry them (for example glasses one day against the next
  day's drawn pleasantness). Each case's mean of a figure must agree within four standard errors of the difference,
  and its spread across people within a factor of two.

A shift of 0.2 in Wine's intercept on the hidden scale (about three points on the share of days with Wine) fails
the check; 0.1 passes.

Not cross-checked, because only Swift has them: the harsh person, self-logged moods that follow low days or a
heavy evening, and the unanswered prompts Swift records (the figures count answered ones only). Swift also gives
the first day at least one coffee, so the journal starts on it.

## Regenerate

From a `master` checkout, with the Flutter pin installed:

```bash
cp tools/truth-crosscheck/truth_summaries_test.dart <master>/test/insights/truth/
cd <master> && TZ=UTC flutter test test/insights/truth/truth_summaries_test.dart \
  --dart-define=TRUTH_SUMMARIES_OUT=<rebuild>/fixtures/truth/dart-summaries.json
```

Last made from `master` at `dafda0cd`. The generator there is frozen with the old app, so this needs doing only if
the figures change.
