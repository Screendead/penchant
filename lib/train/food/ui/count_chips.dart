import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/widgets/bead_painter.dart';

/// Habits by document id, each with how much of it when that is known.
typedef CountedHabit = ({String habit, double? amount});

/// What something had counted as: each habit's bead, name and how much of
/// it. A habit that is gone is left out; with none left this takes no room.
class CountChips extends ConsumerWidget {
  const CountChips(this.counts, {super.key, this.lead, this.gap = 0});

  final List<CountedHabit> counts;

  /// Words before the chips: "Also counts as".
  final String? lead;

  /// The space above, taken only when there is a chip to show.
  final double gap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Vice> all = ref.watch(viceListProvider).value ?? const <Vice>[];
    final Map<String, HabitMark> marks = habitMarks(all);
    final DialColors colors = DialColors.of(context);
    final List<(Vice, double?)> shown = _shown(all, counts);
    if (shown.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label:
          '${lead ?? 'Counts as'} '
          '${shown.map(((Vice, double?) s) => _words(s.$1, s.$2)).join(', ')}',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(top: gap),
        child: Wrap(
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            if (lead case final String words)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  words,
                  style: DialTypeScale.bodyS.copyWith(color: colors.muted),
                ),
              ),
            for (final (Vice v, double? amount) in shown)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  HabitPip(mark: marks[v.id]!, size: 9),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        _words(v, amount),
                        style: DialTypeScale.bodyS.copyWith(
                          fontWeight: FontWeight.w500,
                          color: colors.habitInk(marks[v.id]!),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static List<(Vice, double?)> _shown(
    List<Vice> all,
    List<CountedHabit> counts,
  ) => <(Vice, double?)>[
    for (final CountedHabit c in counts)
      for (final Vice v in all)
        if (v.id == c.habit) (v, c.amount),
  ];

  static String _words(Vice v, double? amount) =>
      amount == null ? v.name : '${formatAmount(amount)} ${v.name}';
}

/// [counts] in a line of text: "1 Energy drinks, 1 Junk food"; empty with
/// none.
String countedNames(WidgetRef ref, List<CountedHabit> counts) =>
    CountChips._shown(
      ref.watch(viceListProvider).value ?? const <Vice>[],
      counts,
    ).map(((Vice, double?) s) => CountChips._words(s.$1, s.$2)).join(', ');

/// The same for a screen reader: "counts as 1 Junk food"; null with none.
String? countedWords(WidgetRef ref, List<CountedHabit> counts) =>
    switch (countedNames(ref, counts)) {
      '' => null,
      final String names => 'counts as $names',
    };

/// As [countedNames], where there is no ref to watch with.
String countedText(BuildContext context, List<CountedHabit> counts) =>
    CountChips._shown(
      ProviderScope.containerOf(
            context,
            listen: false,
          ).read(viceListProvider).value ??
          const <Vice>[],
      counts,
    ).map(((Vice, double?) s) => CountChips._words(s.$1, s.$2)).join(', ');
