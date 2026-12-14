import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

// Terminal (dark only): its palette and its skin, whole in this file. The
// skin does nothing yet; README.md in lib/design/skins/ says what each hook
// is given.
final PenchantTheme terminalTheme = PenchantTheme(
  id: 'terminal',
  name: 'Terminal',
  blurb: 'Green phosphor on black.',
  dark: _dark,
  skin: const TerminalSkin(),
);

final DialPalette _dark = themePalette(
  brightness: Brightness.dark,
  bg: Color(0xFF050805),
  surface: Color(0xFF0A100A),
  surface2: Color(0xFF142014),
  text: Color(0xFFB8FFC0),
  muted: Color(0xFF7CC487),
  accent: Color(0xFF39FF6A),
  onAccent: Color(0xFF021004),
  clear: Color(0xFF0C1F12),
  clearInk: Color(0xFF7DF59A),
);

class TerminalSkin extends Skin {
  const TerminalSkin();
}
