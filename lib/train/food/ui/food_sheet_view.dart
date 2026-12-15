import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/food/ui/food_list.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

/// Food to log or to choose: the ways in, where there are any, over the
/// foods known already.
class FoodSheetView extends StatelessWidget {
  const FoodSheetView({
    super.key,
    required this.foods,
    this.title = logTitle,
    this.adds = true,
    this.onPhoto,
    this.onSay,
    this.onShop,
    this.loading = false,
    this.foot,
  });

  final String title;
  final List<FoodChoice> foods;
  final bool adds;
  final VoidCallback? onPhoto;
  final VoidCallback? onSay;

  /// Logs a food shop's total rather than something eaten.
  final VoidCallback? onShop;
  final bool loading;

  /// Under the list: a way to have none, when choosing.
  final Widget? foot;

  static const String logTitle = 'Food';
  static const String photo = 'Photo';
  static const String say = 'Say or type it';
  static const String shop = 'Log a shop';
  static const String offline = 'One tap, no signal needed';
  static const String none = 'No foods yet';
  static const String noneBody =
      'Send your coach a photo of a label, or say what you had. After that it '
      'is here, a tap away.';

  @override
  Widget build(BuildContext context) {
    final List<Widget> ways = <Widget>[
      if (onPhoto != null)
        TrainButton(
          label: photo,
          kind: TrainButtonKind.outline,
          icon: const TrainIcon(TrainGlyph.camera),
          onPressed: onPhoto,
        ),
      if (onSay != null)
        TrainButton(
          label: say,
          kind: TrainButtonKind.outline,
          icon: const StrokeIcon(DialGlyph.mic),
          onPressed: onSay,
        ),
    ];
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
          const SizedBox(height: 14),
          if (ways.isNotEmpty) ...<Widget>[
            if (foodStacks(context))
              for (final (int i, Widget w) in ways.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  child: w,
                )
            else
              Row(
                spacing: 8,
                children: <Widget>[
                  for (final Widget w in ways) Expanded(child: w),
                ],
              ),
            const SizedBox(height: 18),
          ],
          if (onShop != null) ...<Widget>[
            TrainButton(
              key: const ValueKey<String>('food-sheet-shop'),
              label: shop,
              kind: TrainButtonKind.quiet,
              icon: const TrainIcon(TrainGlyph.basket),
              onPressed: onShop,
            ),
            const SizedBox(height: 10),
          ],
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: DialSpace.xl),
              child: Center(child: CircularProgressIndicator.adaptive()),
            )
          else if (foods.isEmpty)
            TrainEmpty(
              art: InkArt.card,
              hue: TrainColors.of(context).sun,
              title: none,
              body: noneBody,
            )
          else ...<Widget>[
            if (adds) const TrainSectionLabel(offline),
            FoodList(foods: foods, adds: adds),
          ],
          ?foot,
        ],
      ),
    );
  }
}
