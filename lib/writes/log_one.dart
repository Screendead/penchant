import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/widgets/bead_arrivals.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';
import 'package:tracker/writes/what_was_going_on.dart';

// What a tap on a Log-fan wedge records.
const int defaultQuantity = 1;

const String removedMessage = 'Activity removed';

String logOneLabel(Vice vice) =>
    'Log ${vice.units.label(defaultQuantity)} of ${vice.name}';

InlineSpan loggedMessage(
  Vice vice,
  int quantity,
  DateTime at, {
  required bool alwaysUse24HourFormat,
}) => TextSpan(
  children: <InlineSpan>[
    const TextSpan(text: 'Logged '),
    TextSpan(text: vice.units.label(quantity), style: undoBarBold),
    TextSpan(text: ' of ${vice.name} at '),
    TextSpan(
      text: formatTime(at, alwaysUse24HourFormat: alwaysUse24HourFormat),
      style: undoBarBold,
    ),
  ],
);

// Bumped by each log, so a log that settles late does not replace the bar of
// one made after it.
int _latestLog = 0;

/// Logs [defaultQuantity] of [vice] now. The bar says so at once, since the
/// entry is on the device as soon as it is written, and says it is queued if
/// the server has not answered by [writeTimeout]. Each call takes its own id,
/// so two taps are two entries. [from], in global coordinates, is where the
/// dial's bead flies in from. What the habit usually goes with is logged with
/// it ([OneEvent.tap]), and the bar says so. Beside Undo, the bar asks what was
/// going on, which opens the trigger picker for the entry over [context]. Given
/// [offerUndo], the caller shows both where the log was made, and the bar
/// carries notices only.
Future<void> logOne(
  WidgetRef ref,
  BuildContext context,
  Vice vice, {
  Offset? from,
  void Function(VoidCallback undo, VoidCallback whatWasGoingOn)? offerUndo,
}) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool alwaysUse24HourFormat = MediaQuery.alwaysUse24HourFormatOf(
    context,
  );
  final User? user = ref.read(userProvider).value;
  if (user == null) {
    showUndoBar(messenger, const TextSpan(text: 'You are signed out'));
    return;
  }

  final TrackerWrites writes = ref.read(trackerWritesProvider);
  if (!writes.canCreate) {
    showUndoBar(
      messenger,
      const TextSpan(text: 'Not logged. $noJournalKeyMessage'),
    );
    return;
  }
  final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
  final bool offline = ref.read(offlineProvider).value ?? false;
  final String activityID = writes.newActivityID();
  late final LoggedEvent event;
  CoachHas? coachHas;
  final DateTime at = clock.now();
  final String entry = describeActivity(
    vice.name,
    vice.unit,
    defaultQuantity,
    at,
    alwaysUse24HourFormat: alwaysUse24HourFormat,
  );
  final int log = ++_latestLog;
  bool undone = false;
  // Once asked, a later bar leaves the question out: the picker has had it.
  bool asked = false;

  void undo() {
    undone = true;
    undoLog(messenger, writes, rejected, activityID, entry);
  }

  void ask() {
    if (undone || asked || !context.mounted) {
      return;
    }
    asked = true;
    askWhatWasGoingOn(
      context,
      ref,
      activityID: activityID,
      vice: vice,
      at: at,
      cancelled: () => undone,
      entry: entry,
      onUndone: () => undone = true,
    );
  }

  void showBar({InlineSpan? instead}) {
    final EventBar? bar = offerUndo == null && context.mounted
        ? tapBar(
            context,
            event,
            vice: vice,
            ask: asked ? null : (label: whatWasGoingOnLabel, onPressed: ask),
            coachHas: coachHas,
          )
        : null;
    showUndoBar(
      messenger,
      instead ??
          bar?.message ??
          loggedMessage(
            vice,
            defaultQuantity,
            at,
            alwaysUse24HourFormat: alwaysUse24HourFormat,
          ),
      detail: bar?.detail,
      steps: bar?.steps ?? const <BarStep>[],
      onUndo: offerUndo == null ? undo : null,
    );
  }

  if (from != null) {
    ref.read(beadArrivalsProvider).launch(activityID, from);
  }
  event = ref
      .read(oneEventProvider)
      .tap(
        id: activityID,
        vice: vice,
        amount: defaultQuantity,
        at: at,
        via: LoggedVia.oneTap,
      );
  if (context.mounted) {
    SkinHost.mark(context, SkinOccasion.entrySaved, at: from);
  }
  askMoodAfterLog(ref, activityID: activityID, viceID: vice.id);
  const InlineSpan queued = TextSpan(text: queuedMessage);
  if (offerUndo == null) {
    showBar(instead: offline ? queued : null);
    unawaited(
      event.coachHas.then((CoachHas? has) {
        if (has == null || undone || log != _latestLog) return;
        coachHas = has;
        if (messenger.mounted && context.mounted) showBar();
      }),
    );
  } else {
    offerUndo(undo, ask);
    if (offline) showBar(instead: queued);
  }

  try {
    final bool synced = await rejected.settle(event.sent!, 'Not saved: $entry');
    if (!synced &&
        !offline &&
        !undone &&
        log == _latestLog &&
        messenger.mounted) {
      showBar(instead: queued);
    }
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while logging one');
    if (log == _latestLog && messenger.mounted) {
      // The rules deny a habit that was deleted after this list loaded.
      showUndoBar(
        messenger,
        TextSpan(
          text: e.code == 'permission-denied'
              ? 'That habit no longer exists'
              : 'Not logged. ${firestoreErrorMessage(e)}',
        ),
      );
    }
  }
}

/// Deletes the entry a log just wrote and what was logged with it, and says
/// how that went.
Future<void> undoLog(
  ScaffoldMessengerState messenger,
  TrackerWrites writes,
  RejectedWrites rejected,
  String activityID,
  String entry, {
  void Function(VoidCallback undo)? offerUndo,
}) async {
  String? message;
  final EventEdit? rest = messenger.mounted
      ? ProviderScope.containerOf(
          messenger.context,
          listen: false,
        ).read(oneEventProvider).deleteRest(activityID)
      : null;

  try {
    message =
        await rejected.settle(
          writes.deleteActivity(activityID),
          'Not deleted: $entry',
        )
        ? removedMessage
        : queuedDeleteMessage;
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while undoing a recorded activity');
    // The banner already says the entry was not saved.
    if (rejected.createRefused(activityID)) {
      message = null;
    } else {
      message = 'Could not undo. ${firestoreErrorMessage(e)}';
      unawaited(rest?.undo());
    }
  }

  if (message != null && messenger.mounted) {
    showUndoBar(messenger, TextSpan(text: message));
  }
}
