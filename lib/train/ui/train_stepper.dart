import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/ui/train_buttons.dart';
import 'package:tracker/train/ui/train_motion.dart';
import 'package:tracker/train/ui/train_numbers.dart';

// Train's one stepper. It walks a list of values (the loads a rack can make,
// a run of rep counts) and can rest on nothing else, so there is no typing:
// minus and plus step one place, and a drag along the reel steps a place
// every 36 pt with a selection click. The neighbours show faintly each side
// and a row of ticks shows where the value sits in its list. [compact] drops
// the neighbours and the ticks for a narrow column.
class TrainSnapStepper extends StatefulWidget {
  const TrainSnapStepper({
    super.key,
    required this.values,
    required this.index,
    required this.onChanged,
    this.unit,
    this.label,
    this.hue,
    this.compact = false,
    this.lessTooltip = 'Less',
    this.moreTooltip = 'More',
  });

  // What each place reads as, in order ("10", "12.5", "15").
  final List<String> values;
  final int index;
  final ValueChanged<int>? onChanged;
  final String? unit;
  // Named above the reel ("Load", "Reps") and read out with the value.
  final String? label;
  final TrainHue? hue;
  final bool compact;
  final String lessTooltip;
  final String moreTooltip;

  @override
  State<TrainSnapStepper> createState() => _TrainSnapStepperState();
}

class _TrainSnapStepperState extends State<TrainSnapStepper> {
  static const double _dragStep = 36;
  double _drag = 0;
  int _direction = 1;

  void _to(int index) {
    final int next = index.clamp(0, widget.values.length - 1);
    if (next == widget.index || widget.onChanged == null) {
      return;
    }
    _direction = next > widget.index ? 1 : -1;
    HapticFeedback.selectionClick();
    widget.onChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainHue hue = widget.hue ?? TrainColors.of(context).accent;
    final int i = widget.index.clamp(0, widget.values.length - 1);
    final bool still = trainStill(context);
    // Past 1.3 times the text size the value needs the reel to itself.
    final bool neighbours = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    String? at(int j) =>
        j >= 0 && j < widget.values.length ? widget.values[j] : null;

    // A long neighbour ("17.5") shrinks to its column, clear of the buttons.
    Widget neighbour(String? words) => Expanded(
      child: words == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Opacity(
                  opacity: 0.38,
                  child: TrainNumeral(words, size: TrainNumeralSize.m),
                ),
              ),
            ),
    );

    final Widget value = AnimatedSwitcher(
      duration: trainDuration(context, TrainMotion.stepperSnap),
      switchInCurve: DialMotion.enter,
      switchOutCurve: DialMotion.exit,
      transitionBuilder: (Widget child, Animation<double> a) {
        if (still) {
          return FadeTransition(opacity: a, child: child);
        }
        final bool entering = child.key == ValueKey<int>(i);
        final double from = (entering ? 0.35 : -0.35) * _direction;
        return FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(from, 0),
              end: Offset.zero,
            ).animate(a),
            child: child,
          ),
        );
      },
      child: TrainNumeral(
        widget.values[i],
        key: ValueKey<int>(i),
        size: widget.compact ? TrainNumeralSize.m : TrainNumeralSize.l,
        unit: widget.unit,
      ),
    );

    final Widget reel = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _drag = 0,
      onHorizontalDragUpdate: (DragUpdateDetails d) {
        _drag += d.delta.dx;
        while (_drag.abs() >= _dragStep) {
          // Dragging the reel left brings the next value in.
          final int step = _drag < 0 ? 1 : -1;
          _drag += step * _dragStep;
          _to(widget.index + step);
        }
      },
      child: widget.compact || !neighbours
          ? Center(child: value)
          : Row(
              children: <Widget>[
                neighbour(at(i - 1)),
                Expanded(flex: 3, child: Center(child: value)),
                neighbour(at(i + 1)),
              ],
            ),
    );

    return Semantics(
      container: true,
      label: widget.label,
      value:
          '${widget.values[i]}${widget.unit == null ? '' : ' ${widget.unit}'}',
      increasedValue: at(i + 1),
      decreasedValue: at(i - 1),
      onIncrease: at(i + 1) == null ? null : () => _to(i + 1),
      onDecrease: at(i - 1) == null ? null : () => _to(i - 1),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.label != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ExcludeSemantics(
                child: Text(
                  widget.label!.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TrainTypeScale.eyebrow.copyWith(color: dial.muted),
                ),
              ),
            ),
          Row(
            children: <Widget>[
              TrainRoundButton(
                icon: const StrokeIcon(DialGlyph.minus),
                tooltip: widget.lessTooltip,
                onPressed: at(i - 1) == null || widget.onChanged == null
                    ? null
                    : () => _to(i - 1),
              ),
              Expanded(child: ExcludeSemantics(child: reel)),
              TrainRoundButton(
                icon: const StrokeIcon(DialGlyph.plus),
                tooltip: widget.moreTooltip,
                onPressed: at(i + 1) == null || widget.onChanged == null
                    ? null
                    : () => _to(i + 1),
              ),
            ],
          ),
          if (!widget.compact && widget.values.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(56, 6, 56, 0),
              child: ExcludeSemantics(
                child: CustomPaint(
                  size: const Size(double.infinity, 14),
                  painter: _TicksPainter(
                    count: widget.values.length,
                    index: i,
                    on: hue.fill,
                    off: theme.colorScheme.outline,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TicksPainter extends CustomPainter {
  _TicksPainter({
    required this.count,
    required this.index,
    required this.on,
    required this.off,
  });

  final int count;
  final int index;
  final Color on;
  final Color off;

  @override
  void paint(Canvas canvas, Size size) {
    final double step = count > 1 ? size.width / (count - 1) : 0;
    for (int i = 0; i < count; i++) {
      final bool here = i == index;
      final double h = here ? size.height : size.height * 0.45;
      final double w = here ? 4 : 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(i * step, size.height / 2),
            width: w,
            height: h,
          ),
          Radius.circular(w / 2),
        ),
        Paint()..color = here ? on : off,
      );
    }
  }

  @override
  bool shouldRepaint(_TicksPainter old) =>
      old.count != count ||
      old.index != index ||
      old.on != on ||
      old.off != off;
}
