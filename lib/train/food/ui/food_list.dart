import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/food_day.dart' show spokenFigure;
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// One thing to log or choose again.
@immutable
class FoodChoice {
  const FoodChoice({
    required this.name,
    required this.amount,
    required this.figures,
    required this.onTap,
    this.counts = const <CountedHabit>[],
    this.picked = false,
  });

  final String name;

  /// "500 ml", "as this morning".
  final String amount;
  final String figures;
  final List<CountedHabit> counts;
  final bool picked;
  final VoidCallback? onTap;
}

/// Foods known already, a row and a tap each, with a search past
/// [searchFrom] of them.
class FoodList extends StatefulWidget {
  const FoodList({super.key, required this.foods, this.adds = true});

  final List<FoodChoice> foods;

  /// Whether a tap logs the food, rather than choosing it.
  final bool adds;

  static const int searchFrom = 8;
  static const String search = 'Search your foods';

  @override
  State<FoodList> createState() => _FoodListState();
}

class _FoodListState extends State<FoodList> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final String q = _query.text.trim().toLowerCase();
    final List<FoodChoice> found = <FoodChoice>[
      for (final FoodChoice f in widget.foods)
        if (f.name.toLowerCase().contains(q)) f,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.foods.length > FoodList.searchFrom)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: FoodList.search,
                prefixIcon: Padding(
                  padding: EdgeInsets.only(left: 16, right: 8),
                  child: StrokeIcon(DialGlyph.search, size: 20),
                ),
                prefixIconConstraints: BoxConstraints(minWidth: 44),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        if (found.isEmpty && q.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Text(
              'No food matches “${_query.text.trim()}”.',
              style: foodSmall(context),
            ),
          ),
        for (final (int i, FoodChoice f) in found.indexed) ...<Widget>[
          if (i > 0) SizedBox(height: 1, child: ColoredBox(color: colors.line)),
          _Row(f, adds: widget.adds),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.food, {required this.adds});

  final FoodChoice food;
  final bool adds;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final String detail = <String>[
      food.amount,
      if (food.figures.isNotEmpty) food.figures,
    ].join(' · ');
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: adds ? null : food.picked,
        hint: adds ? 'Logs it now' : null,
        child: InkWell(
          onTap: food.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(food.name, style: foodTitle(context)),
                      Text(
                        detail,
                        semanticsLabel: spokenFigure(
                          detail.replaceAll(' · ', ', '),
                        ),
                        style: foodSmall(context),
                      ),
                      CountChips(food.counts, gap: 2),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (adds || food.picked)
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: scheme.surfaceContainerHigh,
                      shape: Skin.of(
                        context,
                      ).circle(BorderSide(color: colors.line)),
                    ),
                    child: SizedBox.square(
                      dimension: 32,
                      child: Center(
                        child: StrokeIcon(
                          adds ? DialGlyph.plus : DialGlyph.check,
                          size: 16,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
