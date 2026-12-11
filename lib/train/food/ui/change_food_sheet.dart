import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

/// What the person wants changed about the food that went with an entry.
enum FoodChange { amount, food, counts, remove }

/// The ways to change a food already logged; [onPick] takes the one tapped.
/// A meal of several items is one sheet too: each item, to change its amount
/// ([onItem]), and the meal's one delete.
class ChangeFoodSheet extends StatelessWidget {
  const ChangeFoodSheet({
    super.key,
    required this.title,
    required this.figures,
    required this.amount,
    required this.counts,
    required this.onPick,
    this.canSwap = true,
    this.ofEntry = true,
    this.items,
    this.onItem,
  });

  final String title;
  final String figures;
  final String amount;

  /// The habits it counts as, in words; null for a food that is not saved,
  /// which counts as nothing next time.
  final String? counts;

  /// Whether it can be another food: it goes with an entry.
  final bool canSwap;

  /// Whether it is an entry's, which taking the food off leaves, rather than
  /// a meal's.
  final bool ofEntry;
  final ValueChanged<FoodChange> onPick;

  /// A meal's several items, each its title and figures, in place of the one
  /// food's rows.
  final List<({String title, String detail})>? items;
  final ValueChanged<int>? onItem;

  static const String howMuch = 'How much';
  static const String another = 'Another food';
  static const String anotherDetail = 'From the foods you’ve had';
  static const String countsAs = 'What it counts as';
  static const String nothing = 'None of your habits';
  static const String takeOff = 'Take the food off';
  static const String takeOffFoot =
      'Your entry stays. Deleting the entry takes both.';

  static const String deleteMeal = 'Delete this meal';

  @override
  Widget build(BuildContext context) {
    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: DialTypeScale.displayM.copyWith(
                      fontSize: 20,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          if (figures.isNotEmpty) Text(figures, style: foodSmall(context)),
          const SizedBox(height: 14),
          if (items?.isEmpty ?? false)
            const SizedBox.shrink()
          else
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                children: <Widget>[
                  if (items
                      case final List<({String title, String detail})> all)
                    for (final (int i, ({String title, String detail}) item)
                        in all.indexed)
                      TrainInboxRow(
                        icon: const StrokeIcon(DialGlyph.pencil),
                        title: item.title,
                        detail: item.detail,
                        onTap: () => onItem?.call(i),
                      )
                  else ...<Widget>[
                    TrainInboxRow(
                      icon: const StrokeIcon(DialGlyph.pencil),
                      title: howMuch,
                      detail: amount,
                      onTap: () => onPick(FoodChange.amount),
                    ),
                    if (canSwap)
                      TrainInboxRow(
                        icon: const TrainIcon(TrainGlyph.swap),
                        title: another,
                        detail: anotherDetail,
                        onTap: () => onPick(FoodChange.food),
                      ),
                    if (counts case final String words)
                      TrainInboxRow(
                        icon: const TrainIcon(TrainGlyph.flag),
                        title: countsAs,
                        detail: words.isEmpty ? nothing : words,
                        onTap: () => onPick(FoodChange.counts),
                      ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: DialSpace.xs),
          TrainButton(
            label: ofEntry ? takeOff : deleteMeal,
            kind: TrainButtonKind.quiet,
            danger: true,
            onPressed: () => onPick(FoodChange.remove),
          ),
          if (ofEntry)
            Text(
              takeOffFoot,
              textAlign: TextAlign.center,
              style: foodSmall(context),
            ),
        ],
      ),
    );
  }
}
