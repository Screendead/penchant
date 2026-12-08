import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/widgets/train_words.dart';
import 'package:tracker/widgets/settings_card.dart';

/// The session step by step: warm-up, the work (a repeated group under its
/// count of rounds), cool-down. Each step has its name, how long or how
/// many, its target (beats a minute when [hrMax] is known, else Borg's
/// words; reps in reserve as plain advice) and its cue.
class SessionBlocks extends StatelessWidget {
  const SessionBlocks({super.key, required this.plan, this.hrMax});

  final SessionPlan plan;
  final int? hrMax;

  static String roundsLabel(int n) => '$n rounds';

  @override
  Widget build(BuildContext context) {
    final List<Widget> sections = <Widget>[
      if (plan.warmup.isNotEmpty)
        _Section(label: 'Warm-up', blocks: plan.warmup, hrMax: hrMax),
      for (int i = 0; i < plan.groups.length; i++)
        if (plan.groups[i].blocks.isNotEmpty)
          _Section(
            label: plan.groups[i].iterations > 1
                ? roundsLabel(plan.groups[i].iterations)
                // The programme ends its intervals on an effort with no
                // recovery after it, as a group of its own.
                : i > 0 && plan.groups[i - 1].iterations > 1
                ? 'Then'
                : 'Work',
            blocks: plan.groups[i].blocks,
            hrMax: hrMax,
            repeated: plan.groups[i].iterations > 1,
          ),
      if (plan.cooldown.isNotEmpty)
        _Section(label: 'Cool-down', blocks: plan.cooldown, hrMax: hrMax),
    ];
    return DialCard(top: 0, inset: 0, children: sections);
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.label,
    required this.blocks,
    required this.hrMax,
    this.repeated = false,
  });

  final String label;
  final List<Block> blocks;
  final int? hrMax;
  final bool repeated;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final Widget rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < blocks.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: DialSpace.s),
          _BlockRow(blocks[i], hrMax: hrMax),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              label,
              style: theme.textTheme.labelMedium!.copyWith(color: colors.muted),
            ),
          ),
          const SizedBox(height: DialSpace.xs),
          if (repeated)
            // The rail ties the steps that repeat together.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    width: 3,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: DialSpace.s),
                  Expanded(child: rows),
                ],
              ),
            )
          else
            rows,
        ],
      ),
    );
  }
}

/// A string's numbers (with their × and dashes) in [figure], its words in
/// the ambient style: Mono sets numbers only.
List<InlineSpan> figureSpans(String text, TextStyle figure) => <InlineSpan>[
  for (final RegExpMatch m in RegExp(
    r'(\d[\d×–\-.:]*)|([^\d]+)',
  ).allMatches(text))
    TextSpan(text: m[0], style: m[1] != null ? figure : null),
];

class _BlockRow extends StatelessWidget {
  const _BlockRow(this.block, {required this.hrMax});

  final Block block;
  final int? hrMax;

  // The Watch's step names carry the sets ("Goblet squat 3×8–15"); here the
  // sets stand apart on the right, so the name drops them.
  static final RegExp _setsSuffix = RegExp(r'\s+\d+×.*$');

  static String name(Block b) =>
      b.sets == null ? b.name : b.name.replaceFirst(_setsSuffix, '');

  // "3×8–12 each side", "2×30 s", "10 min".
  static String? amount(Block b) {
    if (b.duration case final Duration d) {
      return b.sets != null && b.sets! > 1
          ? '${b.sets}×${durationWords(d)}'
          : durationWords(d);
    }
    if (b.sets != null && b.reps != null) {
      return '${b.sets}×${b.reps}';
    }
    if (b.sets case final int sets) {
      return '$sets ${pluralWord(sets, one: 'set', other: 'sets')}';
    }
    return b.reps;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final String? amount = _BlockRow.amount(block);
    final ({String before, String figure, String after}) target = targetWords(
      block.target,
      hrMax: hrMax,
    );
    final TextStyle small = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    final TextStyle smallFigure = type.monoM.copyWith(
      fontSize: 13,
      height: 18 / 13,
    );
    final String? rest = block.restSeconds == null
        ? null
        : 'Rest ${durationWords(Duration(seconds: block.restSeconds!))}';
    final bool hasTarget = target.before.isNotEmpty || target.figure.isNotEmpty;

    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DialSpace.s,
            children: <Widget>[
              Text(_BlockRow.name(block), style: theme.textTheme.bodyLarge),
              if (amount != null)
                Text.rich(
                  TextSpan(
                    style: theme.textTheme.bodyMedium,
                    children: figureSpans(amount, type.monoM),
                  ),
                ),
            ],
          ),
          if (hasTarget || rest != null)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text.rich(
                TextSpan(
                  style: small,
                  children: <InlineSpan>[
                    TextSpan(text: target.before),
                    TextSpan(text: target.figure, style: smallFigure),
                    TextSpan(text: target.after),
                    if (hasTarget && rest != null) const TextSpan(text: ' · '),
                    if (rest != null) TextSpan(text: rest),
                  ],
                ),
              ),
            ),
          if (block.cue case final String cue)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(cue, style: small),
            ),
        ],
      ),
    );
  }
}
