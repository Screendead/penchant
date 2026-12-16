// What the intake needs from the coach's store. The intake reads the state
// through [intakeCoachStateProvider] and writes each change through
// [intakeStoreProvider], which holds edits made offline and retries them.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart' show noJournalKeyMessage;

/// How a write went.
enum IntakeSave {
  saved,

  /// Held in memory and retried when the connection returns.
  offline,

  /// A newer build wrote the state (`CoachState.writable` is false).
  readOnly,

  /// Refused, e.g. `state_full`, or no journal key.
  failed,
}

/// Names a held edit that was not named.
const String heldEdit = 'Not saved: what you told your coach';

abstract interface class IntakeStore {
  /// Applies [edit] to a fresh read of `coachState/{uid}` (a missing one is
  /// `const CoachState()`) and writes it with `rev + 1`, in one
  /// transaction, retried on a stale `rev`. [what] is the banner's line if
  /// this answers [IntakeSave.offline] and the edit is then refused.
  Future<IntakeSave> update(CoachEdit edit, {String what = heldEdit});

  /// The person reached the end of the intake, or of a re-ask round. Starts
  /// an `intakeDone` turn when the coach runs the plan; nothing is sent
  /// otherwise.
  Future<void> intakeDone({required bool reask});
}

/// The person's coach state: loading, then the stored state or
/// `const CoachState()` when there is none.
final intakeCoachStateProvider = Provider.autoDispose<AsyncValue<CoachState>>(
  (ref) => ref
      .watch(coachStateProvider)
      .whenData((CoachState? s) => s ?? const CoachState()),
);

/// Kept alive so edits held offline outlive the page.
final intakeStoreProvider = Provider<IntakeStore>((ref) {
  final CoachIntakeStore store = CoachIntakeStore(ref);
  ref.onDispose(store.dispose);
  return store;
});

class _Held {
  _Held(this.edit, this.what);

  final CoachEdit edit;
  final String what;
  final Stopwatch since = Stopwatch()..start();

  /// How long it was queued before the drain that first tried it started.
  Duration? waited;

  /// How many edits that drain wrote together.
  int batch = 0;

  /// How the last try went; one never tried was dropped with its user.
  IntakeSave outcome = IntakeSave.failed;
}

/// [IntakeStore] over [CoachStore]: edits are written in order, every held
/// edit in one transaction, so none is applied twice. What is held is in memory
/// alone and goes when the app does.
class CoachIntakeStore implements IntakeStore {
  CoachIntakeStore(this._ref);

  static const Duration retryEvery = Duration(seconds: 30);

  final Ref _ref;
  final List<_Held> _held = <_Held>[];
  String? _heldFor;
  CoachState? _written;
  Future<void> _queue = Future<void>.value();
  Timer? _retry;

  @override
  Future<IntakeSave> update(CoachEdit edit, {String what = heldEdit}) async {
    final String? uid = _ref.read(userProvider).value?.uid;
    if (uid == null) return IntakeSave.failed;
    if (_heldFor != uid) {
      _held.clear();
      _heldFor = uid;
      _written = null;
    }
    final _Held held = _Held(edit, what);
    _held.add(held);
    await (_queue = _queue.then((_) => _drain(uid)));
    diag.event(DiagCode.coachEdit, <String, Object>{
      'outcome': held.outcome,
      'waitMs': ?held.waited,
      'ms': held.since.elapsed,
      'batch': held.batch,
    });
    return held.outcome;
  }

  Future<void> _drain(String uid) async {
    if (_held.isEmpty || _heldFor != uid) return;
    final List<_Held> held = List<_Held>.of(_held);
    for (final _Held h in held) {
      h.waited ??= h.since.elapsed;
      h.batch = held.length;
    }
    try {
      _written = await _ref
          .read(coachStoreProvider)
          .update(
            uid,
            (CoachState s) =>
                held.fold(s, (CoachState a, _Held h) => h.edit(a)),
          );
      _held.removeWhere(held.contains);
      if (_held.isEmpty) _stopRetry();
      for (final _Held h in held) {
        h.outcome = IntakeSave.saved;
      }
    } on CoachStateRefused catch (e) {
      _refused(
        uid,
        held,
        e.reason == 'read_only' ? IntakeSave.readOnly : IntakeSave.failed,
        because: switch (e.reason) {
          'read_only' => 'A newer Penchant has changed it since. Update first.',
          'state_full' => 'There’s no room left for it.',
          'no_key' => noJournalKeyMessage,
          _ => 'Your coach’s notes won’t open on this device.',
        },
      );
    } on FirebaseException catch (e, stack) {
      if (e.code == 'unavailable') {
        _retry ??= Timer.periodic(retryEvery, (_) {
          _queue = _queue.then((_) => _drain(uid));
        });
        for (final _Held h in held) {
          h.outcome = IntakeSave.offline;
        }
        return;
      }
      reportError(e, stack, context: 'while saving the coach intake');
      _refused(uid, held, IntakeSave.failed, error: e);
    }
  }

  // Whoever asked just now hears it from [update]; an edit whose page was
  // told it would save later is named in the banner.
  void _refused(
    String uid,
    List<_Held> held,
    IntakeSave outcome, {
    FirebaseException? error,
    String? because,
  }) {
    _held.removeWhere(held.contains);
    if (_held.isEmpty) _stopRetry();
    final Set<String> late = <String>{
      for (final _Held h in held)
        if (h.outcome == IntakeSave.offline) h.what,
    };
    for (final _Held h in held) {
      h.outcome = outcome;
    }
    if (late.isEmpty || _ref.read(userProvider).value?.uid != uid) return;
    final RejectedWrites rejected = _ref.read(rejectedWritesProvider.notifier);
    for (final String what in late) {
      rejected.heldEditRefused(what, error: error, because: because);
    }
  }

  void _stopRetry() {
    _retry?.cancel();
    _retry = null;
  }

  @override
  Future<void> intakeDone({required bool reask}) async {
    final bool runsPlan =
        _written?.runsPlan ??
        _ref.read(coachStateProvider).value?.runsPlan ??
        false;
    if (!runsPlan || _ref.read(coachCallProvider) == null) return;
    await _ref
        .read(coachTalkProvider)
        .turn(const TurnAsk(triggers: <CoachTrigger>[CoachTrigger.intakeDone]));
  }

  void dispose() => _stopRetry();
}
