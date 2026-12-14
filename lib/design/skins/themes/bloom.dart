import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

// Bloom (light only): its palette and its skin, whole in this file. The
// skin does nothing yet; README.md in lib/design/skins/ says what each hook
// is given.
final PenchantTheme bloomTheme = PenchantTheme(
  id: 'bloom',
  name: 'Bloom',
  blurb: 'A garden in daylight.',
  light: _light,
  skin: const BloomSkin(),
);

final DialPalette _light = themePalette(
  brightness: Brightness.light,
  bg: Color(0xFFF7F4EA),
  surface: Color(0xFFFFFDF7),
  surface2: Color(0xFFECE8D8),
  text: Color(0xFF23301F),
  muted: Color(0xFF56634F),
  accent: Color(0xFF2F5D34),
  onAccent: Color(0xFFF7F4EA),
  clear: Color(0xFFE2EFD9),
  clearInk: Color(0xFF2F6B3A),
);

class BloomSkin extends Skin {
  const BloomSkin();
}
