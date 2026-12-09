// What the debrief does off the page: saves the person's feedback on the
// log, asks the coach for the session's debrief (the `afterSession` turn) at
// most once, and takes back what that turn changed. Kept alive, so a turn
// asked for goes on after the page is left and its state is there when the
// page, or Today, looks again.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/ui/train_ui.dart' show TrainPlace;
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One log's debrief as this launch knows it.
class DebriefAsk {
  const DebriefAsk({this.running = false, this.failure, this.reply});

  /// The turn is on its way to the coach, or the coach is answering.
  final bool running;

  /// Why the last turn asked for wrote nothing.
  final TalkFailure? failure;

  /// The reply as it came back, shown until the chat's stream holds it.
  final CoachMessage? reply;
}

/// Every chat message the device holds, oldest first.
List<CoachMessage> coachMessagesOf(Ref ref) => <CoachMessage>[
  for (final StoredMessage m
      in (ref.read(coachMessagesProvider).value ?? const <StoredMessage>[])
          .reversed)
    m.message,
];

final debriefAsksProvider =
    NotifierProvider<DebriefAsks, Map<String, DebriefAsk>>(DebriefAsks.new);

class DebriefAsks extends Notifier<Map<String, DebriefAsk>> {
  // Logs whose debrief this launch has asked for on its own.
  final Set<String> _asked = <String>{};
  final Set<String> _celebrated = <String>{};

  // Each log as last written from here, for the turn to wait on.
  final Map<String, SessionLog> _saved = <String, SessionLog>{};

  /// How long a turn waits for the saved feedback to show in the logs the
  /// request is built from.
  static const Duration settleWait = Duration(seconds: 8);
  static const Duration _poll = Duration(milliseconds: 100);

  @override
  Map<String, DebriefAsk> build() {
    // A turn reads these as they stand when it goes, perhaps after the page
    // has gone: held so that they are still there.
    ref.listen(sessionLogsProvider, (_, _) {});
    ref.listen(everySessionLogProvider, (_, _) {});
    ref.listen(trainingProfileProvider, (_, _) {});
    ref.listen(coachStateProvider, (_, _) {});
    ref.listen(coachMessagesProvider, (_, _) {});
    return const <String, DebriefAsk>{};
  }

  /// True the first time it is asked for [logId] in this launch: a session
  /// is celebrated once.
  bool takeCelebration(String logId) => _celebrated.add(logId);

  SessionLog? _log(String logId) {
    for (final SessionLog l
        in ref.read(everySessionLogProvider).value ??
            ref.read(sessionLogsProvider).value ??
            const <SessionLog>[]) {
      if (l.id == logId) return l;
    }
    return null;
  }

  void _set(String logId, DebriefAsk? ask) {
    final Map<String, DebriefAsk> next = <String, DebriefAsk>{...state};
    if (ask == null) {
      next.remove(logId);
    } else {
      next[logId] = ask;
    }
    state = next;
  }

  /// Writes [feedback] and [note] on the log, over the log as it stands now
  /// (its heart rate may have landed since the page opened). Null once the
  /// write is on its way, else the words to show.
  Future<String?> save(
    String logId,
    SessionFeedback feedback,
    String? note,
  ) async {
    final SessionLog? log = _log(logId);
    if (log == null) return 'That session is no longer here.';
    final TrackerWrites writes = ref.read(trackerWritesProvider);
    if (!writes.canCreate) return noJournalKeyMessage;
    final SessionLog updated = log.withFeedback(feedback).withNote(note);
    try {
      final SentWrite sent = await writes.updateSessionLog(updated);
      _saved[logId] = updated;
      unawaited(
        ref
            .read(rejectedWritesProvider.notifier)
            .settle(sent, 'Not saved: how a session went')
            .then<void>((_) {}, onError: (Object _) {}),
      );
      return null;
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while saving a session’s feedback');
      return 'Not saved. ${firestoreErrorMessage(e)}';
    }
  }

  /// Called once the feedback is saved or passed over: while the coach runs
  /// the plan, asks for the debrief, unless this launch already has or the
  /// coach has written since the session.
  Future<void> afterFeedback(String logId) async {
    if (ref.read(coachCallProvider) == null) return;
    if (ref.read(coachStateProvider).value?.runsPlan != true) return;
    final SessionLog? log = _log(logId);
    if (log == null || !canAskDebrief(log, clock.now())) return;
    if (coachSpokeSince(log, coachMessagesOf(ref))) return;
    if (!_asked.add(logId)) return;
    await _ask(logId, own: true);
  }

  /// "Ask for your debrief", and "Try again" after a turn that failed.
  Future<void> ask(String logId) {
    _asked.add(logId);
    return _ask(logId, own: false);
  }

  Future<bool> _until(bool Function() test, Duration wait) async {
    final DateTime start = clock.now();
    while (!test()) {
      if (clock.now().difference(start) >= wait || !ref.mounted) return false;
      await Future<void>.delayed(_poll);
    }
    return true;
  }

  Future<void> _ask(String logId, {required bool own}) async {
    if (state[logId]?.running ?? false) return;
    _set(logId, const DebriefAsk(running: true));
    try {
      final CoachTalk talk = ref.read(coachTalkProvider);
      // The request is built from the logs the provider holds when the turn
      // goes: wait for the write just made to show there.
      final SessionLog? saved = _saved[logId];
      String said(SessionLog l) =>
          '${(l.feedback ?? const SessionFeedback()).toStored()} ${l.note}';
      bool settled() {
        for (final SessionLog l
            in ref.read(sessionLogsProvider).value ?? const <SessionLog>[]) {
          if (l.id == logId) return saved == null || said(l) == said(saved);
        }
        return false;
      }

      await _until(settled, settleWait);
      // Whether the coach has already answered is read off the chat.
      await _until(() => ref.read(coachMessagesProvider).hasValue, settleWait);
      // One turn at a time: another may be the very one that answers this.
      await _until(() => !talk.busy, coachTalkTimeout);
      if (!ref.mounted) return;
      final SessionLog? log = _log(logId);
      if (log == null) {
        _set(logId, null);
        return;
      }
      final List<CoachMessage> messages = coachMessagesOf(ref);
      if (debriefOf(log, messages) != null ||
          (own && coachSpokeSince(log, messages))) {
        _set(logId, null);
        return;
      }
      TalkResult result;
      try {
        result = await talk.turn(
          const TurnAsk(triggers: <CoachTrigger>[CoachTrigger.afterSession]),
        );
      } catch (e, stack) {
        reportError(e, stack, context: 'while asking for a debrief');
        result = const TalkResult.failed(TalkFailure.other);
      }
      if (!ref.mounted) return;
      _set(
        logId,
        result.ok
            ? DebriefAsk(
                reply: CoachMessage(
                  role: MessageRole.coach,
                  at: clock.now(),
                  text: result.message ?? '',
                  trigger: CoachTrigger.afterSession,
                  outcomes: result.outcomes,
                ),
              )
            : DebriefAsk(failure: result.failure),
      );
    } catch (e, stack) {
      reportError(e, stack, context: 'while asking for a debrief');
      if (ref.mounted) {
        _set(logId, const DebriefAsk(failure: TalkFailure.other));
      }
    }
  }

  /// Takes back each of [outcomes] the state can still undo, the last made
  /// first (an earlier change cannot be undone while a later one stands on
  /// it). Null when all are back, else why not: `gone`, `changed`,
  /// `offline`, or a store refusal's reason.
  Future<String?> undo(List<ActionOutcome> outcomes) async {
    final CoachTalk talk = ref.read(coachTalkProvider);
    for (final String id in undoOrder(
      outcomes,
      ref.read(coachStateProvider).value?.undos ?? const <UndoRecord>[],
    )) {
      final String? refused = await talk.undo(id);
      if (refused != null) return refused;
    }
    return null;
  }
}

/// The undo ids among [outcomes] that [undos] still holds, last made first.
List<String> undoOrder(List<ActionOutcome> outcomes, List<UndoRecord> undos) {
  final Set<String> live = <String>{for (final UndoRecord u in undos) u.id};
  return <String>[
    for (final ActionOutcome o in outcomes.reversed)
      if (o.undo case final String id when o.applied && live.contains(id)) id,
  ];
}

/// Where Train's home should be once the debrief has closed: the Coach place
/// after "Reply", Today after "Done". The home shows it and clears this.
final debriefLeftForProvider = NotifierProvider<DebriefLeftFor, TrainPlace?>(
  DebriefLeftFor.new,
);

class DebriefLeftFor extends Notifier<TrainPlace?> {
  @override
  TrainPlace? build() => null;

  void go(TrainPlace place) => state = place;

  void clear() => state = null;
}
