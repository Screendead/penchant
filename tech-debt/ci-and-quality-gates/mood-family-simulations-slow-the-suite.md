# The mood family's simulations add about three and a half minutes to `flutter test`

**Severity:** low

The null simulations that hold the family's false-discovery line are the larger part of its test time, and run on every PR's test shards.

## Evidence

- `test/insights/links/link_family_null_test.dart`
- `docs/design/mood/stage-2.md` §9
