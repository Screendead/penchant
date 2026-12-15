import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/train/ui/train_motion.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// One step of a session as the strip draws it: its phase and its length.
@immutable
class TrainStepSegment {
  const TrainStepSegment(this.phase, this.seconds);

  final TrainPhase phase;
  final double seconds;
}

// A session's steps as coloured segments, each as wide as its share of the
// time. With [progress] (0 to 1 of the whole) what is done is solid, what is
// ahead is faint, and a notch marks now; without it every segment is solid.
// The same strip is the hero's summary, the player's progress and the
// history graph's key.
class TrainStepStrip extends StatelessWidget {
  const TrainStepStrip({
    super.key,
    required this.segments,
    this.progress,
    this.height = 8,
    this.semanticsLabel,
  });

  final List<TrainStepSegment> segments;
  final double? progress;
  final double height;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final TrainColors colors = TrainColors.of(context);
    final Color notch = Theme.of(context).colorScheme.onSurface;
    Widget paint(double? progress) => CustomPaint(
      size: Size(double.infinity, height + (progress == null ? 0 : 8)),
      painter: _StripPainter(
        segments: segments,
        colors: colors,
        progress: progress,
        height: height,
        notch: notch,
        corner: skinCorner(context, height / 2),
      ),
    );
    return SkinChrome(
      part: SkinPart.sessionStrip,
      radius: 0,
      interactive: false,
      child: Semantics(
        label: semanticsLabel,
        container: semanticsLabel != null,
        child: progress == null
            ? paint(null)
            : TweenAnimationBuilder<double>(
                tween: Tween<double>(end: progress!.clamp(0, 1).toDouble()),
                duration: trainStill(context)
                    ? Duration.zero
                    : TrainMotion.stepChange,
                curve: DialMotion.travel,
                builder: (BuildContext context, double value, Widget? _) =>
                    paint(value),
              ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter({
    required this.segments,
    required this.colors,
    required this.progress,
    required this.height,
    required this.notch,
    required this.corner,
  });

  final List<TrainStepSegment> segments;
  final TrainColors colors;
  final double? progress;
  final double height;
  final Color notch;
  // A phase's corners: half its height, or the skin's.
  final double corner;

  static const double _gap = 2;
  static const double _least = 3;

  @override
  void paint(Canvas canvas, Size size) {
    if (segments.isEmpty) {
      return;
    }
    final double total = segments.fold<double>(
      0,
      (double sum, TrainStepSegment s) => sum + math.max(s.seconds, 0),
    );
    if (total <= 0) {
      return;
    }
    final double room = size.width - _gap * (segments.length - 1);
    // Every segment gets at least [_least]; the rest is shared by time.
    final double spare = math.max(room - _least * segments.length, 0);
    final double top = (size.height - height) / 2;
    final Radius round = Radius.circular(corner);
    final double? nowX = progress == null ? null : size.width * progress!;
    double x = 0;
    for (final TrainStepSegment s in segments) {
      final double w = _least + spare * math.max(s.seconds, 0) / total;
      final Color fill = colors.phase(s.phase).fill;
      final RRect whole = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, top, w, height),
        round,
      );
      if (nowX == null || nowX >= x + w) {
        canvas.drawRRect(whole, Paint()..color = fill);
      } else {
        canvas.drawRRect(whole, Paint()..color = fill.withValues(alpha: 0.28));
        if (nowX > x) {
          canvas
            ..save()
            ..clipRect(Rect.fromLTWH(x, 0, nowX - x, size.height))
            ..drawRRect(whole, Paint()..color = fill)
            ..restore();
        }
      }
      x += w + _gap;
    }
    if (nowX != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(nowX.clamp(1.5, size.width - 1.5), size.height / 2),
            width: 3,
            height: size.height,
          ),
          const Radius.circular(1.5),
        ),
        Paint()..color = notch,
      );
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.progress != progress ||
      old.segments != segments ||
      old.colors != colors ||
      old.height != height ||
      old.notch != notch ||
      old.corner != corner;
}
