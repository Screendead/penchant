import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

// Blueprint (light and dark): its palettes and its skin, whole in this file. The
// skin does nothing yet; README.md in lib/design/skins/ says what each hook
// is given.
final PenchantTheme blueprintTheme = PenchantTheme(
  id: 'blueprint',
  name: 'Blueprint',
  blurb: 'Drafting lines on blue.',
  light: _light,
  dark: _dark,
  skin: const BlueprintSkin(),
);

final DialPalette _light = themePalette(
  brightness: Brightness.light,
  bg: Color(0xFFEEF2F8),
  surface: Color(0xFFFFFFFF),
  surface2: Color(0xFFDFE6F1),
  text: Color(0xFF10264A),
  muted: Color(0xFF4A5C7A),
  accent: Color(0xFF1B3F8B),
  onAccent: Color(0xFFF4F7FC),
  clear: Color(0xFFDCEBF5),
  clearInk: Color(0xFF1D5A7A),
);

final DialPalette _dark = themePalette(
  brightness: Brightness.dark,
  bg: Color(0xFF051228),
  surface: Color(0xFF071631),
  surface2: Color(0xFF0F2748),
  text: Color(0xFFEAF1FF),
  muted: Color(0xFFA9BBDD),
  accent: Color(0xFFDCE8FF),
  onAccent: Color(0xFF051228),
  clear: Color(0xFF0B2A3D),
  clearInk: Color(0xFFA8DDF0),
);

class BlueprintSkin extends Skin {
  const BlueprintSkin();
}
