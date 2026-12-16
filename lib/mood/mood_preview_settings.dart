import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/mood/mood_health_settings.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_prompt_settings.dart';
import 'package:tracker/train/ghost/ghost_preview.dart';
import 'package:tracker/widgets/settings_card.dart';

abstract final class PreviewCopy {
  static const String section = 'Preview';
  static const String moodLabel = 'Mood';
  static const String moodBody =
      'Log how you feel on a wheel. Still being built, so it may change.';
  static const String foot =
      'Features you can try before they are finished. On this device only.';
}

/// Settings' Preview section: a switch per unfinished feature.
List<Widget> previewSettingsRows(BuildContext context, WidgetRef ref) {
  final bool on = ref.watch(moodPreviewProvider);
  Future<void> set(bool value) async {
    await ref.read(moodPreviewProvider.notifier).set(value);
    // With no random check-ins there is no baseline to compare moods with.
    if (value && context.mounted) await offerCheckIns(context, ref);
  }

  return <Widget>[
    const CardSectionLabel(PreviewCopy.section),
    DialCard(
      top: 0,
      children: <Widget>[
        MergeSemantics(
          child: CardRow(
            label: PreviewCopy.moodLabel,
            subtitle: PreviewCopy.moodBody,
            onTap: () => set(!on),
            trailing: Switch.adaptive(
              value: on,
              activeTrackColor: Theme.of(context).colorScheme.primary,
              onChanged: set,
            ),
          ),
        ),
        if (on) ...moodHealthRows(ref),
        MergeSemantics(
          child: CardRow(
            label: GhostPreview.label,
            subtitle: GhostPreview.body,
            onTap: () => ref
                .read(ghostPreviewProvider.notifier)
                .set(!ref.read(ghostPreviewProvider)),
            trailing: Switch.adaptive(
              value: ref.watch(ghostPreviewProvider),
              activeTrackColor: Theme.of(context).colorScheme.primary,
              onChanged: ref.read(ghostPreviewProvider.notifier).set,
            ),
          ),
        ),
      ],
    ),
    const CardFoot(PreviewCopy.foot),
    if (on) ...moodPromptSettingsRows(context, ref),
  ];
}
