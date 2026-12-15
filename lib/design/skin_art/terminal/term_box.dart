import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/tokens.dart';

// Terminal idioms as widgets, for screens that draw themselves as a terminal
// would under Terminal (ask TermAnsi.of(context) first; it is null under any
// other theme): a single-line box with its title in the top rule, a progress
// bar of characters, a bracketed command.

/// [label] as a terminal command: `[ LABEL ]`.
String termBracket(String label) => '[ $label ]';

/// A bar of [cells] characters inside brackets, filled to [fraction]:
/// `[#####-----]`.
String termBar(
  double fraction,
  int cells, {
  String on = '#',
  String off = '-',
}) {
  final int n = (fraction.clamp(0.0, 1.0) * cells).round();
  return '[${on * n}${off * (cells - n)}]';
}

/// A box drawn in single lines, as box-drawing characters draw one, square
/// and pixel-snapped, with [title] set into the top rule: `┌─ TITLE ───┐`.
class TermBox extends StatelessWidget {
  const TermBox({
    super.key,
    required this.child,
    this.title,
    this.color,
    this.fill,
    this.padding = const EdgeInsets.fromLTRB(14, 16, 14, 14),
  });

  final Widget child;
  final String? title;
  // The rule's colour; the theme's outline by default.
  final Color? color;
  // The ground inside the box, and behind the title; clear by default.
  final Color? fill;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color rule = color ?? scheme.outline;
    final TextStyle titleStyle = DialTypeScale.label.copyWith(
      color: color ?? scheme.onSurface,
      height: 1,
    );
    final double lift = (titleStyle.fontSize! / 2).roundToDouble();
    return Padding(
      padding: EdgeInsets.only(top: title == null ? 0 : lift),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            child: CustomPaint(
              painter: _TermBoxPainter(rule: rule, fill: fill),
            ),
          ),
          Padding(padding: padding, child: child),
          if (title case final String t)
            Positioned(
              left: 10,
              right: 10,
              top: -lift,
              child: Align(
                alignment: Alignment.centerLeft,
                child: ColoredBox(
                  color: fill ?? scheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      t.toUpperCase(),
                      style: titleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TermBoxPainter extends CustomPainter {
  const _TermBoxPainter({required this.rule, this.fill});

  final Color rule;
  final Color? fill;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect box = Rect.fromLTWH(
      0,
      0,
      size.width.floorToDouble(),
      size.height.floorToDouble(),
    );
    if (fill case final Color f) {
      canvas.drawRect(box, Paint()..color = f);
    }
    final Paint line = Paint()..color = rule;
    canvas
      ..drawRect(Rect.fromLTWH(box.left, box.top, box.width, 1), line)
      ..drawRect(Rect.fromLTWH(box.left, box.bottom - 1, box.width, 1), line)
      ..drawRect(Rect.fromLTWH(box.left, box.top, 1, box.height), line)
      ..drawRect(Rect.fromLTWH(box.right - 1, box.top, 1, box.height), line);
  }

  @override
  bool shouldRepaint(_TermBoxPainter old) =>
      old.rule != rule || old.fill != fill;
}

/// A progress bar of characters, `[#####-----]`, as many cells as fit the
/// width it is given: the filled cells in [color], the rest dim. A null
/// [value] is a terminal's indeterminate bar, a short run of `#` sweeping
/// back and forth, held still under reduce motion.
class TermProgressBar extends StatefulWidget {
  const TermProgressBar({
    super.key,
    required this.value,
    this.color,
    this.semanticsLabel,
  });

  final double? value;
  final Color? color;
  final String? semanticsLabel;

  @override
  State<TermProgressBar> createState() => _TermProgressBarState();
}

class _TermProgressBarState extends State<TermProgressBar>
    with SingleTickerProviderStateMixin {
  AnimationController? _sweep;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _arrange();
  }

  @override
  void didUpdateWidget(TermProgressBar old) {
    super.didUpdateWidget(old);
    _arrange();
  }

  // Only an indeterminate bar with motion allowed owns a running clock.
  void _arrange() {
    final bool moves =
        widget.value == null && !MediaQuery.disableAnimationsOf(context);
    if (moves && _sweep == null) {
      _sweep = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600),
      )..repeat(reverse: true);
    } else if (!moves && _sweep != null) {
      _sweep!.dispose();
      _sweep = null;
    }
  }

  @override
  void dispose() {
    _sweep?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TermAnsi? ansi = TermAnsi.of(context);
    final Color on = widget.color ?? ansi?.prompt ?? scheme.onSurface;
    final Color off = ansi?.secondary ?? scheme.onSurfaceVariant;
    // Ligatures off: a face that joins a run of `-` into a rule would draw
    // the empty cells as a line.
    final TextStyle style = DialTypeScale.monoS.copyWith(
      color: scheme.onSurface,
      height: 1.2,
      fontFeatures: const <FontFeature>[
        FontFeature.tabularFigures(),
        FontFeature.disable('liga'),
        FontFeature.disable('calt'),
      ],
    );
    final double? value = widget.value?.clamp(0.0, 1.0);
    return Semantics(
      label: widget.semanticsLabel,
      value: value == null ? null : '${(value * 100).round()} %',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final TextPainter one = TextPainter(
              text: TextSpan(text: '#', style: style),
              textDirection: TextDirection.ltr,
              textScaler: MediaQuery.textScalerOf(context),
            )..layout();
            final double cell = one.width;
            one.dispose();
            final int cells = math.max(
              4,
              ((box.maxWidth.isFinite ? box.maxWidth : 240) / cell).floor() - 2,
            );
            Widget line(double t) {
              final (int from, int to) = value == null
                  ? _run(t, cells)
                  : (0, (value * cells).round());
              return Text.rich(
                TextSpan(
                  style: style,
                  children: <TextSpan>[
                    const TextSpan(text: '['),
                    TextSpan(
                      text: '-' * from,
                      style: TextStyle(color: off),
                    ),
                    TextSpan(
                      text: '#' * (to - from),
                      style: TextStyle(color: on),
                    ),
                    TextSpan(
                      text: '-' * (cells - to),
                      style: TextStyle(color: off),
                    ),
                    const TextSpan(text: ']'),
                  ],
                ),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
              );
            }

            final AnimationController? sweep = _sweep;
            if (sweep == null) return line(0);
            return AnimatedBuilder(
              animation: sweep,
              builder: (BuildContext context, _) => line(sweep.value),
            );
          },
        ),
      ),
    );
  }

  // The indeterminate run: a quarter of the bar at [t] of the way across.
  static (int, int) _run(double t, int cells) {
    final int len = math.max(2, cells ~/ 4);
    final int from = ((cells - len) * t).round();
    return (from, from + len);
  }
}
