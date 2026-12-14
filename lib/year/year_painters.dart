import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';

/// One habit's days as a band of the year dial.
class YearRing {
  const YearRing({
    required this.daily,
    required this.color,
    this.full,
    this.reach = 1,
    this.wash = true,
  });

  final List<double> daily;
  final Color color;

  /// The day's amount that reaches the band's full depth; by default the
  /// habit's own heavy days.
  final double? full;

  /// How much of the band's depth the strokes may take.
  final double reach;

  /// Whether a soft wash of the week around each day sits under the strokes.
  final bool wash;
}

/// The year as one turn of a dial, read like the Day Dial: January at the
/// top, months as spokes, each day a stroke in from the rim as long as that
/// day was heavy against the habit's own heavy days. Several rings nest, the
/// oldest habit outermost.
class YearDialPainter extends CustomPainter {
  YearDialPainter({
    required this.year,
    required this.rings,
    required this.startDay,
    required this.endDay,
    required this.ink,
    required this.spoke,
    required this.line,
    required this.ground,
    required this.labelStyle,
    required this.monthLetters,
    this.busiestMonth,
    this.quietestMonth,
    this.markColor,
    this.todayDay,
    this.trace = const <(int, double)>[],
    this.progress = 1,
  }) : dayCount = daysBetween(DateTime(year, 1, 1), DateTime(year + 1, 1, 1));

  final int year;
  final int dayCount;
  final List<YearRing> rings;

  /// The span's first day of the year and the day after its last.
  final int startDay;
  final int endDay;
  final Color ink;
  final Color spoke;
  final Color line;
  final Color ground;
  final TextStyle labelStyle;

  /// Twelve, January first.
  final List<String> monthLetters;

  final int? busiestMonth;
  final int? quietestMonth;
  final Color? markColor;

  /// Where the year has reached while it is still running.
  final int? todayDay;

  /// A measure through the year in ink, as (day, 0 to 1), oldest first:
  /// 1 sits at the rim, 0 a band's depth in.
  final List<(int, double)> trace;

  /// How far round the sweep has drawn, 0 to 1.
  final double progress;

  static const double labelGap = 18;

  double _angle(double day) => -pi / 2 + 2 * pi * day / dayCount;

  Offset _at(double angle, double r) => Offset(cos(angle), sin(angle)) * r;

  int _monthStart(int month) =>
      daysBetween(DateTime(year, 1, 1), DateTime(year, month, 1));

  // Strokes scale to the 95th percentile of the habit's logged days, so one
  // outsized day doesn't flatten the rest.
  static double _scaleOf(List<double> daily) {
    final List<double> logged = <double>[
      for (final double q in daily)
        if (q > 0) q,
    ]..sort();
    if (logged.isEmpty) return 1;
    return logged[min(logged.length - 1, (logged.length * 0.95).floor())];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double side = size.shortestSide;
    canvas.translate(size.width / 2, size.height / 2);
    final double rim = side / 2 - labelGap - 6;
    final double hub = rim * (rings.length > 1 ? 0.34 : 0.5);
    final double sweep = progress.clamp(0.0, 1.0) * dayCount;

    // Spokes: quarters heavier, as 00, 06, 12 and 18 are on the Day Dial.
    for (int m = 1; m <= 12; m++) {
      final double a = _angle(_monthStart(m).toDouble());
      final bool major = (m - 1) % 3 == 0;
      canvas.drawLine(
        _at(a, hub * (major ? 0.82 : 0.92)),
        _at(a, rim),
        Paint()
          ..color = major ? spoke : spoke.withValues(alpha: spoke.a * 0.45)
          ..strokeWidth = major ? 1.4 : 0.8,
      );
    }

    // The rim: drawn through the span, faint where the journal had not begun
    // or the year has not happened yet.
    final Rect rimRect = Rect.fromCircle(center: Offset.zero, radius: rim);
    canvas.drawCircle(
      Offset.zero,
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = line,
    );
    final double spanEnd = min(endDay.toDouble(), sweep);
    if (spanEnd > startDay) {
      canvas.drawArc(
        rimRect,
        _angle(startDay.toDouble()),
        2 * pi * (spanEnd - startDay) / dayCount,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = spoke.withValues(alpha: spoke.a * 0.6),
      );
    }

    // The rings, each a band in from the rim.
    final double band = (rim - hub - 6) / max(1, rings.length);
    final double tick = max(1.1, min(2.2, 2 * pi * rim / dayCount * 0.55));
    for (int i = 0; i < rings.length; i++) {
      final YearRing ring = rings[i];
      final double outer = rim - 4 - i * band;
      final double depth = (band - (rings.length > 1 ? 4 : 0)) * ring.reach;
      final double scale = ring.full ?? _scaleOf(ring.daily);
      final Path ribbon = Path();
      bool open = false;
      // A soft wash under the strokes: the week around each day, so the
      // year's shape reads before its days do.
      for (int d = startDay; d < min(endDay, sweep.ceil()); d++) {
        double sum = 0;
        int n = 0;
        for (int k = max(startDay, d - 3); k <= min(endDay - 1, d + 3); k++) {
          sum += ring.daily[k];
          n++;
        }
        final double r = outer - depth * min(1, sum / n / scale);
        final Offset p = _at(_angle(d + 0.5), r);
        if (!open) {
          ribbon.moveTo(p.dx, p.dy);
          open = true;
        } else {
          ribbon.lineTo(p.dx, p.dy);
        }
      }
      if (open && ring.wash) {
        final int last = min(endDay, sweep.ceil());
        ribbon
          ..lineTo(
            _at(_angle(last - 0.5), outer).dx,
            _at(_angle(last - 0.5), outer).dy,
          )
          ..arcTo(
            Rect.fromCircle(center: Offset.zero, radius: outer),
            _angle(last - 0.5),
            -(2 * pi * (last - startDay - 1) / dayCount),
            false,
          )
          ..close();
        canvas.drawPath(
          ribbon,
          Paint()..color = ring.color.withValues(alpha: 0.16),
        );
      }
      final Paint stroke = Paint()
        ..color = ring.color
        ..strokeWidth = tick
        ..strokeCap = StrokeCap.round;
      for (int d = startDay; d < endDay && d < sweep; d++) {
        final double q = ring.daily[d];
        if (q <= 0) continue;
        final double a = _angle(d + 0.5);
        final double len = max(tick, depth * min(1, q / scale));
        canvas.drawLine(_at(a, outer), _at(a, outer - len), stroke);
      }
    }

    // Busiest month filled, quietest hollow, just outside the rim.
    final Color mark = markColor ?? ink;
    for (final (int? month, bool filled) in <(int?, bool)>[
      (busiestMonth, true),
      (quietestMonth, false),
    ]) {
      if (month == null) continue;
      final double from = max(_monthStart(month) + 2.0, startDay.toDouble());
      final double to = (month == 12 ? dayCount : _monthStart(month + 1)) - 2.0;
      final double shown = min(min(to, endDay - 1.0), sweep) - from;
      if (shown <= 0) continue;
      final Rect r = Rect.fromCircle(center: Offset.zero, radius: rim + 7);
      final double a0 = _angle(from);
      final double a1 = 2 * pi * shown / dayCount;
      canvas.drawArc(
        r,
        a0,
        a1,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 6
          ..color = mark,
      );
      if (!filled) {
        canvas.drawArc(
          r,
          a0,
          a1,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 3
            ..color = ground,
        );
      }
    }

    // The trace: a line through its points, each a dot with a halo.
    final List<Offset> points = <Offset>[
      for (final (int d, double v) in trace)
        if (d < sweep)
          _at(_angle(d + 0.5), rim - 10 - (1 - v) * (rim - hub) * 0.5),
    ];
    if (points.length > 1) {
      canvas.drawPath(
        Path()..addPolygon(points, false),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round
          ..color = ink,
      );
    }
    for (final Offset p in points) {
      canvas
        ..drawCircle(p, 4.2, Paint()..color = ground)
        ..drawCircle(p, 2.8, Paint()..color = ink);
    }

    // Where the year has reached, as the Day Dial's hand tip.
    if (todayDay case final int t when t < sweep) {
      final Offset tip = _at(_angle(t + 1.0), rim);
      canvas
        ..drawCircle(tip, 5, Paint()..color = ground)
        ..drawCircle(
          tip,
          5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = ink,
        );
    }

    // The sweep's leading edge while it draws.
    if (progress > 0 && progress < 1) {
      final double a = _angle(sweep);
      final double fade = sin(pi * progress).clamp(0.0, 1.0);
      canvas.drawLine(
        _at(a, hub * 0.6),
        _at(a, rim + 4),
        Paint()
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round
          ..color = ink.withValues(alpha: 0.55 * fade),
      );
    }

    // Month letters outside the rim, centred on each month.
    for (int m = 1; m <= 12; m++) {
      final double mid =
          (_monthStart(m) + (m == 12 ? dayCount : _monthStart(m + 1))) / 2;
      final TextPainter label = TextPainter(
        text: TextSpan(text: monthLetters[m - 1], style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final Offset at = _at(_angle(mid), rim + labelGap);
      label.paint(canvas, at - Offset(label.width / 2, label.height / 2));
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(YearDialPainter old) =>
      old.progress != progress ||
      old.rings != rings ||
      old.trace != trace ||
      old.ink != ink ||
      old.ground != ground ||
      old.line != line ||
      old.labelStyle != labelStyle;
}
