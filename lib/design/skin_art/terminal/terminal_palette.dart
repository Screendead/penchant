import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';

// Terminal is dark only: phosphor green on a near-black tube. The habit
// colours keep Paper dark's hues, so a habit is the same colour here.
const DialPalette terminalDark = DialPalette(
  brightness: Brightness.dark,
  bg: Color(0xFF020704),
  surface: Color(0xFF051009),
  surface2: Color(0xFF0A1C11),
  text: Color(0xFF3CFF70),
  muted: Color(0xFF26B552),
  line: Color(0x2633FF66),
  outline: Color(0x9933FF66),
  accent: Color(0xFF33FF66),
  onAccent: Color(0xFF020704),
  danger: Color(0xFFFF6A5E),
  dangerContainer: Color(0xFF2B0C0A),
  data: <Color>[
    Color(0xFFFFB347),
    Color(0xFFFF7A59),
    Color(0xFFE95963),
    Color(0xFFA973E9),
    Color(0xFF4D96FF),
  ],
  dataInk: <Color>[
    Color(0xFFFFB347),
    Color(0xFFFF7A59),
    Color(0xFFF0737C),
    Color(0xFFB48AF0),
    Color(0xFF5CA0FF),
  ],
  dataRim: <Color>[
    Color(0x00FFB347),
    Color(0x00FF7A59),
    Color(0x00E95963),
    Color(0x00A973E9),
    Color(0x004D96FF),
  ],
  dataGlow: <Color>[
    Color(0x66FFB347),
    Color(0x66FF7A59),
    Color(0x66E95963),
    Color(0x66A973E9),
    Color(0x664D96FF),
  ],
  spoke: Color(0x9933FF66),
  clear: Color(0xFF072414),
  clearInk: Color(0xFFA6FFC0),
  scrim: Color(0xC7010402),
  wedgeInk: Color(0xFF120F0C),
);

/// The tube's own colours beyond the palette: the phosphor at its levels of
/// excitation, from the white-hot core of a fresh glyph to the faint ghost a
/// sweep leaves behind.
@immutable
class TermInk {
  const TermInk({
    this.tube = const Color(0xFF020704),
    this.pane = const Color(0xFF041009),
    this.hot = const Color(0xFFD9FFE4),
    this.bright = const Color(0xFF7DFF9C),
    this.phosphor = const Color(0xFF33FF66),
    this.dim = const Color(0xFF1C9E44),
    this.faint = const Color(0xFF0E5226),
    this.ghost = const Color(0xFF07301A),
    this.red = const Color(0xFFFF3B5C),
    this.blue = const Color(0xFF2E8CFF),
    this.danger = const Color(0xFFFF6A5E),
  });

  final Color tube;
  final Color pane;
  final Color hot;
  // Headings and figures: the phosphor driven a little harder.
  final Color bright;
  final Color phosphor;
  final Color dim;
  final Color faint;
  final Color ghost;
  // The two guns a glitch pulls apart from the green.
  final Color red;
  final Color blue;
  final Color danger;

  static const TermInk standard = TermInk();
}

/// Red Hat Mono throughout, with the phosphor's bloom and a hair of colour
/// fringe either side, as a shadow mask leaves on a bright glyph.
abstract final class TermType {
  static const String family = DialFonts.paperMono;

  static TextStyle glow(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = const Color(0xFF3CFF70),
    double tracking = 0,
    double height = 1.25,
    double bloom = 1,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: tracking,
    height: height,
    fontFeatures: DialFonts.tabular,
    shadows: bloom <= 0
        ? null
        : <Shadow>[
            Shadow(
              color: const Color(0xFFFF3B5C).withValues(alpha: 0.22 * bloom),
              offset: const Offset(-0.6, 0),
            ),
            Shadow(
              color: const Color(0xFF2E8CFF).withValues(alpha: 0.22 * bloom),
              offset: const Offset(0.6, 0),
            ),
            Shadow(
              color: color.withValues(alpha: 0.55 * bloom),
              blurRadius: size * 0.45,
            ),
          ],
  );

  // A label set the way a terminal sets a command: upper case, tracked.
  static TextStyle command(
    double size, {
    Color color = const Color(0xFF3CFF70),
    double bloom = 1,
  }) => glow(
    size,
    weight: FontWeight.w600,
    color: color,
    tracking: size * 0.14,
    height: 1,
    bloom: bloom,
  );
}
