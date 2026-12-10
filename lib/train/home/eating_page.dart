import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// "Eating to match", from Plan: the day's protein to aim for, big, with
/// the floor under it; then the guide's other lines in its order (the split
/// over meals, sources, energy, creatine, protein after lifting, the weekly
/// weight check) and, when the evidence under it is thin, how thin. Every
/// sentence is the guide's own, so the page says what the coach is told.
class EatingPage extends StatelessWidget {
  const EatingPage({super.key, required this.guide});

  final NutritionGuide guide;

  static const String title = 'Eating to match';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    // The first line is the protein total, which the figure says.
    final List<String> lines = guide.lines.skip(1).toList();
    return TrainRoute(
      title: title,
      children: <Widget>[
        TrainCard(
          hue: train.sun,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'PROTEIN A DAY',
                style: TrainTypeScale.eyebrow.copyWith(color: train.sun.ink),
              ),
              const SizedBox(height: DialSpace.xs),
              TrainNumeral(
                '${guide.proteinAimLowG}–${guide.proteinAimHighG}',
                unit: 'g',
                color: train.sun.ink,
                semanticsLabel:
                    '${guide.proteinAimLowG} to ${guide.proteinAimHighG} '
                    'grams of protein a day',
              ),
              const SizedBox(height: DialSpace.xxs),
              Text(
                'At least ${guide.proteinLowG} g',
                style: DialTypeScale.label.copyWith(
                  fontSize: 14,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        if (lines.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel('How to get there'),
          TrainCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (int i, String line) in lines.indexed) ...<Widget>[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: DialSpace.s,
                      ),
                      child: Divider(height: 1, color: dial.line),
                    ),
                  Text(
                    line,
                    style: DialTypeScale.body.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (guide.caveat case final String caveat) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          Text(caveat, style: DialTypeScale.bodyS.copyWith(color: dial.muted)),
        ],
        const SizedBox(height: DialSpace.xl),
      ],
    );
  }
}
