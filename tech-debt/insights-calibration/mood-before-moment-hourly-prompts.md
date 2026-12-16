# "Mood before a use" over-reports with a prompt an hour

**Severity:** medium

With a mood prompt every hour, on slow moods and spells, `mood.before.moment` stays at 8% to 9% of p-values under 0.05 against a rate of 5% (5% at three prompts a day).

## Evidence

- `docs/design/mood/stage-2.md` §9 "Left open"
- `lib/insights/links/mood_links.dart`
