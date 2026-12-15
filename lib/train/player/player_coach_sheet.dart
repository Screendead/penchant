import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/coach/voice/voice_widgets.dart';
import 'package:tracker/train/home/home_sheets.dart' show showTrainSheet;
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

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
  }) =>
      showTrainSheet<void>(context, PlayerCoachSheet(live: live, since: since));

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
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final List<StoredMessage> messages = <StoredMessage>[
      for (final StoredMessage m
          in ref.watch(coachMessagesProvider).value ?? const <StoredMessage>[])
        if (!m.message.at.isBefore(widget.since)) m,
    ];
    final bool busy = _busy || ref.watch(proactiveCoachProvider).running;
    final TurnAsk? failedAsk = _failedAsk;
    final TalkFailure? failure = _failure;
    _voice.canListen = ref.watch(coachCanListenProvider).value ?? false;
    final bool canSend = !busy && _text.text.trim().isNotEmpty;
    final bool quick = _text.text.trim().isEmpty && !busy;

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
    final OutlineInputBorder rim = OutlineInputBorder(
      borderRadius: skinRadius(context, DialRadius.tile + 4),
      borderSide: BorderSide(color: dial.line),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.66,
      ),
      child: TrainSheet(
        title: PlayerCoachSheet.title,
        onClose: widget.onClose,
        children: <Widget>[
          Flexible(
            child: items.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(bottom: DialSpace.s),
                    child: Text(
                      PlayerCoachSheet.empty,
                      style: DialTypeScale.body.copyWith(color: dial.muted),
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
          ListenableBuilder(
            listenable: _voice,
            builder: (BuildContext context, _) {
              final bool talk = _voice.speech != null;
              if (!talk && !quick) return const SizedBox(height: 8);
              return Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    children: <Widget>[
                      if (talk) CoachTalkToggle(voice: _voice),
                      if (quick)
                        for (final (int i, (String label, String words))
                            in PlayerCoachSheet.quickReplies.indexed)
                          Padding(
                            padding: EdgeInsets.only(
                              left: i == 0 && !talk ? 0 : 8,
                            ),
                            child: TrainChoiceChips<int>(
                              options: <(int, String)>[(i, label)],
                              selected: const <int>{},
                              dense: true,
                              onTap: (_) => unawaited(_say(words)),
                            ),
                          ),
                    ],
                  ),
                ),
              );
            },
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 3,
                  maxLength: maxPersonMessage,
                  textCapitalization: TextCapitalization.sentences,
                  style: DialTypeScale.bodyL.copyWith(
                    fontWeight: FontWeight.w400,
                    color: theme.colorScheme.onSurface,
                  ),
                  decoration: InputDecoration(
                    hintText: CoachChatPage.hint,
                    hintStyle: DialTypeScale.bodyL.copyWith(
                      fontWeight: FontWeight.w400,
                      color: dial.muted,
                    ),
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: theme.colorScheme.surface,
                    contentPadding: const EdgeInsets.fromLTRB(18, 13, 18, 13),
                    border: rim,
                    enabledBorder: rim,
                    disabledBorder: rim,
                    focusedBorder: rim.copyWith(
                      borderSide: BorderSide(
                        color: train.accent.fill,
                        width: 1.5,
                      ),
                    ),
                  ),
                  onSubmitted: (_) {
                    if (canSend) unawaited(_send());
                  },
                ),
              ),
              CoachMicButton(voice: _voice, enabled: !busy),
              const SizedBox(width: 6),
              Semantics(
                label: CoachChatPage.send,
                child: TrainRoundButton(
                  icon: const TrainIcon(TrainGlyph.up),
                  tooltip: CoachChatPage.send,
                  hue: canSend ? train.accent : null,
                  size: 46,
                  onPressed: canSend ? () => unawaited(_send()) : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
