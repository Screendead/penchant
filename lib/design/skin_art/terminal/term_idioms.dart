import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/term_box.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';

// How a terminal program prints the pieces a screen is made of: a section's
// heading, a rule, a number in its column. Text idioms are ASCII and set in
// termLiteral, so the private face's ligatures cannot join `==` or `--`
// into a glyph of their own, and the fallback face draws them the same.

/// A heading as a report printed to a terminal sets one: `== TITLE ==`,
/// the rules in blue, the title in bold bright white.
class TermHeading extends StatelessWidget {
  const TermHeading(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final TermAnsi ansi = TermAnsi.of(context) ?? TermAnsi.standard;
    final TextStyle rule = style.copyWith(
      color: ansi.blue,
      fontWeight: FontWeight.w500,
      fontFeatures: termLiteral,
    );
    final TextSpan title = TextSpan(
      text: text.toUpperCase(),
      style: style.copyWith(
        color: ansi.brightWhite,
        fontWeight: FontWeight.w700,
      ),
    );
    // The closing rule only where the line holds it: at large text a
    // heading that wraps reads `== TITLE`, never a rule alone on a line.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final TextSpan whole = TextSpan(
          children: <TextSpan>[
            TextSpan(text: '==\u00A0', style: rule),
            title,
            TextSpan(text: '\u00A0==', style: rule),
          ],
        );
        final TextPainter fit = TextPainter(
          text: whole,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final bool closes = fit.width <= box.maxWidth;
        fit.dispose();
        return Text.rich(
          closes
              ? whole
              : TextSpan(
                  children: <TextSpan>[
                    TextSpan(text: '==\u00A0', style: rule),
                    title,
                  ],
                ),
          semanticsLabel: text,
        );
      },
    );
  }
}

/// A horizontal rule as a terminal prints one: a dotted line of [color],
/// one point thick, on whole points.
class TermRule extends StatelessWidget {
  const TermRule({super.key, this.color, this.height = 1});

  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _DotsPainter(
        color:
            color ??
            TermAnsi.of(context)?.secondary.withValues(alpha: 0.6) ??
            Theme.of(context).dividerColor,
      ),
    ),
  );
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint p = Paint()..color = color;
    final double y = ((size.height - 1) / 2).floorToDouble();
    for (double x = 0; x < size.width - 0.5; x += 4) {
      canvas.drawRect(Rect.fromLTWH(x, y, 2, 1), p);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.color != color;
}
