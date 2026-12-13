import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/ui/household_page.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/kitchen/food_budget_provider.dart';
import 'package:tracker/train/kitchen/ui/supermarket_page.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/children_pages.dart';
import 'package:tracker/train/settings/food_pages.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/widgets/settings_card.dart';

/// The rows of Settings' Food section, which is hidden while this is empty.
List<Widget> foodSettingsRows(BuildContext context, WidgetRef ref) {
  // The supermarket is kept in the training profile, so it waits for one.
  final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
  return <Widget>[
    if (profile != null)
      CardRow(
        label: SupermarketWords.title,
        value: Text(profile.supermarket?.label ?? SupermarketWords.none),
        glyph: DialGlyph.right,
        onTap: () => pushSettings<void>(context, const SupermarketPage()),
      ),
    if (ref.watch(foodSettingsProvider) case final FoodSettings food)
      ...foodBudgetRows(context, ref, food),
    const ChildrenRow(),
    CardRow(
      label: HouseholdCopy.settingsLabel,
      value: Text(HouseholdPage.rowValue(ref.watch(householdProvider))),
      glyph: DialGlyph.right,
      onTap: () => Navigator.of(context).pushNamed(HouseholdPage.route),
    ),
  ];
}
