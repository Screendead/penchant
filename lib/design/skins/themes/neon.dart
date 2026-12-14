import 'package:tracker/design/skin_art/neon/neon_palette.dart';
import 'package:tracker/design/skin_art/neon/neon_skin.dart';
import 'package:tracker/design/themes.dart';

// Neon (dark only): a synthwave night. Its palette and its skin's art are in
// lib/design/skin_art/neon/.
final PenchantTheme neonTheme = PenchantTheme(
  id: 'neon',
  name: 'Neon',
  blurb: 'Synthwave after dark.',
  dark: NeonPalette.dark,
  skin: const NeonSkin(),
);
