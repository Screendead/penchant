import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_ui.dart';

// Stand-in charts for the mocks. The real heart-rate chart is built to these
// pictures; nothing here is shipped.

// A made-up heart-rate trace: [count] samples that follow [targets] (bpm at
// each sample) with a lag and a little noise.
List<double> mockTrace(
  List<double> targets, {
  int seed = 7,
  double lag = 0.18,
}) {
  final math.Random random = math.Random(seed);
  double at = targets.first - 6;
  return <double>[
    for (final double target in targets)
      at = at + (target - at) * lag + (random.nextDouble() - 0.5) * 2.4,
  ];
}

// The player's small graph: the last minutes of heart rate as a line, the
// step's target range as a band behind it, the latest sample as a dot in its
// zone's hue.
class MockHeartSpark extends StatelessWidget {
  const MockHeartSpark({
    super.key,
    required this.bpm,
    required this.low,
    required this.high,
    required this.hue,
    this.size = const Size(112, 32),
  });

  final List<double> bpm;
  final double low;
  final double high;
  final TrainHue hue;
  final Size size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: size,
    painter: _SparkPainter(
      bpm: bpm,
      low: low,
      high: high,
      line: Theme.of(context).colorScheme.onSurface,
      band: hue.fill.withValues(alpha: 0.22),
      dot: hue.fill,
    ),
  );
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({
    required this.bpm,
    required this.low,
    required this.high,
    required this.line,
    required this.band,
    required this.dot,
  });

  final List<double> bpm;
  final double low;
  final double high;
  final Color line;
  final Color band;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    final double floor = math.min(bpm.reduce(math.min), low) - 4;
    final double ceiling = math.max(bpm.reduce(math.max), high) + 4;
    double y(double v) =>
        size.height - (v - floor) / (ceiling - floor) * size.height;
    final double right = size.width - 4;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(0, y(high), size.width, y(low)),
        const Radius.circular(4),
      ),
      Paint()..color = band,
    );
    final Path path = Path();
    for (int i = 0; i < bpm.length; i++) {
      final double x = right * i / (bpm.length - 1);
      i == 0 ? path.moveTo(x, y(bpm[i])) : path.lineTo(x, y(bpm[i]));
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = line,
      )
      ..drawCircle(Offset(right, y(bpm.last)), 4, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => true;
}

// One stretch of a session on the history graph: a phase from [start] to
// [end], in seconds from the session's start.
@immutable
class MockSpan {
  const MockSpan(this.phase, this.start, this.end, [this.label]);

  final TrainPhase phase;
  final double start;
  final double end;
  final String? label;
}

// The history graph: heart rate over the session, the ground shaded by step
// in each phase's hue, zone lines across, and the peak marked.
class MockHeartChart extends StatelessWidget {
  const MockHeartChart({
    super.key,
    required this.bpm,
    required this.spans,
    required this.hrMax,
    this.height = 190,
    this.stopAt,
  });

  // One sample every ten seconds.
  final List<double> bpm;
  final List<MockSpan> spans;
  final int hrMax;
  final double height;
  // The session's ceiling, as a fraction of the maximum.
  final double? stopAt;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    return CustomPaint(
      size: Size(double.infinity, height),
      painter: _ChartPainter(
        bpm: bpm,
        spans: spans,
        hrMax: hrMax,
        stopAt: stopAt,
        colors: TrainColors.of(context),
        ink: theme.colorScheme.onSurface,
        muted: dial.muted,
        line: dial.line,
        surface: theme.colorScheme.surfaceContainerLow,
        danger: theme.colorScheme.error,
        dark: theme.brightness == Brightness.dark,
        scaler: MediaQuery.textScalerOf(
          context,
        ).clamp(maxScaleFactor: TrainTypeScale.numeralMaxScale),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.bpm,
    required this.spans,
    required this.hrMax,
    required this.stopAt,
    required this.colors,
    required this.ink,
    required this.muted,
    required this.line,
    required this.surface,
    required this.danger,
    required this.dark,
    required this.scaler,
  });

  final List<double> bpm;
  final List<MockSpan> spans;
  final int hrMax;
  final double? stopAt;
  final TrainColors colors;
  final Color ink;
  final Color muted;
  final Color line;
  final Color surface;
  final Color danger;
  final bool dark;
  final TextScaler scaler;

  TextPainter _text(String words, Color color, {FontWeight? weight}) =>
      TextPainter(
        text: TextSpan(
          text: words,
          style: DialTypeScale.monoS.copyWith(
            color: color,
            fontSize: 11,
            fontWeight: weight,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const double left = 34;
    const double bottom = 22;
    const double top = 16;
    final Rect plot = Rect.fromLTRB(
      left,
      top,
      size.width,
      size.height - bottom,
    );
    final double total = spans.last.end;
    final double floor = hrMax * 0.45;
    final double ceiling = hrMax * 1.02;
    double x(double seconds) => plot.left + plot.width * seconds / total;
    double y(double v) =>
        plot.bottom - (v - floor) / (ceiling - floor) * plot.height;

    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(plot, const Radius.circular(10)));
    for (final MockSpan span in spans) {
      canvas.drawRect(
        Rect.fromLTRB(x(span.start), plot.top, x(span.end), plot.bottom),
        Paint()
          ..color = colors
              .phase(span.phase)
              .fill
              .withValues(alpha: dark ? 0.30 : 0.24),
      );
    }
    canvas.restore();

    // Zone lines: the floor of zones 2 to 5.
    for (int zone = 2; zone <= 5; zone++) {
      final double at = y(hrMax * (0.4 + zone * 0.1));
      canvas.drawLine(
        Offset(plot.left, at),
        Offset(plot.right, at),
        Paint()
          ..color = surface.withValues(alpha: dark ? 0.5 : 0.8)
          ..strokeWidth = 1,
      );
      final TextPainter label = _text(
        'Z$zone',
        colors.zone(zone).ink,
        weight: FontWeight.w700,
      );
      label.paint(canvas, Offset(left - label.width - 8, at - label.height));
    }
    final TextPainter z1 = _text(
      'Z1',
      colors.zone(1).ink,
      weight: FontWeight.w700,
    );
    z1.paint(canvas, Offset(left - z1.width - 8, y(hrMax * 0.6) + 4));

    if (stopAt != null) {
      final double at = y(hrMax * stopAt!);
      const double dash = 5;
      for (double dx = plot.left; dx < plot.right; dx += dash * 2) {
        canvas.drawLine(
          Offset(dx, at),
          Offset(math.min(dx + dash, plot.right), at),
          Paint()
            ..color = danger
            ..strokeWidth = 1.5,
        );
      }
    }

    final Path path = Path();
    int peak = 0;
    for (int i = 0; i < bpm.length; i++) {
      final Offset p = Offset(x(i * 10), y(bpm[i]));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      if (bpm[i] > bpm[peak]) {
        peak = i;
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = ink,
    );
    final Offset peakAt = Offset(x(peak * 10), y(bpm[peak]));
    canvas
      ..drawCircle(peakAt, 5, Paint()..color = surface)
      ..drawCircle(peakAt, 3.5, Paint()..color = ink);
    final TextPainter peakLabel = _text(
      '${bpm[peak].round()}',
      ink,
      weight: FontWeight.w700,
    );
    peakLabel.paint(
      canvas,
      Offset(
        (peakAt.dx - peakLabel.width / 2).clamp(
          plot.left,
          plot.right - peakLabel.width,
        ),
        peakAt.dy - peakLabel.height - 6,
      ),
    );

    for (final (double at, String words) in <(double, String)>[
      (0, '0'),
      (total / 2, '${(total / 120).round()}'),
      (total, '${(total / 60).round()} min'),
    ]) {
      final TextPainter label = _text(words, muted);
      label.paint(
        canvas,
        Offset(
          (x(at) - label.width / 2).clamp(plot.left, plot.right - label.width),
          plot.bottom + 6,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => true;
}

// A small trend: a week-by-week line in a hue, the latest value as a dot.
class MockTrend extends StatelessWidget {
  const MockTrend({
    super.key,
    required this.values,
    required this.hue,
    this.size = const Size(72, 30),
  });

  final List<double> values;
  final TrainHue hue;
  final Size size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: size, painter: _TrendPainter(values, hue.fill));
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.values, this.colour);

  final List<double> values;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final double low = values.reduce(math.min);
    final double high = values.reduce(math.max);
    final double span = high == low ? 1 : high - low;
    Offset at(int i) => Offset(
      4 + (size.width - 8) * i / (values.length - 1),
      size.height - 4 - (size.height - 8) * (values[i] - low) / span,
    );
    final Path path = Path()..moveTo(at(0).dx, at(0).dy);
    for (int i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = colour,
      )
      ..drawCircle(at(values.length - 1), 4, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_TrendPainter old) => true;
}
