import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/food_day.dart' show spokenFigure;
import 'package:tracker/train/ui/train_ui.dart';

/// What the coach logged, under its words: the figures, what it counted as
/// and the row's own steps beneath.
class CoachMealRow extends StatelessWidget {
  const CoachMealRow({
    super.key,
    required this.what,
    required this.figures,
    this.counts = const <CountedHabit>[],
    this.below = const <Widget>[],
    this.actions = const <Widget>[],
    this.was,
    this.now,
  });

  final String what;
  final String figures;
  final List<CountedHabit> counts;
  final List<Widget> below;
  final List<Widget> actions;
  final String? was;
  final String? now;

  @override
  Widget build(BuildContext context) => TrainChangeRow(
    glyph: TrainGlyph.food,
    what: what,
    was: was,
    now: now,
    below: <Widget>[
      if (figures.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            figures,
            semanticsLabel: spokenFigure(figures),
            style: DialTypeScale.bodyS.copyWith(
              color: DialColors.of(context).muted,
            ),
          ),
        ),
      CountChips(counts, gap: 7),
      ...below,
      if (actions.isNotEmpty) Wrap(spacing: 20, children: actions),
    ],
  );
}
