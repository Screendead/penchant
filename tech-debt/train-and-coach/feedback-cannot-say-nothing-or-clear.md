# Session feedback cannot record "nothing" or be cleared

**Severity:** medium

Feedback cannot record "nothing hurt", "nothing got in the way" or "seen and skipped", and an answer once given cannot be cleared. Today therefore judges a waiting session log by whether anything was said, plus a 48-hour window, and may keep asking a person who had nothing to say.

## Evidence

- `lib/train/feedback.dart:56` — `SessionFeedback`
- `lib/train/debrief/debrief_facts.dart:133` — `debriefWant`
- `docs/architecture/training.md:466`
