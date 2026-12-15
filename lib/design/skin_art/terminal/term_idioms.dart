import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/term_box.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';

// How a terminal program prints the pieces a screen is made of. Text idioms
// are ASCII and set in termLiteral, so the private face's ligatures cannot
// join `==` into a glyph of their own, and the fallback face draws them the
// same.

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
    // The rules hold to the title (no-break spaces), so a heading that
    // wraps never leaves one alone on a line; at large text, where a word
    // and its rule may not fit a line, the closing rule goes.
    final bool closes = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    return Text.rich(
      TextSpan(
        children: <TextSpan>[
          TextSpan(text: '==\u00A0', style: rule),
          title,
          if (closes) TextSpan(text: '\u00A0==', style: rule),
        ],
      ),
      semanticsLabel: text,
    );
  }
}
