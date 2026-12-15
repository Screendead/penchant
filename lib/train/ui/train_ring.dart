import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_motion.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// One arc of a TrainRing: its share of the circle, its hue, and how much of
// it is filled (0 to 1). The unfilled part shows as a faint track in the hue.
@immutable
class TrainRingArc {
  const TrainRingArc({
    required this.hue,
    this.weight = 1,
    this.filled = 1,
    this.active = false,
  });

  final TrainHue hue;
  final double weight;
  final double filled;
  // The arc under way: its track is drawn stronger than the ones ahead.
  final bool active;
}

// Train's one ring. A countdown is one arc emptying or filling; a block of
// sets is an arc a set; a session is an arc a step. It starts at twelve and
// runs clockwise. A change of [arcs] animates over [duration] (a jump under
// reduce motion). [pulse] from 0 to 1 throws one halo outward: drive it over
// TrainMotion.targetReached when a target is reached or a set is done.
class TrainRing extends StatefulWidget {
  const TrainRing({
    super.key,
    required this.arcs,
    this.size = 240,
    this.stroke,
    this.pulse = 0,
    this.duration = TrainMotion.setDone,
    this.curve = DialMotion.enter,
    this.semanticsLabel,
    this.child,
  });

  // One sweep: [value] of the circle filled in [hue].
  TrainRing.sweep({
    super.key,
    required double value,
    required TrainHue hue,
    this.size = 240,
    this.stroke,
    this.pulse = 0,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.linear,
    this.semanticsLabel,
    this.child,
  }) : arcs = <TrainRingArc>[TrainRingArc(hue: hue, filled: value)];

  // An arc a set: [done] of [total] filled, and [current] (0 to 1) of the
  // next one.
  TrainRing.sets({
    super.key,
    required int done,
    required int total,
    required TrainHue hue,
    double current = 0,
    this.size = 240,
    this.stroke,
    this.pulse = 0,
    this.duration = TrainMotion.setDone,
    this.curve = DialMotion.enter,
    this.semanticsLabel,
    this.child,
  }) : arcs = <TrainRingArc>[
         for (int i = 0; i < total; i++)
           TrainRingArc(
             hue: hue,
             filled: i < done
                 ? 1
                 : i == done
                 ? current
                 : 0,
             active: i == done,
           ),
       ];

  final List<TrainRingArc> arcs;
  final double size;
  // Defaults to a twentieth of [size], at least 6.
  final double? stroke;
  final double pulse;
  final Duration duration;
  final Curve curve;
  final String? semanticsLabel;
  final Widget? child;

  @override
  State<TrainRing> createState() => _TrainRingState();
}

class _TrainRingState extends State<TrainRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  late List<double> _from = _fills(widget);
  late List<double> _to = _from;

  static List<double> _fills(TrainRing ring) => <double>[
    for (final TrainRingArc arc in ring.arcs) arc.filled.clamp(0, 1).toDouble(),
  ];

  List<double> get _shown {
    final double t = widget.curve.transform(_move.value);
    return <double>[
      for (int i = 0; i < _to.length; i++) _from[i] + (_to[i] - _from[i]) * t,
    ];
  }

  @override
  void didUpdateWidget(TrainRing old) {
    super.didUpdateWidget(old);
    final List<double> next = _fills(widget);
    if (next.length != _to.length) {
      _from = _to = next;
      _move.value = 1;
      return;
    }
    bool same = true;
    for (int i = 0; i < next.length; i++) {
      same = same && next[i] == _to[i];
    }
    if (same) {
      return;
    }
    _from = _shown;
    _to = next;
    if (trainStill(context) || widget.duration == Duration.zero) {
      _move.value = 1;
    } else {
      _move
        ..duration = widget.duration
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double stroke = widget.stroke ?? math.max(6, widget.size / 20);
    return Semantics(
      label: widget.semanticsLabel,
      container: widget.semanticsLabel != null,
      // With a label the ring reads as that alone, not also as what is in it.
      excludeSemantics: widget.semanticsLabel != null,
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _move,
          builder: (BuildContext context, Widget? child) => CustomPaint(
            painter: _RingPainter(
              arcs: widget.arcs,
              fills: _shown,
              stroke: stroke,
              pulse: trainStill(context) ? 0 : widget.pulse,
            ),
            child: child,
          ),
          child: widget.child == null
              ? null
              : Padding(
                  padding: EdgeInsets.all(stroke * 2.4),
                  child: Center(child: widget.child),
                ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.arcs,
    required this.fills,
    required this.stroke,
    required this.pulse,
  });

  final List<TrainRingArc> arcs;
  final List<double> fills;
  final double stroke;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset centre = size.center(Offset.zero);
    final double radius = (size.shortestSide - stroke) / 2;
    final Rect box = Rect.fromCircle(center: centre, radius: radius);
    final double total = arcs.fold<double>(
      0,
      (double sum, TrainRingArc arc) => sum + arc.weight,
    );
    if (total <= 0) {
      return;
    }
    // Round caps reach half a stroke past each end, so this leaves a gap of
    // about half a stroke between neighbours.
    final double gap = arcs.length > 1 ? stroke * 1.5 / radius : 0;
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    if (pulse > 0 && pulse < 1 && arcs.isNotEmpty) {
      canvas.drawCircle(
        centre,
        radius + pulse * stroke * 2.4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * (1 - 0.6 * pulse)
          ..color = arcs.last.hue.fill.withValues(alpha: 0.45 * (1 - pulse)),
      );
    }

    double at = -math.pi / 2;
    for (int i = 0; i < arcs.length; i++) {
      final TrainRingArc arc = arcs[i];
      final double span = 2 * math.pi * arc.weight / total;
      final double sweep = math.max(span - gap, 0.0001);
      final double start = at + gap / 2;
      if (arcs.length == 1) {
        canvas.drawCircle(
          centre,
          radius,
          paint..color = arc.hue.fill.withValues(alpha: 0.2),
        );
      } else {
        canvas.drawArc(
          box,
          start,
          sweep,
          false,
          paint..color = arc.hue.fill.withValues(alpha: arc.active ? 0.5 : 0.2),
        );
      }
      final double filled = i < fills.length ? fills[i] : arc.filled;
      if (filled > 0) {
        canvas.drawArc(
          box,
          start,
          math.max(sweep * filled, 0.0001),
          false,
          paint..color = arc.hue.fill,
        );
      }
      at += span;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => true;
}

// The rest's breath: a soft disc in the hue's wash that swells and falls
// behind whatever it holds, once every TrainMotion.restBreath. Still under
// reduce motion. [t] fixes the moment (0 in, 0.5 out).
class TrainBreath extends StatelessWidget {
  const TrainBreath({
    super.key,
    required this.hue,
    required this.size,
    this.t,
    this.child,
  });

  final TrainHue hue;
  final double size;
  final double? t;
  final Widget? child;

  @override
  Widget build(BuildContext context) => TrainLoop(
    period: TrainMotion.restBreath,
    t: t,
    rest: 0.5,
    child: child,
    builder: (BuildContext context, double t, Widget? child) {
      final double swell = (1 - math.cos(2 * math.pi * t)) / 2;
      return SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Transform.scale(
              scale: 0.86 + 0.14 * swell,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: Skin.of(context).disc,
                  color: hue.fill.withValues(alpha: 0.10 + 0.10 * swell),
                ),
                child: SizedBox.square(dimension: size),
              ),
            ),
            ?child,
          ],
        ),
      );
    },
  );
}
