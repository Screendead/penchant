import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// What Train's intake card asks for, if anything.
enum IntakeCardState { start, resume, reask }

IntakeCardState? intakeCardState(IntakeState s, DateTime now) {
  if (s.finishedAt == null) {
    return s.answers.isEmpty ? IntakeCardState.start : IntakeCardState.resume;
  }
  return s.reaskDue(now) || s.staleIds.isNotEmpty
      ? IntakeCardState.reask
      : null;
}

/// The card that starts the intake, picks it up again, or asks the "where
/// you are now" questions when they are due. Opens [IntakeMode.full] for
/// the first two and [IntakeMode.reask] for the last through [onOpen].
class IntakeCard extends StatelessWidget {
  const IntakeCard({
    super.key,
    required this.state,
    required this.intake,
    required this.onOpen,
  });

  final IntakeCardState state;
  final IntakeState intake;
  final ValueChanged<IntakeMode> onOpen;

  static const String startTitle = 'Brief your coach';
  static const String startBody =
      'About 100 questions, 15 minutes: your goals, body, food, sleep, time '
      'and kit, and how hard to push you. Skip anything. Your coach plans '
      'from the answers.';
  static const String start = 'Start';
  static const String resumeTitle = 'Finish briefing your coach';
  static const String resume = 'Carry on';
  static const String reaskTitle = 'Where you are now: 5 minutes';
  static const String reaskBody =
      'Eight weeks since you last said. Fresh numbers for your weight, '
      'tests, sleep and stress, so your coach plans from today, not from '
      'then.';
  static const String reask = 'Update';

  static String resumeBody(int answered, int of) =>
      '$answered of $of answered. It picks up where you stopped.';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialType type = DialType.of(context);
    final List<IntakeQuestion> asked = askedIn(IntakeMode.full, intake);
    final int of = asked.length;
    final int answered = asked
        .where((IntakeQuestion q) => given(intake.answers[q.id]))
        .length;
    final (
      String title,
      String body,
      String action,
      IntakeMode mode,
    ) = switch (state) {
      IntakeCardState.start => (startTitle, startBody, start, IntakeMode.full),
      IntakeCardState.resume => (
        resumeTitle,
        resumeBody(answered, of),
        resume,
        IntakeMode.full,
      ),
      IntakeCardState.reask => (reaskTitle, reaskBody, reask, IntakeMode.reask),
    };
    return DialCard(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: StrokeIcon(
                      DialGlyph.pencil,
                      size: MediaQuery.textScalerOf(
                        context,
                      ).scale(20).clamp(20, 30),
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: DialSpace.xs),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: type.displayM.copyWith(
                          fontSize: 20,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DialSpace.xs),
              Text(body, style: theme.textTheme.bodyMedium),
              if (state == IntakeCardState.resume && of > 0) ...<Widget>[
                const SizedBox(height: DialSpace.s),
                SkinProgress(
                  value: answered / of,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(DialRadius.pill),
                    child: LinearProgressIndicator(
                      value: answered / of,
                      minHeight: 4,
                      backgroundColor: DialColors.of(context).line,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: DialSpace.m),
              FilledButton(
                onPressed: () => onOpen(mode),
                child: ButtonWords(action),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
