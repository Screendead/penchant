import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

// Lava (dark only): its palette and its skin, whole in this file. The
// skin does nothing yet; README.md in lib/design/skins/ says what each hook
// is given.
final PenchantTheme lavaTheme = PenchantTheme(
  id: 'lava',
  name: 'Lava',
  blurb: 'Ember and basalt.',
  dark: _dark,
  skin: const LavaSkin(),
);

final DialPalette _dark = themePalette(
  brightness: Brightness.dark,
  bg: Color(0xFF120806),
  surface: Color(0xFF1B0D09),
  surface2: Color(0xFF2C1610),
  text: Color(0xFFFFEDE0),
  muted: Color(0xFFC9A594),
  accent: Color(0xFFFF7A2E),
  onAccent: Color(0xFF1A0803),
  clear: Color(0xFF1F1A0C),
  clearInk: Color(0xFFF2D48A),
);

class LavaSkin extends Skin {
  const LavaSkin();
}
