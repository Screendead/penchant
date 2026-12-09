import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';

// A dumbbell as it is loaded: the handle with [plates] (kg, inner first) on
// each end, every plate as tall as its weight suggests. It makes a load
// something to look at and check against the floor, not only a number.
class TrainLoadGlyph extends StatelessWidget {
  const TrainLoadGlyph({
    super.key,
    required this.plates,
    required this.hue,
    this.size = const Size(120, 44),
  });

  final List<double> plates;
  final TrainHue hue;
  final Size size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: size,
      painter: _LoadPainter(
        plates: plates,
        plate: hue.fill,
        handle: Theme.of(context).colorScheme.outline,
        collar: DialColors.of(context).muted,
      ),
    ),
  );
}

class _LoadPainter extends CustomPainter {
  _LoadPainter({
    required this.plates,
    required this.plate,
    required this.handle,
    required this.collar,
  });

  final List<double> plates;
  final Color plate;
  final Color handle;
  final Color collar;

  @override
  void paint(Canvas canvas, Size size) {
    final double mid = size.height / 2;
    const double plateWidth = 6;
    const double gap = 2;
    final double grip = math.max(
      size.width - 2 * (plates.length * (plateWidth + gap) + 8),
      size.width * 0.25,
    );
    final double left = (size.width - grip) / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(2, mid - 2.5, size.width - 2, mid + 2.5),
        const Radius.circular(2.5),
      ),
      Paint()..color = handle,
    );
    for (final double side in <double>[-1, 1]) {
      double x = side < 0 ? left : left + grip;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, mid), width: 3, height: 12),
          const Radius.circular(1.5),
        ),
        Paint()..color = collar,
      );
      x += side * 4;
      for (final double kg in plates) {
        // Height by the square root of the weight, as a plate's radius goes.
        final double h =
            size.height * (0.38 + 0.62 * math.sqrt(kg.clamp(0.5, 10) / 10));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              side < 0 ? x - plateWidth : x,
              mid - h / 2,
              plateWidth,
              h,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = plate,
        );
        x += side * (plateWidth + gap);
      }
    }
  }

  @override
  bool shouldRepaint(_LoadPainter old) =>
      old.plates != plates || old.plate != plate || old.handle != handle;
}
