import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skin_art/terminal/terminal_art.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_glyphs.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// One thing the coach changed: its name, what it was (struck through) and
/// what it is now, on surface2. The chat, the debrief and Today all draw a
/// change with it.
///
/// The values sit at the row's end, up to most of its width, and go under
/// the name past 1.3 times the text size or when the row has [actions].
/// Undone, the change reads the other way: the new value is struck and the
/// old one stands again. [below] goes under the name and values (a hint, a
/// question to answer); [actions] are the row's own small buttons.
///
/// Under a square skin (Terminal) it is a status line: `[ ok ]` and the
/// name, the values as a diff, `[fail]` for a change not made, `[warn]` for
/// one an update would make ([mendable]).
class TrainChangeRow extends StatelessWidget {
  const TrainChangeRow({
    super.key,
    required this.what,
    this.was,
    this.now,
    this.undone = false,
    this.glyph = TrainGlyph.swap,
    this.glyphColor,
    this.quiet = false,
    this.below = const <Widget>[],
    this.actions = const <Widget>[],
    this.onTap,
    this.spoken,
    this.mendable = false,
  });

  final String what;
  final String? was;
  final String? now;
  final bool undone;
  final TrainGlyph glyph;

  /// The glyph's colour; muted when null.
  final Color? glyphColor;

  /// The name in the muted colour, for a change that was not made.
  final bool quiet;
  final List<Widget> below;
  final List<Widget> actions;

  /// Opens what was changed.
  final VoidCallback? onTap;

  /// [what] for a screen reader, where a mark in it would not be read.
  final String? spoken;

  /// Not made, but a newer build would make it.
  final bool mendable;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    final bool large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final bool under = large || actions.isNotEmpty;
    final bool stackActions = large && actions.isNotEmpty;
    final TextStyle strong = DialTypeScale.label.copyWith(
      fontSize: 14,
      height: 19 / 14,
      color: quiet ? dial.muted : scheme.onSurface,
    );
    final String? gone = undone ? now : was;
    final String? stands = undone ? was : now;
    final List<Widget> values = <Widget>[
      if (gone != null)
        Text(
          gone,
          style: DialTypeScale.bodyS.copyWith(
            color: dial.muted,
            decoration: TextDecoration.lineThrough,
            decorationColor: dial.muted,
          ),
        ),
      if (stands != null)
        Text(
          stands,
          style: strong.copyWith(
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
      if (undone)
        Text('Undone', style: DialTypeScale.bodyS.copyWith(color: dial.muted)),
    ];
    final String label = <String>[
      spoken ?? what,
      if (was != null) 'was $was',
      if (now != null) 'now $now',
      if (undone) 'undone',
    ].join(', ');
    if (skinSquare(context)) {
      return TermStatus(
        tag: undone
            ? TermTag.off
            : !quiet
            ? TermTag.ok
            : mendable
            ? TermTag.warn
            : TermTag.fail,
        text: undone ? '$what (undone)' : what,
        textColor: undone || (quiet && mendable) ? dial.muted : null,
        removed: gone,
        added: stands,
        semanticsLabel: label,
        below: below,
        actions: actions,
        onTap: onTap,
      );
    }
    final Widget name = Text(what, style: strong);
    final Widget said = Semantics(
      container: true,
      button: onTap != null,
      onTap: onTap,
      label: label,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) =>
            under || values.isEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  name,
                  if (values.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: values,
                      ),
                    ),
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(child: name),
                  const SizedBox(width: 8),
                  // The values keep their own width, up to most of the row;
                  // the name wraps in what is left.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: values,
                    ),
                  ),
                ],
              ),
      ),
    );
    return Material(
      color: dial.surface2,
      borderRadius: skinRadius(context, 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        child: Padding(
          padding: EdgeInsets.only(
            left: 12,
            right: actions.isEmpty || stackActions ? 12 : 4,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TrainIcon(
                  glyph,
                  size: 16,
                  color: glyphColor ?? dial.muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    top: 10,
                    bottom: stackActions ? 2 : 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      said,
                      ...below,
                      if (stackActions) Wrap(spacing: 4, children: actions),
                    ],
                  ),
                ),
              ),
              if (actions.isNotEmpty && !stackActions) ...actions,
              if (onTap != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    2,
                    13,
                    actions.isEmpty || stackActions ? 0 : 8,
                    0,
                  ),
                  child: StrokeIcon(
                    DialGlyph.right,
                    size: 16,
                    color: dial.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
