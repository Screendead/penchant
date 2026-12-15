import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// A small labelled pill: a phase, a zone, a state. On its hue's wash with the
// hue's ink, or, [filled], on the hue itself. With no hue it is surface2.
class TrainTag extends StatelessWidget {
  const TrainTag(
    this.label, {
    super.key,
    this.hue,
    this.filled = false,
    this.icon,
  });

  // "Z3": the tag for a heart-rate zone, in the zone's hue.
  factory TrainTag.zone(
    BuildContext context,
    int zone, {
    bool filled = false,
  }) => TrainTag(
    'Z$zone',
    hue: TrainColors.of(context).zone(zone),
    filled: filled,
  );

  final String label;
  final TrainHue? hue;
  final bool filled;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color ground = hue == null
        ? DialColors.of(context).surface2
        : filled
        ? hue!.fill
        : hue!.wash;
    final Color ink = hue == null
        ? theme.colorScheme.onSurface
        : filled
        ? TrainColors.of(context).onFill
        : hue!.ink;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: ground,
        shape: Skin.of(context).pill(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              IconTheme.merge(
                data: IconThemeData(color: ink, size: 13),
                child: icon!,
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DialTypeScale.label.copyWith(
                  color: ink,
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// What became of a session, or will.
enum TrainSessionState { rest, planned, today, done, partial, skipped, owed }

// Train's one mark for a session's state, wherever a day or a session is
// listed: a dot for a rest day, an open ring for planned, the ring in flare
// with a centre for today, a leaf disc with a tick for done, a half disc for
// cut short, a struck ring for skipped, a dashed sun ring for owed. Shape
// carries the state; colour only repeats it.
class TrainSessionMark extends StatelessWidget {
  const TrainSessionMark(this.state, {super.key, this.size = 24});

  final TrainSessionState state;
  final double size;

  static String word(TrainSessionState state) => switch (state) {
    TrainSessionState.rest => 'Rest day',
    TrainSessionState.planned => 'Planned',
    TrainSessionState.today => 'Today',
    TrainSessionState.done => 'Done',
    TrainSessionState.partial => 'Cut short',
    TrainSessionState.skipped => 'Skipped',
    TrainSessionState.owed => 'Owed',
  };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    return Semantics(
      label: word(state),
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _MarkPainter(
            state: state,
            outline: theme.colorScheme.outline,
            muted: DialColors.of(context).muted,
            flare: train.flare.fill,
            leaf: train.leaf.fill,
            sun: train.sun.fill,
            onFill: train.onFill,
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({
    required this.state,
    required this.outline,
    required this.muted,
    required this.flare,
    required this.leaf,
    required this.sun,
    required this.onFill,
  });

  final TrainSessionState state;
  final Color outline;
  final Color muted;
  final Color flare;
  final Color leaf;
  final Color sun;
  final Color onFill;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double unit = size.shortestSide / 24;
    final double r = 9 * unit;
    Paint stroke(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * unit
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;

    switch (state) {
      case TrainSessionState.rest:
        canvas.drawCircle(c, 2.5 * unit, Paint()..color = outline);
      case TrainSessionState.planned:
        canvas.drawCircle(c, r, stroke(outline));
      case TrainSessionState.today:
        canvas
          ..drawCircle(c, r, stroke(flare))
          ..drawCircle(c, 4 * unit, Paint()..color = flare);
      case TrainSessionState.done:
        canvas.drawCircle(c, r + unit, Paint()..color = leaf);
        canvas
          ..save()
          ..translate(c.dx - 12 * unit, c.dy - 12 * unit)
          ..scale(unit)
          ..drawPath(
            parseSvgPath(DialGlyph.check.paths.single),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = onFill,
          )
          ..restore();
      case TrainSessionState.partial:
        canvas
          ..drawArc(
            Rect.fromCircle(center: c, radius: r + unit),
            math.pi / 2,
            math.pi,
            true,
            Paint()..color = leaf,
          )
          ..drawCircle(c, r, stroke(leaf));
      case TrainSessionState.skipped:
        canvas
          ..drawCircle(c, r, stroke(muted))
          ..drawLine(
            c + Offset(-4 * unit, 0),
            c + Offset(4 * unit, 0),
            stroke(muted),
          );
      case TrainSessionState.owed:
        const int dashes = 8;
        for (int i = 0; i < dashes; i++) {
          canvas.drawArc(
            Rect.fromCircle(center: c, radius: r),
            2 * math.pi * i / dashes,
            2 * math.pi / dashes * 0.5,
            false,
            stroke(sun),
          );
        }
        canvas.drawCircle(c, 2.5 * unit, Paint()..color = sun);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.state != state ||
      old.outline != outline ||
      old.flare != flare ||
      old.leaf != leaf ||
      old.sun != sun;
}
