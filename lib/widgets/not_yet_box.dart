import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// A section with nothing to say yet: an outlined box, not a card, so it
/// never reads as a finding. [progress], 0 to 1, draws a meter under it.
/// [art] heads it with that drawing over [wash].
class NotYetBox extends StatelessWidget {
  const NotYetBox(
    this.title, {
    super.key,
    required this.body,
    this.progress,
    this.art,
    this.wash,
  }) : assert(art == null || wash != null);

  final String title;
  final String body;
  final double? progress;
  final InkArt? art;
  final Color? wash;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final double? progress = this.progress;
    final InkArt? art = this.art;
    // At large text the drawing gives the words the room.
    final bool large = MediaQuery.textScalerOf(context).scale(16) > 24;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: skinRadius(context, DialRadius.card),
        border: Border.all(color: scheme.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (art != null) ...<Widget>[
              InkArtView(art, size: large ? 64 : 80, wash: wash!),
              const SizedBox(height: DialSpace.s),
            ],
            Text(
              title,
              style: DialTypeScale.bodyL.copyWith(color: scheme.onSurface),
            ),
            const SizedBox(height: DialSpace.xxs),
            Text(
              body,
              style: DialTypeScale.bodyS.copyWith(color: colors.muted),
            ),
            if (progress != null)
              Padding(
                padding: const EdgeInsets.only(top: DialSpace.xs),
                child: SkinProgress(
                  value: progress.clamp(0.0, 1.0),
                  semanticsLabel: title,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(DialRadius.pill),
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      minHeight: 8,
                      color: scheme.primary,
                      backgroundColor: colors.surface2,
                      semanticsLabel: title,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
