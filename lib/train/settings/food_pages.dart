// Settings > Food: how much a meal plan may buy, and the weekly food budget
// (docs/fitness/coach-kitchen.md, "Buying and the budget"). Both are kept on
// the sealed training profile and sent to the coach with the kitchen.

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/settings_card.dart';

const String _eyebrow = 'Food';

abstract final class FoodSettingsWords {
  static const String buyingTitle = 'Buying';
  static const String budgetTitle = 'Weekly food budget';
  static const String notSet = 'Not set';
  static const String none = 'None';
  static const String buyingFoot =
      'How much your coach plans for you to buy each week. From your kitchen '
      'alone, a plan may cover fewer days, and your coach says so.';
  static const String amountLabel = 'Per week';
  static const String amountError = 'Enter an amount from 1 to 10,000.';
  static const String save = 'Save';
  static const String clear = 'Remove the budget';
  static const String ask = 'Ask the coach to suggest one';
  static const String budgetFoot =
      'Meal plans are priced from usual supermarket prices, as an estimate, '
      'and kept within your budget. Your coach can suggest an amount with '
      'its reason; you set it here.';

  /// The coach's composer, prefilled; never words that ask for a meal plan,
  /// which would run the long planning turn.
  static const String askDraft =
      'Suggest a weekly food budget for me, and tell me why.';

  static String a(double amount, String currency) =>
      '${formatMoney(amount, currency)} a week';
}

/// The two Food rows of Settings; none until the training profile reads.
List<Widget> foodBudgetRows(BuildContext context, TrainingProfile p) {
  CardRow row(String label, String value, Widget page) => CardRow(
    label: label,
    value: Text(value, overflow: TextOverflow.ellipsis),
    glyph: DialGlyph.right,
    onTap: () => pushSettings<void>(context, page),
  );
  return <Widget>[
    row(
      FoodSettingsWords.buyingTitle,
      p.buying?.label ?? FoodSettingsWords.notSet,
      const FoodBuyingPage(),
    ),
    row(FoodSettingsWords.budgetTitle, switch (p.foodBudget) {
      null => FoodSettingsWords.none,
      final FoodBudget b => FoodSettingsWords.a(b.amount, b.currency),
    }, const FoodBudgetPage()),
  ];
}

class FoodBuyingPage extends ConsumerWidget {
  const FoodBuyingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingProfile? p = ref.watch(trainingProfileProvider).value;
    return TrainRoute(
      eyebrow: _eyebrow,
      title: FoodSettingsWords.buyingTitle,
      children: p == null
          ? const <Widget>[SettingsLoading()]
          : <Widget>[
              TrainChoiceChips<BuyingLevel>(
                options: <(BuyingLevel, String)>[
                  for (final BuyingLevel b in BuyingLevel.values) (b, b.label),
                ],
                selected: <BuyingLevel>{?p.buying},
                hue: TrainColors.of(context).accent,
                onTap: (BuyingLevel b) => saveProfileEdit(
                  ref,
                  ScaffoldMessenger.of(context),
                  withBuying(b),
                ),
              ),
              const SettingsFoot(FoodSettingsWords.buyingFoot),
            ],
    );
  }
}

class FoodBudgetPage extends ConsumerStatefulWidget {
  const FoodBudgetPage({super.key});

  @override
  ConsumerState<FoodBudgetPage> createState() => _FoodBudgetPageState();
}

class _FoodBudgetPageState extends ConsumerState<FoodBudgetPage> {
  late final FoodBudget? _initial = ref
      .read(trainingProfileProvider)
      .value
      ?.foodBudget;
  late final String _currency = _initial?.currency ?? deviceCurrency();
  late final TextEditingController _amount = TextEditingController(
    text: switch (_initial) {
      null => '',
      final FoodBudget b =>
        b.amount == b.amount.roundToDouble()
            ? '${b.amount.round()}'
            : b.amount.toStringAsFixed(2),
    },
  );
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? get _value {
    final double? v = double.tryParse(_amount.text.trim().replaceAll(',', '.'));
    if (v == null || v < FoodBudget.min || v > FoodBudget.max) return null;
    return (v * 100).round() / 100;
  }

  Future<void> _save(FoodBudget? budget) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    setState(() => _saving = true);
    final bool saved = await saveProfileEdit(
      ref,
      messenger,
      withFoodBudget(budget),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final bool loaded = ref.watch(trainingProfileProvider).value != null;
    final String typed = _amount.text.trim();
    final double? value = _value;
    final String symbol = NumberFormat.simpleCurrency(
      locale: formatLocale,
      name: _currency,
    ).currencySymbol;
    return TrainRoute(
      eyebrow: _eyebrow,
      title: FoodSettingsWords.budgetTitle,
      pinned: TrainButton(
        label: FoodSettingsWords.save,
        large: true,
        onPressed: loaded && value != null && !_saving
            ? () => _save(FoodBudget(amount: value, currency: _currency))
            : null,
      ),
      children: <Widget>[
        TextField(
          key: const ValueKey<String>('food-budget-amount'),
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            LengthLimitingTextInputFormatter(8),
          ],
          decoration: InputDecoration(
            labelText: FoodSettingsWords.amountLabel,
            prefixText: '$symbol ',
            errorText: typed.isNotEmpty && value == null
                ? FoodSettingsWords.amountError
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: DialSpace.l),
        DialCard(
          top: 0,
          children: <Widget>[
            CardRow(
              label: FoodSettingsWords.ask,
              glyph: DialGlyph.right,
              onTap: () => tellCoach(
                Navigator.of(context),
                draft: FoodSettingsWords.askDraft,
              ),
            ),
          ],
        ),
        if (_initial != null) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          TrainButton(
            label: FoodSettingsWords.clear,
            kind: TrainButtonKind.quiet,
            danger: true,
            onPressed: _saving ? null : () => _save(null),
          ),
        ],
        const SettingsFoot(FoodSettingsWords.budgetFoot),
      ],
    );
  }
}
