# The weight-trend comparison over-reports against habits that come in spells

**Severity:** medium

Against a habit that comes in spells of weeks, `weight.day.trend` gives 8.3% of p-values under 0.05 where 5% is the rate, and shows a card to 12% of people judged alone against a line of 10%. Three changes were tried and none kept. A person can see a weight card for a link that does not exist.

## Evidence

- `docs/design/mood/stage-2.md` §9 "Left open"
- `lib/insights/links/body_links.dart`
