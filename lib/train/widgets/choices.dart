import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';

/// One choice of a set, as Train's questions offer them.
class Choice<T> {
  const Choice(this.value, this.label, {this.detail, this.figure});

  final T value;
  final String label;

  /// A quieter second line.
  final String? detail;

  /// A number set before the label in Mono, as a scale's 0 to 4.
  final String? figure;
}

/// A set of choices, one to a row, of which one can be picked: the picked
/// row turns to ink. Rows wrap, so long labels survive any text size.
class ChoiceRows<T> extends StatelessWidget {
  const ChoiceRows({
    super.key,
    required this.choices,
    required this.selected,
    required this.onChanged,
  });

  final List<Choice<T>> choices;
  final T? selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (int i = 0; i < choices.length; i++) ...<Widget>[
        if (i > 0) const SizedBox(height: 6),
        _ChoiceTile<T>(
          choice: choices[i],
          selected: choices[i].value == selected,
          onTap: () => onChanged(choices[i].value),
        ),
      ],
    ],
  );
}

/// A set of choices, one to a row, of which any can be picked.
class ChoiceChecks<T> extends StatelessWidget {
  const ChoiceChecks({
    super.key,
    required this.choices,
    required this.selected,
    required this.onToggle,
  });

  final List<Choice<T>> choices;
  final Set<T> selected;
  final ValueChanged<T> onToggle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (int i = 0; i < choices.length; i++) ...<Widget>[
        if (i > 0) const SizedBox(height: 6),
        _ChoiceTile<T>(
          choice: choices[i],
          selected: selected.contains(choices[i].value),
          onTap: () => onToggle(choices[i].value),
          exclusive: false,
        ),
      ],
    ],
  );
}

/// Two or three short choices side by side (stacked when the text is large).
class ChoiceBar<T> extends StatelessWidget {
  const ChoiceBar({
    super.key,
    required this.choices,
    required this.selected,
    required this.onChanged,
  });

  final List<Choice<T>> choices;
  final T? selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final List<Widget> tiles = <Widget>[
      for (final Choice<T> c in choices)
        _ChoiceTile<T>(
          choice: c,
          selected: c.value == selected,
          onTap: () => onChanged(c.value),
          centred: true,
        ),
    ];
    if (MediaQuery.textScalerOf(context).scale(1) > 1.4) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int i = 0; i < tiles.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 6),
            tiles[i],
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int i = 0; i < tiles.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: DialSpace.xs),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );
  }
}

class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.choice,
    required this.selected,
    required this.onTap,
    this.centred = false,
    this.exclusive = true,
  });

  final Choice<T> choice;
  final bool selected;
  final VoidCallback onTap;
  final bool centred;
  final bool exclusive;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final Color fore = selected ? scheme.onPrimary : scheme.onSurface;
    final Color quiet = selected
        ? scheme.onPrimary.withValues(alpha: 0.78)
        : colors.muted;
    final BorderRadius radius = BorderRadius.circular(DialRadius.tile);
    final bool still = MediaQuery.disableAnimationsOf(context);

    final Widget words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: centred
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          choice.label,
          textAlign: centred ? TextAlign.center : TextAlign.start,
          style: theme.textTheme.labelLarge!.copyWith(color: fore),
        ),
        if (choice.detail case final String detail)
          Text(
            detail,
            textAlign: centred ? TextAlign.center : TextAlign.start,
            style: theme.textTheme.bodySmall!.copyWith(color: quiet),
          ),
      ],
    );

    return Semantics(
      selected: exclusive ? selected : null,
      checked: exclusive ? null : selected,
      inMutuallyExclusiveGroup: exclusive,
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: radius,
            color: selected ? scheme.primary : null,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outline,
              width: 1,
            ),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: centred
                    ? Center(child: words)
                    : Row(
                        children: <Widget>[
                          if (choice.figure
                              case final String figure) ...<Widget>[
                            Text(
                              figure,
                              style: type.monoM.copyWith(color: quiet),
                            ),
                            const SizedBox(width: DialSpace.s),
                          ],
                          Expanded(child: words),
                          AnimatedOpacity(
                            opacity: selected ? 1 : 0,
                            duration: still
                                ? DialMotion.reducedFade
                                : DialMotion.pendingFill,
                            child: StrokeIcon(
                              DialGlyph.check,
                              size: 18,
                              color: fore,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small muted heading over a group of choices.
class QuestionLabel extends StatelessWidget {
  const QuestionLabel(this.text, {super.key, this.strong = false});

  final String text;

  /// A full question in ink, not a muted heading.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.xs),
      child: Text(
        text,
        style: strong
            ? theme.textTheme.bodyLarge
            : theme.textTheme.labelMedium!.copyWith(
                color: DialColors.of(context).muted,
              ),
      ),
    );
  }
}

/// A button's label that may run to two lines at large text sizes and still
/// sit inside its pill.
class ButtonWords extends StatelessWidget {
  const ButtonWords(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(text, textAlign: TextAlign.center),
  );
}
