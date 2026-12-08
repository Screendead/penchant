import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/coach/voice/voice_widgets.dart';
import 'package:tracker/widgets/circle_button.dart';

/// The coach from inside a session: this session's part of the chat, Talk
/// on from the start where the device can listen, and a composer. Each turn
/// carries the session under way, and the coach's changes to it land in the
/// player behind.
class PlayerCoachSheet extends ConsumerStatefulWidget {
  const PlayerCoachSheet({
    super.key,
    required this.live,
    required this.since,
    this.onClose,
  });

  final LiveTurn live;

  /// When the session opened: the messages from then on show.
  final DateTime since;
  final VoidCallback? onClose;

  static const String title = 'Your coach';
  static const String closeTooltip = 'Back to the session';
  static const String empty =
      'Say what’s going on and your coach changes the session as you go.';

  /// The label and the words sent.
  static const List<(String, String)> quickReplies = <(String, String)>[
    ('Too heavy', 'This is too heavy.'),
    ('Too easy', 'This is too easy.'),
    ('Add a set', 'Add a set.'),
    ('Something hurts', 'Something hurts on this one.'),
  ];

  static Future<void> show(
    BuildContext context, {
    required LiveTurn live,
    required DateTime since,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => PlayerCoachSheet(
      live: live,
      since: since,
      onClose: () => Navigator.of(context).pop(),
    ),
  );

  @override
  ConsumerState<PlayerCoachSheet> createState() => _PlayerCoachSheetState();
}

class _PlayerCoachSheetState extends ConsumerState<PlayerCoachSheet> {
  final TextEditingController _text = TextEditingController();
  bool _busy = false;
  bool _talkStarted = false;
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
    // Mid-set the hands are busy: the sheet opens listening where it can.
    ref.listenManual(coachCanListenProvider, (_, AsyncValue<bool> next) {
      if (next.value != true || _talkStarted) return;
      _talkStarted = true;
      _voice.canListen = true;
      unawaited(_voice.setTalk(true));
    }, fireImmediately: true);
    _text.addListener(_typed);
  }

  @override
  void dispose() {
    _text.removeListener(_typed);
    _voice.dispose();
    _text.dispose();
    super.dispose();
  }

  void _typed() => setState(() {});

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

  Future<void> _say(String words) async {
    if (words.isEmpty || _busy || ref.read(proactiveCoachProvider).running) {
      return;
    }
    await _run(
      TurnAsk(
        triggers: const <CoachTrigger>[CoachTrigger.message],
        text: words,
        live: widget.live,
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

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme type = Theme.of(context).textTheme;
    final List<StoredMessage> messages = <StoredMessage>[
      for (final StoredMessage m
          in ref.watch(coachMessagesProvider).value ?? const <StoredMessage>[])
        if (!m.message.at.isBefore(widget.since)) m,
    ];
    final bool busy = _busy || ref.watch(proactiveCoachProvider).running;
    final TurnAsk? failedAsk = _failedAsk;
    final TalkFailure? failure = _failure;
    _voice.canListen = ref.watch(coachCanListenProvider).value ?? false;

    final List<Widget> items = <Widget>[
      if (failure != null && failedAsk != null)
        CoachThreadFailed(
          words: CoachChatPage.failed(failure.words),
          onRetry: busy
              ? null
              : () => _run(failedAsk, retryOf: failedAsk.triggers.first),
        ),
      if (busy) const CoachThreadWriting(),
      for (final (int i, StoredMessage m) in messages.indexed)
        CoachThreadBubble(
          message: m.message,
          joined:
              i + 1 < messages.length &&
              messages[i + 1].message.role == m.message.role,
        ),
    ];

    final double height = MediaQuery.sizeOf(context).height;
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height * 0.62),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              DialSpace.gutter,
              DialSpace.xs,
              DialSpace.gutter,
              math.max(MediaQuery.paddingOf(context).bottom, DialSpace.s),
            ),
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
                          PlayerCoachSheet.title,
                          style: type.titleMedium,
                        ),
                      ),
                    ),
                    CoachTalkToggle(voice: _voice),
                    const SizedBox(width: DialSpace.xs),
                    CircleButton(
                      icon: DialGlyph.close,
                      tooltip: PlayerCoachSheet.closeTooltip,
                      onPressed:
                          widget.onClose ??
                          () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
                Flexible(
                  child: items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: DialSpace.m,
                          ),
                          child: Text(
                            PlayerCoachSheet.empty,
                            style: type.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView(
                          reverse: true,
                          shrinkWrap: true,
                          padding: const EdgeInsets.only(bottom: DialSpace.s),
                          children: items,
                        ),
                ),
                CoachVoiceStrip(voice: _voice),
                if (_text.text.trim().isEmpty && !busy)
                  Padding(
                    padding: const EdgeInsets.only(top: DialSpace.xs),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      child: Row(
                        children: <Widget>[
                          for (final (int i, (String label, String words))
                              in PlayerCoachSheet.quickReplies.indexed)
                            Padding(
                              padding: EdgeInsets.only(
                                left: i == 0 ? 0 : DialSpace.xs,
                              ),
                              child: ActionChip(
                                label: Text(label),
                                onPressed: () => unawaited(_say(words)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: DialSpace.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _text,
                          minLines: 1,
                          maxLines: 3,
                          maxLength: maxPersonMessage,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: CoachChatPage.hint,
                            counterText: '',
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                      const SizedBox(width: DialSpace.xs),
                      CoachMicButton(voice: _voice, enabled: !busy),
                      FilledButton(
                        onPressed: busy || _text.text.trim().isEmpty
                            ? null
                            : _send,
                        child: const Text(CoachChatPage.send),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
