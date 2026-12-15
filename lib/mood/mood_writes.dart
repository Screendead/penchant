import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// How a log is named in the banner and the bar: "Anxious, quite at 09:10".
String moodLogWhat(
  MoodLog log,
  DateTime at, {
  required bool alwaysUse24HourFormat,
}) =>
    '${describeMoodLog(log)} at '
    '${formatTime(at, alwaysUse24HourFormat: alwaysUse24HourFormat)}';

/// Writes [write] through to the banner, saying in a bar when it is only on
/// the device or could not be made. [make] throws synchronously when no key
/// has loaded or the log is too large.
Future<void> _write(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  SentWrite Function(TrackerWrites writes) make, {
  required String what,
  required String failed,
  String? done,
}) async {
  final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
  final bool offline = ref.read(offlineProvider).value ?? false;
  final SentWrite write;
  try {
    write = make(ref.read(trackerWritesProvider));
  } on StateError {
    showUndoBar(messenger, const TextSpan(text: noJournalKeyMessage));
    return;
  } on ArgumentError catch (e, stack) {
    reportError(e, stack, context: 'while saving a mood log');
    showUndoBar(messenger, TextSpan(text: failed));
    return;
  }
  try {
    final bool synced = await rejected.settle(write, what);
    if (!messenger.mounted) return;
    if (!synced && !offline) {
      showUndoBar(messenger, const TextSpan(text: queuedMessage));
    } else if (done != null) {
      showUndoBar(messenger, TextSpan(text: done));
    }
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while saving a mood log');
    if (messenger.mounted) {
      showUndoBar(
        messenger,
        TextSpan(text: '$failed ${firestoreErrorMessage(e)}'),
      );
    }
  }
}

/// Saves [changed], the log of [mood] as read with what was changed: the
/// whole envelope is written again.
Future<void> saveMoodChange(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  Mood mood,
  MoodLog changed, {
  required bool alwaysUse24HourFormat,
}) => _write(
  ref,
  messenger,
  (TrackerWrites w) => w.updateMood(mood.id, changed),
  what:
      'Not saved: '
      '${moodLogWhat(changed, mood.at, alwaysUse24HourFormat: alwaysUse24HourFormat)}',
  failed: 'Could not save these feelings.',
);

/// Writes [log] as a new log at [id], made at [at] (for a log made from a
/// habit entry, the entry's own time, so its petal sits by the entry's bead).
Future<void> recordMoodLog(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  String id, {
  required DateTime at,
  required MoodLog log,
  required bool alwaysUse24HourFormat,
}) async {
  final String? uid = ref.read(userProvider).value?.uid;
  if (uid == null) return;
  await _write(
    ref,
    messenger,
    (TrackerWrites w) =>
        w.recordMood(id, ownerID: uid, createdAt: at, log: log),
    what:
        'Not saved: '
        '${moodLogWhat(log, at, alwaysUse24HourFormat: alwaysUse24HourFormat)}',
    failed: 'Could not save these feelings.',
  );
}

/// Deletes [mood] and shows the bar with Undo at once, which writes the log
/// back under its id and time.
Future<void> deleteMoodWithUndo(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  Mood mood, {
  required bool alwaysUse24HourFormat,
}) async {
  final MoodLog? log = mood.log;
  final String? uid = ref.read(userProvider).value?.uid;
  // Undo writes the log back, which a locked one cannot be.
  if (log == null || uid == null) return;
  final String what = moodLogWhat(
    log,
    mood.at,
    alwaysUse24HourFormat: alwaysUse24HourFormat,
  );
  final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
  final TrackerWrites writes = ref.read(trackerWritesProvider);
  final bool offline = ref.read(offlineProvider).value ?? false;
  bool undone = false;

  void showBar(String message) => showUndoBar(
    messenger,
    TextSpan(text: message),
    onUndo: () {
      undone = true;
      final TrackerWrites current = messenger.mounted
          ? ProviderScope.containerOf(
              messenger.context,
              listen: false,
            ).read(trackerWritesProvider)
          : writes;
      unawaited(_restore(messenger, current, rejected, uid, mood, log, what));
    },
  );

  final SentWrite write = writes.deleteMood(mood.id);
  showBar(offline ? queuedDeleteMessage : 'Deleted $what');
  try {
    final bool synced = await rejected.settle(write, 'Not deleted: $what');
    if (!synced && !offline && !undone && messenger.mounted) {
      showBar(queuedDeleteMessage);
    }
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while deleting a mood log');
    if (messenger.mounted) {
      showUndoBar(
        messenger,
        TextSpan(
          text: 'Could not delete these feelings. ${firestoreErrorMessage(e)}',
        ),
      );
    }
  }
}

Future<void> _restore(
  ScaffoldMessengerState messenger,
  TrackerWrites writes,
  RejectedWrites rejected,
  String uid,
  Mood mood,
  MoodLog log,
  String what,
) async {
  String message;
  try {
    message =
        await rejected.settle(
          writes.recordMood(
            mood.id,
            ownerID: uid,
            createdAt: mood.at,
            log: log,
          ),
          'Not restored: $what',
        )
        ? 'Restored'
        : queuedMessage;
  } on StateError {
    message = 'Not restored. $noJournalKeyMessage';
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while restoring a mood log');
    message = 'Could not restore. ${firestoreErrorMessage(e)}';
  }
  if (messenger.mounted) {
    showUndoBar(messenger, TextSpan(text: message));
  }
}
