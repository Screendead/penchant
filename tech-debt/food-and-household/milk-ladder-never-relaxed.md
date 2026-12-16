# A child's milk-ladder step is recorded but never relaxes the plan

**Severity:** low

A child's milk-ladder step and who set it are stored and sent, but the plan stays strictly milk-free at every step, so a child on a later step gets no baked milk.

## Evidence

- `lib/train/settings/children_pages.dart:59`
- `functions/coach_talk.js:831` — `ladder` in the schema
