import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_edits.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Corrects a saved food: every figure at once, since the checks weigh them
/// against each other. An empty field is a figure not known.
class FoodFiguresPage extends ConsumerStatefulWidget {
  const FoodFiguresPage({super.key, required this.food});

  final Food food;

  static const String save = 'Save';
  static const String another = 'Add another figure';
  static const String foot = 'Leave a field empty when the label doesn’t say.';
  static const String unread = 'Not a number';

  @override
  ConsumerState<FoodFiguresPage> createState() => _FoodFiguresPageState();
}

class _FoodFiguresPageState extends ConsumerState<FoodFiguresPage> {
  late final Map<Nutrient, TextEditingController> _figures =
      <Nutrient, TextEditingController>{
        for (final Nutrient n in Nutrient.values)
          if (n.group == NutrientGroup.label || widget.food.per100[n] != null)
            n: _field(widget.food.per100[n]),
      };
  late final TextEditingController _serving = _field(widget.food.serving);
  late final TextEditingController _pack = _field(widget.food.pack);
  late FoodSource _source = widget.food.source;

  /// Why the last Save was refused; it follows what is typed since.
  bool _tried = false;
  bool _saving = false;

  static TextEditingController _field(double? v) =>
      TextEditingController(text: v == null ? '' : formatAmount(v));

  @override
  void dispose() {
    for (final TextEditingController c in _figures.values) {
      c.dispose();
    }
    _serving.dispose();
    _pack.dispose();
    super.dispose();
  }

  /// What [c] holds: [was] while its text is untouched, so a figure kept to
  /// more places than shown is not rounded by opening the page.
  (double?, bool unread) _read(TextEditingController c, double? was) {
    final String text = c.text.trim();
    if (text.isEmpty) return (null, false);
    if (was != null && text == formatAmount(was)) return (was, false);
    final double? v = parseAmount(text)?.toDouble();
    return v == null || v < 0 ? (null, true) : (v, false);
  }

  Nutrients get _per100 {
    Nutrients n = Nutrients.none;
    for (final MapEntry<Nutrient, TextEditingController> e
        in _figures.entries) {
      n = n.withValue(e.key, _read(e.value, widget.food.per100[e.key]).$1);
    }
    return n;
  }

  String? get _trouble {
    final Food food = widget.food;
    if (_figures.entries.any(
          (MapEntry<Nutrient, TextEditingController> e) =>
              _read(e.value, food.per100[e.key]).$2,
        ) ||
        _read(_serving, food.serving).$2 ||
        _read(_pack, food.pack).$2) {
      return 'One of these isn’t a number.';
    }
    for (final (String what, double? v) in <(String, double?)>[
      ('serving', _read(_serving, food.serving).$1),
      ('pack', _read(_pack, food.pack).$1),
    ]) {
      if (v != null && (v <= 0 || v > maxFoodAmount)) {
        return 'A $what is more than 0 and at most '
            '${formatCount(maxFoodAmount)} ${food.unit.name}.';
      }
    }
    return foodTrouble(_per100, food.unit);
  }

  Future<void> _save() async {
    if (_trouble != null) {
      setState(() => _tried = true);
      return;
    }
    final NavigatorState navigator = Navigator.of(context);
    final Food food = widget.food;
    final Nutrients per100 = _per100;
    final double? serving = _read(_serving, food.serving).$1;
    final double? pack = _read(_pack, food.pack).$1;
    final FoodSource source = _source;
    final DateTime at = clock.now();
    setState(() => _saving = true);
    final bool saved = await FoodEdits(ref, context).changeFood(
      food.name,
      (Food now) => Food(
        name: now.name,
        brand: now.brand,
        unit: now.unit,
        per100: per100,
        serving: serving,
        pack: pack,
        source: source,
        at: at,
        photo: now.photo,
        batch: now.batch,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  Future<void> _another() async {
    final Nutrient? n = await askNutrient(
      context,
      title: FoodFiguresPage.another,
      among: <Nutrient>{
        for (final Nutrient n in Nutrient.values)
          if (!_figures.containsKey(n)) n,
      },
    );
    if (n == null || !mounted) return;
    setState(() => _figures[n] = _field(null));
  }

  Widget _input(
    String label,
    TextEditingController c,
    String unit,
    double? was,
  ) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textInputAction: TextInputAction.next,
    inputFormatters: <TextInputFormatter>[
      FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
      LengthLimitingTextInputFormatter(9),
    ],
    decoration: InputDecoration(
      labelText: label,
      suffixText: unit,
      errorText: _read(c, was).$2 ? FoodFiguresPage.unread : null,
    ),
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final Food food = widget.food;
    final String? trouble = _tried ? _trouble : null;
    final List<Widget> figures = <Widget>[
      for (final Nutrient n in Nutrient.values)
        if (_figures[n] case final TextEditingController c)
          KeyedSubtree(
            key: ValueKey<Nutrient>(n),
            child: _input(n.label, c, n.unit, food.per100[n]),
          ),
    ];
    final List<Widget> sizes = <Widget>[
      _input('Serving', _serving, food.unit.name, food.serving),
      _input('Pack', _pack, food.unit.name, food.pack),
    ];
    return TrainRoute(
      close: true,
      eyebrow: 'Correct the figures',
      title: food.name,
      pinned: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (trouble != null) ...<Widget>[
            Semantics(liveRegion: true, child: TrainNotice(title: trouble)),
            const SizedBox(height: DialSpace.s),
          ],
          TrainButton(
            label: FoodFiguresPage.save,
            large: true,
            onPressed: _saving ? null : () => unawaited(_save()),
          ),
        ],
      ),
      children: <Widget>[
        TrainSectionLabel('Per 100 ${food.unit.name}'),
        const SizedBox(height: DialSpace.xs),
        _Pairs(children: figures),
        const FoodFoot(FoodFiguresPage.foot),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TrainButton(
            label: FoodFiguresPage.another,
            kind: TrainButtonKind.quiet,
            expand: false,
            flush: true,
            onPressed: () => unawaited(_another()),
          ),
        ),
        const SizedBox(height: DialSpace.l),
        const TrainSectionLabel('Sizes'),
        const SizedBox(height: DialSpace.xs),
        _Pairs(children: sizes),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('Where the figures are from'),
        TrainChoiceChips<FoodSource>(
          even: true,
          options: const <(FoodSource, String)>[
            (FoodSource.label, 'The label'),
            (FoodSource.estimate, 'An estimate'),
          ],
          selected: <FoodSource>{_source},
          onTap: (FoodSource s) => setState(() => _source = s),
        ),
      ],
    );
  }
}

/// Fields two to a row, one at large text.
class _Pairs extends StatelessWidget {
  const _Pairs({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      const double gap = DialSpace.s;
      final double width = foodStacks(context)
          ? box.maxWidth
          : (box.maxWidth - gap) / 2;
      return Wrap(
        spacing: gap,
        runSpacing: DialSpace.m,
        children: <Widget>[
          for (final Widget c in children)
            SizedBox(key: c.key, width: width, child: c),
        ],
      );
    },
  );
}
