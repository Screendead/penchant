import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/model.dart';

enum RingPhase { warmup, work, recovery, cooldown }

String ringPhaseWord(RingPhase phase) => switch (phase) {
  RingPhase.warmup => 'Warm-up',
  RingPhase.work => 'Work',
  RingPhase.recovery => 'Recovery',
  RingPhase.cooldown => 'Cool-down',
};

/// One stretch of the session around the ring.
class RingSegment {
  const RingSegment(this.phase, this.seconds, {required this.timed});

  final RingPhase phase;
  final double seconds;

  /// False for a strength exercise, whose share of the ring is an estimate
  /// from its sets and rests and is never shown as minutes.
  final bool timed;
}

// A set's time under the bar, for a strength exercise's share of the ring.
const double _setSeconds = 40;

double _seconds(Block b) {
  final int? sets = b.sets;
  if (sets == null) {
    return b.duration?.inSeconds.toDouble() ?? _setSeconds;
  }
  // Sets with their rests, whether each set is timed (a hold) or counted.
  return sets *
      ((b.duration?.inSeconds.toDouble() ?? _setSeconds) +
          (b.restSeconds ?? 60));
}

bool _timed(Block b) => b.duration != null && b.sets == null;

// Within a repeated group, the easier steps between efforts: those whose
// target sits below the group's hardest of the same kind.
bool _isRecovery(Block b, BlockGroup g) {
  if (g.blocks.length < 2 || b.target.type == TargetType.none) {
    return false;
  }
  for (final Block other in g.blocks) {
    if (other.target.type == b.target.type &&
        other.target.high > b.target.high) {
      return true;
    }
  }
  return false;
}

/// The session in order, each step as a segment: warm-up, each effort and
/// the recovery after it, cool-down. A group's last recovery is kept, as the
/// plan lists it.
List<RingSegment> ringSegments(SessionPlan plan) => <RingSegment>[
  for (final Block b in plan.warmup)
    RingSegment(RingPhase.warmup, _seconds(b), timed: _timed(b)),
  for (final BlockGroup g in plan.groups)
    for (int i = 0; i < g.iterations; i++)
      for (final Block b in g.blocks)
        RingSegment(
          _isRecovery(b, g) ? RingPhase.recovery : RingPhase.work,
          _seconds(b),
          timed: _timed(b),
        ),
  for (final Block b in plan.cooldown)
    RingSegment(RingPhase.cooldown, _seconds(b), timed: _timed(b)),
];

/// Whole minutes of each phase, for the legend; null where any of the
/// phase's steps is untimed.
Map<RingPhase, int?> ringMinutes(List<RingSegment> segments) {
  final Map<RingPhase, double> sum = <RingPhase, double>{};
  final Set<RingPhase> untimed = <RingPhase>{};
  for (final RingSegment s in segments) {
    sum[s.phase] = (sum[s.phase] ?? 0) + s.seconds;
    if (!s.timed) {
      untimed.add(s.phase);
    }
  }
  return <RingPhase, int?>{
    for (final RingPhase p in RingPhase.values)
      if (sum.containsKey(p))
        p: untimed.contains(p) ? null : (sum[p]! / 60).round(),
  };
}

/// The session as a ring drawn like the Day Dial's face: a paper disc, the
/// steps as arcs in time proportion from the top, clockwise. Efforts are
/// heavy ink, warm-up and cool-down a fine line, recoveries dotted.
class SessionRing extends StatelessWidget {
  const SessionRing({
    super.key,
    required this.segments,
    required this.semanticsLabel,
    this.diameter = 232,
    this.child,
  });

  final List<RingSegment> segments;
  final String semanticsLabel;
  final double diameter;

  /// Sits in the middle of the disc.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final bool still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: semanticsLabel,
      image: true,
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: still ? DialMotion.reducedFade : DialMotion.daySweep,
          curve: still ? Curves.linear : DialMotion.travel,
          builder: (BuildContext context, double t, Widget? child) => Opacity(
            opacity: still ? t : 1,
            child: SizedBox.square(
              dimension: diameter,
              child: CustomPaint(
                painter: _RingPainter(
                  segments: segments,
                  sweep: still ? 1 : t,
                  ink: theme.colorScheme.onSurface,
                  surface: theme.colorScheme.surfaceContainerLow,
                  colors: colors,
                  shadows: DialShadows.disc(theme.brightness),
                ),
                child: child,
              ),
            ),
          ),
          child: child == null ? null : Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.segments,
    required this.sweep,
    required this.ink,
    required this.surface,
    required this.colors,
    required this.shadows,
  });

  final List<RingSegment> segments;
  final double sweep;
  final Color ink;
  final Color surface;
  final DialColors colors;
  final List<BoxShadow> shadows;

  static const double _heavy = 11;
  static const double _fine = 3;
  // Between neighbouring steps, in points along the track.
  static const double _gap = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double disc = size.shortestSide / 2 - 1;
    final double track = disc - 20;

    for (final BoxShadow shadow in shadows) {
      canvas.drawCircle(c + shadow.offset, disc, shadow.toPaint());
    }
    canvas.drawCircle(c, disc, Paint()..color = surface);
    canvas.drawCircle(
      c,
      disc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = colors.line,
    );
    canvas.drawCircle(
      c,
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = colors.line,
    );

    final double total = segments.fold<double>(
      0,
      (double a, RingSegment s) => a + s.seconds,
    );
    if (total <= 0) {
      return;
    }
    final Rect arc = Rect.fromCircle(center: c, radius: track);
    final double gap = segments.length > 1 ? _gap / track : 0;
    final double shown = 2 * pi * sweep;
    double at = 0;
    for (final RingSegment s in segments) {
      final double span = 2 * pi * s.seconds / total;
      final bool heavy = s.phase == RingPhase.work;
      final double width = heavy ? _heavy : _fine;
      // Round caps reach half a stroke past each end.
      final double cap = segments.length > 1 ? width / 2 / track : 0;
      final double from = at + gap / 2 + cap;
      final double to = min(at + span - gap / 2 - cap, shown - cap);
      at += span;
      if (to <= from) {
        if (at - span + gap / 2 < shown && span > gap) {
          // Too short for an arc: a dot holds its place.
          final double mid = at - span / 2;
          if (mid <= shown) {
            canvas.drawCircle(
              c + Offset(sin(mid), -cos(mid)) * track,
              width / 2,
              Paint()..color = heavy ? ink : colors.spoke,
            );
          }
        }
        continue;
      }
      final Paint paint = Paint()
        ..style = PaintingStyle.stroke
        // A lone step closes into an unbroken circle.
        ..strokeCap = segments.length > 1 ? StrokeCap.round : StrokeCap.butt
        ..strokeWidth = width
        ..color = heavy ? ink : colors.spoke;
      if (s.phase == RingPhase.recovery) {
        final double step = 7 / track;
        final Paint dot = Paint()..color = colors.spoke;
        final int n = max(1, ((to - from) / step).round());
        for (int i = 0; i <= n; i++) {
          final double a = n == 0 ? from : from + (to - from) * i / n;
          canvas.drawCircle(
            c + Offset(sin(a), -cos(a)) * track,
            _fine / 2,
            dot,
          );
        }
      } else {
        canvas.drawArc(arc, from - pi / 2, to - from, false, paint);
      }
    }

    // Where the session starts, as the dial marks midnight.
    canvas.drawLine(
      c + Offset(0, -(track + 9)),
      c + Offset(0, -(track + 15)),
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.4
        ..color = colors.spoke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.sweep != sweep ||
      old.segments != segments ||
      old.ink != ink ||
      old.surface != surface ||
      old.colors != colors;
}

/// The small mark a legend sets beside a phase's name, drawn as the ring
/// draws that phase.
class RingPhaseMark extends StatelessWidget {
  const RingPhaseMark(this.phase, {super.key});

  final RingPhase phase;

  @override
  Widget build(BuildContext context) {
    final Color ink = Theme.of(context).colorScheme.onSurface;
    final Color fine = DialColors.of(context).spoke;
    return SizedBox(
      width: 18,
      height: 12,
      child: CustomPaint(
        painter: _MarkPainter(phase, ink: ink, fine: fine),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.phase, {required this.ink, required this.fine});

  final RingPhase phase;
  final Color ink;
  final Color fine;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    switch (phase) {
      case RingPhase.work:
        canvas.drawLine(
          Offset(4, y),
          Offset(size.width - 4, y),
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 8
            ..color = ink,
        );
      case RingPhase.recovery:
        for (final double x in <double>[3, 9, 15]) {
          canvas.drawCircle(Offset(x, y), 1.5, Paint()..color = fine);
        }
      case RingPhase.warmup:
      case RingPhase.cooldown:
        canvas.drawLine(
          Offset(2, y),
          Offset(size.width - 2, y),
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 3
            ..color = fine,
        );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.phase != phase || old.ink != ink || old.fine != fine;
}
