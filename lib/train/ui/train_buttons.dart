import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/train/ui/train_motion.dart';
import 'package:tracker/design/skins/skin_shape.dart';

enum TrainButtonKind { filled, outline, quiet }

// Train's one button. Filled takes a hue (the phase's in the player, flare
// for Start) or, with none, the app's ink; outline is the second choice on a
// screen; quiet is a text action. It dips to 97 % while pressed
// (TrainMotion.press), grows with the text size, and wraps to two lines
// rather than clip.
class TrainButton extends StatefulWidget {
  const TrainButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = TrainButtonKind.filled,
    this.hue,
    this.icon,
    this.large = false,
    this.expand = true,
    this.danger = false,
    this.flush = false,
    this.maxLines = 2,
  });

  final String label;
  final VoidCallback? onPressed;
  final TrainButtonKind kind;
  final TrainHue? hue;
  // A TrainIcon or StrokeIcon; it takes the label's colour.
  final Widget? icon;
  // 60 pt for a screen's one main action; otherwise 48.
  final bool large;
  final bool expand;
  final bool danger;
  // A quiet button under a block of text: moved left by its own padding so
  // that its label starts where the text does.
  final bool flush;
  final int maxLines;

  @override
  State<TrainButton> createState() => _TrainButtonState();
}

class _TrainButtonState extends State<TrainButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final bool enabled = widget.onPressed != null;
    final TrainHue? hue = widget.hue;

    final (Color ground, Color ink, BorderSide edge) = switch (widget.kind) {
      TrainButtonKind.filled => (
        !enabled
            ? dial.surface2
            : widget.danger
            ? scheme.error
            : hue?.fill ?? scheme.primary,
        !enabled
            ? dial.muted
            : widget.danger
            ? scheme.onError
            : hue == null
            ? scheme.onPrimary
            : train.onFill,
        BorderSide.none,
      ),
      TrainButtonKind.outline => (
        scheme.surface.withValues(alpha: 0),
        !enabled
            ? dial.muted
            : widget.danger
            ? scheme.error
            : hue?.ink ?? scheme.onSurface,
        BorderSide(
          color: !enabled
              ? dial.line
              : widget.danger
              ? scheme.error
              : hue?.ink ?? scheme.outline,
          width: 1.5,
        ),
      ),
      TrainButtonKind.quiet => (
        scheme.surface.withValues(alpha: 0),
        !enabled
            ? dial.muted
            : widget.danger
            ? scheme.error
            : hue?.ink ?? scheme.onSurface,
        BorderSide.none,
      ),
    };

    final double height = widget.large ? 60 : 48;
    final TextStyle style = DialTypeScale.label.copyWith(
      color: ink,
      fontSize: widget.large ? 18 : 15,
      height: 1.2,
      fontWeight: FontWeight.w700,
    );
    final Widget content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (widget.icon != null) ...<Widget>[
          IconTheme.merge(
            data: IconThemeData(color: ink, size: widget.large ? 22 : 18),
            child: widget.icon!,
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            skinLabel(context, widget.label),
            style: style,
            textAlign: TextAlign.center,
            maxLines: widget.maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    final Widget button = AnimatedScale(
      scale: _down && !trainStill(context) ? 0.97 : 1,
      duration: TrainMotion.press,
      curve: DialMotion.enter,
      child: SkinChrome(
        part: switch (widget.kind) {
          TrainButtonKind.filled => SkinPart.trainFilled,
          TrainButtonKind.outline => SkinPart.trainOutline,
          TrainButtonKind.quiet => SkinPart.trainQuiet,
        },
        states: <WidgetState>{if (!enabled) WidgetState.disabled},
        child: Material(
          color: ground,
          shape: Skin.of(context).pill(edge),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: (bool down) => setState(() => _down = down),
            // The press is the label's colour, light, to the pill's own
            // shape: the theme's grey over a dark pill hid the label.
            customBorder: Skin.of(context).pill(),
            overlayColor: WidgetStatePropertyAll<Color>(
              skinInk(context, switch (widget.kind) {
                TrainButtonKind.filled => SkinPart.trainFilled,
                TrainButtonKind.outline => SkinPart.trainOutline,
                TrainButtonKind.quiet => SkinPart.trainQuiet,
              }, ink.withValues(alpha: 0.12)),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height, minWidth: height),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.kind == TrainButtonKind.quiet ? 12 : 22,
                  vertical: 10,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
    if (!widget.flush) {
      return button;
    }
    return Transform.translate(
      offset: Offset(
        Directionality.of(context) == TextDirection.rtl ? 12 : -12,
        0,
      ),
      child: button,
    );
  }
}

// A round icon button on Train's screens: 44 pt, surface with a line rim, or
// a hue's fill when [hue] is given. A smaller disc keeps a 44 pt target.
class TrainRoundButton extends StatelessWidget {
  const TrainRoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.hue,
    this.size = 44,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final TrainHue? hue;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final Color ink = hue == null
        ? theme.colorScheme.onSurface
        : TrainColors.of(context).onFill;
    final double target = math.max(size, 44);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onPressed,
          child: SizedBox.square(
            dimension: target,
            child: Center(
              child: Opacity(
                opacity: onPressed == null ? 0.35 : 1,
                child: SkinChrome(
                  part: SkinPart.circleButton,
                  states: <WidgetState>{
                    if (onPressed == null) WidgetState.disabled,
                  },
                  child: Material(
                    color: hue?.fill ?? theme.colorScheme.surfaceContainerLow,
                    shape: Skin.of(context).circle(
                      hue == null
                          ? BorderSide(color: dial.line)
                          : BorderSide.none,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onPressed,
                      child: SizedBox.square(
                        dimension: size,
                        child: Center(
                          child: IconTheme.merge(
                            data: IconThemeData(color: ink, size: size * 0.5),
                            child: icon,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
