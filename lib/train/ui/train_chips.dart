import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/train/ui/train_motion.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// Train's one way to choose among a few named answers: pills that wrap. One
// answer or several is the caller's rule: it gets each tap and passes back
// what is [selected]. A chosen pill fills with the hue (ink with none).
// [even] sets the pills in one row of equal widths, for two to four short
// answers.
class TrainChoiceChips<T> extends StatelessWidget {
  const TrainChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onTap,
    this.hue,
    this.even = false,
    this.dense = false,
    this.scroll = false,
  });

  final List<(T value, String label)> options;
  final Set<T> selected;
  final ValueChanged<T>? onTap;
  final TrainHue? hue;
  final bool even;
  // 36 pt pills (44 pt targets) for a row inside a list.
  final bool dense;
  // One line of pills that scrolls sideways, for more than fit a phone's
  // width; past 1.3 times the text size they wrap like the rest.
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    // Equal widths would break words at large text; the pills wrap instead.
    final bool row = even && MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    final List<Widget> chips = <Widget>[
      for (final (T value, String label) in options)
        _Chip(
          label: label,
          on: selected.contains(value),
          hue: hue,
          dense: dense,
          fill: row,
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!(value);
                },
        ),
    ];
    if (row) {
      return Row(
        children: <Widget>[
          for (int i = 0; i < chips.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: chips[i]),
          ],
        ],
      );
    }
    if (scroll && MediaQuery.textScalerOf(context).scale(1) <= 1.3) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          children: <Widget>[
            for (int i = 0; i < chips.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 8),
              chips[i],
            ],
          ],
        ),
      );
    }
    return Wrap(spacing: 8, runSpacing: 8, children: chips);
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.on,
    required this.hue,
    required this.dense,
    required this.fill,
    required this.onTap,
  });

  final String label;
  final bool on;
  final TrainHue? hue;
  final bool dense;
  final bool fill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color ground = !on
        ? scheme.surfaceContainerLow
        : hue?.fill ?? scheme.primary;
    final Color ink = !on
        ? scheme.onSurface
        : hue == null
        ? scheme.onPrimary
        : TrainColors.of(context).onFill;
    return Semantics(
      button: true,
      selected: on,
      child: SkinChrome(
        part: SkinPart.chip,
        states: <WidgetState>{
          if (on) WidgetState.selected,
          if (onTap == null) WidgetState.disabled,
        },
        child: AnimatedContainer(
          duration: trainDuration(context, TrainMotion.chipSelect),
          curve: DialMotion.enter,
          decoration: ShapeDecoration(
            color: ground,
            shape: Skin.of(
              context,
            ).pill(BorderSide(color: on ? ground : scheme.outline, width: 1.5)),
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: Skin.of(context).pill(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              // The press is the label's colour, light, to the pill's shape.
              customBorder: Skin.of(context).pill(),
              overlayColor: WidgetStatePropertyAll<Color>(
                skinInk(context, SkinPart.chip, ink.withValues(alpha: 0.12)),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: dense ? 36 : 44),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: dense || fill ? 10 : 16,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          skinLabel(context, label),
                          textAlign: TextAlign.center,
                          style: DialTypeScale.label.copyWith(
                            color: ink,
                            fontSize: dense ? 13 : 15,
                            height: 1.2,
                          ),
                        ),
                      ),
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

// A one-to-five answer (enjoyment): five numbered discs in a row with a word
// under each end. The chosen disc fills with the hue and the ones below it
// take its wash, so the answer reads as a level.
class TrainScale extends StatelessWidget {
  const TrainScale({
    super.key,
    required this.value,
    required this.onChanged,
    required this.lowLabel,
    required this.highLabel,
    this.hue,
    this.steps = 5,
  });

  final int? value;
  final ValueChanged<int>? onChanged;
  final String lowLabel;
  final String highLabel;
  final TrainHue? hue;
  final int steps;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final TrainHue hue = this.hue ?? train.accent;
    final TextStyle end = DialTypeScale.bodyS.copyWith(color: dial.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            for (int i = 1; i <= steps; i++)
              Semantics(
                button: true,
                selected: value == i,
                label: '$i of $steps',
                excludeSemantics: true,
                child: InkWell(
                  customBorder: Skin.of(context).circle(),
                  onTap: onChanged == null
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          onChanged!(i);
                        },
                  child: AnimatedContainer(
                    duration: trainDuration(context, TrainMotion.chipSelect),
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: Skin.of(context).disc,
                      color: value == null || i > value!
                          ? theme.colorScheme.surfaceContainerLow
                          : i == value
                          ? hue.fill
                          : hue.wash,
                      border: Border.all(
                        color: value == null || i > value!
                            ? theme.colorScheme.outline
                            : i == value
                            ? hue.fill
                            : hue.wash,
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: Text(
                          '$i',
                          style: DialTypeScale.displayM.copyWith(
                            fontWeight: DialFonts.weight(FontWeight.w900),
                            color: value != null && i == value
                                ? train.onFill
                                : value != null && i < value!
                                ? hue.ink
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(lowLabel, style: end),
            Text(highLabel, style: end),
          ],
        ),
      ],
    );
  }
}
