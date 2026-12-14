import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

// Neon (dark only): its palette and its skin, whole in this file. The
// skin does nothing yet; README.md in lib/design/skins/ says what each hook
// is given.
final PenchantTheme neonTheme = PenchantTheme(
  id: 'neon',
  name: 'Neon',
  blurb: 'Synthwave after dark.',
  dark: _dark,
  skin: const NeonSkin(),
);

final DialPalette _dark = themePalette(
  brightness: Brightness.dark,
  bg: Color(0xFF0D0518),
  surface: Color(0xFF150A26),
  surface2: Color(0xFF24123D),
  text: Color(0xFFF6EBFF),
  muted: Color(0xFFB9A3D1),
  accent: Color(0xFFFF5FD2),
  onAccent: Color(0xFF1A0316),
  clear: Color(0xFF10203A),
  clearInk: Color(0xFF8FD8FF),
);

class NeonSkin extends Skin {
  const NeonSkin();
}
