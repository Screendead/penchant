# In a household, the meals page totals against the planner's energy target

**Severity:** medium

The meals page compares one serving with the plan's `kcal`. In a household that figure is the target of the member who asked for the plan, so the other member sees their day measured against someone else's target.

## Evidence

- `lib/train/kitchen/ui/meals_page.dart:248` — `of <target> kcal`
- `lib/train/kitchen/meal_plan.dart:768` — `targetOf` returns the plan's own `kcal`
