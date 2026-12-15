import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

// Shapes as the theme's skin wants them (Skin.corner). Under a skin that
// keeps the app's corners each returns the very shape the app used, so
// Paper's tree is unchanged; under one that squares them, a square.

extension SkinShapes on Skin {
  /// True where this skin draws every corner square.
  bool get square => corner(DialRadius.card) == 0;

  BorderRadius radius(double r) => BorderRadius.circular(corner(r));

  /// Only the top corners rounded (a sheet).
  BorderRadius top(double r) =>
      BorderRadius.vertical(top: Radius.circular(corner(r)));

  /// A pill (StadiumBorder), or the skin's own corners.
  OutlinedBorder pill([BorderSide side = BorderSide.none]) =>
      square ? RoundedRectangleBorder(side: side) : StadiumBorder(side: side);

  /// A circle (CircleBorder), or a square under a skin with no curves.
  OutlinedBorder circle([BorderSide side = BorderSide.none]) =>
      square ? RoundedRectangleBorder(side: side) : CircleBorder(side: side);

  /// A disc's BoxShape: a circle, or a square under a skin with no curves.
  BoxShape get disc => square ? BoxShape.rectangle : BoxShape.circle;

  RoundedRectangleBorder rounded(
    double r, [
    BorderSide side = BorderSide.none,
  ]) => RoundedRectangleBorder(borderRadius: radius(r), side: side);
}

/// The radius [r] takes in the theme on screen.
double skinCorner(BuildContext context, double r) => Skin.of(context).corner(r);

/// BorderRadius.circular(r) in the theme on screen.
BorderRadius skinRadius(BuildContext context, double r) =>
    Skin.of(context).radius(r);

/// True where the theme on screen draws every corner square.
bool skinSquare(BuildContext context) => Skin.of(context).square;

/// A progress bar in the theme's own idiom: [child] (the app's bar) unless
/// the skin draws its own (Skin.progress), so Paper's tree is the child.
class SkinProgress extends StatelessWidget {
  const SkinProgress({
    super.key,
    required this.value,
    required this.child,
    this.color,
    this.semanticsLabel,
  });

  final double? value;
  final Widget child;
  final Color? color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) =>
      Skin.of(context).progress(
        context,
        value,
        color: color,
        semanticsLabel: semanticsLabel,
      ) ??
      child;
}
