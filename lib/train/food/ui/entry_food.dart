import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/food_day.dart' show spokenFigure;
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// The food that went with an entry, over the entry's fields: what it was,
/// its figures and the other habits it counts as. A tap changes it.
class EntryFoodCard extends StatelessWidget {
  const EntryFoodCard({
    super.key,
    required this.title,
    required this.figures,
    required this.also,
    required this.onTap,
  });

  final String title;
  final String figures;
  final List<CountedHabit> also;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return _Tile(
      onTap: onTap,
      hint: 'Changes the food',
      child: Row(
        children: <Widget>[
          TrainIcon(TrainGlyph.food, size: 20, color: scheme.onSurface),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: DialTypeScale.label.copyWith(color: scheme.onSurface),
                ),
                if (figures.isNotEmpty)
                  Text(
                    figures,
                    semanticsLabel: spokenFigure(figures),
                    style: DialTypeScale.bodyS.copyWith(
                      fontSize: 12.5,
                      color: colors.muted,
                    ),
                  ),
                CountChips(also, lead: 'Also counts as', gap: 4),
              ],
            ),
          ),
          if (onTap != null) ...<Widget>[
            const SizedBox(width: 8),
            StrokeIcon(DialGlyph.pencil, size: 17, color: colors.muted),
          ],
        ],
      ),
    );
  }
}

/// In place of the card on an entry with no food, of a habit that could have
/// one.
class EntryAddFood extends StatelessWidget {
  const EntryAddFood({super.key, required this.onTap, this.label = add});

  static const String add = 'Add the food or drink';

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return _Tile(
      onTap: onTap,
      child: Row(
        children: <Widget>[
          TrainIcon(TrainGlyph.food, size: 20, color: colors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: DialTypeScale.label.copyWith(color: scheme.onSurface),
            ),
          ),
          const SizedBox(width: 8),
          StrokeIcon(DialGlyph.plus, size: 17, color: colors.muted),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, required this.onTap, this.hint});

  final Widget child;
  final VoidCallback? onTap;
  final String? hint;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: onTap != null,
      hint: onTap == null ? null : hint,
      child: Material(
        color: DialColors.of(context).surface2,
        borderRadius: skinRadius(context, DialRadius.tile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}
