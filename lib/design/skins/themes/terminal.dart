import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/skin_art/terminal/terminal_skin.dart';
import 'package:tracker/design/themes.dart';

// Terminal (dark only): green phosphor on a CRT, square everywhere, in a
// terminal's ANSI colours. Its palette and its skin
// are in lib/design/skin_art/terminal/.
final PenchantTheme terminalTheme = PenchantTheme(
  id: 'terminal',
  name: 'Terminal',
  blurb: 'Green phosphor on black.',
  dark: terminalDark,
  trainDark: terminalTrain,
  skin: const TerminalSkin(),
);
