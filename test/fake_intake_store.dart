import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_prefill.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/intake/intake_suggestions_provider.dart';

/// Holds the coach state in memory and applies each edit as the real store's
/// transaction would.
class FakeIntakeStore implements IntakeStore {
  FakeIntakeStore([this.state = const CoachState()]);

  CoachState state;

  /// What Health and the log suggest; none unless a test sets them.
  Map<String, IntakeSuggestion> suggestions =
      const <String, IntakeSuggestion>{};
  IntakeSave answer = IntakeSave.saved;
  int writes = 0;
  final List<bool> done = <bool>[];

  @override
  Future<IntakeSave> update(CoachEdit edit, {String what = heldEdit}) async {
    if (answer == IntakeSave.saved || answer == IntakeSave.offline) {
      state = edit(state);
      writes++;
    }
    return answer;
  }

  @override
  Future<void> intakeDone({required bool reask}) async => done.add(reask);

  List<Override> get overrides => <Override>[
    intakeCoachStateProvider.overrideWithValue(AsyncData<CoachState>(state)),
    intakeStoreProvider.overrideWithValue(this),
    intakeSuggestionsProvider.overrideWithValue(
      AsyncData<Map<String, IntakeSuggestion>>(suggestions),
    ),
  ];
}
