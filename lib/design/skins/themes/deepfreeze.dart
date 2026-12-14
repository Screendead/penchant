import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

// Deep Freeze (light and dark): its palettes and its skin, whole in this file. The
// skin does nothing yet; README.md in lib/design/skins/ says what each hook
// is given.
final PenchantTheme deepfreezeTheme = PenchantTheme(
  id: 'deepfreeze',
  name: 'Deep Freeze',
  blurb: 'Blue ice, light or dark.',
  light: _light,
  dark: _dark,
  skin: const DeepFreezeSkin(),
);

final DialPalette _light = themePalette(
  brightness: Brightness.light,
  bg: Color(0xFFEEF5FA),
  surface: Color(0xFFFFFFFF),
  surface2: Color(0xFFDDEAF3),
  text: Color(0xFF0B2436),
  muted: Color(0xFF48606F),
  accent: Color(0xFF0F4C75),
  onAccent: Color(0xFFF2F9FD),
  clear: Color(0xFFDCEFF7),
  clearInk: Color(0xFF17607D),
);

final DialPalette _dark = themePalette(
  brightness: Brightness.dark,
  bg: Color(0xFF06121C),
  surface: Color(0xFF0A1A27),
  surface2: Color(0xFF132B3D),
  text: Color(0xFFE8F4FB),
  muted: Color(0xFF9DB8C9),
  accent: Color(0xFF9FDCF5),
  onAccent: Color(0xFF06121C),
  clear: Color(0xFF0E2A36),
  clearInk: Color(0xFFA8DFF0),
);

class DeepFreezeSkin extends Skin {
  const DeepFreezeSkin();
}
