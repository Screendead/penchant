import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';

// THEME=<id> renders a render test under that theme, with main.dart's
// SkinHost (a skinned theme offers dark only: read its -dark stills). Unset,
// the theme is Paper and the tree is as it always was.
const String _themeId = String.fromEnvironment('THEME');

final PenchantTheme renderTheme = PenchantTheme.byId(_themeId);

Widget renderSkinned(BuildContext context, Widget? child) =>
    _themeId.isEmpty ? child! : SkinHost(child: child!);
