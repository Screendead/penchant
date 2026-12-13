import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/food_pages.dart';

/// The rows of Settings' Food section, which is hidden while this is empty.
/// Settings > Household (docs/design/household.md) joins here as a `CardRow`.
List<Widget> foodSettingsRows(BuildContext context, WidgetRef ref) =>
    switch (ref.watch(trainingProfileProvider)) {
      AsyncData<TrainingProfile?>(value: final TrainingProfile p) =>
        foodBudgetRows(context, p),
      _ => const <Widget>[],
    };
