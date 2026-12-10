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
import 'package:tracker/train/food/ui/event_words.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_edits.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The day's meals, the latest first and those without a time last, each
/// opening to its items.
class DayMeals extends StatefulWidget {
  const DayMeals({super.key, required this.day, this.opened});

  final FoodDay day;

  /// The meal open and in view at first.
  final String? opened;

  static const String deleteMeal = 'Delete meal';
  static const String olderNote =
      'An older Penchant logged this one. It can’t be changed, and goes '
      '$mealDays days after its day.';

  @override
  State<DayMeals> createState() => _DayMealsState();
}

class _DayMealsState extends State<DayMeals> {
  late String? _open = widget.opened;
  final GlobalKey _first = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.opened == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_first.currentContext case final BuildContext c) {
        unawaited(Scrollable.ensureVisible(c, alignment: 0.2));
      }
    });
  }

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
            key: m.id != null && m.id == widget.opened
                ? _first
                : ValueKey<String>(_keyOf(m)),
            meal: m,
            open: _open == _keyOf(m),
            onTap: () =>
                setState(() => _open = _open == _keyOf(m) ? null : _keyOf(m)),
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
          expanded: open,
          label: <String>[
            ?e.time,
            e.text,
            spokenFigure(detail.replaceAll(' · ', ', ')),
            ?countedWords(ref, counted),
          ].join(', '),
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

class _Items extends ConsumerWidget {
  const _Items({required this.meal});

  final LoggedMeal meal;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(DialSpace.s, 0, DialSpace.s, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (meal.editable || meal.entry.items.length > 1)
          for (final (int i, MealItem item) in meal.entry.items.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _Item(
                item: item,
                onTap: meal.editable
                    ? () => unawaited(
                        showAmountSheet(context, meal: meal, index: i),
                      )
                    : null,
              ),
            ),
        if (meal.editable)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TrainButton(
              label: DayMeals.deleteMeal,
              kind: TrainButtonKind.quiet,
              expand: false,
              danger: true,
              onPressed: () =>
                  unawaited(FoodEdits(ref, context).deleteMeal(meal)),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            child: Text(DayMeals.olderNote, style: foodSmall(context)),
          ),
      ],
    ),
  );
}

class _Item extends ConsumerWidget {
  const _Item({required this.item, required this.onTap});

  final MealItem item;
  final VoidCallback? onTap;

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
      button: onTap != null,
      label: <String>[
        words,
        spokenFigure(detail.replaceAll(' · ', ', ')),
        ?countedWords(ref, counted),
      ].join(', '),
      hint: onTap == null ? null : 'Changes the amount',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: dial.surface2,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        words,
                        style: foodTitle(context).copyWith(fontSize: 14),
                      ),
                      Text(detail, style: foodSmall(context)),
                      CountChips(counted, gap: 3),
                    ],
                  ),
                ),
                if (onTap != null) ...<Widget>[
                  const SizedBox(width: 10),
                  StrokeIcon(DialGlyph.pencil, size: 16, color: dial.muted),
                ],
              ],
            ),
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
