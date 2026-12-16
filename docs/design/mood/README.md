# Mood tracker and the cross-source model: design files

How mood works as built is in `docs/architecture/mood.md`. This folder holds the designs and contracts behind it.

State: Jack answered the round 32 page on 2026-12-15. Stage 1 (the record, the wheel, prompts, history, notes,
Apple Health) and stage 2 (the streams family in Insights) are built behind Settings › Preview › Mood. Stage 3 is a
plan with its truth generator and harness; no engine yet.

Contracts:

- `stage-2.md`: the stage 2 contract, brought into line with what was built. `stage-2-mood.md`, `stage-2-body.md`
  and `stage-2-urges.md` each record where one piece departed from it, with the measurements.
- `stage-3.md`: the stage 3 build plan and acceptance gates (one model replacing today's Insights cards).
- `vocabulary.json`: the mood vocabulary, the source `tools/mood-vocabulary.py` turns into `lib/mood/vocabulary.dart`.

Design record, written for the round 32 decision page (`docs/pitch/round-32/`):

- `option-a.md` to `option-d.md`: the four capture options (prototypes `proto-a.html` to `proto-d.html` beside the
  page); `critique.md`: the independent critique, whose recommendation (`proto-e.html`) is the wheel that was built.
- `engine.md`: the engine design; `prior-art.md`: the prior-art survey; `existing-map.md`: the map of what the app
  had before mood.
- `power_*.py`: the simulations quoted in `engine.md` and `critique.md`.

Some of these files were written while a patent was considered and say they must stay out of the public repo, and
`engine.md` drafts claim language. No patent is being filed; the secrecy notes no longer apply and the claim draft
stands only as a statement of what is new.
