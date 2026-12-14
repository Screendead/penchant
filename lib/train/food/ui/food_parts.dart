import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';

TextStyle foodTitle(BuildContext context) => DialTypeScale.label.copyWith(
  color: Theme.of(context).colorScheme.onSurface,
);

TextStyle foodSmall(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

/// Whether what sits side by side stacks (design.md, "Train").
bool foodStacks(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// A small line under a card.
class FoodFoot extends StatelessWidget {
  const FoodFoot(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, DialSpace.xs, 4, 0),
    child: Text(text, style: foodSmall(context)),
  );
}

/// Every nutrient of the contract, as the page groups them.
const List<(NutrientGroup, String)> nutrientGroups = <(NutrientGroup, String)>[
  (NutrientGroup.label, 'On the label'),
  (NutrientGroup.vitamin, 'Vitamins'),
  (NutrientGroup.mineral, 'Minerals'),
  (NutrientGroup.more, 'Also'),
];

/// [among] as a list to choose one from, grouped; the one [shown] ticked.
class NutrientList extends StatelessWidget {
  const NutrientList({
    super.key,
    required this.among,
    required this.onPick,
    this.shown,
  });

  final Set<Nutrient> among;
  final Nutrient? shown;
  final ValueChanged<Nutrient> onPick;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final (NutrientGroup group, String words) in nutrientGroups)
        if (among.any((Nutrient n) => n.group == group)) ...<Widget>[
          TrainSectionLabel(words),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: DialSpace.m,
              children: <Widget>[
                for (final Nutrient n in Nutrient.values)
                  if (n.group == group && among.contains(n))
                    TrainPickRow(
                      title: n.label,
                      picked: n == shown,
                      exclusive: true,
                      onTap: () => onPick(n),
                    ),
              ],
            ),
          ),
          const SizedBox(height: DialSpace.l),
        ],
    ],
  );
}

/// Asks for one of [among].
Future<Nutrient?> askNutrient(
  BuildContext context, {
  required String title,
  required Set<Nutrient> among,
  Nutrient? shown,
}) => showModalBottomSheet<Nutrient>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  // The sheet inside draws its own frame; this clear host has none.
  shape: const RoundedRectangleBorder(),
  builder: (BuildContext context) => TrainSheet(
    title: title,
    children: <Widget>[
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.62,
        ),
        child: SingleChildScrollView(
          child: NutrientList(
            among: among,
            shown: shown,
            onPick: (Nutrient n) => Navigator.of(context).pop(n),
          ),
        ),
      ),
    ],
  ),
);

/// A name and its value at the two ends of a row, the value under the name
/// at large text.
class FoodEnds extends StatelessWidget {
  const FoodEnds({
    super.key,
    required this.name,
    required this.value,
    this.strong = true,
  });

  final String name;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final TextStyle small = foodSmall(context);
    final Widget label = Text(name, style: strong ? foodTitle(context) : small);
    final Widget figure = Text(
      value,
      semanticsLabel: spokenFigure(value),
      style: strong
          ? foodTitle(context).copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            )
          : small,
    );
    if (foodStacks(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[label, figure],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: label),
        const SizedBox(width: 12),
        figure,
      ],
    );
  }
}
