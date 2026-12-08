// What the intake needs from the coach's store. The intake reads the state
// through [intakeCoachStateProvider] and writes each change through
// [intakeStoreProvider], which holds edits made offline and retries them.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/intake/intake_edits.dart';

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

abstract interface class IntakeStore {
  /// Applies [edit] to a fresh read of `coachState/{uid}` (a missing one is
  /// `const CoachState()`) and writes it with `rev + 1`, in one
  /// transaction, retried on a stale `rev`.
  Future<IntakeSave> update(CoachEdit edit);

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

/// [IntakeStore] over [CoachStore]: edits are written in order, every held
/// edit in one transaction, so none is applied twice.
class CoachIntakeStore implements IntakeStore {
  CoachIntakeStore(this._ref);

  static const Duration retryEvery = Duration(seconds: 30);

  final Ref _ref;
  final List<CoachEdit> _held = <CoachEdit>[];
  String? _heldFor;
  CoachState? _written;
  Future<IntakeSave> _queue = Future<IntakeSave>.value(IntakeSave.saved);
  Timer? _retry;

  @override
  Future<IntakeSave> update(CoachEdit edit) {
    final String? uid = _ref.read(userProvider).value?.uid;
    if (uid == null) return Future<IntakeSave>.value(IntakeSave.failed);
    if (_heldFor != uid) {
      _held.clear();
      _heldFor = uid;
      _written = null;
    }
    _held.add(edit);
    return _queue = _queue.then((_) => _drain(uid));
  }

  Future<IntakeSave> _drain(String uid) async {
    if (_held.isEmpty || _heldFor != uid) return IntakeSave.saved;
    final List<CoachEdit> edits = List<CoachEdit>.of(_held);
    try {
      _written = await _ref
          .read(coachStoreProvider)
          .update(
            uid,
            (CoachState s) =>
                edits.fold(s, (CoachState a, CoachEdit e) => e(a)),
          );
      _held.removeRange(0, edits.length);
      if (_held.isEmpty) _stopRetry();
      return IntakeSave.saved;
    } on CoachStateRefused catch (e) {
      _drop();
      return e.reason == 'read_only' ? IntakeSave.readOnly : IntakeSave.failed;
    } on FirebaseException catch (e, stack) {
      if (e.code == 'unavailable') {
        _retry ??= Timer.periodic(retryEvery, (_) {
          _queue = _queue.then((_) => _drain(uid));
        });
        return IntakeSave.offline;
      }
      reportError(e, stack, context: 'while saving the coach intake');
      _drop();
      return IntakeSave.failed;
    }
  }

  void _drop() {
    _held.clear();
    _stopRetry();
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
