import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/ui/train_motion.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// Train's heart-rate graph, in two forms: a whole session (the line over
// spans shaded by step, zone lines, the peak, each step's target range, the
// stop ceiling, the moments a bound was broken, and a key) and the compact
// live one (the session so far, the current step's range, the latest reading
// as a dot). It is given plain values and knows nothing of where they came
// from. Every time is in seconds from one origin, the session's start.

// One heart-rate reading.
@immutable
class HeartReading {
  const HeartReading(this.seconds, this.bpm);

  final double seconds;
  final double bpm;
}

// One stretch of the session: a step or the rest after one, in its phase,
// with the heart-rate range it was held to (bpm), when it had one.
@immutable
class HeartSpan {
  const HeartSpan({
    required this.start,
    required this.end,
    required this.phase,
    this.low,
    this.high,
  });

  final double start;
  final double end;
  final TrainPhase phase;
  final double? low;
  final double? high;

  bool get hasRange => low != null || high != null;
}

// A moment a bound was broken: where on the line, and whether it was the
// session's stop ceiling.
@immutable
class HeartMark {
  const HeartMark(this.seconds, this.bpm, {this.stop = false});

  final double seconds;
  final double bpm;
  final bool stop;
}

// Readings further apart than this many seconds are not joined: a gap in the
// readings is a gap in the line.
const double heartGapSeconds = 15;

// The readings as runs with no gap inside any of them.
List<List<HeartReading>> heartRuns(
  List<HeartReading> readings, {
  double gap = heartGapSeconds,
}) {
  final List<List<HeartReading>> runs = <List<HeartReading>>[];
  for (final HeartReading r in readings) {
    if (!r.bpm.isFinite || r.bpm <= 0) {
      continue;
    }
    if (runs.isEmpty || r.seconds - runs.last.last.seconds > gap) {
      runs.add(<HeartReading>[r]);
    } else {
      runs.last.add(r);
    }
  }
  return runs;
}

// Minutes in zones 1 to 5. A reading stands for the time until the next one;
// before a gap, and at the end, for the usual time between readings.
List<double> heartZoneMinutes(
  List<HeartReading> readings,
  int hrMax, {
  double gap = heartGapSeconds,
}) {
  final List<double> minutes = List<double>.filled(5, 0);
  final List<List<HeartReading>> runs = heartRuns(readings, gap: gap);
  double usual = 10;
  for (final List<HeartReading> run in runs) {
    for (int i = 1; i < run.length; i++) {
      usual = math.min(usual, run[i].seconds - run[i - 1].seconds);
    }
  }
  usual = usual.clamp(1, gap).toDouble();
  for (final List<HeartReading> run in runs) {
    for (int i = 0; i < run.length; i++) {
      final double held = i + 1 < run.length
          ? run[i + 1].seconds - run[i].seconds
          : usual;
      minutes[trainZoneOf(run[i].bpm / hrMax) - 1] += held / 60;
    }
  }
  return minutes;
}

// The mean and the highest reading with its moment; null with no reading.
({int average, int peak, double peakAt})? heartStats(
  List<HeartReading> readings,
) {
  double sum = 0;
  int count = 0;
  HeartReading? top;
  for (final HeartReading r in readings) {
    if (!r.bpm.isFinite || r.bpm <= 0) {
      continue;
    }
    sum += r.bpm;
    count++;
    if (top == null || r.bpm > top.bpm) {
      top = r;
    }
  }
  if (top == null) {
    return null;
  }
  return (
    average: (sum / count).round(),
    peak: top.bpm.round(),
    peakAt: top.seconds,
  );
}

// What a screen reader is told in place of the picture: the average, the
// peak and the time in each zone. [average] and [peak] replace the ones
// worked out from [readings], for a caller that shows its own beside it.
String heartSummary(
  List<HeartReading> readings,
  int hrMax, {
  double gap = heartGapSeconds,
  int? average,
  int? peak,
}) {
  final ({int average, int peak, double peakAt})? stats = heartStats(readings);
  if (stats == null) {
    return 'Heart rate: no readings';
  }
  final List<double> zones = heartZoneMinutes(readings, hrMax, gap: gap);
  final List<String> parts = <String>[
    for (int i = 0; i < 5; i++)
      if (zones[i].round() > 0)
        '${zones[i].round()} ${zones[i].round() == 1 ? 'minute' : 'minutes'} '
            'in zone ${i + 1}',
  ];
  return 'Heart rate: average ${average ?? stats.average}, peak '
      '${peak ?? stats.peak} beats per minute'
      '${parts.isEmpty ? '' : '. ${parts.join(', ')}'}';
}

String _clock(double seconds) {
  final int s = seconds.round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

class TrainHeartChart extends StatefulWidget {
  // A whole session. [end] is its length in seconds; without it, the last
  // span's end or the last reading. [selected] points at a moment from
  // outside (a notice tapped); a touch on the graph points at one too.
  const TrainHeartChart({
    super.key,
    required this.readings,
    required this.hrMax,
    this.spans = const <HeartSpan>[],
    this.marks = const <HeartMark>[],
    this.stopBpm,
    this.end,
    this.selected,
    this.phaseWords = const <TrainPhase, String>{
      TrainPhase.warmUp: 'Warm-up',
      TrainPhase.work: 'Work',
      TrainPhase.rest: 'Rest',
      TrainPhase.coolDown: 'Cool-down',
    },
    this.height = 190,
    this.gap = heartGapSeconds,
    this.semanticsLabel,
    this.t,
  }) : live = false,
       window = null,
       ghost = const <HeartReading>[],
       ghostGap = heartGapSeconds;

  // The session so far, as wide and as tall as its box: the spans shaded,
  // the last span's range as a band, the latest reading as a dot in its
  // zone's hue. [end] is now, in seconds from the start (the last reading
  // without it); [window] shows only that long before it. Readings and spans
  // may grow between builds; the line draws in once, when first shown.
  const TrainHeartChart.live({
    super.key,
    required this.readings,
    required this.hrMax,
    this.spans = const <HeartSpan>[],
    this.stopBpm,
    this.end,
    this.window,
    this.height = 64,
    this.gap = heartGapSeconds,
    this.semanticsLabel,
    this.t,
    this.ghost = const <HeartReading>[],
    this.ghostGap = heartGapSeconds,
  }) : live = true,
       marks = const <HeartMark>[],
       selected = null,
       phaseWords = const <TrainPhase, String>{};

  // Oldest first.
  final List<HeartReading> readings;
  final List<HeartSpan> spans;
  final List<HeartMark> marks;

  // The maximum heart rate the zones are cut from.
  final int hrMax;

  // The ceiling at which the session stops, drawn as a dashed danger line.
  final double? stopBpm;
  final double? end;
  final double? selected;
  final Duration? window;

  // The key's word for each phase ("Sets" and "Rests" for strength).
  final Map<TrainPhase, String> phaseWords;
  final double height;
  final double gap;

  // Read out in place of the picture; the summary of the readings without it.
  final String? semanticsLabel;
  final bool live;

  // Fixes the draw-in at a moment, 0 to 1; null in the app.
  final double? t;

  // Another run on this one's clock, drawn dashed behind the line; readings
  // further apart than [ghostGap] are not joined.
  final List<HeartReading> ghost;
  final double ghostGap;

  @override
  State<TrainHeartChart> createState() => _TrainHeartChartState();
}

class _TrainHeartChartState extends State<TrainHeartChart> {
  // Where a touch points, as a share of the plot's width.
  double? _touch;

  double get _end {
    if (widget.end != null) {
      return widget.end!;
    }
    double end = widget.readings.isEmpty ? 0 : widget.readings.last.seconds;
    if (widget.spans.isNotEmpty) {
      end = math.max(end, widget.spans.last.end);
    }
    return end;
  }

  double get _start => widget.live && widget.window != null
      ? math.max(0, _end - widget.window!.inSeconds)
      : 0;

  _HeartPainter _painter(BuildContext context, double reveal) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final double end = _end;
    final double start = _start;
    return _HeartPainter(
      runs: heartRuns(widget.readings, gap: widget.gap),
      ghost: widget.ghost.isEmpty
          ? const <List<HeartReading>>[]
          : heartRuns(widget.ghost, gap: widget.ghostGap),
      spans: widget.spans,
      marks: widget.marks,
      hrMax: widget.hrMax,
      stopBpm: widget.stopBpm,
      start: start,
      end: math.max(end, start + 1),
      live: widget.live,
      reveal: reveal,
      touch: _touch,
      selected: widget.selected,
      colors: TrainColors.of(context),
      ink: theme.colorScheme.onSurface,
      paper: theme.colorScheme.surfaceContainerLow,
      muted: dial.muted,
      ground: dial.surface2,
      danger: theme.colorScheme.error,
      dark: theme.brightness == Brightness.dark,
      scaler: MediaQuery.textScalerOf(
        context,
      ).clamp(maxScaleFactor: TrainTypeScale.numeralMaxScale),
      square: skinSquare(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget graph = TrainOnce(
      duration: TrainMotion.graphDraw,
      curve: DialMotion.travel,
      t: widget.t,
      builder: (BuildContext context, double t, Widget? _) => CustomPaint(
        size: Size(double.infinity, widget.height),
        painter: _painter(context, t),
      ),
    );
    if (widget.live) {
      final ({int average, int peak, double peakAt})? stats = heartStats(
        widget.readings,
      );
      return Semantics(
        label:
            widget.semanticsLabel ??
            (stats == null
                ? 'Heart rate so far: no readings'
                : 'Heart rate so far: now '
                      '${widget.readings.last.bpm.round()}, peak ${stats.peak} '
                      'beats per minute'),
        image: true,
        child: ExcludeSemantics(child: graph),
      );
    }

    void point(Offset local, double width) => setState(() {
      _touch = (local.dx / width).clamp(0, 1).toDouble();
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          label:
              widget.semanticsLabel ??
              heartSummary(widget.readings, widget.hrMax, gap: widget.gap),
          image: true,
          child: ExcludeSemantics(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) =>
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (TapDownDetails d) =>
                        point(d.localPosition, box.maxWidth),
                    onHorizontalDragStart: (DragStartDetails d) =>
                        point(d.localPosition, box.maxWidth),
                    onHorizontalDragUpdate: (DragUpdateDetails d) =>
                        point(d.localPosition, box.maxWidth),
                    child: graph,
                  ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _Key(
          spans: widget.spans,
          words: widget.phaseWords,
          stopBpm: widget.stopBpm,
        ),
      ],
    );
  }
}

// Under the graph: a dot and a word for each phase shaded on it, the target
// range when a step had one, and the stop ceiling.
class _Key extends StatelessWidget {
  const _Key({required this.spans, required this.words, required this.stopBpm});

  final List<HeartSpan> spans;
  final Map<TrainPhase, String> words;
  final double? stopBpm;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final TextStyle style = DialTypeScale.bodyS.copyWith(color: dial.muted);
    final Set<TrainPhase> shown = <TrainPhase>{
      for (final HeartSpan s in spans) s.phase,
    };
    Widget item(Widget swatch, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        swatch,
        const SizedBox(width: 5),
        Text(text, style: style),
      ],
    );
    Widget dot(Color color) => SizedBox.square(
      dimension: 8,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: Skin.of(context).disc, color: color),
      ),
    );
    final List<Widget> items = <Widget>[
      for (final TrainPhase phase in TrainPhase.values)
        if (shown.contains(phase) && words[phase] != null)
          item(dot(train.phase(phase).fill), words[phase]!),
      if (spans.any((HeartSpan s) => s.hasRange))
        item(
          SizedBox(
            width: 12,
            height: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: dial.muted.withValues(alpha: 0.28),
                border: Border.symmetric(
                  horizontal: BorderSide(color: dial.muted),
                ),
              ),
            ),
          ),
          'Target range',
        ),
      if (stopBpm != null)
        item(
          SizedBox(
            width: 12,
            height: 8,
            child: CustomPaint(
              painter: _DashPainter(Theme.of(context).colorScheme.error),
            ),
          ),
          'Stop at ${stopBpm!.round()}',
        ),
    ];
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Wrap(spacing: 14, runSpacing: 4, children: items),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final double y = size.height / 2;
    canvas
      ..drawLine(Offset(0, y), Offset(size.width * 0.4, y), paint)
      ..drawLine(Offset(size.width * 0.6, y), Offset(size.width, y), paint);
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

class _HeartPainter extends CustomPainter {
  _HeartPainter({
    required this.runs,
    this.ghost = const <List<HeartReading>>[],
    required this.spans,
    required this.marks,
    required this.hrMax,
    required this.stopBpm,
    required this.start,
    required this.end,
    required this.live,
    required this.reveal,
    required this.touch,
    required this.selected,
    required this.colors,
    required this.ink,
    required this.paper,
    required this.muted,
    required this.ground,
    required this.danger,
    required this.dark,
    required this.scaler,
    this.square = false,
  });

  final List<List<HeartReading>> runs;
  final List<List<HeartReading>> ghost;
  final List<HeartSpan> spans;
  final List<HeartMark> marks;
  final int hrMax;
  final double? stopBpm;
  final double start;
  final double end;
  final bool live;
  final double reveal;
  final double? touch;
  final double? selected;
  final TrainColors colors;
  final Color ink;
  final Color paper;
  final Color muted;
  final Color ground;
  final Color danger;
  final bool dark;
  final TextScaler scaler;
  // Square corners, for a skin with no curves.
  final bool square;

  double _r(double r) => square ? 0 : r;

  TextPainter _text(String words, Color color, {FontWeight? weight}) =>
      TextPainter(
        text: TextSpan(
          text: words,
          style: DialTypeScale.monoS.copyWith(
            color: color,
            fontSize: 11,
            height: 14 / 11,
            fontWeight: weight,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();

  Iterable<HeartReading> get _shown sync* {
    for (final List<HeartReading> run in runs) {
      for (final HeartReading r in run) {
        if (r.seconds >= start && r.seconds <= end) {
          yield r;
        }
      }
    }
  }

  void _dashed(Canvas canvas, Offset from, Offset to, Paint paint) {
    const double dash = 5;
    final double length = (to - from).distance;
    final Offset unit = (to - from) / length;
    for (double at = 0; at < length; at += dash * 2) {
      canvas.drawLine(
        from + unit * at,
        from + unit * math.min(at + dash, length),
        paint,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (live) {
      _paintLive(canvas, size);
    } else {
      _paintWhole(canvas, size);
    }
  }

  void _line(
    Canvas canvas,
    double Function(double) x,
    double Function(double) y,
    double width,
  ) {
    final Paint stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = ink;
    for (final List<HeartReading> run in runs) {
      if (run.last.seconds < start || run.first.seconds > end) {
        continue;
      }
      // A reading with a gap on both sides would otherwise not show.
      if (run.length == 1) {
        canvas.drawCircle(
          Offset(x(run.single.seconds), y(run.single.bpm)),
          width * 0.9,
          Paint()..color = ink,
        );
        continue;
      }
      final Path path = Path()..moveTo(x(run.first.seconds), y(run.first.bpm));
      for (int i = 1; i < run.length; i++) {
        path.lineTo(x(run[i].seconds), y(run[i].bpm));
      }
      canvas.drawPath(path, stroke);
    }
  }

  // Dashed along each run as a whole, so short steps between readings still
  // read as dashes rather than as a solid line.
  void _ghost(
    Canvas canvas,
    double Function(double) x,
    double Function(double) y,
  ) {
    if (ghost.isEmpty) return;
    const double dash = 4;
    const double space = 4;
    final Paint stroke = Paint()
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..color = muted;
    for (final List<HeartReading> run in ghost) {
      double along = 0;
      for (int i = 1; i < run.length; i++) {
        if (run[i].seconds < start || run[i - 1].seconds > end) continue;
        final Offset a = Offset(x(run[i - 1].seconds), y(run[i - 1].bpm));
        final Offset b = Offset(x(run[i].seconds), y(run[i].bpm));
        final double length = (b - a).distance;
        if (length == 0) continue;
        final Offset unit = (b - a) / length;
        double at = 0;
        while (at < length) {
          final double phase = along % (dash + space);
          final double step = phase < dash
              ? math.min(dash - phase, length - at)
              : math.min(dash + space - phase, length - at);
          if (phase < dash) {
            canvas.drawLine(a + unit * at, a + unit * (at + step), stroke);
          }
          at += step;
          along += step;
        }
      }
    }
  }

  void _paintWhole(Canvas canvas, Size size) {
    final List<TextPainter> zoneLabels = <TextPainter>[
      for (int zone = 1; zone <= 5; zone++)
        _text('Z$zone', colors.zone(zone).ink, weight: FontWeight.w700),
    ];
    final double gutter =
        zoneLabels.map((TextPainter t) => t.width).reduce(math.max) + 8;
    final TextPainter endLabel = _text('${(end / 60).round()} min', muted);
    final Rect plot = Rect.fromLTRB(
      gutter,
      8,
      size.width,
      size.height - endLabel.height - 8,
    );

    double peak = 0;
    HeartReading? top;
    for (final HeartReading r in _shown) {
      if (r.bpm > peak) {
        peak = r.bpm;
        top = r;
      }
    }
    double highest = math.max(hrMax * 1.02, peak + hrMax * 0.1);
    if (stopBpm != null) {
      highest = math.max(highest, stopBpm! + hrMax * 0.04);
    }
    for (final HeartSpan s in spans) {
      if (s.high != null) {
        highest = math.max(highest, s.high! + hrMax * 0.02);
      }
    }
    double lowest = hrMax * 0.48;
    for (final HeartReading r in _shown) {
      lowest = math.min(lowest, r.bpm - 5);
    }
    double x(double seconds) =>
        plot.left + plot.width * (seconds - start) / (end - start);
    double y(double bpm) =>
        plot.bottom - (bpm - lowest) / (highest - lowest) * plot.height;

    final RRect frame = RRect.fromRectAndRadius(plot, Radius.circular(_r(10)));
    canvas
      ..save()
      ..clipRRect(frame)
      ..drawRect(plot, Paint()..color = ground);
    for (final HeartSpan span in spans) {
      final Rect box = Rect.fromLTRB(
        x(span.start),
        plot.top,
        x(span.end),
        plot.bottom,
      );
      final Color fill = colors.phase(span.phase).fill;
      canvas
        ..drawRect(box, Paint()..color = paper)
        ..drawRect(
          box,
          Paint()..color = fill.withValues(alpha: dark ? 0.30 : 0.24),
        );
      if (span.hasRange) {
        final double bandTop = span.high == null ? plot.top : y(span.high!);
        final double bandBottom = span.low == null ? plot.bottom : y(span.low!);
        final Paint edge = Paint()
          ..color = fill.withValues(alpha: 0.9)
          ..strokeWidth = 1;
        canvas.drawRect(
          Rect.fromLTRB(box.left, bandTop, box.right, bandBottom),
          Paint()..color = fill.withValues(alpha: dark ? 0.34 : 0.3),
        );
        if (span.high != null) {
          canvas.drawLine(
            Offset(box.left, bandTop),
            Offset(box.right, bandTop),
            edge,
          );
        }
        if (span.low != null) {
          canvas.drawLine(
            Offset(box.left, bandBottom),
            Offset(box.right, bandBottom),
            edge,
          );
        }
      }
    }
    // Zone lines: the floor of zones 2 to 5.
    for (int zone = 2; zone <= 5; zone++) {
      final double at = y(hrMax * (0.4 + zone * 0.1));
      canvas.drawLine(
        Offset(plot.left, at),
        Offset(plot.right, at),
        Paint()
          ..color = paper.withValues(alpha: dark ? 0.5 : 0.8)
          ..strokeWidth = 1,
      );
    }
    canvas.restore();

    for (int zone = 2; zone <= 5; zone++) {
      final TextPainter label = zoneLabels[zone - 1];
      final double at = y(hrMax * (0.4 + zone * 0.1));
      label.paint(
        canvas,
        Offset(gutter - label.width - 8, at - label.height + 1),
      );
    }
    final double z1 = y(hrMax * 0.6) + 3;
    if (z1 + zoneLabels.first.height <= plot.bottom) {
      zoneLabels.first.paint(
        canvas,
        Offset(gutter - zoneLabels.first.width - 8, z1),
      );
    }

    if (stopBpm != null) {
      _dashed(
        canvas,
        Offset(plot.left, y(stopBpm!)),
        Offset(plot.right, y(stopBpm!)),
        Paint()
          ..color = danger
          ..strokeWidth = 1.5,
      );
    }

    // The line draws in from the left; what sits on it shows once passed.
    final double edge = plot.left + plot.width * reveal;
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(plot.left - 1, 0, edge + 1, size.height));
    for (final HeartMark mark in marks) {
      final double at = x(mark.seconds);
      _dashed(
        canvas,
        Offset(at, math.min(y(mark.bpm) + 9, plot.bottom)),
        Offset(at, plot.bottom),
        Paint()
          ..color = (mark.stop ? danger : ink).withValues(alpha: 0.55)
          ..strokeWidth = 1,
      );
    }
    _line(canvas, x, y, 2);
    canvas.restore();

    for (final HeartMark mark in marks) {
      final Offset at = Offset(x(mark.seconds), y(mark.bpm));
      if (at.dx > edge) {
        continue;
      }
      canvas
        ..drawCircle(at, 8.5, Paint()..color = paper)
        ..drawCircle(
          at,
          7,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = mark.stop ? danger : ink,
        );
    }
    if (top != null && x(top.seconds) <= edge) {
      final Offset at = Offset(x(top.seconds), y(top.bpm));
      final bool marked = marks.any(
        (HeartMark m) => (x(m.seconds) - at.dx).abs() < 9,
      );
      if (!marked) {
        canvas.drawCircle(at, 5, Paint()..color = paper);
      }
      canvas.drawCircle(at, 3.5, Paint()..color = ink);
      final TextPainter label = _text(
        '${top.bpm.round()}',
        ink,
        weight: FontWeight.w700,
      );
      label.paint(
        canvas,
        Offset(
          (at.dx - label.width / 2).clamp(
            plot.left + 2,
            plot.right - label.width - 2,
          ),
          at.dy - label.height - (marked ? 10 : 6),
        ),
      );
    }

    final double? pointed = touch != null
        ? start +
              (end - start) *
                  ((touch! * size.width - plot.left) / plot.width).clamp(0, 1)
        : selected;
    HeartReading? under;
    if (pointed != null) {
      for (final HeartReading r in _shown) {
        if (under == null ||
            (r.seconds - pointed).abs() < (under.seconds - pointed).abs()) {
          under = r;
        }
      }
    }
    if (under != null && reveal >= 1) {
      final Offset at = Offset(x(under.seconds), y(under.bpm));
      canvas
        ..drawLine(
          Offset(at.dx, plot.top),
          Offset(at.dx, plot.bottom),
          Paint()
            ..color = ink
            ..strokeWidth = 1,
        )
        ..drawCircle(at, 5.5, Paint()..color = paper)
        ..drawCircle(at, 4, Paint()..color = ink);
      final TextPainter words = _text(
        '${_clock(under.seconds)} · ${under.bpm.round()} bpm',
        paper,
        weight: FontWeight.w700,
      );
      final double left = (at.dx - words.width / 2 - 8).clamp(
        plot.left,
        plot.right - words.width - 16,
      );
      final Rect pill = Rect.fromLTWH(
        left,
        plot.top + 4,
        words.width + 16,
        words.height + 6,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(pill, Radius.circular(_r(pill.height / 2))),
        Paint()..color = ink,
      );
      words.paint(canvas, Offset(pill.left + 8, pill.top + 3));
    }

    final TextPainter zero = _text('0', muted);
    final TextPainter half = _text('${(end / 120).round()}', muted);
    final double labelTop = plot.bottom + 6;
    zero.paint(canvas, Offset(plot.left, labelTop));
    if (end >= 240) {
      half.paint(canvas, Offset(plot.center.dx - half.width / 2, labelTop));
    }
    endLabel.paint(canvas, Offset(plot.right - endLabel.width, labelTop));
  }

  void _paintLive(Canvas canvas, Size size) {
    final bool small = size.height < 48;
    final double dot = small ? 3.5 : 4.5;
    final Rect plot = Rect.fromLTRB(0, 0, size.width, size.height);
    // The line stops short of the edge so the latest reading's dot fits.
    final double right = size.width - dot;
    final HeartSpan? current = spans.isEmpty ? null : spans.last;

    double lowest = double.infinity;
    double highest = 0;
    HeartReading? latest;
    for (final HeartReading r in _shown) {
      lowest = math.min(lowest, r.bpm);
      highest = math.max(highest, r.bpm);
      latest = r;
    }
    for (final List<HeartReading> run in ghost) {
      for (final HeartReading r in run) {
        if (r.seconds < start || r.seconds > end) continue;
        lowest = math.min(lowest, r.bpm);
        highest = math.max(highest, r.bpm);
      }
    }
    if (current?.low != null) {
      lowest = math.min(lowest, current!.low!);
      highest = math.max(highest, current.low!);
    }
    if (current?.high != null) {
      lowest = math.min(lowest, current!.high!);
      highest = math.max(highest, current.high!);
    }
    if (!lowest.isFinite) {
      lowest = hrMax * 0.5;
      highest = hrMax * 0.7;
    }
    // A steady heart rate should read as a level line, not as noise.
    final double spare = math.max(0, 30 - (highest - lowest)) / 2;
    lowest -= spare + 5;
    highest += spare + 5;

    double x(double seconds) => right * (seconds - start) / (end - start);
    double y(double bpm) =>
        plot.bottom -
        dot -
        (bpm - lowest) / (highest - lowest) * (plot.height - dot * 2);

    final RRect frame = RRect.fromRectAndRadius(
      plot,
      Radius.circular(_r(small ? 6 : 10)),
    );
    canvas
      ..save()
      ..clipRRect(frame);
    for (final HeartSpan span in spans) {
      if (span.end <= start) {
        continue;
      }
      final bool now = identical(span, current);
      final Color fill = colors.phase(span.phase).fill;
      final Rect box = Rect.fromLTRB(
        math.max(0, x(span.start)),
        plot.top,
        now ? size.width : x(span.end),
        plot.bottom,
      );
      canvas.drawRect(
        box,
        Paint()..color = fill.withValues(alpha: dark ? 0.2 : 0.14),
      );
      if (now && span.hasRange) {
        final double bandTop = span.high == null ? plot.top : y(span.high!);
        final double bandBottom = span.low == null ? plot.bottom : y(span.low!);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(box.left, bandTop, box.right, bandBottom),
            Radius.circular(_r(4)),
          ),
          Paint()..color = fill.withValues(alpha: dark ? 0.36 : 0.3),
        );
      }
    }
    if (stopBpm != null && stopBpm! < highest) {
      _dashed(
        canvas,
        Offset(0, y(stopBpm!)),
        Offset(size.width, y(stopBpm!)),
        Paint()
          ..color = danger
          ..strokeWidth = 1.5,
      );
    }
    canvas
      ..restore()
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, size.width * reveal + 1, size.height));
    _ghost(canvas, x, y);
    _line(canvas, x, y, 2);
    canvas.restore();
    if (latest != null && reveal >= 1) {
      canvas.drawCircle(
        Offset(x(latest.seconds), y(latest.bpm)),
        dot,
        Paint()..color = colors.zone(trainZoneOf(latest.bpm / hrMax)).fill,
      );
    }
  }

  @override
  bool shouldRepaint(_HeartPainter old) => true;
}
