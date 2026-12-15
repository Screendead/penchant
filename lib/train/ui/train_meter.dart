import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/ui/train_motion.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/skins/skin.dart';

// A bar that fills: the programme's weeks, standing toward the next level.
// [divisions] cuts it into that many equal parts (a part a week). A change
// of [value] slides over TrainMotion.setDone.
class TrainMeter extends StatelessWidget {
  const TrainMeter({
    super.key,
    required this.value,
    required this.hue,
    this.divisions,
    this.height = 10,
    this.semanticsLabel,
  });

  final double value;
  final TrainHue hue;
  final int? divisions;
  final double height;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticsLabel,
    value: '${(value * 100).round()} %',
    child: TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.clamp(0, 1).toDouble()),
      duration: trainStill(context) ? Duration.zero : TrainMotion.setDone,
      curve: DialMotion.enter,
      builder: (BuildContext context, double shown, Widget? _) => SkinProgress(
        value: shown,
        color: hue.fill,
        child: CustomPaint(
          size: Size(double.infinity, height),
          painter: _MeterPainter(
            value: shown,
            fill: hue.fill,
            track: hue.fill.withValues(alpha: 0.2),
            divisions: divisions,
          ),
        ),
      ),
    ),
  );
}

class _MeterPainter extends CustomPainter {
  _MeterPainter({
    required this.value,
    required this.fill,
    required this.track,
    required this.divisions,
  });

  final double value;
  final Color fill;
  final Color track;
  final int? divisions;

  @override
  void paint(Canvas canvas, Size size) {
    final Radius round = Radius.circular(size.height / 2);
    final int parts = divisions ?? 1;
    const double gap = 3;
    final double w = (size.width - gap * (parts - 1)) / parts;
    for (int i = 0; i < parts; i++) {
      final Rect part = Rect.fromLTWH(i * (w + gap), 0, w, size.height);
      final RRect shape = RRect.fromRectAndRadius(part, round);
      canvas.drawRRect(shape, Paint()..color = track);
      final double filled = (value * parts - i).clamp(0, 1).toDouble();
      if (filled > 0) {
        canvas
          ..save()
          ..clipRRect(shape)
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                part.left,
                0,
                math.max(w * filled, size.height),
                size.height,
              ),
              round,
            ),
            Paint()..color = fill,
          )
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_MeterPainter old) =>
      old.value != value || old.fill != fill || old.divisions != divisions;
}

// A measured value against the range it should sit in: the range as a band
// on a scale from [min] to [max] with its ends written under it, a ceiling
// as a danger line with its number, and the value as a pin (in danger only
// at or past the ceiling). The breach panel and the live heart rate both
// read this way.
class TrainRangeBar extends StatelessWidget {
  const TrainRangeBar({
    super.key,
    required this.min,
    required this.max,
    required this.value,
    required this.hue,
    this.low,
    this.high,
    this.stop,
    this.format,
  });

  final double min;
  final double max;
  final double value;
  // The range; either end may be open.
  final double? low;
  final double? high;
  // A ceiling beyond the range, drawn as a danger line.
  final double? stop;
  final TrainHue hue;
  final String Function(double value)? format;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    String words(double v) => format?.call(v) ?? v.round().toString();
    return Semantics(
      label:
          '${words(value)}, range ${low == null ? '' : words(low!)} to '
          '${high == null ? '' : words(high!)}',
      child: ExcludeSemantics(
        child: CustomPaint(
          size: const Size(double.infinity, 58),
          painter: _RangePainter(
            min: min,
            max: max,
            value: value,
            low: low,
            high: high,
            stop: stop,
            band: hue.fill,
            track: dial.surface2,
            pin: stop != null && value >= stop!
                ? theme.colorScheme.error
                : theme.colorScheme.onSurface,
            danger: theme.colorScheme.error,
            label: DialTypeScale.monoM.copyWith(
              color: dial.muted,
              fontSize: 12,
            ),
            rangeWords: low != null && high != null
                ? '${words(low!)}–${words(high!)}'
                : high != null
                ? 'under ${words(high!)}'
                : low != null
                ? 'over ${words(low!)}'
                : null,
            stopWords: stop == null ? null : words(stop!),
            scaler: MediaQuery.textScalerOf(
              context,
            ).clamp(maxScaleFactor: TrainTypeScale.numeralMaxScale),
            corner: skinCorner(context, 7),
          ),
        ),
      ),
    );
  }
}

class _RangePainter extends CustomPainter {
  _RangePainter({
    required this.min,
    required this.max,
    required this.value,
    required this.low,
    required this.high,
    required this.stop,
    required this.band,
    required this.track,
    required this.pin,
    required this.danger,
    required this.label,
    required this.rangeWords,
    required this.stopWords,
    required this.scaler,
    required this.corner,
  });

  final double min;
  final double max;
  final double value;
  final double? low;
  final double? high;
  final double? stop;
  final Color band;
  final Color track;
  final Color pin;
  final Color danger;
  final TextStyle label;
  final String? rangeWords;
  final String? stopWords;
  final TextScaler scaler;
  // The bar's corners: half its height, or the skin's.
  final double corner;

  @override
  void paint(Canvas canvas, Size size) {
    const double barTop = 18;
    const double barHeight = 14;
    double x(double v) =>
        size.width * ((v - min) / (max - min)).clamp(0, 1).toDouble();
    final RRect whole = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, barTop, size.width, barHeight),
      Radius.circular(corner),
    );
    canvas
      ..drawRRect(whole, Paint()..color = track)
      ..save()
      ..clipRRect(whole)
      ..drawRect(
        Rect.fromLTRB(
          x(low ?? min),
          barTop,
          x(high ?? max),
          barTop + barHeight,
        ),
        Paint()..color = band,
      )
      ..restore();
    if (stop != null) {
      canvas.drawLine(
        Offset(x(stop!), barTop - 5),
        Offset(x(stop!), barTop + barHeight + 5),
        Paint()
          ..color = danger
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    final double at = x(value).clamp(7, size.width - 7).toDouble();
    canvas
      ..drawPath(
        Path()
          ..moveTo(at - 7, 2)
          ..lineTo(at + 7, 2)
          ..lineTo(at, 14)
          ..close(),
        Paint()..color = pin,
      )
      ..drawLine(
        Offset(at, 12),
        Offset(at, barTop + barHeight + 3),
        Paint()
          ..color = pin
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    TextPainter words(String text, Color color) => TextPainter(
      text: TextSpan(
        text: text,
        style: label.copyWith(color: color),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    const double labelTop = barTop + barHeight + 8;
    double stopLeft = size.width;
    if (stop != null && stopWords != null) {
      final TextPainter text = words(stopWords!, danger);
      stopLeft = (x(stop!) - text.width / 2)
          .clamp(0, size.width - text.width)
          .toDouble();
      text.paint(canvas, Offset(stopLeft, labelTop));
    }
    if (rangeWords != null) {
      final TextPainter text = words(rangeWords!, label.color!);
      final double centre = (x(low ?? min) + x(high ?? max)) / 2;
      final double left = (centre - text.width / 2)
          .clamp(0, math.max(0, stopLeft - text.width - 8))
          .toDouble();
      text.paint(canvas, Offset(left, labelTop));
    }
  }

  @override
  bool shouldRepaint(_RangePainter old) => true;
}

// Time in each heart-rate zone: one bar cut by share of the time, in the
// zones' hues, with each zone's name and minutes beneath. A zone with no
// time is left out of the bar and shown as a dash.
class TrainZoneBar extends StatelessWidget {
  const TrainZoneBar({super.key, required this.minutes});

  // Minutes in zones 1 to 5.
  final List<double> minutes;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final ThemeData theme = Theme.of(context);
    // Five columns cannot hold "20 min" past 1.3 times the text size.
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final List<Widget> keys = <Widget>[
      for (int i = 0; i < 5; i++)
        Semantics(
          label: 'Zone ${i + 1}, ${minutes[i].round()} minutes',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox.square(
                    dimension: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: Skin.of(context).disc,
                        color: train.zone(i + 1).fill,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Z${i + 1}',
                    style: DialTypeScale.label.copyWith(
                      fontSize: 12,
                      height: 16 / 12,
                      color: train.zone(i + 1).ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Text(
                minutes[i] > 0 ? '${minutes[i].round()} min' : '–',
                softWrap: false,
                style: DialTypeScale.bodyS.copyWith(
                  fontWeight: FontWeight.w600,
                  color: minutes[i] > 0
                      ? theme.colorScheme.onSurface
                      : dial.muted,
                ),
              ),
            ],
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ClipRRect(
          borderRadius: skinRadius(context, 7),
          child: SizedBox(
            height: 14,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < 5; i++)
                  if (minutes[i] > 0)
                    Expanded(
                      flex: math.max(1, (minutes[i] * 10).round()),
                      child: Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 2),
                        child: ColoredBox(color: train.zone(i + 1).fill),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (stacked)
          Wrap(spacing: 14, runSpacing: 4, children: keys)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final Widget key in keys) Expanded(child: key),
            ],
          ),
      ],
    );
  }
}
