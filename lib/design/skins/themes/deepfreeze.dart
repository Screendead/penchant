import 'package:tracker/design/skin_art/deepfreeze/deepfreeze_skin.dart';
import 'package:tracker/design/skin_art/deepfreeze/palette.dart';
import 'package:tracker/design/themes.dart';

// Deep Freeze (light and dark): frost-white and glacier blue by day, polar
// night with ice-blue glow by night. Its palettes and skin are in
// lib/design/skin_art/deepfreeze/.
final PenchantTheme deepfreezeTheme = PenchantTheme(
  id: 'deepfreeze',
  name: 'Deep Freeze',
  blurb: 'Glacial ice, light or dark.',
  light: DeepFreezePalette.light,
  dark: DeepFreezePalette.dark,
  skin: const DeepFreezeSkin(),
);
