import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_motion.dart';

enum TrainNumeralSize { xl, l, m }

// A Train numeral (Display Black, tabular): the countdown, a load, a heart
// rate, a stat. It follows the text size up to 1.3 times and then holds, and shrinks
// to fit its box, so it is never clipped. [unit] sits after it in the Text
// face ("kg", "bpm"), on the same baseline.
class TrainNumeral extends StatelessWidget {
  const TrainNumeral(
    this.text, {
    super.key,
    this.size = TrainNumeralSize.l,
    this.unit,
    this.color,
    this.semanticsLabel,
  });

  final String text;
  final TrainNumeralSize size;
  final String? unit;
  final Color? color;
  final String? semanticsLabel;

  static TextStyle styleOf(TrainNumeralSize size) => switch (size) {
    TrainNumeralSize.xl => TrainTypeScale.numeralXL,
    TrainNumeralSize.l => TrainTypeScale.numeralL,
    TrainNumeralSize.m => TrainTypeScale.numeralM,
  };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color ink = color ?? theme.colorScheme.onSurface;
    final TextStyle numeral = styleOf(size).copyWith(color: ink);
    final double unitSize = switch (size) {
      TrainNumeralSize.xl => 20,
      TrainNumeralSize.l => 16,
      TrainNumeralSize.m => 13,
    };
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: TrainTypeScale.numeralMaxScale,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            text: text,
            style: numeral,
            children: <InlineSpan>[
              if (unit != null)
                TextSpan(
                  text: ' $unit',
                  style: DialTypeScale.label.copyWith(
                    fontSize: unitSize,
                    height: 1,
                    letterSpacing: 0,
                    color: color ?? DialColors.of(context).muted,
                  ),
                ),
            ],
          ),
          maxLines: 1,
          softWrap: false,
          semanticsLabel: semanticsLabel,
        ),
      ),
    );
  }
}

// A number that counts up to [value] when it first shows or changes, over
// TrainMotion.countUp. Under reduce motion it shows the value at once. [t]
// fixes the moment shown (0 the old value, 1 the new).
class TrainCountUp extends StatelessWidget {
  const TrainCountUp({
    super.key,
    required this.value,
    this.from = 0,
    this.format,
    this.size = TrainNumeralSize.l,
    this.unit,
    this.color,
    this.t,
  });

  final double value;
  final double from;
  final String Function(double value)? format;
  final TrainNumeralSize size;
  final String? unit;
  final Color? color;
  final double? t;

  String _words(double v) => format?.call(v) ?? v.round().toString();

  @override
  Widget build(BuildContext context) => TrainOnce(
    duration: TrainMotion.countUp,
    trigger: value,
    curve: DialMotion.enter,
    t: t,
    builder: (BuildContext context, double t, Widget? _) => TrainNumeral(
      _words(from + (value - from) * t),
      size: size,
      unit: unit,
      color: color,
      semanticsLabel: '${_words(value)}${unit == null ? '' : ' $unit'}',
    ),
  );
}

// A screen's title, or the name of the one thing a screen is about (today's
// session): Display Black at 34 pt. It follows the text size to
// TrainTypeScale.titleMaxScale and then holds, so that a single long word
// still fits a phone's width.
class TrainTitle extends StatelessWidget {
  const TrainTitle(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textScaler: MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: TrainTypeScale.titleMaxScale),
    style: DialTypeScale.displayXL.copyWith(
      color: color ?? Theme.of(context).colorScheme.onSurface,
      height: 1.05,
    ),
  );
}
