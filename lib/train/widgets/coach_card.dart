import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart' show claudeNeedsEmail;
import 'package:tracker/claude/claude_working.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Whether the coach can be asked from here.
enum CoachReach {
  ready,

  /// A guest or an unverified email: Claude refuses them.
  needsEmail,
  offline,
}

/// "This week, from your coach": the last note, or what one would say, with
/// the two ways to ask. Nothing is sent until a button is tapped.
class CoachCard extends StatelessWidget {
  const CoachCard({
    super.key,
    required this.reach,
    required this.today,
    required this.onReview,
    required this.onAsk,
    this.note,
    this.resultTag,
    this.onAccount,
    this.coachRunsPlan = false,
  });

  final CoachReach reach;
  final DateTime today;
  final CoachNote? note;

  /// Where the working screen resolves into the note.
  final Object? resultTag;

  /// With the tapped button's context, for the working screen to grow from.
  final ValueChanged<BuildContext> onReview;
  final ValueChanged<BuildContext> onAsk;
  final VoidCallback? onAccount;

  /// "Let the coach run my plan" is on: the plan is the coach's, not the
  /// table programme's.
  final bool coachRunsPlan;

  static const String section = 'Your coach';
  static const String title = 'This week, from your coach';
  static const String empty =
      'A short note on your last two weeks: what went well, what to watch, '
      'and one thing to focus on next.';
  static const String review = 'Review my week';
  static const String ask = 'Ask your coach';
  static const String wentWell = 'Went well';
  static const String watch = 'Watch';
  static const String focus = 'This week’s focus';
  static const String meal = 'The meal';
  static const String offline =
      'You’re offline. Your coach needs a connection.';
  static const String foot =
      'Claude writes this from your plan and logs when you tap. Your plan '
      'decides what comes next; this only suggests.';
  static const String footHealth =
      'Claude wrote this from your plan, your logs and Health’s weekly '
      'figures. Your plan decides what comes next; this only suggests.';
  static const String footRuns =
      'Claude writes this from your plan and logs when you tap. Your coach '
      'runs your plan in the chat; this note changes nothing.';
  static const String footRunsHealth =
      'Claude wrote this from your plan, your logs and Health’s weekly '
      'figures. Your coach runs your plan in the chat; this note changes '
      'nothing.';
  static const String account = 'Account settings';

  static String written(DateTime at, DateTime today) {
    final int ago = daysBetween(at, today);
    if (ago <= 1) return 'Written ${dayWord(at, today).toLowerCase()}';
    if (ago < 7) return 'Written on ${dayWord(at, today)}';
    return 'Written ${formatShortDay(at)}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    final CoachNote? note = this.note;
    final Widget body = note == null
        ? Text(empty, style: theme.textTheme.bodyMedium)
        : _NoteBody(note: note);
    final bool ready = reach == CoachReach.ready;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const CardSectionLabel(section),
        DialCard(
          top: 0,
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
                            style: DialType.of(
                              context,
                            ).displayM.copyWith(fontSize: 20, height: 1.2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(written(note.writtenAt, today), style: quiet),
                    ),
                  const SizedBox(height: DialSpace.s),
                  if (resultTag case final Object tag)
                    ClaudeWorkingResult(tag: tag, child: body)
                  else
                    body,
                  const SizedBox(height: DialSpace.m),
                  if (reach == CoachReach.needsEmail) ...<Widget>[
                    Text(claudeNeedsEmail, style: quiet),
                    const SizedBox(height: DialSpace.xs),
                    OutlinedButton(
                      onPressed: onAccount,
                      child: const ButtonWords(account),
                    ),
                  ] else ...<Widget>[
                    Builder(
                      builder: (BuildContext context) => FilledButton(
                        onPressed: ready ? () => onReview(context) : null,
                        child: const ButtonWords(review),
                      ),
                    ),
                    const SizedBox(height: DialSpace.xs),
                    Builder(
                      builder: (BuildContext context) => OutlinedButton(
                        onPressed: ready ? () => onAsk(context) : null,
                        child: const ButtonWords(ask),
                      ),
                    ),
                    if (reach == CoachReach.offline) ...<Widget>[
                      const SizedBox(height: DialSpace.s),
                      Text(offline, style: quiet, textAlign: TextAlign.center),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
        CardFoot(switch ((coachRunsPlan, note?.sawHealth ?? false)) {
          (true, true) => footRunsHealth,
          (true, false) => footRuns,
          (false, true) => footHealth,
          (false, false) => foot,
        }),
      ],
    );
  }
}

class _NoteBody extends StatelessWidget {
  const _NoteBody({required this.note});

  final CoachNote note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _Part(label: CoachCard.wentWell, text: note.wentWell),
      _Part(label: CoachCard.watch, text: note.watch),
      _Part(label: CoachCard.focus, text: note.focus, strong: true),
      if (note.meal case final String meal)
        _Part(label: CoachCard.meal, text: meal),
    ],
  );
}

// One part of the note: a muted label over its sentences. The focus, the
// one thing to act on, sits beside a rule in ink.
class _Part extends StatelessWidget {
  const _Part({required this.label, required this.text, this.strong = false});

  final String label;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final Widget words = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.labelMedium!.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 2),
          Text(
            text,
            style: strong
                ? theme.textTheme.bodyLarge
                : theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.s),
      child: strong
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: DialSpace.s),
                  Expanded(child: words),
                ],
              ),
            )
          : words,
    );
  }
}

/// One question to the coach, answered in the sheet. [onAsk] sends it and
/// gets the answer; the sheet only shows the call in flight. [question] and
/// [answer] start it filled in.
class CoachAskSheet extends StatefulWidget {
  const CoachAskSheet({
    super.key,
    required this.onAsk,
    required this.onClose,
    this.offline = false,
    this.question,
    this.answer,
  });

  final Future<CoachAnswer> Function(String question) onAsk;
  final VoidCallback onClose;
  final bool offline;
  final String? question;
  final CoachAnswer? answer;

  static const String title = 'Ask your coach';
  static const String subtitle =
      'One question about your plan, answered in a few sentences.';
  static const String hint = 'Ask about a session, a move or how you feel';
  static const String send = 'Ask';
  static const String another = 'Ask something else';
  static const String sending = 'Your coach is reading your plan';
  static const String sent =
      'Sent: your question, your plan and the last two weeks’ logs';
  static const String swapLabel = 'Your coach suggests';
  static const String swapFoot =
      'Your plan stays as it is: the swap is yours to make today.';
  static const String failed =
      'Your coach couldn’t answer that just now. Try again, or ask it another '
      'way.';
  static const String enough =
      'That’s all your coach can answer today. It’s back tomorrow.';
  static const String offlineLine =
      'You’re offline. Your coach needs a connection.';
  static const List<String> examples = <String>[
    'My knee aches on split squats',
    'Can I swap today’s walk for a bike ride?',
    'I missed Tuesday',
  ];

  /// Shows the sheet; completes when it closes.
  static Future<void> show(
    BuildContext context, {
    required Future<CoachAnswer> Function(String question) onAsk,
    bool offline = false,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => CoachAskSheet(
      onAsk: onAsk,
      offline: offline,
      onClose: () => Navigator.of(context).pop(),
    ),
  );

  @override
  State<CoachAskSheet> createState() => _CoachAskSheetState();
}

class _CoachAskSheetState extends State<CoachAskSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.question,
  );
  late CoachAnswer? _answer = widget.answer;
  late String? _asked = widget.answer == null ? null : widget.question;
  bool _sending = false;
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _canSend =>
      !_sending && !widget.offline && _text.text.trim().isNotEmpty;

  Future<void> _send(BuildContext from) async {
    final String question = _text.text.trim();
    setState(() {
      _sending = true;
      _round++;
    });
    final ClaudeWork work = ClaudeWork(
      subject: question,
      status: CoachAskSheet.sending,
      detail: CoachAskSheet.sent,
    );
    unawaited(showClaudeWorking(from, work, resultTag: ('coach-ask', _round)));
    final CoachAnswer answer = await widget.onAsk(question);
    if (!mounted) {
      work.finish(ClaudeWorkEnd.failed);
      return;
    }
    setState(() {
      _sending = false;
      _asked = question;
      _answer = answer;
    });
    // After the frame that builds the answer, so the screen finds it.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => work.finish(
        answer is CoachFailed ? ClaudeWorkEnd.failed : ClaudeWorkEnd.answered,
      ),
    );
  }

  void _again() => setState(() {
    _answer = null;
    _asked = null;
    _text.clear();
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    final CoachAnswer? answer = _answer;
    return AmountSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    CoachAskSheet.title,
                    style: DialTypeScale.displayM.copyWith(fontSize: 20),
                  ),
                ),
              ),
              SheetCloseButton(onPressed: widget.onClose),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: DialSpace.l),
            child: Text(
              CoachAskSheet.subtitle,
              style: theme.textTheme.bodyMedium!.copyWith(color: colors.muted),
            ),
          ),
          if (answer == null) ...<Widget>[
            TextField(
              controller: _text,
              enabled: !_sending,
              autofocus: widget.question == null,
              minLines: 2,
              maxLines: 5,
              maxLength: coachQuestionMax,
              textCapitalization: TextCapitalization.sentences,
              // A box, not the theme's pill: it grows to five lines.
              decoration: InputDecoration(
                hintText: CoachAskSheet.hint,
                hintMaxLines: 3,
                border: _box(colors.line),
                enabledBorder: _box(colors.line),
                disabledBorder: _box(colors.line),
                focusedBorder: _box(theme.colorScheme.onSurface, width: 2),
              ),
            ),
            if (_text.text.isEmpty) ...<Widget>[
              const SizedBox(height: DialSpace.xs),
              Wrap(
                spacing: DialSpace.xs,
                runSpacing: DialSpace.xs,
                children: <Widget>[
                  for (final String e in CoachAskSheet.examples)
                    _Example(text: e, onTap: () => _text.text = e),
                ],
              ),
            ],
            const SizedBox(height: DialSpace.l),
            Builder(
              builder: (BuildContext from) => FilledButton(
                onPressed: _canSend ? () => _send(from) : null,
                child: const Text(CoachAskSheet.send),
              ),
            ),
            if (widget.offline) ...<Widget>[
              const SizedBox(height: DialSpace.s),
              Text(
                CoachAskSheet.offlineLine,
                style: quiet,
                textAlign: TextAlign.center,
              ),
            ],
          ] else ...<Widget>[
            if (_asked case final String asked)
              Text(
                asked,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: colors.muted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            const SizedBox(height: DialSpace.s),
            ClaudeWorkingResult(
              tag: ('coach-ask', _round),
              child: _AnswerView(answer: answer),
            ),
            const SizedBox(height: DialSpace.l),
            OutlinedButton(
              onPressed: _again,
              child: const ButtonWords(CoachAskSheet.another),
            ),
          ],
        ],
      ),
    );
  }
}

OutlineInputBorder _box(Color color, {double width = 1}) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(DialRadius.tile),
  borderSide: BorderSide(color: color, width: width),
);

// A question to start from; its words wrap, unlike a chip's, at large text.
class _Example extends StatelessWidget {
  const _Example({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = BorderRadius.circular(DialRadius.tile);
    return Material(
      color: DialColors.of(context).surface2,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(text, style: Theme.of(context).textTheme.labelLarge),
          ),
        ),
      ),
    );
  }
}

class _AnswerView extends StatelessWidget {
  const _AnswerView({required this.answer});

  final CoachAnswer answer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return switch (answer) {
      CoachFailed(:final CoachFailure why) => Text(switch (why) {
        CoachFailure.enough => CoachAskSheet.enough,
        CoachFailure.offline => CoachAskSheet.offlineLine,
        CoachFailure.other => CoachAskSheet.failed,
      }, style: theme.textTheme.bodyMedium),
      CoachWeekAnswer() => const SizedBox.shrink(),
      CoachAskAnswer(:final String text, :final String? swapTo) => DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface2,
          borderRadius: BorderRadius.circular(DialRadius.tile),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(text, style: theme.textTheme.bodyLarge),
              if (swapTo != null) ...<Widget>[
                const SizedBox(height: DialSpace.s),
                QuestionLabel(CoachAskSheet.swapLabel),
                MergeSemantics(
                  child: Row(
                    children: <Widget>[
                      StrokeIcon(
                        DialGlyph.right,
                        size: 18,
                        color: scheme.onSurface,
                      ),
                      const SizedBox(width: DialSpace.xs),
                      Expanded(
                        child: Text(swapTo, style: theme.textTheme.titleMedium),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: DialSpace.xxs),
                Text(
                  CoachAskSheet.swapFoot,
                  style: theme.textTheme.bodySmall!.copyWith(
                    color: colors.muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    };
  }
}
