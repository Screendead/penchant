import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/guide_why.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// "Eating to match", on Food: the day's protein to aim for, big, with the
/// floor under it and a link to why each item fits them (GuideWhyPage); then
/// the guide's other lines in its order and, when the evidence under it is
/// thin, how thin. Every sentence is the guide's own, so the page says what
/// the coach is told. Under a supplement's line, how much of it today's log
/// holds: the coach logs a dose when told of one.
class EatingPage extends ConsumerWidget {
  const EatingPage({super.key, required this.guide});

  final NutritionGuide guide;

  static const String title = 'Eating to match';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final DateTime today = ref.watch(todayProvider);
    final List<LoggedMeal>? meals = ref.watch(foodLogProvider).value;
    final NutrientTotals? logged = meals == null
        ? null
        : dayTotals(meals, today);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    // The first line is the protein total, which the figure says.
    final List<String> lines = guide.lines.skip(1).toList();
    String? takenWords(int line) {
      final Nutrient? n = guide.taken[line + 1];
      if (n == null || logged == null) return null;
      return switch (logged[n]) {
        final double v when v > 0 => 'Logged today: ${figureWords(n, v)}',
        _ => 'None logged today. Tell the coach when you take it.',
      };
    }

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
              GuideWhyLink(guide: guide),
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
                  if (takenWords(i) case final String words) ...<Widget>[
                    const SizedBox(height: DialSpace.xxs),
                    Text(
                      words,
                      style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                    ),
                  ],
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
