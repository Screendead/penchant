import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/blueprint_skin.dart';
import 'package:tracker/design/themes.dart';

// Blueprint: an engineer's drawing. Dark is a cyanotype, white line work on
// Prussian blue; light is drafting paper, graphite and blue pencil on a
// blue-grey grid. Its palettes and skin are in lib/design/skin_art/blueprint/.
final PenchantTheme blueprintTheme = PenchantTheme(
  id: 'blueprint',
  name: 'Blueprint',
  blurb: 'White lines on blue, or pencil on paper.',
  light: blueprintLight,
  dark: blueprintDark,
  trainLight: blueprintTrainLight,
  trainDark: blueprintTrainDark,
  skin: const BlueprintSkin(),
);
