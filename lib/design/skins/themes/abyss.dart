import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_skin.dart';
import 'package:tracker/design/themes.dart';

// Abyss (dark only): the deep sea at night. Its palette and skin are in
// lib/design/skin_art/abyss/.
const PenchantTheme abyssTheme = PenchantTheme(
  id: 'abyss',
  name: 'Abyss',
  blurb: 'The deep sea, lit from within.',
  dark: AbyssPalette.dark,
  trainDark: AbyssPalette.train,
  skin: AbyssSkin(),
);
