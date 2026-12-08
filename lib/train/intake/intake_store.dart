// What the intake needs from the coach's store (PR 1's `store.dart`). The
// intake reads the state through [intakeCoachStateProvider] and writes each
// change through [intakeStoreProvider]; both are wired by the coach PR.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/coach/coach_state.dart';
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
final intakeCoachStateProvider =
    Provider.autoDispose<AsyncValue<CoachState>>(
      (ref) => throw UnimplementedError(
        'intakeCoachStateProvider: wire to the coach store',
      ),
    );

final intakeStoreProvider =
    Provider.autoDispose<IntakeStore>(
      (ref) => throw UnimplementedError(
        'intakeStoreProvider: wire to the coach store',
      ),
    );
