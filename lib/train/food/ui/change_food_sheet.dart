import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

/// What the person wants changed about the food that went with an entry.
enum FoodChange { amount, food, counts, remove }

/// The ways to change a food already logged; closes with the one tapped.
class ChangeFoodSheet extends StatelessWidget {
  const ChangeFoodSheet({
    super.key,
    required this.title,
    required this.figures,
    required this.amount,
    required this.counts,
    this.entryStays = true,
  });

  final String title;
  final String figures;
  final String amount;

  /// The habits it counts as, in words; null for a food that is not saved,
  /// which counts as nothing next time.
  final String? counts;

  /// Whether taking the food off leaves the entry it went with.
  final bool entryStays;

  static const String howMuch = 'How much';
  static const String another = 'Another food';
  static const String anotherDetail = 'From the foods you’ve had';
  static const String countsAs = 'What it counts as';
  static const String nothing = 'None of your habits';
  static const String takeOff = 'Take the food off';
  static const String takeOffFoot =
      'Your entry stays. Deleting the entry takes both.';

  static Future<FoodChange?> show(
    BuildContext context,
    ChangeFoodSheet sheet,
  ) => showModalBottomSheet<FoodChange>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => sheet,
  );

  @override
  Widget build(BuildContext context) {
    void close(FoodChange with_) => Navigator.of(context).pop(with_);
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
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              children: <Widget>[
                TrainInboxRow(
                  icon: const StrokeIcon(DialGlyph.pencil),
                  title: howMuch,
                  detail: amount,
                  onTap: () => close(FoodChange.amount),
                ),
                TrainInboxRow(
                  icon: const TrainIcon(TrainGlyph.swap),
                  title: another,
                  detail: anotherDetail,
                  onTap: () => close(FoodChange.food),
                ),
                if (counts case final String words)
                  TrainInboxRow(
                    icon: const TrainIcon(TrainGlyph.flag),
                    title: countsAs,
                    detail: words.isEmpty ? nothing : words,
                    onTap: () => close(FoodChange.counts),
                  ),
              ],
            ),
          ),
          const SizedBox(height: DialSpace.xs),
          TrainButton(
            label: takeOff,
            kind: TrainButtonKind.quiet,
            danger: true,
            onPressed: () => close(FoodChange.remove),
          ),
          if (entryStays)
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
