import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/ui/train_motion.dart';
import 'package:tracker/train/ui/train_stepper.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// Rows of a settings card (docs/architecture/design.md, "Train"), for the
// pages behind the gear and first run: a switch, a pick, a value set by the
// stepper, and the week's days. They sit in a TrainCard's TrainRows beside
// TrainInboxRow, with its padding and text.

TextStyle _title(BuildContext context) => DialTypeScale.label.copyWith(
  color: Theme.of(context).colorScheme.onSurface,
);

TextStyle _detail(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

Widget _texts(BuildContext context, String title, String? detail) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: <Widget>[
    Text(title, style: _title(context)),
    if (detail != null) Text(detail, style: _detail(context)),
  ],
);

// A setting that is on or off. The whole row is the switch; [onTap], when
// given, replaces the plain toggle (to ask first). Off with no [onChanged].
class TrainSwitchRow extends StatelessWidget {
  const TrainSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.detail,
    this.onTap,
    this.leading,
  });

  final String title;
  final String? detail;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final VoidCallback? tap =
        onTap ?? (onChanged == null ? null : () => onChanged!(!value));
    return MergeSemantics(
      child: InkWell(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(DialSpace.m, 12, 10, 12),
          child: Row(
            children: <Widget>[
              if (leading != null) ...<Widget>[
                leading!,
                const SizedBox(width: 10),
              ],
              Expanded(child: _texts(context, title, detail)),
              const SizedBox(width: 10),
              Switch.adaptive(
                value: value,
                activeTrackColor: train.accent.fill,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// One answer among several, or one of a set that is each on or off: a round
// mark (empty, or the accent with a tick) at the end of the row. [icon], when
// given, leads as TrainInboxRow's does.
class TrainPickRow extends StatelessWidget {
  const TrainPickRow({
    super.key,
    required this.title,
    required this.picked,
    required this.onTap,
    this.detail,
    this.icon,
    this.exclusive = false,
  });

  final String title;
  final String? detail;
  final bool picked;
  final VoidCallback? onTap;
  final Widget? icon;

  // One of a group (a radio) rather than each on its own (a check).
  final bool exclusive;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainHue accent = TrainColors.of(context).accent;
    return Semantics(
      button: true,
      checked: exclusive ? null : picked,
      selected: exclusive ? picked : null,
      inMutuallyExclusiveGroup: exclusive,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DialSpace.m,
            vertical: 12,
          ),
          child: Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: dial.surface2,
                    shape: Skin.of(context).disc,
                  ),
                  child: SizedBox.square(
                    dimension: 40,
                    child: Center(
                      child: IconTheme.merge(
                        data: IconThemeData(
                          color: theme.colorScheme.onSurface,
                          size: 20,
                        ),
                        child: icon!,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(child: _texts(context, title, detail)),
              const SizedBox(width: 10),
              AnimatedContainer(
                duration: trainDuration(context, TrainMotion.chipSelect),
                curve: DialMotion.enter,
                width: 26,
                height: 26,
                decoration: ShapeDecoration(
                  color: picked ? accent.fill : Colors.transparent,
                  shape: Skin.of(context).circle(
                    BorderSide(
                      color: picked ? accent.fill : theme.colorScheme.outline,
                      width: 1.5,
                    ),
                  ),
                ),
                child: picked
                    ? Center(
                        child: StrokeIcon(
                          DialGlyph.check,
                          size: 16,
                          color: TrainColors.of(context).onFill,
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// A value chosen from a list by the compact stepper, named at the start of
// the row ("How many", "0.5 kg" with its plate). Past 1.3 times the text
// size the stepper goes under the name.
class TrainStepperRow extends StatelessWidget {
  const TrainStepperRow({
    super.key,
    required this.label,
    required this.values,
    required this.index,
    required this.onChanged,
    this.leading,
    this.unit,
    this.detail,
    this.width = 148,
  });

  final String label;
  final String? detail;
  final Widget? leading;
  final List<String> values;
  final int index;
  final ValueChanged<int>? onChanged;
  final String? unit;
  final double width;

  @override
  Widget build(BuildContext context) {
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget name = Row(
      children: <Widget>[
        if (leading != null) ...<Widget>[leading!, const SizedBox(width: 10)],
        Expanded(child: _texts(context, label, detail)),
      ],
    );
    final Widget stepper = TrainSnapStepper(
      values: values,
      index: index,
      compact: true,
      unit: unit,
      onChanged: onChanged,
    );
    // The name is read with the stepper's value and its adjust actions.
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(DialSpace.m, 6, 8, 6),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: 8),
                    child: name,
                  ),
                  stepper,
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(child: name),
                  SizedBox(width: width, child: stepper),
                ],
              ),
      ),
    );
  }
}

// The days of the week as seven round toggles, Monday first: the day's
// initial, its full name to a screen reader, the accent when chosen.
class TrainDayPicker extends StatelessWidget {
  const TrainDayPicker({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  // ISO weekdays, 1 (Monday) to 7.
  final Set<int> selected;
  final ValueChanged<int> onToggle;

  // 1 January 2024 was a Monday.
  static DateTime _dayOf(int weekday) => DateTime(2024, 1, weekday);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          for (int day = 1; day <= 7; day++)
            Semantics(
              label: DateFormat.EEEE(formatLocale).format(_dayOf(day)),
              selected: selected.contains(day),
              button: true,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onToggle(day);
                },
                child: AnimatedContainer(
                  duration: trainDuration(context, TrainMotion.chipSelect),
                  curve: DialMotion.enter,
                  width: 44,
                  height: 44,
                  decoration: ShapeDecoration(
                    color: selected.contains(day)
                        ? train.accent.fill
                        : theme.colorScheme.surfaceContainerLow,
                    shape: Skin.of(context).circle(
                      BorderSide(
                        color: selected.contains(day)
                            ? train.accent.fill
                            : theme.colorScheme.outline,
                        width: 1.5,
                      ),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      DateFormat.EEEEE(formatLocale).format(_dayOf(day)),
                      style: DialTypeScale.label.copyWith(
                        fontSize: 15,
                        color: selected.contains(day)
                            ? train.onFill
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
