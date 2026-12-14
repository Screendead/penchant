import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_skin.dart';
import 'package:tracker/design/themes.dart';

// Bloom (light only): a garden that grows. Its palette and skin are in
// lib/design/skin_art/bloom/.
const PenchantTheme bloomTheme = PenchantTheme(
  id: 'bloom',
  name: 'Bloom',
  blurb: 'A garden that grows: vines, buds that bloom, dappled light.',
  light: BloomPalette.light,
  skin: BloomSkin(),
);
