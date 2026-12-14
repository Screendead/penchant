import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/train/ui/train_buttons.dart';

// Train's one card: surface with a line rim (and the card shadow in light),
// or, with [hue], that hue's wash with no rim. Everything boxed on a Train
// screen is this card; nothing nests a card in a card.
class TrainCard extends StatelessWidget {
  const TrainCard({
    super.key,
    required this.child,
    this.hue,
    this.padding = const EdgeInsets.all(DialSpace.l),
    this.onTap,
  });

  final Widget child;
  final TrainHue? hue;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final BorderRadius radius = BorderRadius.circular(DialRadius.card);
    return SkinChrome(
      part: SkinPart.card,
      radius: DialRadius.card,
      onTap: true,
      fill: hue?.wash ?? theme.colorScheme.surfaceContainerLow,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: hue == null
              ? DialShadows.card(theme.brightness)
              : const <BoxShadow>[],
        ),
        child: Material(
          color: hue?.wash ?? theme.colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: hue == null ? BorderSide(color: dial.line) : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

// The small capitals above a group ("THIS WEEK"), with an optional trailing
// action or count.
class TrainSectionLabel extends StatelessWidget {
  const TrainSectionLabel(this.text, {super.key, this.trailing, this.color});

  final String text;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, DialSpace.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              text.toUpperCase(),
              style: TrainTypeScale.eyebrow.copyWith(
                color: color ?? DialColors.of(context).muted,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

// Train's one notice: a line or two that states something and may offer one
// action (eased today, offline, the Watch is not connected). A tile of
// surface2, of a hue's wash, or of the danger container; never a card.
class TrainNotice extends StatelessWidget {
  const TrainNotice({
    super.key,
    required this.title,
    this.body,
    this.icon,
    this.hue,
    this.danger = false,
    this.action,
    this.onAction,
  });

  final String title;
  final String? body;
  final Widget? icon;
  final TrainHue? hue;
  final bool danger;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors dial = DialColors.of(context);
    final Color ground = danger
        ? scheme.errorContainer
        : hue?.wash ?? dial.surface2;
    final Color accent = danger ? scheme.error : hue?.ink ?? scheme.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(DialRadius.tile),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: IconTheme.merge(
                  data: IconThemeData(color: accent, size: 20),
                  child: icon!,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: DialTypeScale.label.copyWith(
                      color: scheme.onSurface,
                      fontSize: 14,
                      height: 20 / 14,
                    ),
                  ),
                  if (body != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        body!,
                        style: DialTypeScale.bodyS.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  if (action != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: InkWell(
                        onTap: onAction,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            action!,
                            style: DialTypeScale.label.copyWith(
                              color: accent,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                              decorationColor: accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// A place with nothing in it yet: its drawing, what is missing, how it fills,
// and the one action that fills it, centred on the page ground. Never a card
// or a notice, so it reads as the page and not as a message on it.
class TrainEmpty extends StatelessWidget {
  const TrainEmpty({
    super.key,
    required this.art,
    required this.title,
    required this.body,
    this.hue,
    this.action,
    this.onAction,
  });

  final InkArt art;
  final String title;
  final String body;
  // The place's hue, washed under the drawing in InkArtStyle.wash.
  final TrainHue? hue;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    // At large text the drawing gives the words the room.
    final bool large = MediaQuery.textScalerOf(context).scale(16) > 24;
    final String? action = this.action;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DialSpace.xs,
        DialSpace.xl,
        DialSpace.xs,
        DialSpace.l,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            children: <Widget>[
              InkArtView(art, size: large ? 84 : 112, wash: hue?.wash),
              const SizedBox(height: DialSpace.l),
              Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: DialTypeScale.displayM.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                body,
                textAlign: TextAlign.center,
                style: DialTypeScale.body.copyWith(color: dial.muted),
              ),
              if (action != null) ...<Widget>[
                const SizedBox(height: DialSpace.l),
                TrainButton(
                  label: action,
                  onPressed: onAction,
                  kind: TrainButtonKind.outline,
                  expand: false,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// One thing waiting on an answer, as a row of the inbox card: a round mark
// in its hue, what it is, a line of detail, and the word of the one action.
// The whole row is the button. With no action word it is a row that opens
// something (settings).
class TrainInboxRow extends StatelessWidget {
  const TrainInboxRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.action,
    this.detail,
    this.hue,
  });

  final Widget icon;
  final String title;
  final String? detail;
  final String? action;
  final VoidCallback? onTap;
  final TrainHue? hue;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors dial = DialColors.of(context);
    // Past 1.3 times the text size the action's word goes under the text,
    // which then has the row's width.
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    // Past twice the text size the disc gives its width to the text, which
    // would otherwise break inside words at 320 pt.
    final bool bare = MediaQuery.textScalerOf(context).scale(1) > 2;
    final Widget word = Text(
      action ?? '',
      style: DialTypeScale.label.copyWith(
        color: scheme.onSurface,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
    return SkinChrome(
      part: SkinPart.row,
      radius: 0,
      onTap: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DialSpace.m,
            vertical: 12,
          ),
          child: Row(
            children: <Widget>[
              if (!bare) ...<Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: hue?.wash ?? dial.surface2,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: 40,
                    child: Center(
                      child: IconTheme.merge(
                        data: IconThemeData(
                          color: hue?.ink ?? scheme.onSurface,
                          size: 20,
                        ),
                        child: icon,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: DialTypeScale.label.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail!,
                        style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                      ),
                    if (stacked && action != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: word,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (!stacked && action != null) word,
              const SizedBox(width: 2),
              StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
            ],
          ),
        ),
      ),
    );
  }
}

// Rows of a card with a hairline between them, inset to the text.
class TrainRows extends StatelessWidget {
  const TrainRows({super.key, required this.children, this.inset = 68});

  final List<Widget> children;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final Color line = DialColors.of(context).line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < children.length; i++) ...<Widget>[
          if (i > 0)
            Padding(
              padding: EdgeInsets.only(left: inset),
              child: SizedBox(height: 1, child: ColoredBox(color: line)),
            ),
          children[i],
        ],
      ],
    );
  }
}
