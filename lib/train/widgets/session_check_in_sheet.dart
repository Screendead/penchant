import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/train/widgets/session_heart_line.dart';
import 'package:tracker/train/widgets/train_words.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

/// What the after-session sheet collected. [effort] and [feltAfter] are
/// null for a skipped session.
class SessionCheckInAnswer {
  const SessionCheckInAnswer({
    required this.outcome,
    this.effort,
    this.feltAfter,
  });

  final SessionOutcome outcome;
  final int? effort;
  final Felt? feltAfter;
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

/// After a session: did it happen, how hard was it on Borg's 6 to 20, and
/// how he feels now. Writes nothing; the answer goes to [onSubmit].
class SessionCheckInSheet extends StatefulWidget {
  const SessionCheckInSheet({
    super.key,
    required this.plan,
    required this.onSubmit,
    required this.onClose,
    this.initialOutcome,
    this.session,
  });

  final SessionPlan plan;

  /// The scheduled session, when known: its heart rate from Health shows
  /// under the title once a matching workout exists.
  final ScheduledSession? session;

  /// Already picked on opening, as for a session the Watch says is finished.
  final SessionOutcome? initialOutcome;
  final ValueChanged<SessionCheckInAnswer> onSubmit;
  final VoidCallback onClose;

  static const String title = 'How did it go?';
  static const String outcomeLabel = 'The session';
  static const String effortLabel = 'How hard was it?';
  static const String effortHint = 'Slide to rate the whole session';
  static const String feltLabel = 'How do you feel now?';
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
    ScheduledSession? session,
  }) => showModalBottomSheet<SessionCheckInAnswer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => SessionCheckInSheet(
      plan: plan,
      initialOutcome: initialOutcome,
      session: session,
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

  bool get _happened =>
      _outcome == SessionOutcome.done || _outcome == SessionOutcome.partial;

  bool get _complete =>
      _outcome == SessionOutcome.skipped ||
      (_happened && _effort != null && _felt != null);

  void _submit() => widget.onSubmit(
    _happened
        ? SessionCheckInAnswer(
            outcome: _outcome!,
            effort: _effort,
            feltAfter: _felt,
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
          if (widget.session case final ScheduledSession session)
            PendingSessionHeart(session),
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

/// The morning after a session: how he feels against before it. Writes
/// nothing; the answer goes to [onSubmit].
class NextDayCheckSheet extends StatefulWidget {
  const NextDayCheckSheet({
    super.key,
    required this.sessionTitle,
    required this.onSubmit,
    required this.onClose,
  });

  /// Yesterday's session, as its plan names it.
  final String sessionTitle;
  final ValueChanged<Felt> onSubmit;
  final VoidCallback onClose;

  static const String title = 'How do you feel today?';
  static String subtitle(String sessionTitle) =>
      'Compared with before $sessionTitle.';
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
  static Future<Felt?> show(
    BuildContext context, {
    required String sessionTitle,
  }) => showModalBottomSheet<Felt>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => NextDayCheckSheet(
      sessionTitle: sessionTitle,
      onSubmit: (Felt f) => Navigator.of(context).pop(f),
      onClose: () => Navigator.of(context).pop(),
    ),
  );

  @override
  State<NextDayCheckSheet> createState() => _NextDayCheckSheetState();
}

class _NextDayCheckSheetState extends State<NextDayCheckSheet> {
  Felt? _felt;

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
          const SizedBox(height: DialSpace.xl),
          FilledButton(
            onPressed: _felt != null ? () => widget.onSubmit(_felt!) : null,
            child: const Text(NextDayCheckSheet.saveLabel),
          ),
        ],
      ),
    );
  }
}
