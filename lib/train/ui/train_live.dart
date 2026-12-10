import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_motion.dart';

// The sign that a reading is live (heart rate from the Watch, a workout
// running): a dot in the hue with a ring that spreads and fades once every
// TrainMotion.liveDot. Under reduce motion the ring holds half out. A live
// reading always says so in words as well.
class TrainLiveDot extends StatelessWidget {
  const TrainLiveDot({super.key, required this.hue, this.size = 10, this.t});

  final TrainHue hue;
  final double size;
  final double? t;

  @override
  Widget build(BuildContext context) => TrainLoop(
    period: TrainMotion.liveDot,
    t: t,
    rest: 0.4,
    builder: (BuildContext context, double t, Widget? _) => SizedBox.square(
      dimension: size * 2.4,
      child: CustomPaint(
        painter: _LivePainter(color: hue.fill, dot: size / 2, t: t),
      ),
    ),
  );
}

class _LivePainter extends CustomPainter {
  _LivePainter({required this.color, required this.dot, required this.t});

  final Color color;
  final double dot;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double spread = DialMotion.enter.transform(t);
    canvas
      ..drawCircle(
        c,
        dot + (size.shortestSide / 2 - dot) * spread,
        Paint()..color = color.withValues(alpha: 0.42 * (1 - spread)),
      )
      ..drawCircle(c, dot, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.t != t || old.color != color || old.dot != dot;
}
