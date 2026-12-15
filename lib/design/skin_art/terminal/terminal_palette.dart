import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/private_fonts.dart';
import 'package:tracker/design/tokens.dart';

// Terminal is dark only: phosphor green on a near-black tube, with a
// terminal's sixteen ANSI colours (TermAnsi) for what green does not say.
// Text and the prompt are green; secondary text is bright black, errors red.
// The habit colours keep Paper dark's hues, so a habit is the same colour
// here.
const DialPalette terminalDark = DialPalette(
  brightness: Brightness.dark,
  bg: Color(0xFF020704),
  surface: Color(0xFF051009),
  surface2: Color(0xFF0A1C11),
  text: Color(0xFF3CFF70),
  muted: TermAnsi._brightBlack,
  line: Color(0x2633FF66),
  outline: Color(0x9933FF66),
  accent: Color(0xFF33FF66),
  onAccent: Color(0xFF020704),
  danger: TermAnsi._red,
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

/// Train's five hues as a terminal's colours, cool to hot: blue, cyan,
/// green, yellow, magenta. Fills and ink are the ANSI colours themselves,
/// washes the same hue barely lit; anything on a fill is the tube's black.
const TrainPalette terminalTrain = TrainPalette(
  dusk: TrainHue(
    fill: TermAnsi._blue,
    ink: TermAnsi._brightBlue,
    wash: Color(0xFF0B1A2E),
  ),
  tide: TrainHue(
    fill: TermAnsi._cyan,
    ink: TermAnsi._cyan,
    wash: Color(0xFF082424),
  ),
  leaf: TrainHue(
    fill: Color(0xFF33FF66),
    ink: Color(0xFF3CFF70),
    wash: Color(0xFF082612),
  ),
  sun: TrainHue(
    fill: TermAnsi._yellow,
    ink: TermAnsi._yellow,
    wash: Color(0xFF26200A),
  ),
  flare: TrainHue(
    fill: TermAnsi._magenta,
    ink: TermAnsi._brightMagenta,
    wash: Color(0xFF26102A),
  ),
  onFill: Color(0xFF020704),
);

/// A terminal's sixteen colours (SGR 30-37 and 90-97), tuned to read on the
/// tube's near-black: every one but black is 4.5:1 on the palette's grounds.
/// Only Terminal's theme carries it; read it with [of], which is null under
/// any other theme, so a screen asks for these through the theme and never
/// writes a literal. The meanings a screen should reach for are named below
/// the sixteen.
@immutable
class TermAnsi extends ThemeExtension<TermAnsi> {
  const TermAnsi._();

  static const TermAnsi standard = TermAnsi._();

  static TermAnsi? of(BuildContext context) =>
      Theme.of(context).extension<TermAnsi>();

  static const Color _black = Color(0xFF1A1F1B);
  static const Color _red = Color(0xFFFF5F57);
  static const Color _green = Color(0xFF33FF66);
  static const Color _yellow = Color(0xFFE5C843);
  static const Color _blue = Color(0xFF5C9CFF);
  static const Color _magenta = Color(0xFFD670D6);
  static const Color _cyan = Color(0xFF3FD8D8);
  static const Color _white = Color(0xFFC8CCC9);
  static const Color _brightBlack = Color(0xFF9AA39D);
  static const Color _brightRed = Color(0xFFFF8A80);
  static const Color _brightGreen = Color(0xFF7DFF9C);
  static const Color _brightYellow = Color(0xFFFFF07A);
  static const Color _brightBlue = Color(0xFF8AB8FF);
  static const Color _brightMagenta = Color(0xFFFF8AFF);
  static const Color _brightCyan = Color(0xFF8AF5F5);
  static const Color _brightWhite = Color(0xFFF2F5F3);

  Color get black => _black;
  Color get red => _red;
  Color get green => _green;
  Color get yellow => _yellow;
  Color get blue => _blue;
  Color get magenta => _magenta;
  Color get cyan => _cyan;
  Color get white => _white;
  Color get brightBlack => _brightBlack;
  Color get brightRed => _brightRed;
  Color get brightGreen => _brightGreen;
  Color get brightYellow => _brightYellow;
  Color get brightBlue => _brightBlue;
  Color get brightMagenta => _brightMagenta;
  Color get brightCyan => _brightCyan;
  Color get brightWhite => _brightWhite;

  /// The sixteen in SGR order: 0-7 normal (30-37), 8-15 bright (90-97).
  List<Color> get colors => const <Color>[
    _black,
    _red,
    _green,
    _yellow,
    _blue,
    _magenta,
    _cyan,
    _white,
    _brightBlack,
    _brightRed,
    _brightGreen,
    _brightYellow,
    _brightBlue,
    _brightMagenta,
    _brightCyan,
    _brightWhite,
  ];

  // What each means. Green is the prompt and the text; the rest say what a
  // terminal uses them for.
  Color get prompt => _green;
  Color get error => _red;
  Color get warning => _yellow;
  Color get link => _cyan;
  Color get selection => _blue;
  Color get secondary => _brightBlack;
  Color get highlight => _magenta;
  // A figure or a heading driven a little harder than the text.
  Color get bold => _brightGreen;

  @override
  TermAnsi copyWith() => this;

  @override
  TermAnsi lerp(TermAnsi? other, double t) => this;
}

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

/// One monospace face throughout (the licensed private face where the build
/// carries it, else Red Hat Mono), with the phosphor's bloom and a hair of colour
/// fringe either side, as a shadow mask leaves on a bright glyph.
abstract final class TermType {
  static String get family =>
      PrivateFonts.terminal ? PrivateFonts.terminalFamily : DialFonts.paperMono;

  // The private face's cells are 620 units wide to Red Hat Mono's 600: set
  // at this, a line holds the same characters in either.
  static double get scale => PrivateFonts.terminal ? 600 / 620 : 1;

  static TextStyle glow(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = const Color(0xFF3CFF70),
    double tracking = 0,
    double height = 1.25,
    double bloom = 1,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size * scale,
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
