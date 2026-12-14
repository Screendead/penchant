import 'package:tracker/design/skin_art/lava/lava_palette.dart';
import 'package:tracker/design/skin_art/lava/lava_skin.dart';
import 'package:tracker/design/themes.dart';

// Lava (dark only): obsidian and basalt with magma glowing through the
// cracks. Its palette and its skin's art are in lib/design/skin_art/lava/.
final PenchantTheme lavaTheme = PenchantTheme(
  id: 'lava',
  name: 'Lava',
  blurb: 'Basalt crust over molten rock.',
  dark: LavaPalette.dark,
  skin: const LavaSkin(),
);
