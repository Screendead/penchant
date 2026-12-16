import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';

typedef CallRange = ({num lo, num mid, num hi});

enum _Thumb { lo, mid, hi }

/// A guess and the range around it on one track from 0 to [max]: the centre
/// moves the whole range, each end moves alone. Values snap to [step].
class RangeControl extends StatefulWidget {
  const RangeControl({
    super.key,
    required this.value,
    required this.max,
    required this.onChanged,
    required this.colour,
    required this.semanticLabel,
    required this.describe,
    this.step = 1,
    this.enabled = true,
  });

  final CallRange value;
  final num max;
  final num step;
  final ValueChanged<CallRange> onChanged;
  final Color colour;
  final String semanticLabel;

  /// Words an amount for the screen reader: `5 drinks`.
  final String Function(num) describe;
  final bool enabled;

  static const double height = 52;

  // The ends stand this far outside the values they mark, so a range of one
  // step still shows three separate thumbs.
  static const double endGap = 10;

  @override
  State<RangeControl> createState() => _RangeControlState();
}

class _RangeControlState extends State<RangeControl> {
  _Thumb? _dragging;
  double _startX = 0;
  CallRange _startValue = (lo: 0, mid: 0, hi: 0);

  // Inset so a thumb at 0 or at the top keeps its whole tap target.
  static const double _inset = DialSize.minTapTarget / 2;

  double _x(num v, double width) =>
      _inset + (width - 2 * _inset) * (v / widget.max).clamp(0, 1);

  num _snap(num v) {
    final num s = widget.step;
    final num snapped = (v / s).round() * s;
    return snapped.clamp(0, widget.max);
  }

  _Thumb? _pick(double x, double width) {
    final CallRange v = widget.value;
    final double mid = _x(v.mid, width);
    final double lo = _x(v.lo, width) - RangeControl.endGap;
    final double hi = _x(v.hi, width) + RangeControl.endGap;
    const double reach = DialSize.minTapTarget / 2;
    final List<(_Thumb, double)> near = <(_Thumb, double)>[
      for (final (_Thumb t, double at) in <(_Thumb, double)>[
        (_Thumb.mid, mid),
        (_Thumb.lo, lo),
        (_Thumb.hi, hi),
      ])
        if ((x - at).abs() <= reach) (t, (x - at).abs()),
    ];
    if (near.isEmpty) return null;
    // The centre wins within its own dot, since the ends sit beside it.
    if ((x - mid).abs() <= 11) return _Thumb.mid;
    near.sort((a, b) => a.$2.compareTo(b.$2));
    return near.first.$1;
  }

  CallRange _moved(_Thumb thumb, CallRange from, num delta) {
    switch (thumb) {
      case _Thumb.mid:
        final num shift = delta.clamp(-from.lo, widget.max - from.hi);
        return (
          lo: _snap(from.lo + shift),
          mid: _snap(from.mid + shift),
          hi: _snap(from.hi + shift),
        );
      case _Thumb.lo:
        return (
          lo: _snap(min(from.lo + delta, from.mid)),
          mid: from.mid,
          hi: from.hi,
        );
      case _Thumb.hi:
        return (
          lo: from.lo,
          mid: from.mid,
          hi: _snap(max(from.hi + delta, from.mid)),
        );
    }
  }

  void _nudge(_Thumb thumb, int direction) {
    final CallRange next = _moved(thumb, widget.value, widget.step * direction);
    if (next != widget.value) widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final CallRange v = widget.value;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double width = box.maxWidth;
        final double perStep = (width - 2 * _inset) / widget.max;
        Widget thumbSemantics(_Thumb t, String name, num value) {
          num of(CallRange r) => switch (t) {
            _Thumb.lo => r.lo,
            _Thumb.mid => r.mid,
            _Thumb.hi => r.hi,
          };
          final double at = switch (t) {
            _Thumb.lo => _x(v.lo, width) - RangeControl.endGap,
            _Thumb.mid => _x(v.mid, width),
            _Thumb.hi => _x(v.hi, width) + RangeControl.endGap,
          };
          return Positioned(
            left: at - _inset,
            top: 0,
            width: DialSize.minTapTarget,
            height: RangeControl.height,
            child: Semantics(
              slider: true,
              enabled: widget.enabled,
              label: '${widget.semanticLabel}, $name',
              value: widget.describe(value),
              increasedValue: widget.describe(of(_moved(t, v, widget.step))),
              decreasedValue: widget.describe(of(_moved(t, v, -widget.step))),
              onIncrease: widget.enabled ? () => _nudge(t, 1) : null,
              onDecrease: widget.enabled ? () => _nudge(t, -1) : null,
              child: const SizedBox.expand(),
            ),
          );
        }

        return RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            HorizontalDragGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  HorizontalDragGestureRecognizer
                >(HorizontalDragGestureRecognizer.new, (
                  HorizontalDragGestureRecognizer r,
                ) {
                  r
                    ..onDown = widget.enabled
                        ? (DragDownDetails d) {
                            _dragging = _pick(d.localPosition.dx, width);
                            _startX = d.localPosition.dx;
                            _startValue = widget.value;
                          }
                        : null
                    ..onUpdate = (DragUpdateDetails d) {
                      final _Thumb? t = _dragging;
                      if (t == null) return;
                      final CallRange next = _moved(
                        t,
                        _startValue,
                        (d.localPosition.dx - _startX) / perStep,
                      );
                      if (next != widget.value) widget.onChanged(next);
                      setState(() {});
                    }
                    ..onEnd = ((_) => setState(() => _dragging = null))
                    ..onCancel = (() => setState(() => _dragging = null));
                }),
          },
          child: SizedBox(
            height: RangeControl.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: CustomPaint(
                      painter: _RangePainter(
                        lo: _x(v.lo, width),
                        mid: _x(v.mid, width),
                        hi: _x(v.hi, width),
                        start: _inset,
                        end: width - _inset,
                        colour: widget.enabled ? widget.colour : colors.line,
                        track: colors.line,
                        ring: scheme.surfaceContainerLow,
                        active: _dragging,
                      ),
                    ),
                  ),
                ),
                thumbSemantics(_Thumb.lo, 'low end', v.lo),
                thumbSemantics(_Thumb.mid, 'guess', v.mid),
                thumbSemantics(_Thumb.hi, 'high end', v.hi),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RangePainter extends CustomPainter {
  const _RangePainter({
    required this.lo,
    required this.mid,
    required this.hi,
    required this.start,
    required this.end,
    required this.colour,
    required this.track,
    required this.ring,
    required this.active,
  });

  final double lo;
  final double mid;
  final double hi;
  final double start;
  final double end;
  final Color colour;
  final Color track;
  final Color ring;
  final _Thumb? active;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    final Paint line = Paint()
      ..color = track
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(start, y), Offset(end, y), line);
    const double gap = RangeControl.endGap;
    canvas.drawRRect(
      RRect.fromLTRBR(
        lo - gap,
        y - 9,
        hi + gap,
        y + 9,
        const Radius.circular(9),
      ),
      Paint()..color = Color.alphaBlend(colour.withValues(alpha: 0.28), ring),
    );
    final Paint ends = Paint()..color = colour;
    for (final (double x, _Thumb t) in <(double, _Thumb)>[
      (lo - gap, _Thumb.lo),
      (hi + gap, _Thumb.hi),
    ]) {
      final double grow = active == t ? 3 : 0;
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - 3 - grow / 2,
          y - 15 - grow,
          x + 3 + grow / 2,
          y + 15 + grow,
          const Radius.circular(3),
        ),
        ends,
      );
    }
    final double r = active == _Thumb.mid ? 13 : 11;
    canvas.drawCircle(Offset(mid, y), r + 2.5, Paint()..color = ring);
    canvas.drawCircle(Offset(mid, y), r, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_RangePainter old) =>
      old.lo != lo ||
      old.mid != mid ||
      old.hi != hi ||
      old.start != start ||
      old.end != end ||
      old.colour != colour ||
      old.track != track ||
      old.ring != ring ||
      old.active != active;
}
