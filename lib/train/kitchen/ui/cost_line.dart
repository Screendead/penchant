// The coach's price estimates on screen (docs/fitness/coach-kitchen.md,
// "Buying and the budget"): every figure says "est.", and the week's total
// sits beside the budget when one is set in the same currency.

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/ui/train_ui.dart';

abstract final class CostWords {
  static const String title = 'Estimated shopping';
  static const String forTheWeek = 'for the week';
  static const String note =
      'Your coach’s estimate from usual supermarket prices, nothing looked '
      'up: whole packs, each thing once, nothing for what your kitchen holds.';

  /// "£1.50 est."
  static String est(double v, String? currency) =>
      '${formatMoney(v, currency)} est.';

  static String budget(FoodBudget b) =>
      'Budget ${formatMoney(b.amount, b.currency)} a week';
}

/// The budget, when it is set in [currency] (or [currency] is unknown).
FoodBudget? budgetIn(FoodBudget? budget, String? currency) =>
    budget != null && (currency == null || budget.currency == currency)
    ? budget
    : null;

/// A total of the coach's estimates, and the budget beside it.
class CostLine extends StatelessWidget {
  const CostLine({
    super.key,
    required this.total,
    required this.currency,
    this.title = CostWords.title,
    this.budget,
  });

  final double total;
  final String? currency;
  final String title;
  final FoodBudget? budget;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final FoodBudget? b = budgetIn(budget, currency);
    final bool over = b != null && total > b.amount;
    final String amount = CostWords.est(total, currency);
    return Semantics(
      label: <String>[
        title,
        amount,
        if (b != null) CostWords.budget(b),
      ].join(', '),
      excludeSemantics: true,
      child: TrainCard(
        padding: const EdgeInsets.fromLTRB(
          DialSpace.m,
          DialSpace.s,
          DialSpace.m,
          DialSpace.s,
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: DialSpace.s,
          runSpacing: 4,
          children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: foodTitle(context)),
                if (b != null)
                  Text(CostWords.budget(b), style: foodSmall(context)),
              ],
            ),
            Text(
              amount,
              style: DialTypeScale.label.copyWith(
                color: over
                    ? TrainColors.of(context).flare.ink
                    : scheme.onSurface,
                fontWeight: DialFonts.weight(FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
