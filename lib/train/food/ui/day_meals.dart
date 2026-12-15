import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/apply.dart' show mealDays;
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/event_flow.dart' show changeMealFood;
import 'package:tracker/train/food/ui/event_words.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_edits.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// The day's meals, the latest first and those without a time last. A tap
/// opens a meal's one editor ([changeMealFood]); one an older Penchant
/// logged, which cannot be changed, opens to its items.
class DayMeals extends StatefulWidget {
  const DayMeals({super.key, required this.day});

  final FoodDay day;

  static const String olderNote =
      'An older Penchant logged this one. It can’t be changed, and goes '
      '$mealDays days after its day.';

  @override
  State<DayMeals> createState() => _DayMealsState();
}

class _DayMealsState extends State<DayMeals> {
  String? _open;

  static String _keyOf(LoggedMeal m) =>
      m.id ?? 'older ${m.createdAt.microsecondsSinceEpoch} ${m.entry.text}';

  @override
  Widget build(BuildContext context) => TrainCard(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: TrainRows(
      inset: DialSpace.m,
      children: <Widget>[
        for (final LoggedMeal m in <LoggedMeal>[
          ...widget.day.meals.reversed.where(
            (LoggedMeal m) => m.entry.time != null,
          ),
          ...widget.day.meals.where((LoggedMeal m) => m.entry.time == null),
        ])
          _Meal(
            key: ValueKey<String>(_keyOf(m)),
            meal: m,
            open: _open == _keyOf(m),
            onTap: m.editable
                ? () => unawaited(changeMealFood(context, m))
                : () => setState(
                    () => _open = _open == _keyOf(m) ? null : _keyOf(m),
                  ),
          ),
      ],
    ),
  );
}

class _Meal extends ConsumerWidget {
  const _Meal({
    super.key,
    required this.meal,
    required this.open,
    required this.onTap,
  });

  final LoggedMeal meal;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MealEntry e = meal.entry;
    final Color muted = DialColors.of(context).muted;
    final String figures = mealFigures(e.totals.sum, est: e.est);
    final List<CountedHabit> counted = countedIn(e.items);
    final String detail = <String>[
      figures.isEmpty ? 'No figures' : figures,
      ?restsOn(e.items),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: meal.editable ? null : open,
          label: <String>[
            ?e.time,
            e.text,
            spokenFigure(detail.replaceAll(' · ', ', ')),
            ?countedWords(ref, counted),
          ].join(', '),
          hint: meal.editable ? 'Changes or deletes it' : null,
          excludeSemantics: true,
          onTap: onTap,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(DialSpace.m, 12, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (e.time case final String time)
                          Text(
                            time,
                            style: DialTypeScale.monoM.copyWith(
                              fontSize: 13,
                              color: muted,
                            ),
                          ),
                        Text(
                          e.text,
                          maxLines: open || foodStacks(context) ? null : 2,
                          overflow: open || foodStacks(context)
                              ? null
                              : TextOverflow.ellipsis,
                          style: foodTitle(context),
                        ),
                        Text(detail, style: foodSmall(context)),
                        CountChips(counted, gap: 3),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (meal.editable)
                    StrokeIcon(DialGlyph.pencil, size: 16, color: muted)
                  else
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: trainDuration(context, TrainMotion.chipSelect),
                      child: StrokeIcon(DialGlyph.down, size: 18, color: muted),
                    ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: trainStill(context)
              ? Duration.zero
              : TrainMotion.inboxResolve,
          curve: DialMotion.travel,
          alignment: Alignment.topCenter,
          child: open
              ? _Items(meal: meal)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

// An older meal's items, which cannot be changed.
class _Items extends StatelessWidget {
  const _Items({required this.meal});

  final LoggedMeal meal;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(DialSpace.s, 0, DialSpace.s, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (meal.entry.items.length > 1)
          for (final MealItem item in meal.entry.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _Item(item: item),
            ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
          child: Text(DayMeals.olderNote, style: foodSmall(context)),
        ),
      ],
    ),
  );
}

class _Item extends ConsumerWidget {
  const _Item({required this.item});

  final MealItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DialColors dial = DialColors.of(context);
    final String figures = mealFigures(item.nutrients, est: item.est);
    final String words =
        '${itemSize(item, ref.watch(savedFoodsProvider).value ?? const <Food>[])} '
        '${item.name}';
    final String detail = <String>[
      figures.isEmpty ? 'No figures' : figures,
      ?restsOn(<MealItem>[item]),
    ].join(' · ');
    final List<CountedHabit> counted = countedIn(<MealItem>[item]);
    return Semantics(
      label: <String>[
        words,
        spokenFigure(detail.replaceAll(' · ', ', ')),
        ?countedWords(ref, counted),
      ].join(', '),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dial.surface2,
          borderRadius: skinRadius(context, 12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(words, style: foodTitle(context).copyWith(fontSize: 14)),
              Text(detail, style: foodSmall(context)),
              CountChips(counted, gap: 3),
            ],
          ),
        ),
      ),
    );
  }
}

/// Changes the amount of the item at [index] of [meal], or takes it out.
Future<void> showAmountSheet(
  BuildContext context, {
  required LoggedMeal meal,
  required int index,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  // The sheet inside draws its own frame; this clear host has none.
  shape: const RoundedRectangleBorder(),
  builder: (BuildContext context) => AmountSheet(meal: meal, index: index),
);

class AmountSheet extends ConsumerStatefulWidget {
  const AmountSheet({super.key, required this.meal, required this.index});

  final LoggedMeal meal;
  final int index;

  static const String save = 'Save';
  static const String takeOut = 'Take it out of the meal';
  static const String unread = 'Enter an amount, like 150.';

  @override
  ConsumerState<AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends ConsumerState<AmountSheet> {
  late final MealItem _item = widget.meal.entry.items[widget.index];
  late final TextEditingController _text = TextEditingController(
    text: formatAmount(_item.amount),
  );
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String? get _trouble {
    final double? to = parseAmount(_text.text)?.toDouble();
    return to == null ? AmountSheet.unread : amountTrouble(_item, to);
  }

  Future<void> _set(double? to) async {
    final NavigatorState navigator = Navigator.of(context);
    final FoodEdits edits = FoodEdits(ref, context);
    setState(() => _saving = true);
    // A refusal is said under the sheet, so it closes either way.
    navigator.pop();
    await edits.setAmount(widget.meal, widget.index, _item, to);
  }

  @override
  Widget build(BuildContext context) {
    final String? trouble = _trouble;
    final double? to = trouble == null
        ? parseAmount(_text.text)!.toDouble()
        : null;
    final bool same = to == _item.amount;
    final MealItem shown = to == null ? _item : _item.withAmount(to);
    final String figures = mealFigures(shown.nutrients, est: shown.est);
    final VoidCallback? save = to == null || same || _saving
        ? null
        : () => unawaited(_set(to));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: TrainSheet(
          title: _item.name,
          children: <Widget>[
            TextField(
              controller: _text,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                LengthLimitingTextInputFormatter(7),
              ],
              textAlign: TextAlign.center,
              style: TrainTypeScale.numeralM.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
              decoration: InputDecoration(
                labelText: 'Amount',
                suffixText: _item.unit.measured
                    ? _item.unit.name
                    : pluralWord(
                        to ?? _item.amount,
                        one: _item.unit.name,
                        other: '${_item.unit.name}s',
                      ),
                errorText: trouble,
                errorMaxLines: 3,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => save?.call(),
            ),
            const SizedBox(height: DialSpace.s),
            Text(
              figures.isEmpty ? 'No figures' : figures,
              semanticsLabel: spokenFigure(figures),
              textAlign: TextAlign.center,
              style: foodTitle(context),
            ),
            if (shown.est)
              Text(
                'An estimate',
                textAlign: TextAlign.center,
                style: foodSmall(context),
              ),
            const SizedBox(height: DialSpace.l),
            TrainButton(label: AmountSheet.save, large: true, onPressed: save),
            if (widget.meal.entry.items.length > 1)
              TrainButton(
                label: AmountSheet.takeOut,
                kind: TrainButtonKind.quiet,
                onPressed: _saving ? null : () => unawaited(_set(null)),
              ),
          ],
        ),
      ),
    );
  }
}
