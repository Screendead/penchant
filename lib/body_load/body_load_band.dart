import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/body_load/body_load.dart';
import 'package:tracker/body_load/body_load_day.dart';
import 'package:tracker/data/dial_layout.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';

// Where the bands sit, in the dial's 320-unit face: caffeine grows inward
// from just inside the rim's session arcs; alcohol has its own lane inside
// that, under the beads, so the two never overlap. Shared puts both in the
// caffeine lane.
abstract final class LoadBand {
  static const double base = 119;
  static const double depth = 17;
  static const double innerBase = 101;
  static const double innerDepth = 14;
  // The full scale never shrinks below these, so a single small cup does
  // not fill the band.
  static const double caffeineScale = 120;
  static const double alcoholScale = 16;
  static const int step = 3;
  // Hours still to come are drawn at this share of the past's strength.
  static const double ahead = 0.5;
}

enum BandLayout { rings, shared }

/// Lets a render show the shared lane beside the rings.
final Provider<BandLayout> bandLayoutProvider = Provider<BandLayout>(
  (Ref ref) => BandLayout.rings,
);

/// Today's caffeine and alcohol on the Day Dial: per habit, a translucent
/// band in its colour whose depth is the amount still in the body, the slow
/// clearer's extent lighter beyond the fast one's and the middle clearer
/// drawn as a line. It sweeps in from midnight; under reduce motion it fades.
class BodyLoadBand extends StatefulWidget {
  const BodyLoadBand({
    super.key,
    required this.loads,
    required this.today,
    this.layout = BandLayout.rings,
  });

  final List<HabitLoad> loads;
  final DateTime today;
  final BandLayout layout;

  @override
  State<BodyLoadBand> createState() => _BodyLoadBandState();
}

class _BodyLoadBandState extends State<BodyLoadBand>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this);
  Timer? _minute;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  // The past and the hours to come part at the hand, so it moves with it.
  void _tick() {
    final DateTime now = clock.now();
    _minute = Timer(
      Duration(seconds: 60 - now.second, milliseconds: -now.millisecond),
      () {
        if (!mounted) return;
        setState(() {});
        _tick();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    _in.duration = reduced ? DialMotion.reducedFade : _sweep;
    unawaited(_in.forward());
  }

  static const Duration _sweep = Duration(milliseconds: 1400);

  @override
  void dispose() {
    _minute?.cancel();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _in,
            builder: (BuildContext context, Widget? _) {
              final double t = _in.value;
              return CustomPaint(
                size: Size.infinite,
                painter: _BandPainter(
                  loads: widget.loads,
                  today: widget.today,
                  layout: widget.layout,
                  now: clock.now(),
                  colours: <Color>[
                    for (final HabitLoad l in widget.loads)
                      colors.habit(l.mark),
                  ],
                  reveal: reduced ? 1 : DialMotion.enter.transform(t),
                  opacity: reduced ? t : min(1, t * 3),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter({
    required this.loads,
    required this.today,
    required this.layout,
    required this.now,
    required this.colours,
    required this.reveal,
    required this.opacity,
  });

  final List<HabitLoad> loads;
  final DateTime today;
  final BandLayout layout;
  final DateTime now;
  final List<Color> colours;
  final double reveal;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final double scale = size.shortestSide / DialFace.side;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    final int nowMinute = minuteOfDay(now).floor();
    final int end = (minutesPerDay * reveal).round();
    for (int i = 0; i < loads.length; i++) {
      final HabitLoad load = loads[i];
      final LoadCurve curve = load.curve;
      final bool inner =
          layout == BandLayout.rings && load.kind == LoadKind.alcohol;
      final double base = inner ? LoadBand.innerBase : LoadBand.base;
      final double lane = inner ? LoadBand.innerDepth : LoadBand.depth;
      final int offset = today.difference(curve.from).inMinutes;
      final double full = max(
        curve.slow.skip(offset).take(minutesPerDay).fold(0, max),
        load.kind == LoadKind.caffeine
            ? LoadBand.caffeineScale
            : LoadBand.alcoholScale,
      );
      double depth(List<double> series, int minute) =>
          lane *
          min(1, series[(offset + minute).clamp(0, series.length - 1)] / full);
      for (final (int from, int to, double share) in <(int, int, double)>[
        (0, min(nowMinute, end), 1),
        (nowMinute, end, LoadBand.ahead),
      ]) {
        if (to <= from) continue;
        final Color c = colours[i];
        final double a = opacity * share;
        _area(
          canvas,
          base,
          from,
          to,
          (int m) => depth(curve.slow, m),
          c,
          0.16 * a,
        );
        _area(
          canvas,
          base,
          from,
          to,
          (int m) => depth(curve.fast, m),
          c,
          0.26 * a,
        );
        _line(
          canvas,
          base,
          from,
          to,
          (int m) => depth(curve.middle, m),
          c,
          0.9 * a,
        );
      }
    }
    canvas.restore();
  }

  List<int> _minutes(int from, int to) => <int>[
    from,
    for (
      int m = (from ~/ LoadBand.step + 1) * LoadBand.step;
      m < to;
      m += LoadBand.step
    )
      m,
    to,
  ];

  void _area(
    Canvas canvas,
    double base,
    int from,
    int to,
    double Function(int) depth,
    Color colour,
    double alpha,
  ) {
    final List<int> ms = _minutes(from, to);
    if (ms.every((int m) => depth(m) < 0.05)) return;
    final Path path = Path();
    final double a0 = dialAngle(from.toDouble());
    final double a1 = dialAngle(to.toDouble());
    path.moveTo(base * cos(a0), base * sin(a0));
    path.arcTo(
      Rect.fromCircle(center: Offset.zero, radius: base),
      a0,
      a1 - a0,
      false,
    );
    for (final int m in ms.reversed) {
      final Offset p = dialPoint(dialAngle(m.toDouble()), base - depth(m));
      path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()..color = colour.withValues(alpha: colour.a * alpha),
    );
  }

  void _line(
    Canvas canvas,
    double base,
    int from,
    int to,
    double Function(int) depth,
    Color colour,
    double alpha,
  ) {
    final Path path = Path();
    bool drawing = false;
    for (final int m in _minutes(from, to)) {
      final double d = depth(m);
      if (d < 0.25) {
        drawing = false;
        continue;
      }
      final Offset p = dialPoint(dialAngle(m.toDouble()), base - d);
      if (drawing) {
        path.lineTo(p.dx, p.dy);
      } else {
        path.moveTo(p.dx, p.dy);
        drawing = true;
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = colour.withValues(alpha: colour.a * alpha),
    );
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.loads != loads ||
      old.layout != layout ||
      old.reveal != reveal ||
      old.opacity != opacity ||
      old.now.minute != now.minute ||
      old.colours.length != colours.length ||
      <int>[
        for (int i = 0; i < colours.length; i++)
          if (old.colours[i] != colours[i]) i,
      ].isNotEmpty;
}
