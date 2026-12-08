import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/gate.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/widgets/settings_card.dart';

/// One question of the safety screen. A yes/no question answers with a
/// `bool`; a frequency-and-severity one (the DSQ-PEM items) with
/// `({int frequency, int severity})`, each 0 to 4 on the gate's own labels,
/// sent once both are picked.
class GateQuestionCard extends StatefulWidget {
  const GateQuestionCard({
    super.key,
    required this.question,
    required this.answer,
    required this.onAnswer,
    this.number,
    this.of,
    this.yesLabel = 'Yes',
    this.noLabel = 'No',
  });

  final GateQuestion question;
  final Object? answer;
  final ValueChanged<Object> onAnswer;

  /// "Question [number] of [of]" above the question, when both are given.
  final int? number;
  final int? of;

  /// For a question whose two answers are not yes and no in so many words.
  final String yesLabel;
  final String noLabel;

  @override
  State<GateQuestionCard> createState() => _GateQuestionCardState();
}

class _GateQuestionCardState extends State<GateQuestionCard> {
  int? _frequency;
  int? _severity;

  @override
  void initState() {
    super.initState();
    _adopt();
  }

  @override
  void didUpdateWidget(GateQuestionCard old) {
    super.didUpdateWidget(old);
    if (old.question.id != widget.question.id) {
      _frequency = null;
      _severity = null;
    }
    _adopt();
  }

  void _adopt() {
    if (widget.answer case (
      frequency: final int frequency,
      severity: final int severity,
    )) {
      _frequency = frequency;
      _severity = severity;
    }
  }

  void _pick({int? frequency, int? severity}) {
    setState(() {
      _frequency = frequency ?? _frequency;
      _severity = severity ?? _severity;
    });
    if (_frequency != null && _severity != null) {
      widget.onAnswer((frequency: _frequency!, severity: _severity!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final GateQuestion q = widget.question;
    final Object? answer = widget.answer;

    return DialCard(
      top: 0,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.number != null && widget.of != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: DialSpace.xs),
                  child: Text(
                    'Question ${widget.number} of ${widget.of}',
                    style: theme.textTheme.labelMedium!.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ),
              Semantics(
                header: true,
                child: Text(
                  q.text,
                  style: DialTypeScale.displayM.copyWith(
                    fontSize: 20,
                    height: 26 / 20,
                  ),
                ),
              ),
              if (q.detail case final String detail)
                Padding(
                  padding: const EdgeInsets.only(top: DialSpace.xs),
                  child: Text(
                    detail,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ),
              const SizedBox(height: DialSpace.l),
              switch (q.kind) {
                GateAnswerKind.yesNo => ChoiceBar<bool>(
                  choices: <Choice<bool>>[
                    Choice<bool>(false, widget.noLabel),
                    Choice<bool>(true, widget.yesLabel),
                  ],
                  selected: answer is bool ? answer : null,
                  onChanged: widget.onAnswer,
                ),
                GateAnswerKind.choice => ChoiceRows<int>(
                  choices: <Choice<int>>[
                    for (int i = 0; i < q.choices.length; i++)
                      Choice<int>(i, q.choices[i]),
                  ],
                  selected: answer is int ? answer : null,
                  onChanged: widget.onAnswer,
                ),
                GateAnswerKind.frequencySeverity => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const QuestionLabel(gateFrequencyQuestion),
                    ChoiceRows<int>(
                      choices: <Choice<int>>[
                        for (int i = 0; i < gateFrequencyLabels.length; i++)
                          Choice<int>(i, gateFrequencyLabels[i], figure: '$i'),
                      ],
                      selected: _frequency,
                      onChanged: (int v) => _pick(frequency: v),
                    ),
                    const SizedBox(height: DialSpace.l),
                    const QuestionLabel(gateSeverityQuestion),
                    ChoiceRows<int>(
                      choices: <Choice<int>>[
                        for (int i = 0; i < gateSeverityLabels.length; i++)
                          Choice<int>(i, gateSeverityLabels[i], figure: '$i'),
                      ],
                      selected: _severity,
                      onChanged: (int v) => _pick(severity: v),
                    ),
                  ],
                ),
              },
            ],
          ),
        ),
      ],
    );
  }
}

/// What the safety screen concluded: see a doctor first, pacing, wait some
/// days, or clear to start. [action] is the page's button for what comes
/// next.
class GateResultCard extends StatelessWidget {
  const GateResultCard({super.key, required this.result, this.action});

  final GateResult result;
  final Widget? action;

  static const String doctorTitle = 'See a doctor first';
  static const String doctorBody =
      'Something in your answers needs a doctor’s assessment before you '
      'train. This is not a diagnosis, and it may turn out to be nothing. '
      'But it is the line the medical guidance draws, and Train will not '
      'set you a programme until a doctor has looked.';
  static const String doctorMeanwhile =
      'Until then, keep to everyday movement that feels light: easy enough '
      'to hold a full conversation. No structured training.';
  static const String doctorAfter =
      'When a doctor has assessed you since these symptoms and cleared you '
      'to exercise, come back and say so here.';

  static const String pacingTitle = 'Start with pacing';
  static const String pacingBody =
      'Your answers suggest that effort can leave you worse afterwards. '
      'When that happens, a programme that steps up week by week is the '
      'wrong tool, so Train will not use one.';
  static const List<String> pacingPoints = <String>[
    'Light activity each day, stopping before symptoms appear.',
    'No intervals and no fixed weekly increases.',
    'A note the next day of how you feel; that alone decides what comes '
        'next.',
    'The same questions again every 4 weeks.',
  ];
  static const String pacingDoctor =
      'It is worth telling your GP about this too.';

  static String waitTitle(int days) =>
      'Wait $days ${pluralWord(days, one: 'day', other: 'days')}';
  static const String waitBody =
      'You have had symptoms in the last week. Training starts after 7 days '
      'free of them. If one comes back, answer these questions again: a new '
      'symptom starts the 7 days over.';

  static const String normalTitle = 'Clear to start';
  static const String normalBody =
      'Nothing in your answers stands in the way. The first weeks are '
      'gentle on purpose, and each week opens only after a clean one '
      'before it.';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors colors = DialColors.of(context);
    final bool doctor = result.outcome == GateOutcome.seeDoctor;
    final bool pacing = result.outcome == GateOutcome.pacing;
    final bool wait = !doctor && !pacing && result.waitDays > 0;

    final String title = doctor
        ? doctorTitle
        : pacing
        ? pacingTitle
        : wait
        ? waitTitle(result.waitDays)
        : normalTitle;
    final String body = doctor
        ? doctorBody
        : pacing
        ? pacingBody
        : wait
        ? waitBody
        : normalBody;
    final TextStyle copy = theme.textTheme.bodyMedium!;

    return DialCard(
      top: 0,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _Badge(
                  glyph: doctor
                      ? DialGlyph.alert
                      : pacing
                      ? DialGlyph.shield
                      : wait
                      ? DialGlyph.habits
                      : DialGlyph.check,
                  fill: doctor ? scheme.errorContainer : colors.surface2,
                  ink: doctor ? scheme.onErrorContainer : scheme.onSurface,
                ),
              ),
              const SizedBox(height: DialSpace.s),
              Semantics(
                header: true,
                child: Text(title, style: DialType.of(context).displayL),
              ),
              const SizedBox(height: DialSpace.xs),
              Text(body, style: copy),
              if (result.reasons.isNotEmpty) ...<Widget>[
                const SizedBox(height: DialSpace.m),
                const QuestionLabel('From your answers'),
                _Points(result.reasons),
              ],
              if (pacing) ...<Widget>[
                const SizedBox(height: DialSpace.m),
                const QuestionLabel('What pacing means'),
                const _Points(pacingPoints),
                const SizedBox(height: DialSpace.s),
                Text(pacingDoctor, style: copy),
              ],
              if (doctor) ...<Widget>[
                const SizedBox(height: DialSpace.m),
                Text(doctorMeanwhile, style: copy),
                const SizedBox(height: DialSpace.s),
                Text(doctorAfter, style: copy.copyWith(color: colors.muted)),
              ],
              if (action != null) ...<Widget>[
                const SizedBox(height: DialSpace.l),
                action!,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.glyph, required this.fill, required this.ink});

  final DialGlyph glyph;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: StrokeIcon(glyph, size: 24, color: ink),
    ),
  );
}

class _Points extends StatelessWidget {
  const _Points(this.points);

  final List<String> points;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextStyle copy = theme.textTheme.bodyMedium!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < points.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Level with the first line's middle.
                Padding(
                  padding: EdgeInsets.only(
                    top:
                        MediaQuery.textScalerOf(
                              context,
                            ).scale(copy.fontSize! * copy.height!) /
                            2 -
                        2,
                    right: 10,
                  ),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                Expanded(child: Text(points[i], style: copy)),
              ],
            ),
          ),
      ],
    );
  }
}
