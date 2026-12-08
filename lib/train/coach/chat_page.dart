import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/coach/voice/voice_widgets.dart';
import 'package:tracker/widgets/circle_button.dart';
import 'package:tracker/widgets/sync_status.dart';

/// The conversation with the coach: newest at the bottom, a composer under
/// it, what each action did as a small card under the coach's words.
class CoachChatPage extends ConsumerStatefulWidget {
  const CoachChatPage({super.key});

  static const String route = '/train/coach';
  static const String title = 'Your coach';
  static const String hint = 'Tell your coach';
  static const String send = 'Send';
  static const String retry = 'Retry';
  static const String thinking = 'Your coach is writing…';
  static const String empty =
      'Say what’s going on: a session you’ll miss, a meal, how a week felt.';
  static String failed(String why) => 'Your coach didn’t answer: $why.';

  @override
  ConsumerState<CoachChatPage> createState() => _CoachChatPageState();
}

class _CoachChatPageState extends ConsumerState<CoachChatPage> {
  final TextEditingController _text = TextEditingController();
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
  }

  @override
  void dispose() {
    _voice.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _run(TurnAsk ask, {CoachTrigger? retryOf}) async {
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

  Future<void> _send() async {
    final String words = _text.text.trim();
    if (words.isEmpty || _busy) return;
    _voice.sending();
    _text.clear();
    await _run(
      TurnAsk(
        triggers: const <CoachTrigger>[CoachTrigger.message],
        text: words,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<StoredMessage> messages =
        ref.watch(coachMessagesProvider).value ?? const <StoredMessage>[];
    final TurnAsk? failedAsk = _failedAsk;
    final TalkFailure? failure = _failure;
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
              child: messages.isEmpty && !_busy
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(DialSpace.gutter),
                        child: Text(
                          CoachChatPage.empty,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  : ListView(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: DialSpace.gutter,
                        vertical: DialSpace.m,
                      ),
                      children: <Widget>[
                        if (failure != null && failedAsk != null)
                          _Failed(
                            words: CoachChatPage.failed(failure.words),
                            onRetry: _busy
                                ? null
                                : () => _run(
                                    failedAsk,
                                    retryOf: failedAsk.triggers.first,
                                  ),
                          ),
                        if (_busy)
                          Padding(
                            padding: const EdgeInsets.all(DialSpace.s),
                            child: Text(
                              CoachChatPage.thinking,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        for (final StoredMessage m in messages)
                          _Bubble(message: m.message),
                      ],
                    ),
            ),
            CoachVoiceStrip(voice: _voice),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DialSpace.gutter,
                DialSpace.s,
                DialSpace.gutter,
                DialSpace.m,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: CoachChatPage.hint,
                        counterText: '',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: DialSpace.s),
                  CoachMicButton(voice: _voice, enabled: !_busy),
                  FilledButton(
                    onPressed: _busy ? null : _send,
                    child: const Text(CoachChatPage.send),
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

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final CoachMessage message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    final bool mine = message.role == MessageRole.person;
    final String? text = message.text;
    final String? grade = message.verdictGrade?.letter;
    final String? commendation = message.commendation;

    if (message.role == MessageRole.event) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: DialSpace.s),
        child: Text(
          text ?? '',
          textAlign: TextAlign.center,
          style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: DialSpace.xs),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: <Widget>[
              if (grade != null)
                Text(
                  'Week grade: $grade',
                  style: type.titleMedium?.copyWith(color: scheme.primary),
                ),
              if (commendation != null)
                Text(
                  commendation,
                  style: type.titleSmall?.copyWith(color: scheme.tertiary),
                ),
              if (text != null && text.isNotEmpty)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: mine
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: SelectableText(
                      text,
                      style: type.bodyLarge?.copyWith(
                        color: mine
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              for (final ActionOutcome o in message.outcomes)
                _OutcomeCard(outcome: o),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutcomeCard extends StatelessWidget {
  const _OutcomeCard({required this.outcome});

  final ActionOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    final String words = outcome.applied
        ? (outcome.summary ?? outcome.type.replaceAll('_', ' '))
        : 'Not done: ${outcome.type.replaceAll('_', ' ')}'
              '${outcome.reason == null ? '' : ' (${outcome.reason})'}';
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.xs),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            words,
            style: type.bodySmall?.copyWith(
              color: outcome.applied
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DialSpace.s),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(words, style: TextStyle(color: scheme.error)),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text(CoachChatPage.retry),
          ),
        ],
      ),
    );
  }
}
