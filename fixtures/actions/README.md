# Action schema and cases

- `actions.schema.json` is generated from the Swift action types in `Packages/Store`'s `Actions` target and must
  not be edited by hand. `swift test` in that package fails when it differs from the types; regenerate it with
  `WRITE_ACTIONS_SCHEMA=1 swift test --package-path Packages/Store --filter schemaFileMatchesTheTypes`.
- `actions.fixture.json` holds cases for every coach tool. The phone runs each one through the stateless checks
  (the schema) and the stateful checks, then applies it. The server runs only the stateless checks and compares
  `stateless` (null: the schema passes).
- Two keywords are the project's own: `x-maxUtf16` and `x-minUtf16` bound strings in UTF-16 units, as the rules
  and Dart count them, and `x-refusal` names the code a failing node refuses with (`shape` when absent).

The server side (the Claude tier's tools built from this schema, and the fixture run in `functions/`) comes later,
on `master`, as `build-order.md` describes: a change to an action is a schema PR to `master` first, then the Swift
change on `rebuild`.
