# The Watch model's tests are not run by CI

**Severity:** medium

`tools/watch-model.test.sh` runs the Watch model's tests against `test/train_live_fixture.json`, but no workflow runs it. It also runs 64-bit only, which is why the 32-bit cue decode failure passed it (#432).

## Evidence

- `tools/watch-model.test.sh`
- `.github/workflows/` — no reference to it
