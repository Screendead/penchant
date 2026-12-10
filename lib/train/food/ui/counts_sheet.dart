import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/widgets/bead_painter.dart';

/// What the person says a food counts as: [size] of it is each of [habits]
/// by its amount, it is the usual of each in [usual], and the coach may not
/// see the taps of each in [unshared].
@immutable
class CountsAnswer {
  const CountsAnswer({
    required this.size,
    this.habits = const <CountedHabit>[],
    this.usual = const <String>{},
    this.unshared = const <String>{},
  });

  final double size;
  final List<CountedHabit> habits;
  final Set<String> usual;
  final Set<String> unshared;
}

/// What a food counts as, asked once and changed here later
/// (docs/fitness/one-event.md, "Asked once").
class CountsSheet extends ConsumerStatefulWidget {
  const CountsSheet({
    super.key,
    required this.title,
    required this.figures,
    required this.unit,
    required this.habits,
    required this.initial,
    required this.onSave,
    this.usuals = const <String, String>{},
  });

  final String title;
  final String figures;
  final FoodUnit unit;

  /// The habits to choose from: the unarchived ones, oldest first.
  final List<Vice> habits;
  final CountsAnswer initial;

  /// Each habit's usual food by name, where it has one.
  final Map<String, String> usuals;
  final ValueChanged<CountsAnswer> onSave;

  static const int most = 4;
  static const String question = 'What does it count as?';
  static const String sizeQuestion = 'How much of it is one?';
  static const String usualQuestion = 'Is it your usual?';
  static const String usualFoot =
      'Your usual goes with each tap of the habit, and you can change it on '
      'any entry.';
  static const String coachQuestion =
      'May your coach see each one, with its time?';
  static const String coachFoot =
      'Switch one off and your Food page still adds it up. Your coach is only '
      'told that the day’s total leaves something out.';
  static const String save = 'Save for next time';
  static const String none = 'None of these';
  static const String mostFoot = 'It can count as up to $most.';
  static const Key sizeKey = ValueKey<String>('counts-size');

  @override
  ConsumerState<CountsSheet> createState() => _CountsSheetState();
}

class _CountsSheetState extends ConsumerState<CountsSheet> {
  // One is what the first habit's amount of 1 takes; the rest keep their
  // share of it.
  late final double _first = widget.initial.habits.firstOrNull?.amount ?? 1;
  late final Map<String, double> _amounts = <String, double>{
    for (final CountedHabit c in widget.initial.habits)
      c.habit: (c.amount ?? 1) / _first,
  };
  late final double _one = widget.initial.size / _first;
  late final TextEditingController _size = TextEditingController(
    text: formatAmount(_one),
  );
  late final Set<String> _usual = <String>{...widget.initial.usual};
  late final Set<String> _unshared = <String>{...widget.initial.unshared};

  @override
  void dispose() {
    _size.dispose();
    super.dispose();
  }

  List<Vice> get _chosen => <Vice>[
    for (final Vice v in widget.habits)
      if (_amounts.containsKey(v.id)) v,
  ];

  double? get _typed {
    final double? to = parseAmount(_size.text)?.toDouble();
    return to == null || to <= 0 || to > maxFoodAmount ? null : to;
  }

  void _toggle(Vice v) => setState(() {
    if (_amounts.remove(v.id) != null) {
      _usual.remove(v.id);
      return;
    }
    _amounts[v.id] = 1;
    if (!widget.usuals.containsKey(v.id)) _usual.add(v.id);
  });

  void _save() {
    // An untouched size keeps what is stored, not its rounding.
    final double one = _size.text == formatAmount(_one) ? _one : _typed!;
    widget.onSave(
      CountsAnswer(
        size: one,
        habits: <CountedHabit>[
          for (final Vice v in _chosen) (habit: v.id, amount: _amounts[v.id]!),
        ],
        usual: _usual,
        unshared: _unshared,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final List<Vice> all = ref.watch(viceListProvider).value ?? widget.habits;
    final Map<String, HabitMark> marks = habitMarks(all);
    final List<Vice> chosen = _chosen;
    final bool full = chosen.length >= CountsSheet.most;
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: colors.muted);
    Widget head(String words) => Semantics(
      header: true,
      child: Text(
        words,
        style: DialTypeScale.label.copyWith(color: scheme.onSurface),
      ),
    );
    Widget choice(
      Vice v, {
      required bool value,
      required ValueChanged<bool> onChanged,
      String? detail,
    }) => _HabitSwitch(
      vice: v,
      mark: marks[v.id],
      detail: detail,
      value: value,
      onChanged: onChanged,
    );
    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    widget.title,
                    style: DialTypeScale.displayM.copyWith(
                      fontSize: 20,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          if (widget.figures.isNotEmpty) Text(widget.figures, style: small),
          const SizedBox(height: 18),
          head(CountsSheet.question),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              for (final Vice v in widget.habits)
                _HabitPill(
                  vice: v,
                  mark: marks[v.id],
                  on: _amounts.containsKey(v.id),
                  onTap: full && !_amounts.containsKey(v.id)
                      ? null
                      : () => _toggle(v),
                ),
            ],
          ),
          if (full) ...<Widget>[
            const SizedBox(height: 6),
            Text(CountsSheet.mostFoot, style: small),
          ],
          if (chosen.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            _SizeField(
              label: chosen.length == 1
                  ? 'How much of it is one '
                        '${chosen.single.units.nameFor(1)}?'
                  : CountsSheet.sizeQuestion,
              controller: _size,
              unit: widget.unit.name,
              trouble: _typed == null,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 16),
            head(CountsSheet.usualQuestion),
            const SizedBox(height: 4),
            for (final Vice v in chosen)
              choice(
                v,
                value: _usual.contains(v.id),
                detail: switch (widget.usuals[v.id]) {
                  final String now when now != widget.title => 'Now $now',
                  _ => null,
                },
                onChanged: (bool on) =>
                    setState(() => on ? _usual.add(v.id) : _usual.remove(v.id)),
              ),
            const SizedBox(height: 4),
            Text(CountsSheet.usualFoot, style: small),
            const SizedBox(height: 18),
            head(CountsSheet.coachQuestion),
            const SizedBox(height: 4),
            for (final Vice v in chosen)
              choice(
                v,
                value: !_unshared.contains(v.id),
                onChanged: (bool on) => setState(
                  () => on ? _unshared.remove(v.id) : _unshared.add(v.id),
                ),
              ),
            const SizedBox(height: 4),
            Text(CountsSheet.coachFoot, style: small),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: chosen.isNotEmpty && _typed == null ? null : _save,
            child: Text(
              chosen.isEmpty ? CountsSheet.none : CountsSheet.save,
              style: DialTypeScale.label.copyWith(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}

class _HabitPill extends StatelessWidget {
  const _HabitPill({
    required this.vice,
    required this.mark,
    required this.on,
    required this.onTap,
  });

  final Vice vice;
  final HabitMark? mark;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final ShapeBorder shape = StadiumBorder(
      side: BorderSide(
        color: on ? scheme.onSurface : colors.line,
        width: on ? 1.5 : 1,
      ),
    );
    return Semantics(
      button: true,
      checked: on,
      enabled: onTap != null,
      label: vice.name,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Opacity(
            opacity: onTap == null ? 0.45 : 1,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: on ? colors.surface2 : scheme.surfaceContainerLow,
                shape: shape,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (mark case final HabitMark m) ...<Widget>[
                        HabitPip(mark: m),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          vice.name,
                          style: DialTypeScale.label.copyWith(
                            fontSize: 14,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      if (on) ...<Widget>[
                        const SizedBox(width: 7),
                        StrokeIcon(
                          DialGlyph.check,
                          size: 15,
                          color: scheme.onSurface,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HabitSwitch extends StatelessWidget {
  const _HabitSwitch({
    required this.vice,
    required this.mark,
    required this.value,
    required this.onChanged,
    this.detail,
  });

  final Vice vice;
  final HabitMark? mark;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? detail;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: () => onChanged(!value),
      child: Row(
        children: <Widget>[
          if (mark case final HabitMark m) ...<Widget>[
            HabitPip(mark: m),
            const SizedBox(width: 9),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  vice.name,
                  style: DialTypeScale.bodyL.copyWith(
                    fontSize: 15,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                if (detail case final String words)
                  Text(
                    words,
                    style: DialTypeScale.bodyS.copyWith(
                      color: DialColors.of(context).muted,
                    ),
                  ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    ),
  );
}

class _SizeField extends StatelessWidget {
  const _SizeField({
    required this.label,
    required this.controller,
    required this.unit,
    required this.trouble,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String unit;
  final bool trouble;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Widget words = ExcludeSemantics(
      child: Text(
        label,
        style: DialTypeScale.label.copyWith(color: scheme.onSurface),
      ),
    );
    final Widget field = Semantics(
      label: label,
      child: TextField(
        key: CountsSheet.sizeKey,
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
          LengthLimitingTextInputFormatter(7),
        ],
        textAlign: TextAlign.end,
        style: DialTypeScale.monoM.copyWith(
          fontSize: 17,
          color: scheme.onSurface,
        ),
        decoration: InputDecoration(
          isDense: true,
          suffixText: unit,
          errorText: trouble ? 'Like 330' : null,
        ),
        onChanged: (_) => onChanged(),
      ),
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[words, const SizedBox(height: 8), field],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: words),
        const SizedBox(width: 12),
        SizedBox(width: 128, child: field),
      ],
    );
  }
}
