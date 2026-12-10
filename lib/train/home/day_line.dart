import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/widgets/day_dial.dart' show RimMark;
import 'package:tracker/widgets/rim_key.dart';

/// [day]'s food log; null while it loads, and without the journal key, when
/// every meal reads as missing.
final foodDayProvider = Provider.autoDispose.family<FoodDay?, DateTime>((
  Ref ref,
  DateTime day,
) {
  final List<LoggedMeal>? log = ref.watch(foodLogProvider).value;
  return log == null || ref.watch(sealerProvider) == null
      ? null
      : FoodDay.of(log, day);
});

/// The day's figures under the dial: energy, protein and caffeine, as far as
/// its meals give them. It opens the Food page; a day with nothing logged has
/// no line.
class DayLine extends ConsumerWidget {
  const DayLine({super.key, required this.day});

  final DateTime day;

  // How far up it reaches under the dial, whose box is blank there: a full
  // tap target in the mock-up's 36 pt.
  static const double overlap = 8;

  static const List<(Nutrient, String, String)> _figures =
      <(Nutrient, String, String)>[
        (Nutrient.kcal, 'kcal', 'kcal'),
        (Nutrient.proteinG, 'g protein', 'g of protein'),
        (Nutrient.caffeineMg, 'mg caffeine', 'mg of caffeine'),
      ];

  static String meals(int n) =>
      '${formatCount(n)} ${pluralWord(n, one: 'meal', other: 'meals')} logged';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FoodDay? food = ref.watch(foodDayProvider(day));
    if (food == null || food.meals.isEmpty) {
      return const SizedBox(height: overlap);
    }
    final DialColors colors = DialColors.of(context);
    final TextStyle words = DialTypeScale.bodyS.copyWith(
      color: colors.muted,
      fontSize: 13.5,
    );
    final TextStyle numbers = DialType.of(
      context,
    ).monoM.copyWith(fontSize: 17, height: 1.2);
    final List<({String number, String unit, String spoken})> shown =
        <({String number, String unit, String spoken})>[
          for (final (Nutrient n, String unit, String spoken) in _figures)
            if (food.totals[n] case final double v when v > 0)
              (
                number: figureNumber(n, v, est: food.est(n)),
                unit: unit,
                spoken: spoken,
              ),
        ];
    void open() => unawaited(FoodPage.open(context, day: day));

    final List<Widget> figures = <Widget>[
      if (shown.isEmpty) Text(meals(food.meals.length), style: words),
      for (final f in shown)
        Text.rich(
          TextSpan(
            style: words,
            children: <InlineSpan>[
              TextSpan(text: f.number, style: numbers),
              TextSpan(text: ' ${f.unit}'),
            ],
          ),
        ),
    ];
    final bool large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget line = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const RimKey.meal(),
        const SizedBox(width: 9),
        if (large)
          Flexible(child: Wrap(spacing: 10, children: figures))
        else
          Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: figures),
        const SizedBox(width: 4),
        StrokeIcon(DialGlyph.right, size: 14, color: colors.muted),
      ],
    );

    return Semantics(
      button: true,
      label: <String>[
        FoodPage.title,
        if (shown.isEmpty) meals(food.meals.length),
        for (final f in shown) spokenFigure('${f.number} ${f.spoken}'),
      ].join(', '),
      hint: 'Opens the food of this day',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(DialRadius.tile),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: DialSize.minTapTarget),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 2),
              // One line on the narrowest phone.
              child: large
                  ? line
                  : FittedBox(fit: BoxFit.scaleDown, child: line),
            ),
          ),
        ),
      ),
    );
  }
}

/// The item behind each entry its meals name, by the entry's id: the beads of
/// one item are one event.
Map<String, String> mealEvents(FoodDay food) => <String, String>{
  for (final (int m, LoggedMeal meal) in food.meals.indexed)
    for (final (int i, MealItem item) in meal.entry.items.indexed)
      for (final ItemCount c in item.counts ?? const <ItemCount>[])
        c.entry: '$m:$i',
};

/// The meals of [food] with something in them that has no bead on the dial,
/// as the rim's dots: [beads] are its entries. A meal with no time has no place there.
List<RimMark> mealMarks(
  FoodDay food, {
  required Set<String> beads,
  required bool alwaysUse24HourFormat,
  required void Function(LoggedMeal meal) onTap,
}) => <RimMark>[
  for (final (int i, LoggedMeal m) in food.meals.indexed)
    if (m.entry.time case final String time
        when m.entry.items.isEmpty ||
            !m.entry.items.every(
              (MealItem i) =>
                  i.counts?.any((ItemCount c) => beads.contains(c.entry)) ??
                  false,
            ))
      if ((int.parse(time.substring(0, 2)), int.parse(time.substring(3))) case (
        final int hour,
        final int minute,
      ))
        RimMark.meal(
          id: 'meal-${m.id ?? i}',
          minute: hour * 60.0 + minute,
          label: <String>[
            m.entry.text,
            if (m.entry.totals[Nutrient.kcal] case final double v)
              spokenFigure(figureWords(Nutrient.kcal, v, est: m.entry.est)),
            'at ${formatTime(DateTime(food.day.year, food.day.month, food.day.day, hour, minute), alwaysUse24HourFormat: alwaysUse24HourFormat)}',
          ].join(', '),
          onTap: () => onTap(m),
        ),
];
