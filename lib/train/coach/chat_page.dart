import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/siri.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/coach/voice/voice_widgets.dart';
import 'package:tracker/widgets/circle_button.dart';
import 'package:tracker/widgets/sync_status.dart';

/// The conversation with the coach: newest at the bottom, quick replies and
/// a composer under it, what each action did in a compact card under the
/// coach's words.
class CoachChatPage extends ConsumerStatefulWidget {
  const CoachChatPage({super.key});

  static const String route = '/train/coach';
  static const String title = 'Your coach';
  static const String hint = 'Tell your coach';
  static const String send = 'Send';
  static const String retry = 'Retry';
  static const String thinking = 'Your coach is writing…';
  static const String emptyTitle = 'Talk to your coach';
  static const String empty =
      'Say what’s going on: a session you’ll miss, a meal, how a week felt. '
      'Your coach changes the plan as you talk.';
  static const String mealPrompt = 'I ate ';
  static String failed(String why) => 'Your coach didn’t answer. $why.';

  /// Quick replies: the label and the words sent, or null words for one
  /// that fills the composer for the person to finish.
  static const List<(String, String?)> quickReplies = <(String, String?)>[
    ('Skipping today', 'Skipping today.'),
    ('Too easy', 'That was too easy.'),
    ('Too hard', 'That was too hard.'),
    ('Log a meal', null),
  ];

  @override
  ConsumerState<CoachChatPage> createState() => _CoachChatPageState();
}

/// The widest the conversation runs, so lines stay readable on a Mac.
const double _column = 720;

class _CoachChatPageState extends ConsumerState<CoachChatPage> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _busy = false;
  TurnAsk? _failedAsk;
  TalkFailure? _failure;
  late final CoachVoice _voice = CoachVoice(
    speech: ref.read(coachSpeechProvider),
    text: _text,
    send: () async {
      await _send();
      return _failure == null;
    },
  );

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      coachMessagesProvider,
      (_, AsyncValue<List<StoredMessage>> next) => _voice.messages(next.value),
      fireImmediately: true,
    );
    _text.addListener(_typed);
    // Words from Siri: prefilled and sent; left in the composer if busy.
    ref.listenManual<CoachWords?>(coachWordsReadyProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final String? words = mounted ? takeCoachWords(ref) : null;
        if (words == null) return;
        _text.text = words;
        _send();
      });
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _text.removeListener(_typed);
    _voice.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed() => setState(() {});

  Future<void> _run(TurnAsk ask, {CoachTrigger? retryOf}) async {
    ref.read(proactiveCoachProvider.notifier).clearFailure();
    setState(() {
      _busy = true;
      _failure = null;
    });
    final TalkResult result = await ref
        .read(coachTalkProvider)
        .turn(ask, retryOf: retryOf);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = result.failure;
      _failedAsk = result.ok ? null : ask;
    });
  }

  Future<void> _say(String words) async {
    if (words.isEmpty || _busy || ref.read(proactiveCoachProvider).running) {
      return;
    }
    await _run(
      TurnAsk(
        triggers: const <CoachTrigger>[CoachTrigger.message],
        text: words,
      ),
    );
  }

  Future<void> _send() async {
    final String words = _text.text.trim();
    if (words.isEmpty || _busy || ref.read(proactiveCoachProvider).running) {
      return;
    }
    _voice.sending();
    _text.clear();
    await _say(words);
  }

  void _quick(String? words) {
    if (words != null) {
      unawaited(_say(words));
      return;
    }
    _text.value = const TextEditingValue(
      text: CoachChatPage.mealPrompt,
      selection: TextSelection.collapsed(
        offset: CoachChatPage.mealPrompt.length,
      ),
    );
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final List<StoredMessage> messages =
        ref.watch(coachMessagesProvider).value ?? const <StoredMessage>[];
    // A turn the coach opened shows here as the person's own would.
    final ProactiveView proactive = ref.watch(proactiveCoachProvider);
    final bool busy = _busy || proactive.running;
    final TurnAsk? failedAsk = _failure == null ? proactive.ask : _failedAsk;
    final TalkFailure? failure = _failure ?? proactive.failure;
    final DateTime today = startOfDay(clock.now());
    bool sameDay(int i, int j) =>
        startOfDay(messages[i].message.at) ==
        startOfDay(messages[j].message.at);

    final List<Widget> items = <Widget>[
      if (failure != null && failedAsk != null)
        _Failed(
          words: CoachChatPage.failed(failure.words),
          onRetry: busy
              ? null
              : () => _run(failedAsk, retryOf: failedAsk.triggers.first),
        ),
      if (busy) const _Writing(),
      for (final (int i, StoredMessage m) in messages.indexed) ...<Widget>[
        _Bubble(
          message: m.message,
          joined:
              i + 1 < messages.length &&
              messages[i + 1].message.role == m.message.role &&
              sameDay(i, i + 1),
        ),
        if (i + 1 == messages.length || !sameDay(i, i + 1))
          _DayLabel(day: startOfDay(m.message.at), today: today),
      ],
    ];
    _voice.canListen = ref.watch(coachCanListenProvider).value ?? false;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
              child: Row(
                children: <Widget>[
                  if (Navigator.of(context).canPop())
                    CircleButton(
                      icon: DialGlyph.left,
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  const SizedBox(width: DialSpace.m),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        CoachChatPage.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  CoachTalkToggle(voice: _voice),
                ],
              ),
            ),
            const OfflineBanner(),
            Expanded(
              child: messages.isEmpty && !busy && failure == null
                  ? const _Empty()
                  : ListView(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(
                        vertical: DialSpace.m,
                      ),
                      children: <Widget>[
                        for (final Widget item in items) _Centred(child: item),
                      ],
                    ),
            ),
            _Centred(child: CoachVoiceStrip(voice: _voice)),
            _Centred(
              child: _Composer(
                controller: _text,
                focus: _focus,
                busy: busy,
                onSend: _send,
                onQuick: _text.text.trim().isEmpty && !busy ? _quick : null,
                mic: CoachMicButton(voice: _voice, enabled: !busy),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [child] in the conversation's column: the gutter on a phone, centred at
/// [_column] wide on a wider window.
class _Centred extends StatelessWidget {
  const _Centred({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _column),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: DialSpace.gutter),
        child: child,
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(DialSpace.gutter),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(DialSpace.m),
                  child: StrokeIcon(
                    DialGlyph.train,
                    size: 32,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: DialSpace.m),
              Text(
                CoachChatPage.emptyTitle,
                textAlign: TextAlign.center,
                style: type.titleMedium,
              ),
              const SizedBox(height: DialSpace.xs),
              Text(
                CoachChatPage.empty,
                textAlign: TextAlign.center,
                style: type.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.busy,
    required this.onSend,
    required this.onQuick,
    required this.mic,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final bool busy;
  final VoidCallback onSend;

  /// Null hides the quick replies.
  final void Function(String? words)? onQuick;

  /// Dictation, between the field and Send.
  final Widget mic;

  @override
  Widget build(BuildContext context) {
    final void Function(String? words)? quick = onQuick;
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.xs, bottom: DialSpace.s),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (quick != null)
            Padding(
              padding: const EdgeInsets.only(bottom: DialSpace.xs),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: <Widget>[
                    for (final (int i, (String label, String? words))
                        in CoachChatPage.quickReplies.indexed)
                      Padding(
                        padding: EdgeInsets.only(
                          left: i == 0 ? 0 : DialSpace.xs,
                        ),
                        child: ActionChip(
                          label: Text(label),
                          onPressed: () => quick(words),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: maxPersonMessage,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: CoachChatPage.hint,
                    counterText: '',
                  ),
                  onSubmitted: (_) => onSend(),
                ),
              ),
              const SizedBox(width: DialSpace.xs),
              mic,
              FilledButton(
                onPressed: busy || controller.text.trim().isEmpty
                    ? null
                    : onSend,
                child: const Text(CoachChatPage.send),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const List<String> _months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const List<String> _weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _dayWords(DateTime day, DateTime today) {
  final int ago = daysBetween(day, today);
  if (ago == 0) return 'Today';
  if (ago == 1) return 'Yesterday';
  final String date = '${day.day} ${_months[day.month - 1]}';
  if (ago > 0 && ago < 7) return '${_weekdays[day.weekday - 1]} $date';
  return day.year == today.year ? date : '$date ${day.year}';
}

class _DayLabel extends StatelessWidget {
  const _DayLabel({required this.day, required this.today});

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: DialSpace.m, bottom: DialSpace.xxs),
    child: Text(
      _dayWords(day, today),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// The corner on the speaker's side is tighter, so a run of bubbles reads
/// as one side of the conversation.
BorderRadius _bubbleShape({required bool mine}) => BorderRadius.only(
  topLeft: const Radius.circular(18),
  topRight: const Radius.circular(18),
  bottomLeft: Radius.circular(mine ? 18 : 6),
  bottomRight: Radius.circular(mine ? 6 : 18),
);

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.joined});

  final CoachMessage message;

  /// Whether the message before it is from the same side, the same day.
  final bool joined;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    final bool mine = message.role == MessageRole.person;
    final String? text = message.text;
    final EdgeInsets gap = EdgeInsets.only(
      top: joined ? DialSpace.xxs : DialSpace.s,
    );

    if (message.role == MessageRole.event) {
      return Padding(
        padding: gap,
        child: Text(
          text ?? '',
          textAlign: TextAlign.center,
          style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }
    if (message.verdictGrade != null || message.commendation != null) {
      return Padding(
        padding: gap,
        child: _Record(message: message),
      );
    }
    return Padding(
      padding: gap,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints c) => Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth * 0.85),
            child: Column(
              crossAxisAlignment: mine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: <Widget>[
                if (text != null && text.isNotEmpty)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: mine
                          ? scheme.primary
                          : scheme.surfaceContainerHigh,
                      borderRadius: _bubbleShape(mine: mine),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: SelectableText(
                        text,
                        style: type.bodyLarge?.copyWith(
                          color: mine ? scheme.onPrimary : scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                if (message.outcomes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: DialSpace.xxs),
                    child: _Outcomes(outcomes: message.outcomes),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A weekly verdict or a commendation: the grade or the title above the
/// coach's words, as a card of its own.
class _Record extends StatelessWidget {
  const _Record({required this.message});

  final CoachMessage message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    final String? grade = message.verdictGrade?.letter;
    final DateTime? week = message.verdictWeek;
    final String heading = grade != null
        ? (week == null
              ? 'Last week'
              : 'Week of ${week.day} ${_months[week.month - 1]}')
        : message.commendation!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(DialRadius.tile),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: MediaQuery.textScalerOf(context).scale(44),
                    child: Center(
                      child: grade != null
                          ? Text(
                              grade,
                              style: type.titleLarge?.copyWith(
                                color: scheme.onPrimary,
                              ),
                            )
                          : StrokeIcon(
                              DialGlyph.check,
                              size: MediaQuery.textScalerOf(context).scale(22),
                              color: scheme.onPrimary,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: DialSpace.s),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        grade != null ? 'Weekly verdict' : 'Commended',
                        style: type.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(heading, style: type.titleMedium),
                    ],
                  ),
                ),
              ],
            ),
            if (message.text case final String text
                when text.isNotEmpty) ...<Widget>[
              const SizedBox(height: DialSpace.s),
              SelectableText(
                text,
                style: type.bodyLarge?.copyWith(color: scheme.onSurface),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const Map<String, String> _actionWords = <String, String>{
  'set_week': 'Set a week',
  'move_session': 'Move a session',
  'skip_session': 'Skip a session',
  'swap_exercise': 'Swap an exercise',
  'adjust_dose': 'Change a dose',
  'log_meal': 'Log a meal',
  'remember': 'Make a note',
  'forget': 'Forget a note',
  'ask_intake': 'Ask you a question',
  'commend': 'Commend you',
  'weekly_verdict': 'Grade the week',
  'write_off_owed': 'Write off a session',
  'suggest_purchase': 'Suggest a purchase',
  'schedule_check_in': 'Set a check-in',
  'notify': 'Set a notification',
  'set_block': 'Set a training block',
  'record_retest': 'Record a re-test',
  'credit_workout': 'Credit a workout',
  'commit': 'Hold you to it',
  'end_session': 'End the session',
};

const Map<String, String> _undoWords = <String, String>{
  'gone': 'It can no longer be undone.',
  'changed': 'Something since has changed it, so it can’t be undone.',
};

const Map<String, String> _reasonWords = <String, String>{
  'past': 'that day has passed',
  'too_far': 'too far ahead',
  'same_day': 'it’s already on that day',
  'off_menu': 'not something your kit allows',
  'per_day': 'two sessions that day already',
  'no_session': 'no such session',
  'not_in_session': 'not in that session',
  'no_step': 'no such step',
  'rounds': 'no such round',
  'minutes': 'the session would be too long or too short',
  'steps': 'too many steps',
  'kind': 'the wrong kind of exercise',
  'dose': 'the dose was out of bounds',
  'zone': 'the effort was out of bounds',
  'day': 'a day outside that week',
  'week_start': 'not a week it can plan',
  'early': 'that week isn’t over',
  'late': 'that week was too long ago',
  'too_old': 'more than a week ago',
  'future': 'a day still to come',
  'memory_full': 'its notes are full',
  'no_memory': 'no such note',
  'too_many_questions': 'too many questions open',
  'one_a_week': 'once a week at most',
  'already_given': 'already given',
  'no_entry': 'no such session',
  'not_owed': 'that session isn’t owed',
  'two_a_week': 'twice a week at most',
  'already_open': 'already suggested',
  'three_pending': 'three check-ins already set',
  'hour': 'outside 7:00 to 22:00',
  'too_many': 'too many changes at once',
  'same': 'nothing would change',
  'notice_words': 'a notification can’t hold figures or links',
  'notice_habit': 'a notification can’t name a habit',
  'phases': 'its phases don’t add up to the block',
  'no_retest': 'no such re-test in this block',
  'state_full': 'the record is full',
  'no_workout': 'no such workout',
  'already_credited': 'that workout is already credited',
  'logged_session': 'that workout was a logged session',
  'kept': 'that session was done',
  'too_many_open': 'five promises open already',
  'no_link': 'no product page from a search',
  'link_unseen': 'a link no search found',
  'no_live': 'only from inside a session',
  'done_already': 'that part is done',
  'ended': 'the session had ended',
  'not_started': 'the session hasn’t started',
};

String _outcomeWords(ActionOutcome o) {
  if (o.applied) {
    return o.summary ?? _actionWords[o.type] ?? o.type.replaceAll('_', ' ');
  }
  final String what = _actionWords[o.type] ?? 'A change';
  final String? why = _reasonWords[o.reason];
  return why == null ? '$what: not done' : '$what: not done, $why';
}

/// What the coach's actions did, a line each, in one compact card. An
/// applied action the state can still take back has Undo; a purchase has
/// its product page to copy.
class _Outcomes extends ConsumerStatefulWidget {
  const _Outcomes({required this.outcomes});

  final List<ActionOutcome> outcomes;

  @override
  ConsumerState<_Outcomes> createState() => _OutcomesState();
}

class _OutcomesState extends ConsumerState<_Outcomes> {
  String? _undoing;

  Future<void> _undo(String id) async {
    setState(() => _undoing = id);
    final String? refused = await ref.read(coachTalkProvider).undo(id);
    if (!mounted) return;
    setState(() => _undoing = null);
    if (refused != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _undoWords[refused] ?? 'That couldn’t be undone. Try again.',
          ),
        ),
      );
    }
  }

  Future<void> _copy(String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Link copied')));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    final DateTime now = clock.now();
    final Set<String> undoable = <String>{
      for (final UndoRecord u
          in ref.watch(coachStateProvider).value?.undos ?? const <UndoRecord>[])
        if (u.until.isAfter(now)) u.id,
    };
    final ButtonStyle small = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: DialSpace.xs),
      textStyle: type.labelMedium,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final (int i, ActionOutcome o) in widget.outcomes.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : DialSpace.xxs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: StrokeIcon(
                        o.applied ? DialGlyph.check : DialGlyph.alert,
                        size: MediaQuery.textScalerOf(context).scale(16),
                        color: o.applied ? scheme.primary : scheme.error,
                      ),
                    ),
                    const SizedBox(width: DialSpace.xs),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            _outcomeWords(o),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: type.bodySmall?.copyWith(
                              color: o.applied
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                          if (o.applied &&
                              (o.link != null || undoable.contains(o.undo)))
                            Wrap(
                              spacing: DialSpace.xs,
                              children: <Widget>[
                                if (o.link case final String link)
                                  TextButton(
                                    style: small,
                                    onPressed: () => _copy(link),
                                    child: const Text('Copy link'),
                                  ),
                                if (o.undo case final String id
                                    when undoable.contains(id))
                                  TextButton(
                                    style: small,
                                    onPressed: _undoing == null
                                        ? () => _undo(id)
                                        : null,
                                    child: const Text('Undo'),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The coach's side while a turn runs: still, so nothing loops on screen.
class _Writing extends StatelessWidget {
  const _Writing();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.s),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          liveRegion: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: _bubbleShape(mine: false),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                CoachChatPage.thinking,
                style: type.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.words, required this.onRetry});

  final String words;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.s),
      child: Semantics(
        liveRegion: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            child: Row(
              children: <Widget>[
                StrokeIcon(
                  DialGlyph.alert,
                  size: MediaQuery.textScalerOf(context).scale(18),
                  color: scheme.onErrorContainer,
                ),
                const SizedBox(width: DialSpace.xs),
                Expanded(
                  child: Text(
                    words,
                    style: type.bodyMedium?.copyWith(
                      color: scheme.onErrorContainer,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.onErrorContainer,
                  ),
                  child: const Text(CoachChatPage.retry),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The chat's pieces for the player's coach sheet, which shows this
/// session's part of the same conversation.
class CoachThreadBubble extends StatelessWidget {
  const CoachThreadBubble({
    super.key,
    required this.message,
    this.joined = false,
  });

  final CoachMessage message;
  final bool joined;

  @override
  Widget build(BuildContext context) =>
      _Bubble(message: message, joined: joined);
}

class CoachThreadWriting extends StatelessWidget {
  const CoachThreadWriting({super.key});

  @override
  Widget build(BuildContext context) => const _Writing();
}

class CoachThreadFailed extends StatelessWidget {
  const CoachThreadFailed({
    super.key,
    required this.words,
    required this.onRetry,
  });

  final String words;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => _Failed(words: words, onRetry: onRetry);
}
