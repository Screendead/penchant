import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/household/household_batches.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/change_food_sheet.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/train/food/ui/event_words.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_edits.dart';
import 'package:tracker/train/food/ui/food_figures_page.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The saved foods, the one last used first, with the household's batches
/// while the person is in one.
final savedFoodsProvider = Provider.autoDispose<AsyncValue<List<Food>>>((
  Ref ref,
) {
  final List<Food> shared =
      ref.watch(sharedFoodsProvider).value ?? const <Food>[];
  return ref
      .watch(coachStateProvider)
      .whenData(
        (CoachState? s) => <Food>[
          ...withShared(s?.foods ?? const <Food>[], shared).reversed,
        ],
      );
});

/// Whether [food] is one of the household's batches.
bool isShared(WidgetRef ref, Food food) =>
    foodNamed(
      ref.watch(sharedFoodsProvider).value ?? const <Food>[],
      food.name,
    ) !=
    null;

/// Every saved food, found by name or brand. A food opens as a page on a
/// phone, beside the list on a wide window.
class SavedFoodsView extends ConsumerStatefulWidget {
  const SavedFoodsView({super.key, required this.foods});

  final List<Food> foods;

  static const String search = 'Search your foods';
  static const String none = 'No saved foods';
  static const String noneBody =
      'Send your coach a photo of a label and it saves the food, so next '
      'time you only say how much.';

  @override
  ConsumerState<SavedFoodsView> createState() => _SavedFoodsViewState();
}

class _SavedFoodsViewState extends ConsumerState<SavedFoodsView> {
  final TextEditingController _query = TextEditingController();
  String? _shown;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.foods.isEmpty) {
      return TrainEmpty(
        art: InkArt.card,
        hue: TrainColors.of(context).sun,
        title: SavedFoodsView.none,
        body: SavedFoodsView.noneBody,
      );
    }
    final bool wide = trainIsWide(context);
    final String q = _query.text.trim().toLowerCase();
    final List<Food> found = <Food>[
      for (final Food f in widget.foods)
        if ('${f.name} ${f.brand ?? ''}'.toLowerCase().contains(q)) f,
    ];
    final Food? shown = !wide
        ? null
        : (_shown == null ? null : foodNamed(widget.foods, _shown!)) ??
              found.firstOrNull;
    return TrainColumns(
      main: <Widget>[
        TextField(
          controller: _query,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: SavedFoodsView.search,
            prefixIcon: Padding(
              padding: EdgeInsets.only(left: 16, right: 8),
              child: StrokeIcon(DialGlyph.search, size: 20),
            ),
            prefixIconConstraints: BoxConstraints(minWidth: 44),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: DialSpace.m),
        if (found.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'No saved food matches “${_query.text.trim()}”.',
              style: foodSmall(context),
            ),
          )
        else
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: DialSpace.m,
              children: <Widget>[
                for (final Food f in found)
                  _FoodRow(
                    food: f,
                    shared: isShared(ref, f),
                    selected: identical(f, shown),
                    onTap: () {
                      if (wide) {
                        setState(() => _shown = f.name);
                      } else {
                        unawaited(
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SavedFoodPage(name: f.name),
                            ),
                          ),
                        );
                      }
                    },
                  ),
              ],
            ),
          ),
        const SizedBox(height: DialSpace.xl),
      ],
      side: <Widget>[
        if (shown != null) ...<Widget>[
          TrainSectionLabel(shown.name),
          FoodDetail(food: shown),
        ],
      ],
    );
  }
}

class _FoodRow extends StatelessWidget {
  const _FoodRow({
    required this.food,
    required this.shared,
    required this.selected,
    required this.onTap,
  });

  final Food food;

  /// One of the household's batches.
  final bool shared;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool est = food.source == FoodSource.estimate;
    final String figures = mealFigures(food.per100, est: est);
    final String detail = <String>[
      ?food.brand,
      figures.isEmpty ? 'No energy or protein' : figures,
      food.weightless ? 'a serving' : 'per 100 ${food.unit.name}',
      if (food.batch != null) shared ? 'household batch' : 'batch',
      if (est) 'estimate',
    ].join(' · ');
    return Semantics(
      button: true,
      selected: selected,
      label: '${food.name}, ${spokenFigure(detail.replaceAll(' · ', ', '))}',
      excludeSemantics: true,
      onTap: onTap,
      child: ColoredBox(
        color: selected ? TrainColors.of(context).sun.wash : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: DialSpace.m,
              vertical: 12,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(food.name, style: foodTitle(context)),
                      Text(detail, style: foodSmall(context)),
                      CountChips(habitsOf(food), gap: 3),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                StrokeIcon(
                  DialGlyph.right,
                  size: 18,
                  color: foodSmall(context).color,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One saved food on a phone.
class SavedFoodPage extends ConsumerWidget {
  const SavedFoodPage({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Food? food = foodNamed(
      ref.watch(savedFoodsProvider).value ?? const <Food>[],
      name,
    );
    return TrainRoute(
      eyebrow: 'Saved food',
      title: name,
      children: <Widget>[
        if (food == null)
          const TrainNotice(title: FoodEdits.foodGone)
        else
          FoodDetail(
            food: food,
            onDeleted: () => Navigator.of(context).maybePop(),
          ),
      ],
    );
  }
}

/// A food's figures per 100 and per serving, with correcting and deleting.
class FoodDetail extends ConsumerStatefulWidget {
  const FoodDetail({super.key, required this.food, this.onDeleted});

  final Food food;
  final VoidCallback? onDeleted;

  static const String correct = 'Correct the figures';
  static const String delete = 'Delete this food';
  static const String deleteShared = 'Delete it for both of you';
  static const String pastMeals =
      'Meals you’ve already logged keep the figures they had.';
  static const String wentIn = 'What went in';

  @override
  ConsumerState<FoodDetail> createState() => _FoodDetailState();
}

class _FoodDetailState extends ConsumerState<FoodDetail> {
  bool _deleting = false;

  Future<void> _delete() async {
    setState(() => _deleting = true);
    final FoodEdits edits = FoodEdits(ref, context);
    final bool gone = isShared(ref, widget.food)
        ? await edits.deleteBatch(widget.food.name)
        : await edits.deleteFood(widget.food.name);
    if (!mounted) return;
    setState(() => _deleting = false);
    if (gone) widget.onDeleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final Food food = widget.food;
    final bool est = food.source == FoodSource.estimate;
    final FoodBatch? batch = food.batch;
    // The household's: its coach corrects it by saving it again, and what a
    // food counts as is each person's own.
    final bool shared = isShared(ref, food);
    // A batch saved by its portions holds one serving's figures, and no
    // weight to put beside them.
    final bool weightless = food.weightless;
    final double? serving = weightless ? null : food.serving;
    final Nutrients? perServing = weightless
        ? null
        : food.nutrientsFor(1, AmountUnit.serving);
    final String hundred = weightless ? 'Serving' : '100 ${food.unit.name}';
    final String? served = serving == null
        ? null
        : 'Serving, ${amountFigure(serving)} ${food.unit.name}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, DialSpace.s),
          child: Text(
            <String>[
              ?food.brand,
              if (batch != null) ...<String>[
                shared
                    ? 'Your household’s batch, ${formatDate(food.at)}'
                    : 'A batch you cooked, ${formatDate(food.at)}',
                batchMade(batch),
                if (est) 'partly estimated',
              ] else ...<String>[
                '${est ? 'Your coach’s estimate' : 'From the label'}, '
                    '${formatDate(food.at)}',
                if (food.pack case final double p)
                  'Pack ${amountFigure(p)} ${food.unit.name}',
              ],
            ].join(' · '),
            style: foodSmall(context),
          ),
        ),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            inset: DialSpace.m,
            children: <Widget>[
              if (!foodStacks(context))
                _Cells(name: '', first: hundred, second: served, heading: true),
              for (final Nutrient n in Nutrient.values)
                if (food.per100[n] case final double v)
                  _Cells(
                    name: n.label,
                    first: figureWords(n, v, est: est),
                    second: switch (perServing?[n]) {
                      final double s => figureWords(n, s, est: est),
                      null => null,
                    },
                    firstOf: weightless ? 'a serving' : 'per $hundred',
                    secondOf: served?.toLowerCase(),
                  ),
            ],
          ),
        ),
        if (batch != null && batch.items.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          const TrainSectionLabel(FoodDetail.wentIn),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: DialSpace.m,
              children: <Widget>[
                for (final BatchItem i in batch.items)
                  _Cells(
                    name: i.name,
                    first: amountWords(i.amount, i.unit),
                    second: null,
                  ),
              ],
            ),
          ),
        ],
        // Counts and the figures page are in g, which such a batch has none
        // of, and a household's batch is corrected by its coach.
        if (!weightless && !shared) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          _Counts(food: food),
          const SizedBox(height: DialSpace.m),
          TrainButton(
            label: FoodDetail.correct,
            kind: TrainButtonKind.outline,
            onPressed: () => unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => FoodFiguresPage(food: food),
                ),
              ),
            ),
          ),
        ] else
          const SizedBox(height: DialSpace.m),
        TrainButton(
          label: shared ? FoodDetail.deleteShared : FoodDetail.delete,
          kind: TrainButtonKind.quiet,
          danger: true,
          onPressed: _deleting ? null : () => unawaited(_delete()),
        ),
        const FoodFoot(FoodDetail.pastMeals),
        const SizedBox(height: DialSpace.xl),
      ],
    );
  }
}

/// What the food counts as, and the habits it is the usual of; a tap
/// changes both.
class _Counts extends ConsumerWidget {
  const _Counts({required this.food});

  final Food food;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<CountedHabit> counted = <CountedHabit>[
      for (final HabitAmount h in food.counts?.habits ?? const <HabitAmount>[])
        (habit: h.habit, amount: h.amount),
    ];
    final String names = countedNames(ref, counted);
    final String usual = countedNames(ref, <CountedHabit>[
      for (final MapEntry<String, Usual> u
          in ref.watch(coachStateProvider).value?.usuals.entries ??
              const <MapEntry<String, Usual>>[])
        if (u.value.food.toLowerCase() == food.name.toLowerCase())
          (habit: u.key, amount: null),
    ]);
    return TrainCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => unawaited(askCounts(context, food)),
        child: MergeSemantics(
          child: Semantics(
            button: true,
            child: Padding(
              padding: const EdgeInsets.all(DialSpace.m),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          ChangeFoodSheet.countsAs,
                          style: foodTitle(context),
                        ),
                        Text(
                          food.counts == null
                              ? 'Not asked yet'
                              : names.isEmpty
                              ? ChangeFoodSheet.nothing
                              : '${amountFigure(food.counts!.size)} '
                                    '${food.unit.name} is',
                          style: foodSmall(context),
                        ),
                        CountChips(counted, gap: 3),
                        if (usual.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              'Your usual for $usual',
                              style: foodSmall(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  StrokeIcon(
                    DialGlyph.pencil,
                    size: 16,
                    color: foodSmall(context).color,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of the figures' table: a nutrient, per 100 and per serving. At
/// large text the two go under the name, each saying what it is for.
class _Cells extends StatelessWidget {
  const _Cells({
    required this.name,
    required this.first,
    required this.second,
    this.firstOf,
    this.secondOf,
    this.heading = false,
  });

  final String name;
  final String first;
  final String? second;
  final String? firstOf;
  final String? secondOf;
  final bool heading;

  @override
  Widget build(BuildContext context) {
    final TextStyle small = foodSmall(context);
    if (foodStacks(context)) {
      return MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.all(DialSpace.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(name, style: foodTitle(context)),
              Text(
                <String>[first, ?firstOf].join(' '),
                semanticsLabel: spokenFigure(
                  <String>[first, ?firstOf].join(' '),
                ),
                style: small,
              ),
              if (second != null)
                Text(
                  '$second a $secondOf',
                  semanticsLabel: spokenFigure('$second a $secondOf'),
                  style: small,
                ),
            ],
          ),
        ),
      );
    }
    Widget cell(String words) => Expanded(
      flex: 3,
      child: Text(
        words,
        semanticsLabel: spokenFigure(words),
        textAlign: TextAlign.end,
        style: heading
            ? small
            : foodTitle(context).copyWith(
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
      ),
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: DialSpace.m,
          vertical: 10,
        ),
        child: Row(
          crossAxisAlignment: heading
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(flex: 4, child: Text(name, style: foodTitle(context))),
            const SizedBox(width: 8),
            cell(first),
            if (second case final String s) ...<Widget>[
              const SizedBox(width: 8),
              cell(s),
            ],
          ],
        ),
      ),
    );
  }
}

/// What a batch made: "Made 1800 g in 6 servings", "Made 6 servings".
String batchMade(FoodBatch b) => switch ((b.madeG, b.servings)) {
  (final double g, final int n) => 'Made ${amountFigure(g)} g in $n servings',
  (final double g, null) => 'Made ${amountFigure(g)} g',
  (null, final int n) => 'Made $n serving${n == 1 ? '' : 's'}',
  (null, null) => 'A batch',
};
