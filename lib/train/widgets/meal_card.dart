import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/widgets/settings_card.dart';

/// The one-meal guide: the protein to aim for, big, with the floor under
/// it; then the guide's own lines (sources, fat, creatine, the optional
/// protein after lifting, the weekly weight check) and how thin the evidence
/// for one meal a day is.
class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.guide});

  final NutritionGuide guide;

  static const String title = 'The meal';
  static const String proteinUnit = 'g protein';
  static const String honesty =
      'No trial has tested one meal a day while building muscle, so this is '
      'the best reading of thin evidence.';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final TextStyle copy = theme.textTheme.bodyMedium!;
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );

    // The line that only restates the figures above is left out.
    final String aim = '${guide.proteinAimLowG}–${guide.proteinAimHighG}';
    final List<String> lines = <String>[
      for (final String line in guide.lines)
        if (!line.contains(aim)) line,
    ];

    return DialCard(
      top: 0,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.labelMedium!.copyWith(
                    color: colors.muted,
                  ),
                ),
              ),
              const SizedBox(height: DialSpace.xxs),
              MergeSemantics(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: DialSpace.xs,
                  children: <Widget>[
                    Text(
                      '${guide.proteinAimLowG}–${guide.proteinAimHighG}',
                      style: type.monoXL.copyWith(fontSize: 36, height: 1.15),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        proteinUnit,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  ],
                ),
              ),
              Text.rich(
                TextSpan(
                  style: quiet,
                  children: <InlineSpan>[
                    const TextSpan(text: 'At least '),
                    TextSpan(
                      text: '${guide.proteinLowG}',
                      style: type.monoM.copyWith(
                        fontSize: 13,
                        height: 18 / 13,
                        color: colors.muted,
                      ),
                    ),
                    const TextSpan(text: ' g'),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (lines.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < lines.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : DialSpace.xs),
                    child: Text(lines[i], style: copy),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Text(honesty, style: quiet),
        ),
      ],
    );
  }
}
