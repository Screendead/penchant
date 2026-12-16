# Finish an entry's detail: its own cost, a duration, who with, and triggers that follow the person

**Priority:** later

## What

Most of the granular-logging idea has shipped. An entry now carries, beside habit, quantity and time: a decimal
`amount`, `triggers` (tree, usual chips, "Your own" chips), `urge` (1 to 5), a one-line `note`, the device's time zone
(`zone`), the device clock when first written (`writtenAt`), how it was logged (`loggedVia`), the note's follow-up
answer, and its own strength (ABV or caffeine). A habit carries `category`, `unitLabel`, `costPerUnit`, `currency` and
an optional line. One-tap logs ask "What was going on?" from the Undo bar. Places come from Core Location visits, not
from a field. The fields are in `docs/architecture/data-model.md`.

Left, each optional:

| Field or change | On | Why |
|---|---|---|
| `cost` | entry | Overrides the habit's cost per unit (a round bought, a cheap pack) |
| `durationMinutes` | entry | Sessions: screen time, a night out |
| `with` | entry | Alone / partner / friends / colleagues, as a small enum |
| Free-text trigger counts in the journal | user | The counts that promote a typed trigger to a chip live on each device (`lib/data/free_text_triggers.dart`), so the Mac and the iPhone learn separately |
| Time-of-day weighting of the usual chips | device | `usualTriggers` ranks by recent use only |

A day with nothing logged counts as clean (`r2-days`), so there is no per-day "nothing to log" record.

## Decision so far

Decided by Jack 2026-11-06 (`r2-data-model`): **B**, optional fields plus a first-launch migrator, with decimals
through a separate optional `amount` beside `quantity`. Shipped: `amount`, and the `category` migrator.

Decided by Jack 2026-11-03 (C18, `goals-fields`): **new fields on vices are allowed**; optional ones freely,
mandatory ones only with a migrator that runs on first launch and adds them to existing records.

## Consequences

- SOURCED (`firestore.rules`): create fixes each collection's field set, so a new plaintext field needs a rules change
  and tests. Content fields go inside `sealed` (`docs/architecture/sealing-and-backup.md`); `cost` is a number but
  says what was bought, so it belongs there too (INFERENCE).
- SOURCED (C1): CI deploys rules on merge, so a new rule is live before every device has the build that writes it.
  Every new field stays optional; an older build on the second person's phone must keep writing.
- SOURCED (code): parsers read every field through `lib/data/json_fields.dart`, which defaults a missing or mistyped
  value, so each new field needs a default there.

## Recommendation

Claude's recommendation: the free-text trigger counts first (the one gap a person notices, on the Mac), then `cost`,
then the others only if Insights would use them.

**Effort:** S each

**Revenue impact:** Indirect: insights are only as good as these fields.

**Depends on:** the device clock stamps `createdAt` (`r4-server-time`, Jack, 2026-11-06).

**Needs Jack:** no
