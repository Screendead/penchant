import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/home/home_sheets.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The next-morning check: how the person feels the day after a session,
/// against how they felt before it. One answer covers the day; it decides
/// whether the plan carries on or eases back.
class NextDayCheckSheet extends StatefulWidget {
  const NextDayCheckSheet({super.key, required this.sessionTitle});

  /// The session asked about, as its plan names it.
  final String sessionTitle;

  static const String title = 'How do you feel today?';
  static String subtitle(String sessionTitle) =>
      'Compared with before $sessionTitle.';
  static const String sorenessNote =
      'Soreness only in the muscles you trained is normal, and counts as '
      'fine.';
  static const String saveLabel = 'Save';

  static const List<(Felt, String)> felts = <(Felt, String)>[
    (Felt.good, 'Good'),
    (Felt.fine, 'Fine'),
    (Felt.drained, 'Drained'),
    (Felt.worse, 'Worse'),
  ];

  static String detail(Felt felt) => switch (felt) {
    Felt.good => 'Fresh, ready for more.',
    Felt.fine => 'Back to how I felt before.',
    Felt.drained => 'More tired than I’d expect from it.',
    Felt.worse => 'More exhausted, foggy, unwell, or sore all over.',
  };

  static Future<Felt?> show(
    BuildContext context, {
    required String sessionTitle,
  }) => showTrainSheet<Felt>(
    context,
    NextDayCheckSheet(sessionTitle: sessionTitle),
  );

  @override
  State<NextDayCheckSheet> createState() => _NextDayCheckSheetState();
}

class _NextDayCheckSheetState extends State<NextDayCheckSheet> {
  Felt? _felt;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final Felt? felt = _felt;
    return TrainSheet(
      title: NextDayCheckSheet.title,
      children: <Widget>[
        Text(
          NextDayCheckSheet.subtitle(widget.sessionTitle),
          style: DialTypeScale.body.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: DialSpace.l),
        TrainChoiceChips<Felt>(
          options: NextDayCheckSheet.felts,
          selected: <Felt>{?felt},
          even: true,
          hue: switch (felt) {
            Felt.good || Felt.fine => train.done,
            Felt.drained => train.sun,
            Felt.worse => train.flare,
            null => null,
          },
          onTap: (Felt f) => setState(() => _felt = f),
        ),
        const SizedBox(height: DialSpace.s),
        // Holds two lines whatever the answer, so the sheet does not jump.
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: MediaQuery.textScalerOf(
              context,
            ).scale(DialTypeScale.bodyS.fontSize! * 1.5 * 2),
          ),
          child: AnimatedSwitcher(
            duration: trainDuration(context, TrainMotion.chipSelect),
            layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
              alignment: Alignment.topLeft,
              children: <Widget>[...previous, ?current],
            ),
            child: Text(
              felt == null
                  ? NextDayCheckSheet.sorenessNote
                  : felt == Felt.fine
                  ? '${NextDayCheckSheet.detail(felt)} '
                        '${NextDayCheckSheet.sorenessNote}'
                  : NextDayCheckSheet.detail(felt),
              key: ValueKey<Felt?>(felt),
              style: DialTypeScale.bodyS.copyWith(color: dial.muted),
            ),
          ),
        ),
        const SizedBox(height: DialSpace.l),
        TrainButton(
          label: NextDayCheckSheet.saveLabel,
          onPressed: felt == null
              ? null
              : () => Navigator.of(context).pop(felt),
        ),
      ],
    );
  }
}
