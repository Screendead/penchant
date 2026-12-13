// The move to a fresh key (docs/design/household.md, "Leaving and
// removing"), run from the app rather than from Settings > Household: once
// the other member has left, or a move was cut short, the remaining member's
// phone moves the household as soon as it opens on it, so the one who left
// opens nothing written from then on. MyApp keeps it listened to and asks it
// to try again on resume; the Household page shows its phase.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/user_provider.dart';

enum HouseholdMovePhase { idle, moving, failed }

/// Which moves this app has run, by the id of the household moved from, so
/// each runs once and a failed one waits for [HouseholdMove.retry]. Outlives
/// the notifier, which rebuilds as the household changes under the move.
class _MoveLedger {
  final Set<String> running = <String>{};
  final Set<String> failed = <String>{};
  final Set<String> done = <String>{};
  void Function()? poke;
}

final _moveLedgerProvider = Provider<_MoveLedger>((ref) => _MoveLedger());

final householdMoveProvider =
    NotifierProvider.autoDispose<HouseholdMove, HouseholdMovePhase>(
      HouseholdMove.new,
    );

class HouseholdMove extends Notifier<HouseholdMovePhase> {
  @override
  HouseholdMovePhase build() {
    final _MoveLedger ledger = ref.watch(_moveLedgerProvider);
    void poke() => ref.invalidateSelf();
    ledger.poke = poke;
    ref.onDispose(() {
      if (ledger.poke == poke) ledger.poke = null;
    });
    final String? uid = ref.watch(userProvider.select((v) => v.value?.uid));
    final HouseholdState? h = ref.watch(householdProvider).value;
    final JournalKey? key = ref.watch(householdJournalKeyProvider);
    if (uid == null || key == null || h is! HouseholdOpen || !h.needsMove) {
      return HouseholdMovePhase.idle;
    }
    // A move under way shows as the new household moving from the old one:
    // the same move, not a second.
    final String from = h.movingFrom?.hid ?? h.hid;
    if (ledger.running.contains(from)) return HouseholdMovePhase.moving;
    if (ledger.failed.contains(from)) return HouseholdMovePhase.failed;
    if (ledger.done.contains(from)) return HouseholdMovePhase.idle;
    ledger.running.add(from);
    final HouseholdService service = ref.read(householdServiceProvider);
    unawaited(
      _run(service, h, uid: uid, key: key).then((bool moved) {
        ledger.running.remove(from);
        (moved ? ledger.done : ledger.failed).add(from);
        ledger.poke?.call();
      }),
    );
    return HouseholdMovePhase.moving;
  }

  /// Runs again every move that failed: on resume, and when Settings >
  /// Household opens.
  void retry() {
    final _MoveLedger ledger = ref.read(_moveLedgerProvider);
    if (ledger.failed.isEmpty) return;
    ledger.failed.clear();
    ref.invalidateSelf();
  }
}

/// Whether the household no longer needs moving afterwards. Another device
/// of the same member may run the same move at once (the moved id is
/// derived from the journal key, so both aim at one household and the
/// rules let only one create it); the one that loses fails part way, so a
/// failure is checked against what is stored before it counts.
Future<bool> _run(
  HouseholdService service,
  HouseholdOpen h, {
  required String uid,
  required JournalKey key,
}) async {
  try {
    await service.finishMove(h, uid: uid, journalKey: key);
    return true;
  } on Object catch (e, stack) {
    try {
      final HouseholdState now = await service.resolve(
        await service.remote.householdsOnce(uid),
        uid: uid,
        journalKey: key,
      );
      if (now is! HouseholdOpen || !now.needsMove) return true;
    } on Object {
      // Unreachable as well: the move counts as failed.
    }
    if (!(e is FirebaseException && e.code == 'unavailable')) {
      reportError(e, stack, context: 'while moving a household to a new key');
    }
    return false;
  }
}
