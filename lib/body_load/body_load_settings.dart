import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/body_load/body_load_preview.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/widgets/settings_card.dart';

abstract final class BodyLoadSettingsCopy {
  static const String label = 'What’s still in you';
  static const String body =
      'Today’s dial shows how much of the day’s caffeine and alcohol is still '
      'in your body, from the strength set on the habit.';
  static const String bed = 'Bed around';
}

/// Its card in Settings' Preview section: the switch, and while it is on,
/// the bedtime the readout looks ahead to.
List<Widget> bodyLoadPreviewRows(BuildContext context, WidgetRef ref) {
  final bool on = ref.watch(bodyLoadPreviewProvider);
  final int bed = ref.watch(bodyLoadBedProvider);
  Future<void> set(bool value) =>
      ref.read(bodyLoadPreviewProvider.notifier).set(value);
  Future<void> pickBed() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: bed ~/ 60, minute: bed % 60),
    );
    if (picked != null) {
      await ref
          .read(bodyLoadBedProvider.notifier)
          .set(picked.hour * 60 + picked.minute);
    }
  }

  return <Widget>[
    DialCard(
      top: DialSpace.s,
      children: <Widget>[
        MergeSemantics(
          child: CardRow(
            label: BodyLoadSettingsCopy.label,
            subtitle: BodyLoadSettingsCopy.body,
            onTap: () => set(!on),
            trailing: Switch.adaptive(
              value: on,
              activeTrackColor: Theme.of(context).colorScheme.primary,
              onChanged: set,
            ),
          ),
        ),
        if (on)
          CardRow(
            label: BodyLoadSettingsCopy.bed,
            value: Text(
              formatTime(
                DateTime(2000, 1, 1, bed ~/ 60, bed % 60),
                alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                  context,
                ),
              ),
            ),
            onTap: pickBed,
          ),
      ],
    ),
  ];
}
