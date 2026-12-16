import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skin_art/terminal/terminal_art.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/food/ui/event_flow.dart' show sayEdit;
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/chat_words.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/session_spec.dart' show StepSpec;
import 'package:tracker/train/coach/siri.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/coach/voice/voice_widgets.dart';
import 'package:tracker/train/intake/intake_card.dart'
    show IntakeCardState, intakeCardState;
import 'package:tracker/train/intake/intake_edits.dart' show answerEdit;
import 'package:tracker/train/intake/intake_page.dart' show IntakePage;
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/food/ui/coach_meal_row.dart';
import 'package:tracker/train/photos/attach_photos.dart';
import 'package:tracker/train/photos/photo_source.dart';
import 'package:tracker/train/photos/photo_store.dart';
import 'package:tracker/train/photos/photo_view.dart';
import 'package:tracker/train/photos/photo_viewer.dart';
import 'package:tracker/train/programme.dart' show variantName;
import 'package:tracker/train/progress/session_detail_page.dart';
import 'package:tracker/train/settings/coach_settings_page.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/train_words.dart'
    show commitmentByWords, weekWords;

// The conversation with the coach: the one place the coach speaks. One
// widget, [CoachConversation], is the Coach place's body and the whole of
// [CoachChatPage], the route still pushed by Siri, a notification and
// anything that names `/train/coach`.

/// A turn the person started from the conversation, running or failed. One
/// for the app, so the place and a pushed page show the same state.
@immutable
class CoachTurnView {
  const CoachTurnView({this.asking, this.failure, this.failedAsk});

  /// The turn running now.
  final TurnAsk? asking;
  final TalkFailure? failure;

  /// The turn that failed, for Retry.
  final TurnAsk? failedAsk;

  bool get busy => asking != null;
}

final coachTurnProvider = NotifierProvider<CoachTurns, CoachTurnView>(
  CoachTurns.new,
);

class CoachTurns extends Notifier<CoachTurnView> {
  @override
  CoachTurnView build() {
    // A new person starts with nothing pending.
    ref.watch(userProvider.select((AsyncValue<User?> u) => u.value?.uid));
    // The daily limit lifts at midnight.
    ref.watch(todayProvider);
    return const CoachTurnView();
  }

  /// Whether a new turn may start: none of the person's or the coach's own
  /// is running.
  bool canStart() => !state.busy && !ref.read(proactiveCoachProvider).running;

  Future<TalkResult?> run(TurnAsk ask, {CoachTrigger? retryOf}) async {
    final ProactiveCoach proactive = ref.read(proactiveCoachProvider.notifier)
      ..clearFailure();
    state = CoachTurnView(asking: ask);
    final CoachState? written = await proactive.refreshForTurn();
    if (!ref.mounted) return null;
    final TalkResult result = await ref
        .read(coachTalkProvider)
        .turn(ask, retryOf: retryOf, written: written);
    if (!ref.mounted) return result;
    state = CoachTurnView(
      failure: result.failure,
      failedAsk: result.ok ? null : ask,
    );
    return result;
  }

  /// Sends [words] and [photos] as the person's message; null when it could
  /// not start.
  Future<TalkResult?> say(
    String words, {
    List<PickedPhoto> photos = const <PickedPhoto>[],
  }) async {
    if ((words.isEmpty && photos.isEmpty) || !canStart()) return null;
    return run(
      TurnAsk(
        triggers: const <CoachTrigger>[CoachTrigger.message],
        text: words.isEmpty ? null : words,
        photos: <SentPhoto>[
          for (final PickedPhoto p in photos)
            SentPhoto(ref.read(photoStoreProvider).newId(), p.bytes),
        ],
      ),
    );
  }
}

/// Words waiting for the composer, with the keyboard up: set by whatever
/// opens the conversation to write something ("Ask for changes" in Plan,
/// "Reply" after a debrief), taken once by the conversation in front.
final coachDraftProvider = NotifierProvider<CoachDraftRequest, String?>(
  CoachDraftRequest.new,
);

class CoachDraftRequest extends Notifier<String?> {
  @override
  String? build() => null;

  /// Opens the composer with [text] in it ('' for an empty one), the next
  /// time a conversation shows.
  void request([String text = '']) => state = text;

  String? take() {
    final String? text = state;
    state = null;
    return text;
  }
}

/// Asks the conversation in front for a photo, once: the food sheet's Photo.
final coachPhotoAskProvider = NotifierProvider<CoachPhotoAsk, bool>(
  CoachPhotoAsk.new,
);

class CoachPhotoAsk extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  bool take() {
    final bool asked = state;
    state = false;
    return asked;
  }
}

/// More of the thread than the first page, once the person asks for it.
final _threadProvider = Provider.autoDispose
    .family<AsyncValue<List<StoredMessage>>, int>(
      (Ref ref, int limit) => watchForSignedInUser(
        ref,
        (String uid) => coachMessagesForUserProvider((uid: uid, limit: limit)),
      ),
    );

/// The conversation as a page of its own, for what pushes `/train/coach`.
class CoachChatPage extends StatelessWidget {
  const CoachChatPage({super.key});

  static const String route = '/train/coach';
  static const String title = 'Coach';
  static const String hint = 'Tell your coach';
  static const String send = 'Send';
  static const String attach = 'Add photos';
  static const String retry = 'Try again';
  static const String thinking = 'Your coach is writing…';
  static const String emptyTitle = 'Talk to your coach';
  static const String empty =
      'Say what’s going on: a session you’ll miss, a meal, how a week felt, '
      'what you want from training. Your coach changes your plan as you '
      'talk.';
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

  /// Opens the conversation as a page; with [draft] or [keyboard], with the
  /// composer focused and [draft] in it.
  static Future<void> open(
    BuildContext context, {
    String? draft,
    bool keyboard = false,
  }) {
    if (draft != null || keyboard) {
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(coachDraftProvider.notifier).request(draft ?? '');
    }
    return Navigator.of(context).pushNamed(route);
  }

  @override
  Widget build(BuildContext context) {
    final bool wide = trainIsWide(context);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.fromLTRB(
                DialSpace.gutter,
                wide ? 28 : 10,
                DialSpace.gutter,
                DialSpace.s,
              ),
              child: Row(
                children: <Widget>[
                  if (Navigator.of(context).canPop()) ...<Widget>[
                    TrainRoundButton(
                      icon: const StrokeIcon(DialGlyph.left),
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: const TrainTitle(title),
                    ),
                  ),
                ],
              ),
            ),
            const Expanded(child: CoachConversation()),
          ],
        ),
      ),
    );
  }
}

/// The thread, the composer and, on a wide window, what the coach holds
/// beside them. Lays itself out to the space it is given; the keyboard
/// lifts the composer through the enclosing [Scaffold].
class CoachConversation extends ConsumerStatefulWidget {
  const CoachConversation({super.key});

  @override
  ConsumerState<CoachConversation> createState() => _CoachConversationState();
}

class _CoachConversationState extends ConsumerState<CoachConversation> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  final List<PickedPhoto> _photos = <PickedPhoto>[];
  bool _reading = false;
  String? _photoTrouble;
  StreamSubscription<PhotoPick>? _drops;
  int _limit = chatPage;
  List<StoredMessage> _shown = const <StoredMessage>[];

  /// Messages present when the thread first loaded; later ones arrive with
  /// motion.
  Set<String>? _first;
  final DateTime _opened = clock.now();

  late final CoachVoice _voice = CoachVoice(
    speech: ref.read(coachSpeechProvider),
    text: _text,
    send: () async {
      await _send();
      return ref.read(coachTurnProvider).failure == null;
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
    final PhotoSource? source = ref.read(photoSourceProvider);
    if (source != null && source.takesDrops) {
      _drops = source.dropped.listen((PhotoPick pick) {
        if (mounted && _inFront) {
          _take(pick);
        }
      });
    }
    for (final ProviderListenable<Object?> asked
        in <ProviderListenable<Object?>>[
          coachWordsReadyProvider,
          coachDraftProvider,
          coachPhotoAskProvider,
        ]) {
      ref.listenManual<Object?>(asked, (_, _) => _whenInFront(_takeAsked));
    }
  }

  /// What another page asked of the conversation, each taken once: words from
  /// Siri, prefilled and sent, or left in the composer if busy; a draft; a
  /// photo.
  void _takeAsked() {
    if (takeCoachWords(ref) case final String words) {
      _text.text = words;
      _send();
    }
    if (ref.read(coachDraftProvider.notifier).take() case final String draft) {
      _text.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
      _focus.requestFocus();
    }
    if (ref.read(coachPhotoAskProvider.notifier).take()) {
      final PhotoSource? source = ref.read(photoSourceProvider);
      if (source == null) {
        _focus.requestFocus();
      } else {
        unawaited(_attach(source));
      }
    }
  }

  /// Under no other page, and the place the app's shell shows: it keeps a
  /// hidden one mounted, with its tickers off.
  bool get _inFront =>
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      TickerMode.valuesOf(context).enabled;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Asked for before this was in sight: as it was first built, or a frame
    // before the shell shows the place, as after a debrief's Reply.
    if (_inFront) _whenInFront(_takeAsked);
    // Nothing goes on listening or speaking once another place shows.
    if (!TickerMode.valuesOf(context).enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _voice.sending();
        unawaited(_voice.setTalk(false));
      });
    }
  }

  /// Runs [act] after this frame if this conversation is the one in front,
  /// so a page pushed over the place takes words meant for the screen.
  void _whenInFront(VoidCallback act) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_inFront) return;
      act();
    });
  }

  @override
  void dispose() {
    unawaited(_drops?.cancel());
    _text.removeListener(_typed);
    _voice.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed() => setState(() {});

  Future<void> _send() async {
    final String words = _text.text.trim();
    final List<PickedPhoto> photos = List<PickedPhoto>.of(_photos);
    if ((words.isEmpty && photos.isEmpty) ||
        _reading ||
        !ref.read(coachTurnProvider.notifier).canStart()) {
      return;
    }
    _voice.sending();
    _text.clear();
    if (photos.isNotEmpty) {
      unawaited(ref.read(photosToldProvider.notifier).tell());
    }
    setState(() {
      _photos.clear();
      _photoTrouble = null;
    });
    await ref.read(coachTurnProvider.notifier).say(words, photos: photos);
  }

  int get _room => maxMessagePhotos - _photos.length;

  void _take(PhotoPick pick) => setState(() {
    _photoTrouble = pick.photos.length > _room
        ? 'A message takes $maxMessagePhotos photos.'
        : pickTrouble(pick);
    _photos.addAll(pick.photos.take(_room).toList());
  });

  Future<void> _attach(PhotoSource source) async {
    if (_reading || _room <= 0) return;
    final PhotoPick? pick = await askForPhotos(
      context,
      source,
      room: _room,
      onPicking: () {
        if (mounted) setState(() => _reading = true);
      },
    );
    if (!mounted) return;
    setState(() => _reading = false);
    if (pick != null) _take(pick);
  }

  /// Takes the photos on the clipboard; false when it holds none, so the
  /// field pastes as ever.
  Future<bool> _paste(PhotoSource source) async {
    if (_room <= 0) return false;
    final PhotoPick pick = await source.paste(limit: _room);
    if (pick.status == PhotoPickStatus.cancelled) return false;
    if (mounted) _take(pick);
    return true;
  }

  void _fill(String words) {
    _text.value = TextEditingValue(
      text: words,
      selection: TextSelection.collapsed(offset: words.length),
    );
    _focus.requestFocus();
  }

  void _quick(String? words) {
    if (words != null) {
      unawaited(ref.read(coachTurnProvider.notifier).say(words));
      return;
    }
    _fill(CoachChatPage.mealPrompt);
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<StoredMessage>> firstPage = ref.watch(
      coachMessagesProvider,
    );
    final AsyncValue<List<StoredMessage>> page = _limit == chatPage
        ? firstPage
        : ref.watch(_threadProvider(_limit));
    final List<StoredMessage>? loaded = page.value;
    if (loaded != null) _shown = loaded;
    final List<StoredMessage> messages = _shown;
    final bool loading = loaded == null && !page.hasError && messages.isEmpty;
    if (loaded != null && _first == null) {
      _first = <String>{for (final StoredMessage m in loaded) m.id};
    }
    // Earlier messages loaded on request arrive without motion.
    if (loaded != null && _limit > chatPage) {
      _first!.addAll(<String>[
        for (final StoredMessage m in loaded)
          if (!m.message.at.isAfter(_opened)) m.id,
      ]);
    }

    final CoachTurnView turn = ref.watch(coachTurnProvider);
    final ProactiveView proactive = ref.watch(proactiveCoachProvider);
    final bool busy = turn.busy || proactive.running;
    final TurnAsk? failedAsk = turn.failure == null
        ? proactive.ask
        : turn.failedAsk;
    final TalkFailure? failure = turn.failure ?? proactive.failure;
    final bool offline = ref.watch(offlineProvider).value ?? false;
    final bool callable = ref.watch(coachCallProvider) != null;
    final bool allowed = ref.watch(claudeAllowedProvider);
    final CoachState? state = ref.watch(coachStateProvider).value;
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    final List<SessionLog> logs =
        ref.watch(sessionLogsProvider).value ?? const <SessionLog>[];
    _voice.canListen = ref.watch(coachCanListenProvider).value ?? false;

    final DateTime now = clock.now();
    final bool empty = messages.isEmpty && !busy && failure == null;

    final Widget? notice = !callable
        ? null
        : failure != null
        ? _FailureNotice(
            failure: failure,
            onRetry: busy || failedAsk == null
                ? null
                : () => ref
                      .read(coachTurnProvider.notifier)
                      .run(failedAsk, retryOf: failedAsk.triggers.first),
          )
        : offline
        ? const _Notice(
            icon: StrokeIcon(DialGlyph.cloudOff),
            title: 'You’re offline',
            body:
                'Everything here stays readable. Your coach answers once '
                'you’re back online.',
          )
        : null;

    final Widget thread = loading
        ? const SizedBox.shrink()
        : empty && callable
        ? _Empty(
            intake: state == null ? null : intakeCardState(state.intake, now),
            onStarter: _fill,
          )
        : empty
        ? _CoachOff(allowed: allowed, centred: true)
        : _Thread(
            messages: messages,
            logs: logs,
            profile: profile,
            busy: busy,
            asking:
                turn.asking?.triggers.first ??
                (proactive.running ? proactive.ask?.triggers.first : null),
            pending: turn.asking ?? turn.failedAsk,
            unsent: turn.asking == null,
            fresh: _first ?? const <String>{},
            tail: callable ? null : _CoachOff(allowed: allowed),
            more: messages.length >= _limit
                ? () => setState(() => _limit += chatPage)
                : null,
            now: now,
          );

    final PhotoSource? source = ref.watch(photoSourceProvider);
    final bool canSend =
        callable && !busy && !offline && failure != TalkFailure.enough;
    final Widget foot = !callable
        ? const SizedBox.shrink()
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ?notice,
              CoachVoiceStrip(voice: _voice),
              AttachedPhotos(
                photos: _photos,
                reading: _reading,
                trouble: _photoTrouble,
                onRemove: (int i) => setState(() {
                  _photos.removeAt(i);
                  _photoTrouble = null;
                }),
              ),
              _Composer(
                controller: _text,
                focus: _focus,
                canSend:
                    canSend &&
                    !_reading &&
                    (_text.text.trim().isNotEmpty || _photos.isNotEmpty),
                enabled: callable && failure != TalkFailure.enough,
                onSend: _send,
                canAttach: !_reading && _room > 0,
                onAttach: source == null ? null : () => _attach(source),
                onPaste: source == null || !source.takesDrops
                    ? null
                    : () => _paste(source),
                quick:
                    _text.text.trim().isEmpty &&
                        _photos.isEmpty &&
                        !_reading &&
                        !busy &&
                        canSend
                    ? _quick
                    : null,
                voice: _voice,
                micEnabled: !busy,
              ),
            ],
          );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final bool wide = trainIsWide(context) && box.maxWidth >= 640;
        final Widget column = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: thread),
            // With photos, large text and the keyboard up, the foot can be
            // taller than what is left: it scrolls, the field in view.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight),
              child: SingleChildScrollView(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(
                  DialSpace.gutter,
                  0,
                  DialSpace.gutter,
                  DialSpace.s,
                ),
                child: foot,
              ),
            ),
          ],
        );
        if (!wide) return column;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(flex: 3, child: column),
            Expanded(
              flex: 2,
              child: _Side(
                state: state,
                callable: callable,
                allowed: allowed,
                now: now,
              ),
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// The thread

/// One thing in the thread, in time order.
sealed class _Item {
  const _Item(this.at);

  final DateTime at;
}

class _MessageItem extends _Item {
  _MessageItem(this.stored, {this.debriefed, this.fresh = false})
    : super(stored.message.at);

  final StoredMessage stored;
  final SessionLog? debriefed;
  final bool fresh;
}

/// The person's feedback on a session, as what they said.
class _FeedbackItem extends _Item {
  _FeedbackItem(this.log, this.sentences, this.session) : super(log.loggedAt!);

  final SessionLog log;
  final List<String> sentences;
  final String? session;
}

/// A breach the app answered itself.
class _DecisionItem extends _Item {
  _DecisionItem(this.log, this.line)
    : super(log.loggedAt!.subtract(const Duration(milliseconds: 1)));

  final SessionLog log;
  final String line;
}

String? _sessionTitle(SessionLog l) => l.served?.spec.title;

String? _stepName(SessionLog l, int step) {
  final List<StepSpec>? steps = l.served?.spec.steps;
  if (steps == null || step < 0 || step >= steps.length) return null;
  return steps[step].name ?? variantName(steps[step].variant);
}

class _Thread extends StatelessWidget {
  const _Thread({
    required this.messages,
    required this.logs,
    required this.profile,
    required this.busy,
    required this.asking,
    this.pending,
    this.unsent = false,
    this.tail,
    required this.fresh,
    required this.more,
    required this.now,
  });

  /// Newest first, as stored.
  final List<StoredMessage> messages;
  final List<SessionLog> logs;
  final TrainingProfile? profile;
  final bool busy;
  final CoachTrigger? asking;

  /// What the person just sent, shown until the stored thread holds it.
  final TurnAsk? pending;

  /// [pending] failed to reach the coach.
  final bool unsent;

  /// Last in the thread, under every message.
  final Widget? tail;
  final Set<String> fresh;
  final VoidCallback? more;
  final DateTime now;

  List<_Item> _items() {
    final List<StoredMessage> oldest = messages.reversed.toList();
    final List<CoachMessage> plain = <CoachMessage>[
      for (final StoredMessage m in oldest) m.message,
    ];
    final DateTime? from = more == null || oldest.isEmpty
        ? null
        : oldest.first.message.at;
    final List<_Item> items = <_Item>[
      for (final (int i, StoredMessage m) in oldest.indexed)
        _MessageItem(
          m,
          debriefed: debriefedLog(plain, i, logs),
          fresh: !fresh.contains(m.id),
        ),
      for (final SessionLog l in logs)
        if (l.loggedAt case final DateTime at
            when (from == null || at.isAfter(from)) &&
                !at.isAfter(now)) ...<_Item>[
          for (final BreachRecord b in l.breaches)
            if (b.by == BreachBy.device)
              _DecisionItem(
                l,
                deviceDecisionLine(b, stepName: _stepName(l, b.step)),
              ),
          if (l.feedback case final f? when !f.isEmpty)
            _FeedbackItem(
              l,
              feedbackSentences(f, stepName: (int step) => _stepName(l, step)),
              _sessionTitle(l),
            ),
        ],
    ];
    items.sort((_Item a, _Item b) => a.at.compareTo(b.at));
    return items;
  }

  /// Whether the stored thread does not hold [ask] yet. Photos are told by
  /// their documents, since two messages may have the same words, or none.
  bool _waits(TurnAsk ask) {
    if (ask.photos.isNotEmpty) {
      final String doc = ask.photos.first.doc;
      return !messages.any((StoredMessage m) => m.message.photos.contains(doc));
    }
    final CoachMessage? newest = messages.firstOrNull?.message;
    return (ask.text ?? '').isNotEmpty &&
        !(newest?.role == MessageRole.person && newest?.text == ask.text);
  }

  @override
  Widget build(BuildContext context) {
    final List<_Item> items = _items();
    final DateTime today = startOfDay(now);
    // Oldest first, with a heading at each new day.
    final List<Widget> rows = <Widget>[
      if (more != null) _Earlier(onTap: more!),
    ];
    DateTime? day;
    _Item? before;
    for (final _Item item in items) {
      final DateTime d = startOfDay(item.at);
      if (day != d) {
        rows.add(_DayHeading(chatDayWords(d, today)));
        day = d;
        before = null;
      }
      rows.add(_row(item, before));
      before = item;
    }
    if (pending case final TurnAsk ask when _waits(ask)) {
      if (day != today) rows.add(_DayHeading(chatDayWords(today, today)));
      rows.add(
        _PersonBubble(
          eyebrow: unsent
              ? 'Not sent'
              : before is _MessageItem &&
                    before.stored.message.role == MessageRole.person
              ? null
              : 'You',
          at: now,
          lines: <String>[?ask.text],
          photos: <ShownPhoto>[
            for (final SentPhoto p in ask.photos) ShownPhoto.unsent(p.jpeg),
          ],
        ),
      );
    }
    if (busy) rows.add(_Thinking(trigger: asking));
    if (tail case final Widget t) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(top: DialSpace.l),
          child: t,
        ),
      );
    }
    return ListView(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(
        DialSpace.gutter,
        DialSpace.xs,
        DialSpace.gutter,
        DialSpace.m,
      ),
      children: rows.reversed.toList(),
    );
  }

  Widget _row(_Item item, _Item? before) {
    final bool joined = switch ((before, item)) {
      (
        _MessageItem(stored: final StoredMessage a),
        _MessageItem(stored: final StoredMessage b),
      ) =>
        a.message.role == b.message.role &&
            b.message.role != MessageRole.event &&
            b.message.at.difference(a.message.at) <
                const Duration(minutes: 10) &&
            b.message.verdictGrade == null &&
            b.message.commendation == null &&
            b.message.trigger != CoachTrigger.afterSession &&
            // A message with a cost shows it in its own header.
            b.message.cost == null,
      _ => false,
    };
    return switch (item) {
      _MessageItem(
        :final StoredMessage stored,
        :final debriefed,
        :final fresh,
      ) =>
        _Arrive(
          key: ValueKey<String>(stored.id),
          animate: fresh,
          child: _MessageView(
            message: stored.message,
            joined: joined,
            debriefed: debriefed,
            pounds: profile?.liftsInPounds ?? false,
            typed: fresh,
          ),
        ),
      _FeedbackItem(:final List<String> sentences, :final String? session) =>
        _PersonBubble(
          eyebrow: session == null ? 'After your session' : 'After $session',
          at: item.at,
          lines: sentences,
        ),
      _DecisionItem(:final String line) => _EventLine(
        glyph: TrainGlyph.bolt,
        text: line,
      ),
    };
  }
}

/// A message arriving while the thread is open rises into place
/// (`TrainMotion.setDone`); under reduce motion it fades in.
class _Arrive extends StatelessWidget {
  const _Arrive({super.key, required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // A terminal prints a line where it goes; the coach's words type.
    if (!animate || skinSquare(context)) return child;
    final bool still = trainStill(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: trainDuration(context, TrainMotion.setDone),
      curve: still ? Curves.linear : DialMotion.enter,
      child: child,
      builder: (BuildContext context, double t, Widget? child) => Opacity(
        opacity: t,
        child: still
            ? child
            : Transform.translate(
                offset: Offset(0, 14 * (1 - t)),
                child: child,
              ),
      ),
    );
  }
}

class _Earlier extends StatelessWidget {
  const _Earlier({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: DialSpace.s),
    child: Center(
      child: skinSquare(context)
          ? TermAction(label: 'Show earlier messages', onTap: onTap)
          : TrainButton(
              label: 'Show earlier messages',
              kind: TrainButtonKind.quiet,
              expand: false,
              onPressed: onTap,
            ),
    ),
  );
}

class _DayHeading extends StatelessWidget {
  const _DayHeading(this.words);

  final String words;

  @override
  Widget build(BuildContext context) {
    if (skinSquare(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: DialSpace.l, bottom: DialSpace.xs),
        child: Semantics(header: true, child: TermRule(words)),
      );
    }
    final DialColors dial = DialColors.of(context);
    final Widget rule = Expanded(
      child: SizedBox(height: 1, child: ColoredBox(color: dial.line)),
    );
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.xl, bottom: DialSpace.xs),
      child: Semantics(
        header: true,
        child: Row(
          children: <Widget>[
            rule,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                words.toUpperCase(),
                style: TrainTypeScale.eyebrow.copyWith(color: dial.muted),
              ),
            ),
            rule,
          ],
        ),
      ),
    );
  }
}

/// The small line over a run of messages: who, and when.
class _Eyebrow extends StatelessWidget {
  const _Eyebrow({required this.words, required this.coach});

  final String words;
  final bool coach;

  @override
  Widget build(BuildContext context) {
    final Color ink = coach
        ? TrainColors.of(context).accent.ink
        : DialColors.of(context).muted;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (coach) ...<Widget>[
            TrainIcon(TrainGlyph.coach, size: 15, color: ink),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              words.toUpperCase(),
              style: TrainTypeScale.eyebrow.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

String _coachEyebrow(CoachMessage m, SessionLog? debriefed) {
  final double? cost = m.cost;
  return <String>[
    _coachWho(m, debriefed),
    chatClock(m.at),
    if (cost != null) chatCost(cost),
  ].join(' · ');
}

/// The coach's header as a log line: the time, then "coach", then why it
/// spoke and what it cost.
Widget _termCoachHeader(
  BuildContext context,
  CoachMessage m,
  SessionLog? debriefed,
) {
  final String who = _coachWho(m, debriefed);
  final String why = who.startsWith('Your coach')
      ? who.substring('Your coach'.length).replaceFirst(RegExp(r'^,?\s*'), '')
      : who;
  final double? cost = m.cost;
  return Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: TermHeader(
      time: chatClock(m.at),
      who: 'coach',
      whoColor: TermColors.of(context).coach,
      rest: <String>[
        if (why.isNotEmpty) _lowerFirst(why),
        if (cost != null) chatCost(cost),
      ],
    ),
  );
}

String _lowerFirst(String s) =>
    s.isEmpty ? s : '${s[0].toLowerCase()}${s.substring(1)}';

String _coachWho(CoachMessage m, SessionLog? debriefed) {
  final String? title = debriefed == null ? null : _sessionTitle(debriefed);
  return switch (m.trigger) {
    CoachTrigger.afterSession =>
      title == null ? 'After your session' : 'After $title',
    CoachTrigger.weekStart => 'Your coach on the week ahead',
    CoachTrigger.verdictDue => 'Your coach on last week',
    CoachTrigger.checkIn => 'Your coach, checking in',
    CoachTrigger.breach => 'Your coach, mid-session',
    CoachTrigger.intakeDone => 'Your coach on your answers',
    _ => 'Your coach',
  };
}

/// The paragraphs of a message: the first in the larger face, as the
/// coach's cards set it.
class _Paragraphs extends StatelessWidget {
  const _Paragraphs(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final List<String> parts = <String>[
      for (final String p in text.split(RegExp(r'\n\s*\n')))
        if (p.trim().isNotEmpty) p.trim(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final (int i, String p) in parts.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: SelectableText(
              p,
              style: (i == 0 ? DialTypeScale.bodyL : DialTypeScale.body)
                  .copyWith(color: color),
            ),
          ),
      ],
    );
  }
}

BorderRadius _bubble({required bool mine, bool joined = false}) =>
    BorderRadius.only(
      topLeft: Radius.circular(!mine && joined ? 8 : DialRadius.tile + 4),
      topRight: Radius.circular(mine && joined ? 8 : DialRadius.tile + 4),
      bottomLeft: Radius.circular(mine ? DialRadius.tile + 4 : 8),
      bottomRight: Radius.circular(mine ? 8 : DialRadius.tile + 4),
    );

/// One stored message, as its role draws it.
class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.message,
    required this.joined,
    this.debriefed,
    this.pounds = false,
    this.typed = false,
  });

  final CoachMessage message;
  final bool joined;
  final SessionLog? debriefed;
  final bool pounds;

  /// Arrived while the thread was open: under Terminal its words type.
  final bool typed;

  @override
  Widget build(BuildContext context) {
    if (message.role == MessageRole.event) {
      final bool undid = message.undid != null;
      return _EventLine(
        glyph: message.medal != null
            ? TrainGlyph.medal
            : undid
            ? TrainGlyph.swap
            : TrainGlyph.coach,
        text: message.text ?? '',
        earned: message.medal != null,
      );
    }
    if (message.verdictGrade != null || message.commendation != null) {
      return Padding(
        padding: const EdgeInsets.only(top: DialSpace.m),
        child: _Record(message: message),
      );
    }
    if (message.role == MessageRole.person) {
      return _PersonBubble(
        eyebrow: joined ? null : 'You',
        at: message.at,
        lines: <String>[?message.text],
        photos: <ShownPhoto>[
          for (final String doc in message.photos)
            ShownPhoto.kept(doc, at: message.at),
        ],
        joined: joined,
      );
    }
    return _CoachBubble(
      message: message,
      joined: joined,
      debriefed: debriefed,
      pounds: pounds,
      typed: typed,
    );
  }
}

class _CoachBubble extends StatelessWidget {
  const _CoachBubble({
    required this.message,
    required this.joined,
    this.debriefed,
    this.pounds = false,
    this.typed = false,
  });

  final CoachMessage message;
  final bool joined;
  final SessionLog? debriefed;
  final bool pounds;
  final bool typed;

  Widget _seeSession(BuildContext context, SessionLog log) {
    void open() => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SessionDetailPage(logId: log.id)),
    );
    final String label = _sessionTitle(log) == null
        ? 'See the session'
        : 'See ${_sessionTitle(log)}';
    if (skinSquare(context)) return TermAction(label: label, onTap: open);
    return TrainButton(
      label: label,
      kind: TrainButtonKind.quiet,
      expand: false,
      flush: true,
      icon: const TrainIcon(TrainGlyph.progress),
      onPressed: open,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (skinSquare(context)) {
      final String? text = message.text;
      final SessionLog? log = debriefed;
      return Padding(
        padding: EdgeInsets.only(top: joined ? 8 : DialSpace.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (!joined) _termCoachHeader(context, message, log),
            if (text != null && text.isNotEmpty) TermOutput(text, typed: typed),
            if (message.outcomes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _Changes(outcomes: message.outcomes, pounds: pounds),
              ),
            if (log != null) _seeSession(context, log),
          ],
        ),
      );
    }
    final TrainColors train = TrainColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? text = message.text;
    final SessionLog? log = debriefed;
    return Padding(
      padding: EdgeInsets.only(
        top: joined ? 6 : DialSpace.m,
        right: DialSpace.xl,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _readable),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!joined)
                _Eyebrow(words: _coachEyebrow(message, log), coach: true),
              if (text != null && text.isNotEmpty)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: train.accent.wash,
                    borderRadius: _bubble(mine: false, joined: joined),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                    child: _Paragraphs(text, color: scheme.onSurface),
                  ),
                ),
              if (message.outcomes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _Changes(outcomes: message.outcomes, pounds: pounds),
                ),
              if (log != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _seeSession(context, log),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The widest a coach message runs on a wide window, for a readable line.
const double _readable = 600;

class _PersonBubble extends StatelessWidget {
  const _PersonBubble({
    required this.eyebrow,
    required this.at,
    required this.lines,
    this.photos = const <ShownPhoto>[],
    this.joined = false,
  });

  final String? eyebrow;
  final DateTime at;
  final List<String> lines;

  /// Shown over the words, outside the bubble.
  final List<ShownPhoto> photos;
  final bool joined;

  @override
  Widget build(BuildContext context) {
    if (skinSquare(context)) {
      final String time = chatClock(at);
      final bool unsent = eyebrow == 'Not sent';
      // A heading of its own (after a session) goes on a log line.
      final String? about = eyebrow == null || eyebrow == 'You' || unsent
          ? null
          : eyebrow;
      return Padding(
        padding: EdgeInsets.only(top: joined ? 6 : DialSpace.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (about != null)
              TermHeader(
                time: time,
                who: 'you',
                rest: <String>[_lowerFirst(about)],
              ),
            if (photos.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: PhotoGrid(
                  photos: photos,
                  onOpen: (int i) =>
                      PhotoViewer.open(context, photos, first: i),
                ),
              ),
            for (final (int i, String line) in lines.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 2),
                child: TermPromptLine(
                  // Later lines keep the column, as a prompt's do.
                  time: i == 0 ? time : ' ' * time.length,
                  text: line,
                  note: unsent && i == lines.length - 1 ? 'not sent' : null,
                ),
              ),
          ],
        ),
      );
    }
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    return Padding(
      padding: EdgeInsets.only(top: joined ? 6 : DialSpace.m, left: 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (eyebrow != null)
            _Eyebrow(words: '$eyebrow · ${chatClock(at)}', coach: false),
          if (photos.isNotEmpty)
            PhotoGrid(
              photos: photos,
              onOpen: (int i) => PhotoViewer.open(context, photos, first: i),
            ),
          if (photos.isNotEmpty && lines.isNotEmpty) const SizedBox(height: 6),
          if (lines.isNotEmpty)
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                border: Border.all(color: dial.line),
                borderRadius: _bubble(mine: true, joined: joined),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final (int i, String line) in lines.indexed)
                      Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                        child: SelectableText(
                          line,
                          style: DialTypeScale.bodyL.copyWith(
                            fontWeight: FontWeight.w400,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Something that happened rather than was said: a medal, an undo, a call
/// the app made mid-session.
class _EventLine extends StatelessWidget {
  const _EventLine({
    required this.glyph,
    required this.text,
    this.earned = false,
  });

  final TrainGlyph glyph;
  final String text;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    if (skinSquare(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: DialSpace.m),
        child: TermStatus(
          tag: earned ? TermTag.star : TermTag.info,
          text: text,
          textColor: earned ? TermColors.of(context).star : null,
        ),
      );
    }
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final Color ink = earned ? train.done.ink : dial.muted;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DialSpace.l,
        DialSpace.m,
        DialSpace.l,
        0,
      ),
      child: MergeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: TrainIcon(glyph, size: 16, color: ink),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                text,
                style: DialTypeScale.bodyS.copyWith(
                  color: earned ? train.done.ink : dial.muted,
                  fontWeight: earned ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A weekly verdict or a commendation: the grade or the medal beside its
/// heading, the coach's words under it.
class _Record extends StatelessWidget {
  const _Record({required this.message});

  final CoachMessage message;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final String? grade = message.verdictGrade?.letter;
    final DateTime? week = message.verdictWeek;
    final bool commended = grade == null;
    final String heading = !commended
        ? (week == null ? 'Last week' : weekWords(week))
        : message.commendation!;
    if (skinSquare(context)) {
      final TermColors c = TermColors.of(context);
      final TextStyle base = termSessionStyle(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text.rich(
            TextSpan(
              style: base,
              children: <InlineSpan>[
                if (grade != null)
                  TextSpan(
                    text: ' $grade ',
                    semanticsLabel: 'Grade $grade, ',
                    style: TextStyle(
                      color: c.onInverse,
                      backgroundColor: c.bold,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  TextSpan(
                    text: '[${TermTag.star.word}]',
                    semanticsLabel: '',
                    style: TextStyle(
                      color: c.star,
                      fontWeight: FontWeight.w700,
                      fontFeatures: termLiteral,
                    ),
                  ),
                TextSpan(
                  text: commended ? ' Commended: ' : ' Weekly verdict: ',
                  style: TextStyle(color: c.dim),
                ),
                TextSpan(
                  text: heading,
                  style: TextStyle(
                    color: commended ? c.star : c.bold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (message.text case final String text when text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TermOutput(text),
            ),
        ],
      );
    }
    final double disc = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: TrainTypeScale.numeralMaxScale).scale(52);
    return TrainCard(
      hue: commended ? train.done : null,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: commended ? train.done.fill : dial.surface2,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: disc,
                  child: Center(
                    child: commended
                        ? TrainIcon(
                            TrainGlyph.medal,
                            size: disc * 0.46,
                            color: train.onFill,
                          )
                        : TrainNumeral(
                            grade,
                            size: TrainNumeralSize.m,
                            semanticsLabel: 'Grade $grade',
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      (commended ? 'Commended' : 'Weekly verdict')
                          .toUpperCase(),
                      style: TrainTypeScale.eyebrow.copyWith(
                        color: commended ? train.done.ink : dial.muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      heading,
                      style: DialTypeScale.displayM.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (message.text case final String text
              when text.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            _Paragraphs(text, color: theme.colorScheme.onSurface),
          ],
        ],
      ),
    );
  }
}

TrainGlyph _glyphFor(ActionOutcome o) {
  if (!o.applied) return refusedForUpdate(o) ? TrainGlyph.up : TrainGlyph.stop;
  return switch (o.type) {
    'move_session' => TrainGlyph.plan,
    'skip_session' || 'write_off_owed' => TrainGlyph.skip,
    'commit' => TrainGlyph.flag,
    'commend' || 'weekly_verdict' => TrainGlyph.medal,
    'credit_workout' => TrainGlyph.watch,
    'record_retest' => TrainGlyph.progress,
    'end_session' => TrainGlyph.stop,
    'decide' => TrainGlyph.bolt,
    'ask_intake' || 'remember' || 'forget' || 'mark_stale' => TrainGlyph.coach,
    'log_habit' => TrainGlyph.progress,
    'schedule_check_in' || 'notify' => TrainGlyph.today,
    'log_meal' ||
    'fix_meal' ||
    'save_food' ||
    'save_batch' ||
    'kitchen_set' ||
    'kitchen_add' ||
    'kitchen_use' ||
    'set_meal_plan' => TrainGlyph.food,
    'log_weight' => TrainGlyph.scale,
    'note_photo' => TrainGlyph.photo,
    _ => TrainGlyph.swap,
  };
}

/// What the coach's actions did, a row each under its words: the change in
/// plain words with what it was and what it is now, Undo while the state
/// can take it back, a product page to copy, a question to answer.
class _Changes extends ConsumerWidget {
  const _Changes({required this.outcomes, this.pounds = false});

  final List<ActionOutcome> outcomes;
  final bool pounds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime now = clock.now();
    final CoachState? state = ref.watch(coachStateProvider).value;
    final Set<String> undoable = <String>{
      for (final UndoRecord u in state?.undos ?? const <UndoRecord>[])
        if (u.until.isAfter(now)) u.id,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (int i, ActionOutcome o) in outcomes.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
            child: _ChangeRow(
              outcome: o,
              undo: o.undo != null && undoable.contains(o.undo) ? o.undo : null,
              question: o.type == 'ask_intake' && o.applied
                  ? _askedQuestion(o, state)
                  : null,
              answers: state?.intake.answers ?? const <String, IntakeAnswer>{},
              pounds: pounds,
            ),
          ),
      ],
    );
  }
}

IntakeQuestion? _askedQuestion(ActionOutcome o, CoachState? state) {
  final String? summary = o.summary;
  if (summary == null || state == null) return null;
  for (final IntakeQuestion q in state.intake.coachQuestions) {
    if (summary == 'Asked: ${q.text}') return q;
  }
  return null;
}

String _answerWords(IntakeAnswer a) {
  if (a.skipped) return 'Skipped';
  if (a.yes case final bool yes) return yes ? 'Yes' : 'No';
  if (a.choices case final List<String> c when c.isNotEmpty) {
    return c.join(', ');
  }
  if (a.number case final num n) {
    return n == n.roundToDouble() ? '${n.round()}' : '$n';
  }
  return a.text ?? '';
}

class _ChangeRow extends ConsumerStatefulWidget {
  const _ChangeRow({
    required this.outcome,
    required this.undo,
    required this.question,
    required this.answers,
    required this.pounds,
  });

  final ActionOutcome outcome;
  final String? undo;
  final IntakeQuestion? question;
  final Map<String, IntakeAnswer> answers;
  final bool pounds;

  @override
  ConsumerState<_ChangeRow> createState() => _ChangeRowState();
}

const Map<String, String> _undoRefusals = <String, String>{
  'gone': 'It can no longer be undone.',
  'changed': 'Something since has changed it, so it can’t be undone.',
  'offline': 'You’re offline. Try again once you’re back.',
};

class _ChangeRowState extends ConsumerState<_ChangeRow> {
  bool _working = false;
  String? _note;
  bool _copied = false;

  Future<void> _undo(String id) async {
    setState(() {
      _working = true;
      _note = null;
    });
    final String? refused = await ref.read(coachTalkProvider).undo(id);
    if (!mounted) return;
    setState(() {
      _working = false;
      _note = refused == null
          ? null
          : _undoRefusals[refused] ?? 'That couldn’t be undone. Try again.';
    });
  }

  Future<void> _copy(String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  Future<void> _answer(IntakeQuestion q, IntakeAnswer a) async {
    setState(() {
      _working = true;
      _note = null;
    });
    final IntakeSave saved = await ref
        .read(intakeStoreProvider)
        .update(answerEdit(q.id, a));
    if (!mounted) return;
    setState(() {
      _working = false;
      _note = switch (saved) {
        IntakeSave.saved => null,
        IntakeSave.offline =>
          'Saved here; it reaches your coach once '
              'you’re back online.',
        _ => 'Not saved. Try again.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final ActionOutcome o = widget.outcome;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    // A terminal sets every line in one size.
    final TextStyle small = skinSquare(context)
        ? termSessionStyle(context)
        : DialTypeScale.bodyS;
    final bool refused = !o.applied;
    final String? hint = outcomeHint(o);
    // A meal's line gives its items, its figures and whether they are an
    // estimate, which its values alone would drop.
    final DateTime? mealDay = o.applied ? o.day : null;
    // A change that carries its values names the thing; any other, the
    // line that says what was done.
    final String? thing =
        o.applied && mealDay == null && o.was != null && o.now != null
        ? o.what
        : null;
    final IntakeQuestion? q = widget.question;
    final IntakeAnswer? answered = q == null ? null : widget.answers[q.id];
    // A habit entry that took a tap, while it still holds it.
    final MatchedEntry? took =
        o.applied &&
            o.type == 'log_habit' &&
            o.matched.isNotEmpty &&
            widget.undo != null &&
            (ref
                    .watch(coachStateProvider)
                    .value
                    ?.undos
                    .where((UndoRecord u) => u.id == widget.undo)
                    .firstOrNull
                    ?.took
                    .isNotEmpty ??
                false)
        ? o.matched.first
        : null;
    final String? tookName = took == null
        ? null
        : ref
              .watch(viceListProvider)
              .value
              ?.where((Vice v) => v.id == took.habit)
              .firstOrNull
              ?.name;

    final List<Widget> below = <Widget>[
      if (took != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            'Counted once.',
            style: small.copyWith(color: dial.muted),
          ),
        ),
      if (hint != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(hint, style: small.copyWith(color: scheme.onSurface)),
        ),
      if (q != null && answered != null && !answered.skipped)
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(
            'You answered: ${_answerWords(answered)}',
            style: small.copyWith(color: dial.muted),
          ),
        ),
      if (q != null && (answered == null || answered.skipped))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _Answer(
            question: q,
            enabled: !_working,
            onAnswer: (IntakeAnswer a) => _answer(q, a),
          ),
        ),
      if (_note case final String note)
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(note, style: small.copyWith(color: scheme.error)),
        ),
    ];

    final Widget? undo = widget.undo == null
        ? null
        : _RowAction(
            label: 'Undo',
            flush: mealDay != null || took != null,
            onTap: _working ? null : () => _undo(widget.undo!),
          );
    if (took != null) {
      below.add(
        Wrap(
          spacing: 20,
          children: <Widget>[
            _RowAction(
              label: CoachMealRow.another,
              flush: true,
              onTap: _working
                  ? null
                  : () => unawaited(
                      sayEdit(
                        ScaffoldMessenger.of(context),
                        () => ref
                            .read(oneEventProvider)
                            .itWasAnotherEntry(widget.undo!),
                        done: 'Logged as another',
                      ),
                    ),
            ),
            ?undo,
          ],
        ),
      );
    }
    if (mealDay != null) {
      return CoachMealRow(
        outcome: o,
        line: outcomeLine(o),
        below: below,
        undo: undo,
        action: (String label, VoidCallback? onTap) =>
            _RowAction(label: label, flush: true, onTap: onTap),
      );
    }

    return TrainChangeRow(
      what:
          thing ??
          (took == null
              ? outcomeLine(o)
              : 'Matched to your ${formatTime(took.at, alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}'
                    '${tookName == null ? ' entry' : ' $tookName'}'),
      spoken: o.est ? o.summary : null,
      was: thing == null ? null : o.was,
      now: thing == null ? null : o.now,
      glyph: _glyphFor(o),
      glyphColor: refused
          ? (refusedForUpdate(o) ? scheme.onSurface : scheme.error)
          : null,
      quiet: refused,
      mendable: refusedForUpdate(o),
      below: below,
      actions: <Widget>[
        if (o.link case final String link when o.applied)
          _RowAction(
            label: _copied ? 'Link copied' : 'Copy link',
            onTap: () => _copy(link),
          ),
        if (took == null) ?undo,
      ],
    );
  }
}

/// A row's own small action: Undo, Copy link.
class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.label,
    required this.onTap,
    this.flush = false,
  });

  final String label;

  /// Starts where the text above it does, under a row rather than after it.
  final bool flush;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (skinSquare(context)) return TermAction(label: label, onTap: onTap);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: flush ? 0 : 10),
            child: Align(
              alignment: flush
                  ? AlignmentDirectional.centerStart
                  : Alignment.center,
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: DialTypeScale.label.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: onTap == null
                      ? DialColors.of(context).muted
                      : scheme.onSurface,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A question the coach asked, answered where it was asked when it is a
/// choice or a yes or no; anything longer opens the intake.
class _Answer extends StatelessWidget {
  const _Answer({
    required this.question,
    required this.enabled,
    required this.onAnswer,
  });

  final IntakeQuestion question;
  final bool enabled;
  final ValueChanged<IntakeAnswer> onAnswer;

  @override
  Widget build(BuildContext context) {
    final DateTime now = clock.now();
    final TrainHue accent = TrainColors.of(context).accent;
    if (skinSquare(context)) {
      // A terminal's choices: each a word in brackets.
      final List<(String, IntakeAnswer)> picks = switch (question.kind) {
        IntakeKind.yesNo => <(String, IntakeAnswer)>[
          ('Yes', IntakeAnswer(at: now, yes: true)),
          ('No', IntakeAnswer(at: now, yes: false)),
        ],
        IntakeKind.choice => <(String, IntakeAnswer)>[
          for (final String c in question.choices)
            (c, IntakeAnswer(at: now, choices: <String>[c])),
        ],
        _ => const <(String, IntakeAnswer)>[],
      };
      return Wrap(
        spacing: 14,
        children: <Widget>[
          for (final (String label, IntakeAnswer a) in picks)
            TermAction(label: label, onTap: enabled ? () => onAnswer(a) : null),
          if (picks.isEmpty)
            TermAction(
              label: 'Answer',
              onTap: enabled
                  ? () => Navigator.of(context).pushNamed(IntakePage.route)
                  : null,
            ),
        ],
      );
    }
    return switch (question.kind) {
      IntakeKind.yesNo => TrainChoiceChips<bool>(
        options: const <(bool, String)>[(true, 'Yes'), (false, 'No')],
        selected: const <bool>{},
        dense: true,
        hue: accent,
        onTap: enabled
            ? (bool yes) => onAnswer(IntakeAnswer(at: now, yes: yes))
            : null,
      ),
      IntakeKind.choice => TrainChoiceChips<String>(
        options: <(String, String)>[
          for (final String c in question.choices) (c, c),
        ],
        selected: const <String>{},
        dense: true,
        hue: accent,
        onTap: enabled
            ? (String c) =>
                  onAnswer(IntakeAnswer(at: now, choices: <String>[c]))
            : null,
      ),
      _ => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TrainButton(
          label: 'Answer',
          kind: TrainButtonKind.outline,
          expand: false,
          onPressed: enabled
              ? () => Navigator.of(context).pushNamed(IntakePage.route)
              : null,
        ),
      ),
    };
  }
}

/// The coach's side while a turn runs: a live dot and what it is doing.
class _Thinking extends StatelessWidget {
  const _Thinking({required this.trigger, this.still = false});

  final CoachTrigger? trigger;

  /// Held still, where nothing on screen may loop (the player's sheet).
  final bool still;

  @override
  Widget build(BuildContext context) {
    if (skinSquare(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: DialSpace.m),
        child: Semantics(
          liveRegion: true,
          child: TermSpinner(words: '${thinkingWords(trigger)}…', still: still),
        ),
      );
    }
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.m, right: DialSpace.xl),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          liveRegion: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: train.accent.wash,
              borderRadius: _bubble(mine: false),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 18, 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TrainLiveDot(
                    hue: train.accent,
                    size: 9,
                    t: still ? 0.4 : null,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${thinkingWords(trigger)}…',
                      style: DialTypeScale.body.copyWith(color: dial.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FailureNotice extends StatelessWidget {
  const _FailureNotice({required this.failure, required this.onRetry});

  final TalkFailure failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ({String title, String body, bool retry}) w = failureWords(failure);
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.xs),
      child: Semantics(
        liveRegion: true,
        child: _Notice(
          danger: failure != TalkFailure.enough,
          icon: StrokeIcon(
            failure == TalkFailure.offline
                ? DialGlyph.cloudOff
                : DialGlyph.alert,
          ),
          title: w.title,
          body: w.body,
          action: w.retry && onRetry != null ? CoachChatPage.retry : null,
          onAction: onRetry,
        ),
      ),
    );
  }
}

/// [TrainNotice], or under Terminal the line a terminal prints for it:
/// `[fail]` or `[warn]` with what happened, why under it, and its action.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.title,
    this.body,
    this.icon,
    this.danger = false,
    this.action,
    this.onAction,
  });

  final String title;
  final String? body;
  final Widget? icon;
  final bool danger;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    if (!skinSquare(context)) {
      return TrainNotice(
        title: title,
        body: body,
        icon: icon,
        danger: danger,
        action: action,
        onAction: onAction,
      );
    }
    final TermColors c = TermColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.xs),
      child: TermStatus(
        tag: danger ? TermTag.fail : TermTag.warn,
        text: title,
        textColor: danger ? c.fail : c.warn,
        below: <Widget>[?(body == null ? null : TermNote(body!))],
        actions: <Widget>[
          if (action case final String a)
            TermAction(label: a, onTap: onAction, color: c.warn),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The composer

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.canSend,
    required this.enabled,
    required this.onSend,
    required this.canAttach,
    required this.onAttach,
    required this.onPaste,
    required this.quick,
    required this.voice,
    required this.micEnabled,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final bool canSend;
  final bool enabled;
  final VoidCallback onSend;
  final bool canAttach;

  /// Null hides the attach button.
  final VoidCallback? onAttach;

  /// Takes photos off the clipboard, false when it holds none.
  final Future<bool> Function()? onPaste;

  /// Null hides the quick replies.
  final void Function(String? words)? quick;
  final CoachVoice voice;
  final bool micEnabled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final void Function(String? words)? quick = this.quick;
    final OutlineInputBorder rim = OutlineInputBorder(
      borderRadius: BorderRadius.circular(DialRadius.tile + 4),
      borderSide: BorderSide(color: dial.line),
    );
    final Widget replies = ListenableBuilder(
      listenable: voice,
      builder: (BuildContext context, _) {
        final bool talk = voice.speech != null;
        if (!talk && quick == null) return const SizedBox(height: 8);
        return Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: <Widget>[
                if (talk) CoachTalkToggle(voice: voice),
                if (quick != null && skinSquare(context))
                  for (final (int i, (String label, String? words))
                      in CoachChatPage.quickReplies.indexed)
                    Padding(
                      padding: EdgeInsets.only(left: i == 0 && !talk ? 0 : 14),
                      child: TermAction(
                        label: label,
                        onTap: () => quick(words),
                      ),
                    )
                else if (quick != null)
                  for (final (int i, (String label, String? words))
                      in CoachChatPage.quickReplies.indexed)
                    Padding(
                      padding: EdgeInsets.only(left: i == 0 && !talk ? 0 : 8),
                      child: TrainChoiceChips<int>(
                        options: <(int, String)>[(i, label)],
                        selected: const <int>{},
                        dense: true,
                        onTap: (_) => quick(words),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
    if (skinSquare(context)) return _commandLine(context, replies);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        replies,
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: _PhotoPaste(
                onPaste: onPaste,
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  enabled: enabled,
                  minLines: 1,
                  maxLines: 5,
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
                    fillColor: theme.colorScheme.surfaceContainerLow,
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
                    if (canSend) onSend();
                  },
                ),
              ),
            ),
            if (onAttach != null)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: TrainRoundButton(
                  icon: const TrainIcon(TrainGlyph.photo, size: 22),
                  tooltip: CoachChatPage.attach,
                  size: 46,
                  onPressed: enabled && canAttach ? onAttach : null,
                ),
              ),
            CoachMicButton(voice: voice, enabled: micEnabled),
            const SizedBox(width: 6),
            Semantics(
              label: CoachChatPage.send,
              child: TrainRoundButton(
                icon: const TrainIcon(TrainGlyph.up),
                tooltip: CoachChatPage.send,
                hue: canSend ? train.accent : null,
                size: 46,
                onPressed: canSend ? onSend : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

extension on _Composer {
  /// The composer as a terminal's command line: a rule, the prompt and what
  /// is typed under a block cursor, and its actions in brackets under it.
  Widget _commandLine(BuildContext context, Widget replies) {
    final TermColors c = TermColors.of(context);
    final TextStyle typed = termSessionStyle(context).copyWith(color: c.typed);
    final double cell = termCell(context, typed);
    final double line = MediaQuery.textScalerOf(
      context,
    ).scale(typed.fontSize! * typed.height!);
    final Widget prompt = Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ExcludeSemantics(
        child: Text(
          r'$ ',
          style: typed.copyWith(
            color: enabled ? c.prompt : c.dim,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    final Widget field = _PhotoPaste(
      onPaste: onPaste,
      child: TextField(
        controller: controller,
        focusNode: focus,
        enabled: enabled,
        minLines: 1,
        maxLines: 5,
        maxLength: maxPersonMessage,
        textCapitalization: TextCapitalization.sentences,
        style: typed,
        cursorWidth: cell,
        cursorHeight: line,
        cursorRadius: Radius.zero,
        cursorColor: c.prompt,
        cursorOpacityAnimates: false,
        decoration: InputDecoration(
          hintText: CoachChatPage.hint,
          hintStyle: typed.copyWith(color: c.dim),
          counterText: '',
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
        onSubmitted: (_) {
          if (canSend) onSend();
        },
      ),
    );
    final TermAction send = TermAction(
      label: CoachChatPage.send,
      word: 'send',
      color: c.prompt,
      onTap: canSend ? onSend : null,
    );
    // Photos and the mic go on a line of their own, so the field keeps
    // most of the line at 320 pt.
    final List<Widget> extras = <Widget>[
      if (onAttach != null)
        TermAction(
          label: CoachChatPage.attach,
          word: 'photo',
          onTap: enabled && canAttach ? onAttach : null,
        ),
      CoachMicButton(voice: voice, enabled: micEnabled),
    ];
    final bool narrow = termNarrow(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        replies,
        SizedBox(
          height: 1,
          child: ColoredBox(color: c.dim.withValues(alpha: 0.5)),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            prompt,
            Expanded(child: field),
            // On the field's first line, where Return would be.
            if (!narrow)
              Padding(
                padding: const EdgeInsets.only(left: 10, top: 6),
                child: send,
              ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 14,
          children: <Widget>[...extras, if (narrow) send],
        ),
      ],
    );
  }
}

/// Offers a paste to [onPaste] first; with no photo on the clipboard the
/// field pastes its text as ever.
class _PhotoPaste extends StatelessWidget {
  const _PhotoPaste({required this.onPaste, required this.child});

  final Future<bool> Function()? onPaste;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Future<bool> Function()? onPaste = this.onPaste;
    if (onPaste == null) return child;
    return Actions(
      actions: <Type, Action<Intent>>{PasteTextIntent: _PasteAction(onPaste)},
      child: child,
    );
  }
}

class _PasteAction extends Action<PasteTextIntent> {
  _PasteAction(this.onPaste);

  final Future<bool> Function() onPaste;

  @override
  Future<void> invoke(PasteTextIntent intent) async {
    // Set only while this runs, so read before the wait.
    final Action<PasteTextIntent>? field = callingAction;
    if (!await onPaste()) field?.invoke(intent);
  }
}

// ---------------------------------------------------------------------------
// States with no thread

/// A new person's conversation: an invitation to write, a few ways to
/// start, and the intake while it waits.
class _Empty extends StatelessWidget {
  const _Empty({required this.intake, required this.onStarter});

  final IntakeCardState? intake;
  final ValueChanged<String> onStarter;

  static const List<String> starters = <String>[
    'What’s my week?',
    'I can’t train on Friday',
    'I only have 20 minutes today',
    'I want to get stronger',
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final IntakeCardState? intake = this.intake;
    final bool square = skinSquare(context);
    // At large text the drawing gives the words the room.
    final double art = MediaQuery.textScalerOf(context).scale(16) > 24
        ? 72
        : 96;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        DialSpace.gutter,
        DialSpace.xl,
        DialSpace.gutter,
        DialSpace.l,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // The bubble's outer edge sits 11 units into its 96-unit grid;
          // moved left by that so it lines up with the title.
          // A terminal opens on words, not a drawing.
          if (!square) ...<Widget>[
            Transform.translate(
              offset: Offset(-art * 11 / 96, 0),
              child: InkArtView(
                InkArt.talk,
                size: art,
                wash: train.accent.wash,
              ),
            ),
            const SizedBox(height: DialSpace.m),
          ],
          Semantics(
            header: true,
            child: Text(
              CoachChatPage.emptyTitle,
              style: square
                  ? termSessionStyle(context).copyWith(
                      color: TermColors.of(context).bold,
                      fontWeight: FontWeight.w700,
                    )
                  : DialTypeScale.displayL.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            CoachChatPage.empty,
            style: (square ? termSessionStyle(context) : DialTypeScale.bodyL)
                .copyWith(fontWeight: FontWeight.w400, color: dial.muted),
          ),
          const SizedBox(height: DialSpace.l),
          const TrainSectionLabel('Start with'),
          if (square)
            Wrap(
              spacing: 14,
              children: <Widget>[
                for (final String s in starters)
                  TermAction(label: s, onTap: () => onStarter(s)),
              ],
            )
          else
            TrainChoiceChips<String>(
              options: <(String, String)>[
                for (final String s in starters) (s, s),
              ],
              selected: const <String>{},
              onTap: onStarter,
            ),
          if (intake != null) ...<Widget>[
            const SizedBox(height: DialSpace.xl),
            _IntakeCard(state: intake),
          ],
        ],
      ),
    );
  }
}

class _IntakeCard extends StatelessWidget {
  const _IntakeCard({required this.state});

  final IntakeCardState state;

  @override
  Widget build(BuildContext context) {
    final (String title, String detail, String action) = switch (state) {
      IntakeCardState.start => (
        'Brief your coach',
        'About 15 minutes: your goals, body, time and kit. Skip anything.',
        'Start',
      ),
      IntakeCardState.resume => (
        'Finish briefing your coach',
        'It picks up where you stopped.',
        'Carry on',
      ),
      IntakeCardState.reask => (
        'Where you are now',
        'Five minutes of fresh numbers, so your coach plans from today.',
        'Update',
      ),
    };
    return TrainCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TrainInboxRow(
        icon: const TrainIcon(TrainGlyph.coach),
        hue: TrainColors.of(context).accent,
        title: title,
        detail: detail,
        action: action,
        onTap: () => Navigator.of(context).pushNamed(
          state == IntakeCardState.reask
              ? IntakePage.reaskRoute
              : IntakePage.route,
        ),
      ),
    );
  }
}

/// The coach can't be reached from this account or build: why, what
/// reaching it shares, and the way to turn it on.
class _CoachOff extends StatelessWidget {
  const _CoachOff({required this.allowed, this.centred = false});

  final bool allowed;
  final bool centred;

  static const String shares =
      'Talking to your coach sends Penchant’s server and Anthropic’s Claude '
      'your words and any photos you attach, with your age, weight, training days and kit, your intake '
      'answers, its notes on you, your plan for the next two weeks, the last '
      'four weeks’ sessions with your notes, your meals for the last week '
      'with the food and drink your taps log and the time of each, '
      'the foods you’ve saved, your last 20 messages, what it noted of your '
      'photos and any it asks to see again, and Health, habits and calendar busy times '
      'if they are on in Coach settings. Taps can be switched off there, habit '
      'by habit.';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool square = skinSquare(context);
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!square) ...<Widget>[
          Text(
            'YOUR COACH IS OFF',
            style: TrainTypeScale.eyebrow.copyWith(
              color: DialColors.of(context).muted,
            ),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          allowed
              ? 'Your coach can’t be reached from this build'
              : 'Add and verify an email to talk to your coach',
          style: DialTypeScale.displayM.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          shares,
          style: DialTypeScale.body.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: DialSpace.m),
        if (!allowed)
          TrainButton(
            label: 'Add an email',
            onPressed: () =>
                Navigator.of(context).pushNamed('/settings/account'),
          ),
        TrainButton(
          label: 'Coach settings',
          kind: TrainButtonKind.quiet,
          onPressed: () =>
              pushSettings<void>(context, const TrainCoachSettingsPage()),
        ),
      ],
    );
    // Under Terminal, a box drawn in lines with its heading in the rule.
    final Widget card = square
        ? TermBox(title: 'Your coach is off', child: words)
        : TrainCard(child: words);
    if (!centred) {
      return Padding(
        padding: const EdgeInsets.only(top: DialSpace.xs),
        child: card,
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        DialSpace.gutter,
        DialSpace.l,
        DialSpace.gutter,
        DialSpace.l,
      ),
      child: card,
    );
  }
}

// ---------------------------------------------------------------------------
// Beside the thread on a wide window

class _Side extends StatelessWidget {
  const _Side({
    required this.state,
    required this.callable,
    required this.allowed,
    required this.now,
  });

  final CoachState? state;
  final bool callable;
  final bool allowed;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final CoachState? s = state;
    final IntakeCardState? intake = s == null
        ? null
        : intakeCardState(s.intake, now);
    final List<Commitment> promises = <Commitment>[
      for (final Commitment c in s?.commitments ?? const <Commitment>[])
        if (c.status == CommitStatus.open) c,
    ]..sort((Commitment a, Commitment b) => a.by.compareTo(b.by));
    final List<MemoryNote> notes = (s?.memory ?? const <MemoryNote>[]).reversed
        .take(6)
        .toList();
    final TextStyle label = DialTypeScale.label.copyWith(
      fontSize: 14,
      color: theme.colorScheme.onSurface,
    );
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: dial.muted);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        DialSpace.s,
        DialSpace.xs,
        DialSpace.gutter,
        DialSpace.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (intake != null && callable) ...<Widget>[
            _IntakeCard(state: intake),
            const SizedBox(height: DialSpace.xl),
          ],
          const TrainSectionLabel('How your coach works'),
          TrainCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  !callable
                      ? 'Off'
                      : (s?.runsPlan ?? false)
                      ? 'Runs your plan'
                      : 'Changes your plan when you ask',
                  style: label,
                ),
                const SizedBox(height: 2),
                Text(
                  !callable
                      ? (allowed
                            ? 'It can’t be reached from this build.'
                            : 'It needs an account with a verified email.')
                      : (s?.runsPlan ?? false)
                      ? 'It writes your weeks, answers after each session '
                            'and checks in without being asked.'
                      : 'It writes nothing until you message it.',
                  style: small,
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TrainButton(
                    label: 'Coach settings',
                    kind: TrainButtonKind.quiet,
                    expand: false,
                    flush: true,
                    onPressed: () => pushSettings<void>(
                      context,
                      const TrainCoachSettingsPage(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (promises.isNotEmpty) ...<Widget>[
            const SizedBox(height: DialSpace.xl),
            TrainSectionLabel(
              'Your promises',
              trailing: TrainTag('${promises.length}'),
            ),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 16,
                children: <Widget>[
                  for (final Commitment c in promises)
                    _SideRow(
                      glyph: TrainGlyph.flag,
                      title: c.what,
                      detail: toBeginningOfSentenceCase(
                        commitmentByWords(c.by, now),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (notes.isNotEmpty) ...<Widget>[
            const SizedBox(height: DialSpace.xl),
            const TrainSectionLabel('What your coach remembers'),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 16,
                children: <Widget>[
                  for (final MemoryNote n in notes)
                    _SideRow(glyph: TrainGlyph.coach, title: n.note),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SideRow extends StatelessWidget {
  const _SideRow({required this.glyph, required this.title, this.detail});

  final TrainGlyph glyph;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: TrainIcon(glyph, size: 16, color: dial.muted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: DialTypeScale.body.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  if (detail != null)
                    Text(
                      detail!,
                      style: DialTypeScale.bodyS.copyWith(color: dial.muted),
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

// ---------------------------------------------------------------------------
// For the player's coach sheet, which shows this session's part of the same
// conversation.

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
      _MessageView(message: message, joined: joined);
}

class CoachThreadWriting extends StatelessWidget {
  const CoachThreadWriting({super.key});

  @override
  Widget build(BuildContext context) =>
      const _Thinking(trigger: null, still: true);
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: DialSpace.s),
    child: Semantics(
      liveRegion: true,
      child: _Notice(
        danger: true,
        icon: const StrokeIcon(DialGlyph.alert),
        title: words,
        action: onRetry == null ? null : CoachChatPage.retry,
        onAction: onRetry,
      ),
    ),
  );
}
