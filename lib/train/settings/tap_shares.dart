import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/bead_painter.dart';

/// Whether the coach sees each tap of a habit, a switch a habit
/// (docs/fitness/one-event.md, "Asked once").
class TapShares extends StatelessWidget {
  const TapShares({
    super.key,
    required this.habits,
    required this.marks,
    required this.unshared,
    required this.onChanged,
  });

  /// The habits a food counts as, or was once kept back for.
  final List<Vice> habits;
  final Map<String, HabitMark> marks;
  final Set<String> unshared;

  /// Null while the coach's state cannot be changed.
  final void Function(Vice habit, bool on)? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      const TrainSectionLabel(TrainSettingsPage.tapsLabel),
      if (habits.isNotEmpty)
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            inset: 16,
            children: <Widget>[
              for (final Vice v in habits)
                TrainSwitchRow(
                  title: v.name,
                  leading: switch (marks[v.id]) {
                    final HabitMark m => HabitPip(mark: m, size: 12),
                    null => null,
                  },
                  value: !unshared.contains(v.id),
                  onChanged: onChanged == null
                      ? null
                      : (bool on) => onChanged!(v, on),
                ),
            ],
          ),
        )
      else
        const TrainNotice(title: TrainSettingsPage.tapsNone),
      const SettingsFoot(TrainSettingsPage.tapsFoot),
    ],
  );
}
