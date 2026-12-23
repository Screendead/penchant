# Coach fixtures

What the coach's server (`functions/coach_turn/`, on `master`) is built from. The Swift build writes these files; nothing
here is typed by hand except the two sets of cases.

- `actions.schema.json`: every action the coach may propose, from the Swift action types. Written by
  `WRITE_ACTIONS_SCHEMA=1 swift test --package-path Packages/Store --filter schemaFileMatchesTheTypes`.
- `caps.json` (what this build can apply and draw), `app-guide.json`, `moods.json`, `intake.json`, `menu.json`: written by
  `CoachContractTests` with `TEST_RUNNER_WRITE_CONTRACT=1`.
- `actions.fixture.json`: a case for every action. The server runs the schema and compares `stateless` (null: it
  passes); the phone also runs its stateful checks and compares `expect`.
- `blocks.fixture.json`: reply and block check cases. Its `rules` list states each check.

A change goes to `master` first, with the server that reads it: there `functions/coach_turn/contract.test.js` fails until
the server's copies match, and `swift.yml` fails here until these files are `master`'s.
