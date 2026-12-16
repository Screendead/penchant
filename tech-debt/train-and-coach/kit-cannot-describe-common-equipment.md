# The kit cannot describe some equipment, so menus offer what the person may lack

**Severity:** low

The kit has no pool, skipping rope or swimming entry, so swimming and skipping appear on every menu and only the intake says whether they can be done. A gym adds only the gym variants: the dumbbell, bench and pull-up bar moves need those ticked as well, although the code's own note says a gym includes them. Nothing uses a pair of kettlebells.

## Evidence

- `lib/train/model.dart:210` — `Equipment`: no pool or rope; `:217` says a gym has dumbbells and benches
- `lib/train/gym_menu.dart:58` — `gymVariantsFor` adds gym variants only
- `lib/train/loads.dart:12` — `LoadKind`: `db2` for a pair of dumbbells, `kb` for one kettlebell only
