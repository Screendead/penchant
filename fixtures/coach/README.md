# Coach fixtures

Shared by the server (`functions/`) and the Swift app. `functions/coach_fixtures.test.js` reads every file here on
each PR that touches this folder or `functions/`.

- `actions.schema.json`: the action catalogue's input schemas, generated from the Swift action types on `rebuild`
  (`Packages/Store`, target `Actions`). Never edited by hand: a change to an action is a PR here first, then the
  Swift change. `x-maxUtf16` and `x-minUtf16` bound strings in UTF-16 units; `x-refusal` names the code a failing
  node refuses with (`shape` when absent).
- `actions.fixture.json`: a case for every action. The server runs the stateless check (the schema) and compares
  `stateless` (null: it passes); the phone also runs the stateful checks and compares `expect`.
- `app-guide.json`: `AppGuide.export(today:)` byte for byte, which `talk.general` caches as a system block and
  `functions/coach_turn/app_guide.json` copies. `tests/General/GeneralCoachTests.swift` fails when they differ.
- `blocks.fixture.json`: reply and block check cases (shape, block count, text length and plainness, route targets
  against the build's `caps`, and numerals only from cells for ask). Its `rules` list states each check.
