import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

// Abyss (dark only): its palette and its skin, whole in this file. The
// skin does nothing yet; README.md in lib/design/skins/ says what each hook
// is given.
final PenchantTheme abyssTheme = PenchantTheme(
  id: 'abyss',
  name: 'Abyss',
  blurb: 'The deep sea, lit from within.',
  dark: _dark,
  skin: const AbyssSkin(),
);

final DialPalette _dark = themePalette(
  brightness: Brightness.dark,
  bg: Color(0xFF020B14),
  surface: Color(0xFF051522),
  surface2: Color(0xFF0C2436),
  text: Color(0xFFDDF3F5),
  muted: Color(0xFF8FB3BC),
  accent: Color(0xFF5FF0D8),
  onAccent: Color(0xFF02110F),
  clear: Color(0xFF072426),
  clearInk: Color(0xFF8DE8DC),
);

class AbyssSkin extends Skin {
  const AbyssSkin();
}
