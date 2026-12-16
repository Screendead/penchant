# Insights and Ask speed on a real journal is unmeasured

**Severity:** low

Unmeasured on a device: which stage of a slow Insights open dominates, stutter when a multi-year view is sealed on the UI isolate, the cold-open cost of one sealed file per span, the delta read's fast path against a real disk cache, and Ask's query time on a full journal (queries run on the UI thread).

## Evidence

- `lib/providers/insights_session.dart`
- `lib/crypto/sealed_files.dart`
- `lib/ask/journal_db.dart`
- `HANDOVER.md:121`
- `HANDOVER.md:1699`
