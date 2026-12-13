// Settings > Food: how much a meal plan may buy, and the weekly food budget
// (docs/fitness/coach-kitchen.md, "Buying and the budget"). Both are kept on
// the sealed training profile, or, in a household, on the household's shared
// settings (household_food.dart), and sent to the coach with the kitchen.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_food.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/household/ui/household_page.dart'
    show householdStepTimeout;
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/kitchen/food_budget_provider.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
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

  /// [name] is the other member's chosen name, when their phone has shared
  /// it.
  static String sharedWith(String? name) =>
      'Shared with ${name ?? 'the other member of your household'}';

  static String sharedFoot(String? name) =>
      '${sharedWith(name)}: either of you can change it, and both your '
      'coaches plan to it.';

  static const String sharedNotSaved =
      'Not saved. Changes to the household’s settings need a connection.';
  static const String locked =
      'This phone can’t open your household’s settings yet.';
}

/// The other member's chosen name, when [food] is the household's.
String? _partnerName(WidgetRef ref, FoodSettings food) {
  final HouseholdOpen? h = food.household;
  final String? uid = ref.watch(userProvider).value?.uid;
  if (h == null || uid == null) return null;
  final String? partner = h.partnerOf(uid);
  if (partner == null) return null;
  return ref.watch(householdSummariesProvider).value?[partner]?.name;
}

/// Saves a change to the buying level or the budget: on the training
/// profile, or as one rev-checked change to the household's settings.
Future<bool> _saveFood(
  WidgetRef ref,
  ScaffoldMessengerState messenger, {
  required ProfileEdit profile,
  required HouseholdFood Function(HouseholdFood food) household,
}) async {
  final FoodSettings? food = ref.read(foodSettingsProvider);
  final HouseholdOpen? h = food?.household;
  if (h == null) return saveProfileEdit(ref, messenger, profile);
  try {
    await changeHouseholdFood(
      ref.read(householdServiceProvider),
      h,
      (HouseholdFood? current) => household(
        current ?? HouseholdFood(buying: food?.buying, budget: food?.budget),
      ),
    ).timeout(householdStepTimeout);
    return true;
  } on Object catch (e, stack) {
    if (!(e is TimeoutException ||
        e is FirebaseException && e.code == 'unavailable')) {
      reportError(
        e,
        stack,
        context: 'while saving the household food settings',
      );
    }
    messenger.showSnackBar(
      const SnackBar(content: Text(FoodSettingsWords.sharedNotSaved)),
    );
    return false;
  }
}

/// The two Food rows of Settings; none until the settings read.
List<Widget> foodBudgetRows(
  BuildContext context,
  WidgetRef ref,
  FoodSettings food,
) {
  final String? shared = food.household == null
      ? null
      : FoodSettingsWords.sharedWith(_partnerName(ref, food));
  CardRow row(String label, String value, Widget page) => CardRow(
    label: label,
    subtitle: shared == null ? value : '$value\n$shared',
    glyph: DialGlyph.right,
    onTap: () => pushSettings<void>(context, page),
  );
  return <Widget>[
    row(
      FoodSettingsWords.buyingTitle,
      food.buying?.label ?? FoodSettingsWords.notSet,
      const FoodBuyingPage(),
    ),
    row(FoodSettingsWords.budgetTitle, switch (food.budget) {
      null => FoodSettingsWords.none,
      final FoodBudget b => FoodSettingsWords.a(b.amount, b.currency),
    }, const FoodBudgetPage()),
  ];
}

class FoodBuyingPage extends ConsumerWidget {
  const FoodBuyingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FoodSettings? food = ref.watch(foodSettingsProvider);
    return TrainRoute(
      eyebrow: _eyebrow,
      title: FoodSettingsWords.buyingTitle,
      children: food == null
          ? <Widget>[_loadingOrLocked(ref)]
          : <Widget>[
              TrainChoiceChips<BuyingLevel>(
                options: <(BuyingLevel, String)>[
                  for (final BuyingLevel b in BuyingLevel.values) (b, b.label),
                ],
                selected: <BuyingLevel>{?food.buying},
                hue: TrainColors.of(context).accent,
                onTap: (BuyingLevel b) => _saveFood(
                  ref,
                  ScaffoldMessenger.of(context),
                  profile: withBuying(b),
                  household: (HouseholdFood h) => h.withBuying(b),
                ),
              ),
              const SettingsFoot(FoodSettingsWords.buyingFoot),
              if (food.household != null)
                SettingsFoot(
                  FoodSettingsWords.sharedFoot(_partnerName(ref, food)),
                ),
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
  late final FoodBudget? _initial = ref.read(foodSettingsProvider)?.budget;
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
    final bool saved = await _saveFood(
      ref,
      messenger,
      profile: withFoodBudget(budget),
      household: (HouseholdFood h) => h.withBudget(budget),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final FoodSettings? food = ref.watch(foodSettingsProvider);
    final bool loaded = food != null;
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
        if (food?.household != null)
          SettingsFoot(FoodSettingsWords.sharedFoot(_partnerName(ref, food!))),
      ],
    );
  }
}

Widget _loadingOrLocked(WidgetRef ref) =>
    ref.watch(householdProvider).value is HouseholdLocked
    ? const SettingsFoot(FoodSettingsWords.locked)
    : const SettingsLoading();
