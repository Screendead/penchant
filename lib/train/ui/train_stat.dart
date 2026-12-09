import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_numbers.dart';

// One figure with its name: a numeral, its unit, and a label under it. On
// surface2, or on a hue's wash with the numeral in the hue's ink. Set
// [countFrom] to have it count up when it first shows.
class TrainStat extends StatelessWidget {
  const TrainStat({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.hue,
    this.note,
    this.countFrom,
    this.format,
    this.t,
  });

  final String label;
  final double value;
  final String? unit;
  final TrainHue? hue;
  // A second line under the label ("up 2.5 kg").
  final String? note;
  final double? countFrom;
  final String Function(double value)? format;
  final double? t;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final Color ink = hue?.ink ?? theme.colorScheme.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: hue?.wash ?? dial.surface2,
        borderRadius: BorderRadius.circular(DialRadius.tile),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: TrainCountUp(
                value: value,
                from: countFrom ?? value,
                format: format,
                size: TrainNumeralSize.m,
                unit: unit,
                color: ink,
                t: t,
              ),
            ),
            Text(
              label,
              style: DialTypeScale.bodyS.copyWith(
                color: hue == null ? dial.muted : theme.colorScheme.onSurface,
              ),
            ),
            if (note != null)
              Text(
                note!,
                style: DialTypeScale.bodyS.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
