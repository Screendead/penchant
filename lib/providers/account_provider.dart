import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/account/export.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/diagnostics/diag_share.dart';
import 'package:tracker/diagnostics/full_sections.dart'
    show diagForgetCoachRequest;
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/journal_read.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/reminder/check_ins.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/reminder/heavy_day_nudge.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/writes/queued_write_journal.dart';

final accountProvider = Provider<Account>((ref) {
  return Account(
    FirebaseAuth.instance,
    FirebaseFirestore.instance,
    ref.watch(queuedWriteJournalProvider),
    sealer: ref.watch(sealerProvider),
    households: ServiceAccountHouseholds(
      () => ref.read(householdServiceProvider),
      () => ref.read(householdJournalKeyProvider),
    ),
    clearDeviceFiles: () async {
      // Before the files go, so no write of the log outlives them.
      diag.forget();
      diagForgetCoachRequest();
      await ref.read(deviceFilesProvider).clearAll();
      await ref.read(diagBundleFilesProvider).sweep();
      // Its plan went with the files; its notifications go too.
      try {
        await ref.read(nudgeSchedulerProvider).cancelExperiment();
      } catch (_) {
        // Up to a week of them may still arrive; none names the habit.
      }
      try {
        await ref.read(nudgeSchedulerProvider).cancelUrgeChecks();
      } catch (_) {
        // A check-in may still arrive; it names nothing, and its answer finds
        // no urge to write to.
      }
      await ref.read(heavyDayNudgeProvider.notifier).forget();
      // Off and withdrawn: a prompt names nothing, but the next account on
      // this device never turned them on.
      await ref.read(checkInsProvider.notifier).forget();
      // Mood prompts not yet written were this account's.
      await ref.read(moodAtEntriesProvider.notifier).forget();
      await ref.read(moodPromptLedgerProvider).forget();
      try {
        await ref.read(nudgeSchedulerProvider).cancelTrain();
      } catch (_) {
        // A session's notification may still arrive; it names no habit, and
        // its tap opens Train for whoever is signed in.
      }
      try {
        // An empty week takes the scheduled sessions out of the Workout app.
        await ref
            .read(watchWorkoutsProvider)
            ?.scheduleWeek(
              const <ScheduledSession>[],
              hrMax: 0,
              cardio: CardioActivity.walking,
            );
      } catch (_) {
        // A session may stay in the Workout app; it names a workout, nothing
        // from the journal.
      }
      // The delta read's cursors describe the cache just cleared.
      await PrefsJournalCursorStore.clearAll();
    },
  );
});

final exportShareProvider = Provider<ExportShare>((ref) {
  return const ExportShare();
});
