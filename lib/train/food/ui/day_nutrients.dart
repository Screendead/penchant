import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/reference_intakes.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/guide_why.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Whose reference intakes a day is set against.
/// [dairyFree]: breastfeeding with dairy cut out (intakeDairyFree).
typedef FoodPerson = ({int age, ReferenceSex? sex, bool dairyFree});

const String notKnown = 'Not known';

/// "82% known", when the day's figure for [n] is not all of it.
String? knownWords(FoodDay day, Nutrient n) {
  // A supplement's share of the day's energy says nothing of how much was
  // taken.
  if (day.totals[n] == null || n == Nutrient.creatineG) return null;
  final double share = day.totals.shareOf(n);
  if (share >= 1) return null;
  return '${math.max(1, math.min(99, (share * 100).round()))}% known';
}

/// The day's energy, and its protein against the meal guide's range.
class DayEnergyCard extends StatelessWidget {
  const DayEnergyCard({super.key, required this.day, required this.guide});

  final FoodDay day;
  final NutritionGuide? guide;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final Color ink = Theme.of(context).colorScheme.onSurface;
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: ink);
    final double? protein = day.totals[Nutrient.proteinG];
    final NutritionGuide? guide = this.guide;

    Widget figure(Nutrient n, TrainNumeralSize size) {
      final double? v = day.totals[n];
      if (v == null) {
        return Text(
          notKnown,
          style: DialTypeScale.displayM.copyWith(color: ink),
        );
      }
      final String words = figureNumber(n, v, est: day.est(n));
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TrainNumeral(
          words,
          size: size,
          unit: n.unit,
          color: train.sun.ink,
          semanticsLabel: '${spokenFigure(words)} ${n.unit}',
        ),
      );
    }

    Widget known(Nutrient n) => switch (knownWords(day, n)) {
      final String words => Text(words, style: small),
      null => const SizedBox.shrink(),
    };

    return TrainCard(
      hue: train.sun,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'ENERGY',
            style: TrainTypeScale.eyebrow.copyWith(color: train.sun.ink),
          ),
          const SizedBox(height: DialSpace.xxs),
          figure(Nutrient.kcal, TrainNumeralSize.l),
          known(Nutrient.kcal),
          const SizedBox(height: DialSpace.l),
          Text(
            'PROTEIN',
            style: TrainTypeScale.eyebrow.copyWith(color: train.sun.ink),
          ),
          const SizedBox(height: DialSpace.xxs),
          figure(Nutrient.proteinG, TrainNumeralSize.m),
          known(Nutrient.proteinG),
          if (guide != null && protein != null) ...<Widget>[
            const SizedBox(height: DialSpace.xxs),
            TrainRangeBar(
              min: 0,
              max: math.max(guide.proteinAimHighG * 1.3, protein * 1.05),
              value: protein,
              low: guide.proteinAimLowG.toDouble(),
              high: guide.proteinAimHighG.toDouble(),
              hue: train.sun,
            ),
          ],
          if (guide != null)
            Text(
              protein == null
                  ? 'Your meal guide aims for ${guide.proteinAimLowG}–'
                        '${guide.proteinAimHighG} g a day.'
                  : 'The band is your meal guide’s aim, in grams.',
              style: small,
            ),
          if (guide != null) GuideWhyLink(guide: guide),
        ],
      ),
    );
  }
}

/// The day's other nutrients, group by group: each figure known, its share
/// of a day's reference intake where there is one, and how much of the day
/// it covers; then the names of those not known.
class DayNutrients extends StatelessWidget {
  const DayNutrients({
    super.key,
    required this.day,
    required this.person,
    required this.onOpen,
  });

  final FoodDay day;
  final FoodPerson person;

  /// Opens a nutrient's trend.
  final ValueChanged<Nutrient> onOpen;

  static const String knownNote =
      '“80% known” means that food with 80% of the day’s energy gives the '
      'figure. The rest doesn’t say.';
  static const String referenceNote =
      'Set against the UK’s recommended daily intakes, or the EU’s for '
      'vitamins E and K, pantothenic acid, biotin and manganese.';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final (NutrientGroup group, String title) in nutrientGroups)
        ..._group(context, group, title),
      if (Nutrient.values.any((Nutrient n) => knownWords(day, n) != null))
        const FoodFoot(knownNote),
      const FoodFoot(referenceNote),
      const SizedBox(height: DialSpace.xl),
    ],
  );

  List<Widget> _group(BuildContext context, NutrientGroup group, String title) {
    final List<Nutrient> all = <Nutrient>[
      for (final Nutrient n in Nutrient.values)
        if (n.group == group && n != Nutrient.kcal && n != Nutrient.proteinG) n,
    ];
    final List<Nutrient> known = <Nutrient>[
      for (final Nutrient n in all)
        if (day.totals[n] != null) n,
    ];
    final List<String> not = <String>[
      for (final Nutrient n in all)
        if (day.totals[n] == null)
          n.label.substring(0, 1).toLowerCase() + n.label.substring(1),
    ];
    // No label has to give these, so their absence says nothing.
    if (group == NutrientGroup.more && known.isEmpty) return const <Widget>[];
    return <Widget>[
      TrainSectionLabel(title),
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: known.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(DialSpace.m),
                child: Text(
                  'None known. Nothing logged this day gives a figure.',
                  style: foodSmall(context),
                ),
              )
            : TrainRows(
                inset: DialSpace.m,
                children: <Widget>[
                  for (final Nutrient n in known)
                    _NutrientRow(
                      day: day,
                      nutrient: n,
                      reference: referenceIntake(
                        n,
                        age: person.age,
                        sex: person.sex,
                        dairyFree: person.dairyFree,
                      ),
                      onTap: () => onOpen(n),
                    ),
                  if (not.isNotEmpty && group != NutrientGroup.more)
                    Padding(
                      padding: const EdgeInsets.all(DialSpace.m),
                      child: Text(
                        '$notKnown: ${not.join(', ')}',
                        style: foodSmall(context),
                      ),
                    ),
                ],
              ),
      ),
      const SizedBox(height: DialSpace.l),
    ];
  }
}

class _NutrientRow extends StatelessWidget {
  const _NutrientRow({
    required this.day,
    required this.nutrient,
    required this.reference,
    required this.onTap,
  });

  final FoodDay day;
  final Nutrient nutrient;
  final ReferenceIntake? reference;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final double v = day.totals[nutrient]!;
    final ReferenceIntake? ref = reference;
    final double part = ref == null ? 0 : v / ref.amount;
    final String value = figureWords(nutrient, v, est: day.est(nutrient));
    final String? against = ref == null
        ? null
        : ref.limit
        ? 'At most ${referenceWords(nutrient, ref.amount)} a day'
        : '${formatCount((part * 100).round())}% of '
              '${referenceWords(nutrient, ref.amount)}';
    final String? known = knownWords(day, nutrient);
    final TextStyle small = foodSmall(context);
    return Semantics(
      button: true,
      label: <String>[
        nutrient.label,
        spokenFigure(value),
        ?against,
        ?known,
      ].join(', '),
      hint: 'Opens its trend',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DialSpace.m,
            vertical: 11,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              FoodEnds(name: nutrient.label, value: value),
              if (ref != null) ...<Widget>[
                const SizedBox(height: 7),
                TrainMeter(
                  value: math.min(1, part),
                  height: 6,
                  hue: TrainColors.of(context).sun,
                ),
              ],
              if (against != null || known != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: <Widget>[
                      if (against != null) Text(against, style: small),
                      if (known != null) Text(known, style: small),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
