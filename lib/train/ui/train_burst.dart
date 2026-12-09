import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/ui/train_motion.dart';

// The celebration: paper shapes in Train's five hues thrown up and out from
// the middle of the box, turning as they fall, over TrainMotion.complete,
// once when it first shows. Under reduce motion nothing flies: the shapes
// lie where they would have settled. It paints behind [child] and takes no
// touches. [t] fixes the moment (0 to 1).
class TrainBurst extends StatelessWidget {
  const TrainBurst({
    super.key,
    this.child,
    this.t,
    this.count = 44,
    this.seed = 9,
    this.origin = const Alignment(0, -0.2),
  });

  final Widget? child;
  final double? t;
  final int count;
  final int seed;
  // Where in the box the throw starts.
  final Alignment origin;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return TrainOnce(
      duration: TrainMotion.complete,
      t: t,
      child: child,
      builder: (BuildContext context, double t, Widget? child) => CustomPaint(
        painter: _BurstPainter(
          t: trainStill(context) ? 1 : t,
          settled: trainStill(context),
          count: count,
          seed: seed,
          origin: origin,
          colours: <Color>[
            for (final TrainHue hue in <TrainHue>[
              train.flare,
              train.sun,
              train.leaf,
              train.tide,
              train.dusk,
            ])
              hue.fill,
          ],
        ),
        child: child,
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter({
    required this.t,
    required this.settled,
    required this.count,
    required this.seed,
    required this.origin,
    required this.colours,
  });

  final double t;
  final bool settled;
  final int count;
  final int seed;
  final Alignment origin;
  final List<Color> colours;

  @override
  void paint(Canvas canvas, Size size) {
    final math.Random random = math.Random(seed);
    final Offset from = origin.alongSize(size);
    final double reach = size.shortestSide * 0.62;
    // Fast out, then slowing; the fall grows with the square of time.
    final double out = DialMotion.enter.transform(t);
    for (int i = 0; i < count; i++) {
      final double angle = -math.pi / 2 + (random.nextDouble() - 0.5) * 3.6;
      final double speed = 0.35 + random.nextDouble() * 0.65;
      final double turn = random.nextDouble() * math.pi;
      final double spin = (random.nextDouble() - 0.5) * 9;
      final double side = 6 + random.nextDouble() * 7;
      final int shape = random.nextInt(3);
      final Color colour = colours[random.nextInt(colours.length)];
      final Offset at =
          from +
          Offset(math.cos(angle), math.sin(angle)) * reach * speed * out +
          Offset(0, reach * 0.55 * t * t * (0.6 + speed * 0.4));
      // The shapes hold, then thin out over the last third; settled ones stay.
      final double alpha = settled
          ? 0.9
          : t < 0.05
          ? t / 0.05
          : t > 0.7
          ? math.max(0, 1 - (t - 0.7) / 0.3)
          : 1;
      final Paint paint = Paint()..color = colour.withValues(alpha: alpha);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(turn + spin * t);
      switch (shape) {
        case 0:
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: side * 1.5,
                height: side * 0.6,
              ),
              const Radius.circular(2),
            ),
            paint,
          );
        case 1:
          canvas.drawCircle(Offset.zero, side * 0.42, paint);
        default:
          canvas.drawPath(
            Path()
              ..moveTo(0, -side * 0.6)
              ..lineTo(side * 0.55, side * 0.45)
              ..lineTo(-side * 0.55, side * 0.45)
              ..close(),
            paint,
          );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) =>
      old.t != t || old.settled != settled || old.colours != colours;
}
