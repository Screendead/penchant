# Nothing checks the rules and index files against the live project

**Severity:** low

CI deploys `firestore.rules` and `firestore.indexes.json` on every merge to `master`, never with `--force`. A rule or
index changed in the console never appears here, and the next merge overwrites the live rules with this file's. Two
dated claims about production's indexes disagree, and neither can be checked from the repository: this file recorded
on 2026-11-09 that production matched the file after a `--force` indexes deploy deleted the 5 unused ones;
`CLAUDE.md` says 4 production indexes the file does not list stay. Nothing keeps them matched.

## Evidence

- `tools/swift-index-scan.py` (and `master`'s `test/firestore_indexes_test.dart`) — checks the file against the code's
  queries only, never against the project
- `CLAUDE.md:35` — "the 4 production indexes `firestore.indexes.json` doesn't list stay"
