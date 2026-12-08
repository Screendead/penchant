import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/train/widgets/train_words.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

/// What the after-session sheet collected. [effort] and [feltAfter] are
/// null for a skipped session; [redFlag] is the heart-and-breathing
/// question's answer (false when skipped, where it is not asked).
class SessionCheckInAnswer {
  const SessionCheckInAnswer({
    required this.outcome,
    this.effort,
    this.feltAfter,
    this.redFlag = false,
  });

  final SessionOutcome outcome;
  final int? effort;
  final Felt? feltAfter;
  final bool redFlag;
}

/// The warning shown the moment a red-flag question is answered yes, before
/// anything is saved.
class RedFlagNotice extends StatelessWidget {
  const RedFlagNotice({super.key});

  static const String title = 'Stop training and see a doctor';
  static const String body =
      'Those symptoms need a doctor’s assessment before any more exercise. '
      'Once you are symptom-free, go through Train’s safety questions again '
      'before the next session.';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(DialRadius.tile),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: StrokeIcon(
                  DialGlyph.alert,
                  size: 20,
                  color: scheme.onErrorContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: theme.textTheme.labelLarge!.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: theme.textTheme.bodySmall!.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle({
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: DialTypeScale.displayM.copyWith(fontSize: 20),
                ),
              ),
            ),
            SheetCloseButton(onPressed: onClose),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: DialSpace.l),
          child: Text(
            subtitle,
            style: theme.textTheme.bodyMedium!.copyWith(
              color: DialColors.of(context).muted,
            ),
          ),
        ),
      ],
    );
  }
}

const List<Choice<bool>> _noYes = <Choice<bool>>[
  Choice<bool>(false, 'No'),
  Choice<bool>(true, 'Yes'),
];

/// After a session: did it happen, how hard was it on Borg's 6 to 20, how
/// he feels now, and the heart-and-breathing question. Writes nothing; the
/// answer goes to [onSubmit].
class SessionCheckInSheet extends StatefulWidget {
  const SessionCheckInSheet({
    super.key,
    required this.plan,
    required this.onSubmit,
    required this.onClose,
    this.initialOutcome,
  });

  final SessionPlan plan;

  /// Already picked on opening, as for a session the Watch says is finished.
  final SessionOutcome? initialOutcome;
  final ValueChanged<SessionCheckInAnswer> onSubmit;
  final VoidCallback onClose;

  static const String title = 'How did it go?';
  static const String outcomeLabel = 'The session';
  static const String effortLabel = 'How hard was it?';
  static const String effortHint = 'Slide to rate the whole session';
  static const String feltLabel = 'How do you feel now?';
  static const String redFlagQuestion =
      'During or after it, did you have chest pain, palpitations, fainting or '
      'near-fainting, or breathlessness out of proportion to the effort?';
  static const String saveLabel = 'Save';

  static const List<Choice<SessionOutcome>> outcomes = <Choice<SessionOutcome>>[
    Choice<SessionOutcome>(SessionOutcome.done, 'Done'),
    Choice<SessionOutcome>(SessionOutcome.partial, 'Part of it'),
    Choice<SessionOutcome>(SessionOutcome.skipped, 'Skipped'),
  ];

  static const List<Choice<Felt>> felts = <Choice<Felt>>[
    Choice<Felt>(Felt.good, 'Good', detail: 'Better than before I started'),
    Choice<Felt>(Felt.fine, 'Fine', detail: 'Back to how I felt before'),
    Choice<Felt>(Felt.drained, 'Drained', detail: 'Not recovered yet'),
    Choice<Felt>(Felt.worse, 'Worse', detail: 'Unwell, or wiped out'),
  ];

  /// Shows the sheet and completes with the answer, or null if closed.
  static Future<SessionCheckInAnswer?> show(
    BuildContext context, {
    required SessionPlan plan,
    SessionOutcome? initialOutcome,
  }) => showModalBottomSheet<SessionCheckInAnswer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => SessionCheckInSheet(
      plan: plan,
      initialOutcome: initialOutcome,
      onSubmit: (SessionCheckInAnswer a) => Navigator.of(context).pop(a),
      onClose: () => Navigator.of(context).pop(),
    ),
  );

  @override
  State<SessionCheckInSheet> createState() => _SessionCheckInSheetState();
}

class _SessionCheckInSheetState extends State<SessionCheckInSheet> {
  late SessionOutcome? _outcome = widget.initialOutcome;
  int? _effort;
  Felt? _felt;
  bool? _redFlag;

  bool get _happened =>
      _outcome == SessionOutcome.done || _outcome == SessionOutcome.partial;

  bool get _complete =>
      _outcome == SessionOutcome.skipped ||
      (_happened && _effort != null && _felt != null && _redFlag != null);

  void _submit() => widget.onSubmit(
    _happened
        ? SessionCheckInAnswer(
            outcome: _outcome!,
            effort: _effort,
            feltAfter: _felt,
            redFlag: _redFlag!,
          )
        : SessionCheckInAnswer(outcome: _outcome!),
  );

  @override
  Widget build(BuildContext context) {
    final bool still = MediaQuery.disableAnimationsOf(context);
    return AmountSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SheetTitle(
            title: SessionCheckInSheet.title,
            subtitle: '${widget.plan.title} · ${widget.plan.minutes} min',
            onClose: widget.onClose,
          ),
          const QuestionLabel(SessionCheckInSheet.outcomeLabel),
          ChoiceBar<SessionOutcome>(
            choices: SessionCheckInSheet.outcomes,
            selected: _outcome,
            onChanged: (SessionOutcome o) => setState(() => _outcome = o),
          ),
          // The rest is asked only of a session that happened.
          AnimatedSwitcher(
            duration: still ? DialMotion.reducedFade : DialMotion.fadeThrough,
            child: !_happened
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(height: DialSpace.l),
                      const QuestionLabel(SessionCheckInSheet.effortLabel),
                      BorgSlider(
                        value: _effort,
                        onChanged: (int v) => setState(() => _effort = v),
                      ),
                      const SizedBox(height: DialSpace.l),
                      const QuestionLabel(SessionCheckInSheet.feltLabel),
                      ChoiceRows<Felt>(
                        choices: SessionCheckInSheet.felts,
                        selected: _felt,
                        onChanged: (Felt f) => setState(() => _felt = f),
                      ),
                      const SizedBox(height: DialSpace.l),
                      const QuestionLabel(
                        SessionCheckInSheet.redFlagQuestion,
                        strong: true,
                      ),
                      ChoiceBar<bool>(
                        choices: _noYes,
                        selected: _redFlag,
                        onChanged: (bool v) => setState(() => _redFlag = v),
                      ),
                      if (_redFlag ?? false) ...<Widget>[
                        const SizedBox(height: DialSpace.s),
                        const RedFlagNotice(),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: DialSpace.xl),
          FilledButton(
            onPressed: _complete ? _submit : null,
            child: const Text(SessionCheckInSheet.saveLabel),
          ),
        ],
      ),
    );
  }
}

/// Effort on Borg's 6 to 20: the rating big in Mono, Borg's words beside it,
/// and a slider under them. Nothing is rated until it is first moved.
class BorgSlider extends StatelessWidget {
  const BorgSlider({super.key, required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int> onChanged;

  static const int low = 6;
  static const int high = 20;
  // Where the thumb rests before a rating: Borg's "somewhat hard".
  static const int _rest = 13;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final int? value = this.value;
    final TextStyle ends = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
      fontSize: 12,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Text(
                value == null ? '–' : '$value',
                style: type.monoXL.copyWith(
                  color: value == null ? colors.muted : null,
                ),
              ),
              const SizedBox(width: DialSpace.s),
              Expanded(
                child: Text(
                  value == null
                      ? SessionCheckInSheet.effortHint
                      : borgWords(value),
                  style: value == null
                      ? theme.textTheme.bodyMedium!.copyWith(
                          color: colors.muted,
                        )
                      : theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
        Slider(
          value: (value ?? _rest).toDouble(),
          min: low.toDouble(),
          max: high.toDouble(),
          divisions: high - low,
          padding: const EdgeInsets.symmetric(vertical: DialSpace.xs),
          semanticFormatterCallback: (double v) =>
              '${v.round()} of 20, ${borgWords(v.round())}',
          onChanged: (double v) => onChanged(v.round()),
          // A tap where the thumb already rests is no change to the slider,
          // but it is a rating.
          onChangeEnd: (double v) => onChanged(v.round()),
        ),
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Flexible(child: Text('6 · ${borgWords(6)}', style: ends)),
              const SizedBox(width: DialSpace.s),
              Flexible(
                child: Text(
                  '${borgWords(20)} · 20',
                  style: ends,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What the next-day sheet collected.
typedef NextDayAnswer = ({Felt felt, bool redFlag});

/// The morning after a session: how he feels against before it, and the
/// heart-and-breathing question. Writes nothing; the answer goes to
/// [onSubmit].
class NextDayCheckSheet extends StatefulWidget {
  const NextDayCheckSheet({
    super.key,
    required this.sessionTitle,
    required this.onSubmit,
    required this.onClose,
  });

  /// Yesterday's session, as its plan names it.
  final String sessionTitle;
  final ValueChanged<NextDayAnswer> onSubmit;
  final VoidCallback onClose;

  static const String title = 'How do you feel today?';
  static String subtitle(String sessionTitle) =>
      'Compared with before $sessionTitle.';
  static const String redFlagQuestion =
      'Since the session, any chest pain, palpitations, fainting or '
      'near-fainting, or unusual breathlessness?';
  static const String sorenessNote =
      'Soreness only in the muscles you trained is normal, and counts as '
      'fine.';
  static const String saveLabel = 'Save';

  static const List<Choice<Felt>> felts = <Choice<Felt>>[
    Choice<Felt>(Felt.good, 'Good', detail: 'Fresh, ready for more'),
    Choice<Felt>(Felt.fine, 'Fine', detail: 'Back to how I felt before'),
    Choice<Felt>(
      Felt.drained,
      'Drained',
      detail: 'More tired than I’d expect from it',
    ),
    Choice<Felt>(
      Felt.worse,
      'Worse',
      detail: 'More exhausted, foggy, unwell, or sore all over',
    ),
  ];

  /// Shows the sheet and completes with the answer, or null if closed.
  static Future<NextDayAnswer?> show(
    BuildContext context, {
    required String sessionTitle,
  }) => showModalBottomSheet<NextDayAnswer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => NextDayCheckSheet(
      sessionTitle: sessionTitle,
      onSubmit: (NextDayAnswer a) => Navigator.of(context).pop(a),
      onClose: () => Navigator.of(context).pop(),
    ),
  );

  @override
  State<NextDayCheckSheet> createState() => _NextDayCheckSheetState();
}

class _NextDayCheckSheetState extends State<NextDayCheckSheet> {
  Felt? _felt;
  bool? _redFlag;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return AmountSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SheetTitle(
            title: NextDayCheckSheet.title,
            subtitle: NextDayCheckSheet.subtitle(widget.sessionTitle),
            onClose: widget.onClose,
          ),
          ChoiceRows<Felt>(
            choices: NextDayCheckSheet.felts,
            selected: _felt,
            onChanged: (Felt f) => setState(() => _felt = f),
          ),
          Padding(
            padding: const EdgeInsets.only(top: DialSpace.xs),
            child: Text(
              NextDayCheckSheet.sorenessNote,
              style: theme.textTheme.bodySmall!.copyWith(
                color: DialColors.of(context).muted,
              ),
            ),
          ),
          const SizedBox(height: DialSpace.l),
          const QuestionLabel(NextDayCheckSheet.redFlagQuestion, strong: true),
          ChoiceBar<bool>(
            choices: _noYes,
            selected: _redFlag,
            onChanged: (bool v) => setState(() => _redFlag = v),
          ),
          if (_redFlag ?? false) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            const RedFlagNotice(),
          ],
          const SizedBox(height: DialSpace.xl),
          FilledButton(
            onPressed: _felt != null && _redFlag != null
                ? () => widget.onSubmit((felt: _felt!, redFlag: _redFlag!))
                : null,
            child: const Text(NextDayCheckSheet.saveLabel),
          ),
        ],
      ),
    );
  }
}
