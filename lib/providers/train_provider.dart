import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/last_night.dart' show meansInBed;
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart' show coachMenu;
import 'package:tracker/train/readiness.dart';

/// How far back Train reads its logs.
const int sessionLogDays = 120;

/// Days of HRV and resting heart rate read for the readiness baseline: ten
/// valid days before today (evidence §5.2) with room for nights the Watch
/// missed.
const int recoveryBaselineDays = 21;

// The person's one profile. A query, not a get of `trainingProfiles/{uid}`:
// the rules deny a get of a missing document, which is everyone before
// setup. Null when there is none, or it will not open or read.
final trainingProfileForUserProvider = StreamProvider.autoDispose
    .family<TrainingProfile?, String>(retry: firestoreRetry, (ref, uid) {
      final SealedOpener opener = SealedOpener(ref.watch(sealerProvider));
      return FirebaseFirestore.instance
          .collection('trainingProfiles')
          .where('ownerID', isEqualTo: uid)
          .limit(1)
          .snapshots()
          .asyncMap((QuerySnapshot<Map<String, dynamic>> snapshot) async {
            if (snapshot.docs.isEmpty) return null;
            final QueryDocumentSnapshot<Map<String, dynamic>> doc =
                snapshot.docs.single;
            final Map<String, Object?>? opened = await opener.open(
              trainingProfilesCollection,
              doc.id,
              doc.data(),
            );
            return opened == null ? null : readTrainingProfile(opened);
          });
    });

final trainingProfileProvider =
    Provider.autoDispose<AsyncValue<TrainingProfile?>>(
      (ref) => watchForSignedInUser(ref, trainingProfileForUserProvider.call),
    );

// Logged sessions created on or after [since], newest first. `createdAt` is
// the device clock, so a log made offline still matches. One that will not
// open or read is left out.
final sessionLogsForUserProvider = StreamProvider.autoDispose
    .family<List<SessionLog>, ({String uid, DateTime since})>(
      retry: firestoreRetry,
      (ref, key) {
        final SealedOpener opener = SealedOpener(ref.watch(sealerProvider));
        return FirebaseFirestore.instance
            .collection('trainingSessions')
            .where('ownerID', isEqualTo: key.uid)
            .where(
              'createdAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(key.since),
            )
            .orderBy('createdAt', descending: true)
            .snapshots()
            .asyncMap((QuerySnapshot<Map<String, dynamic>> snapshot) async {
              final List<SessionLog> logs = <SessionLog>[];
              for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
                  in snapshot.docs) {
                final Map<String, Object?>? opened = await opener.open(
                  trainingSessionsCollection,
                  doc.id,
                  doc.data(),
                );
                if (opened == null) continue;
                if (SessionLogContent.read(doc.id, opened)
                    case final content?) {
                  logs.add(content.log);
                }
              }
              return logs;
            });
      },
    );

/// The last [sessionLogDays] days of logs, newest first.
final sessionLogsProvider = Provider.autoDispose<AsyncValue<List<SessionLog>>>((
  ref,
) {
  final DateTime since = addDays(ref.watch(todayProvider), -sessionLogDays);
  return watchForSignedInUser(
    ref,
    (String uid) => sessionLogsForUserProvider((uid: uid, since: since)),
  );
});

// Health values stay on the device, and every provider failure goes to
// Crashlytics, so nothing here may fail: each read's failure is an empty
// series or a null.

/// The night's recovery signals for readiness; null on macOS or where Health
/// is not connected or cannot be read.
final recoveryInputsProvider = FutureProvider.autoDispose<RecoveryInputs?>((
  ref,
) async {
  if (defaultTargetPlatform == TargetPlatform.macOS) return null;
  final DateTime today = ref.watch(todayProvider);
  final HealthSource source = ref.watch(healthSourceProvider);
  final Future<bool> connected = ref.watch(healthConnectedProvider.future);
  final double? bodyKg = ref.watch(
    trainingProfileProvider.select(
      (AsyncValue<TrainingProfile?> p) => p.value?.bodyKg,
    ),
  );
  final String? uid = ref.watch(
    userProvider.select((AsyncValue<User?> user) => user.value?.uid),
  );
  try {
    if (!await connected || !await source.isAvailable()) return null;
  } catch (_) {
    return null;
  }
  if (!ref.mounted) return null;
  final DateTime first = addDays(today, -recoveryBaselineDays);

  Future<Map<DateTime, double>> daily(HealthMetric metric) async {
    try {
      final HealthRead read = await source.dailyValues(
        <HealthMetric>{metric},
        first,
        addDays(today, 1),
      );
      if (read is! HealthValues) return const <DateTime, double>{};
      return <DateTime, double>{
        for (final DailyOutcome v in read.values)
          if (v.metricId == metric.id) v.date: v.value,
      };
    } catch (_) {
      return const <DateTime, double>{};
    }
  }

  final Map<DateTime, double> asleep = await daily(HealthMetric.sleepAsleep);
  final double? onset = (await daily(HealthMetric.sleepOnset))[today];
  final Map<DateTime, double> resting = await daily(
    HealthMetric.restingHeartRate,
  );
  final Map<DateTime, double> hrv = await _hrvInBed(
    ref,
    source,
    addDays(first, -1),
  );
  if (!ref.mounted) return null;
  final double? asleepMinutes = asleep[today];
  return RecoveryInputs(
    hrv: <({DateTime day, double sdnnMs})>[
      for (final MapEntry<DateTime, double>(:key, :value) in _sorted(hrv))
        (day: key, sdnnMs: value),
    ],
    restingHr: <({DateTime day, double bpm})>[
      for (final MapEntry<DateTime, double>(:key, :value) in _sorted(resting))
        (day: key, bpm: value),
    ],
    sleepHoursLastNight: asleepMinutes == null ? null : asleepMinutes / 60,
    alcoholGramsLastEvening: uid == null
        ? null
        : await _alcoholGramsLastEvening(ref, uid, today, onset),
    bodyKg: bodyKg,
  );
});

List<MapEntry<DateTime, double>> _sorted(Map<DateTime, double> byDay) =>
    byDay.entries.toList()..sort((a, b) => a.key.compareTo(b.key));

// As lastNightProvider reads it: HRV is stored per day, waking hours
// included, so a night's comes from the readings taken in bed. Empty when
// either read fails.
Future<Map<DateTime, double>> _hrvInBed(
  Ref ref,
  HealthSource source,
  DateTime from,
) async {
  final DateTime now = clock.now();
  Future<List<HealthSample>?> read(HealthSampleMetric metric) async {
    final List<HealthSample> got = <HealthSample>[];
    await for (final HealthSampleRead page in healthSamplePages(
      source,
      metric,
      from,
      now,
    )) {
      if (!ref.mounted) return null;
      switch (page) {
        case HealthUnavailable():
          return null;
        case HealthSamples(:final List<HealthSample> samples):
          got.addAll(samples);
      }
    }
    return got;
  }

  try {
    final List<HealthSample>? bed = await read(HealthSampleMetric.bed);
    if (bed == null || bed.isEmpty) return const <DateTime, double>{};
    final List<HealthSample>? hrv = await read(
      HealthSampleMetric.heartRateVariabilitySDNN,
    );
    if (hrv == null) return const <DateTime, double>{};
    return meansInBed(bed, hrv);
  } catch (_) {
    return const <DateTime, double>{};
  }
}

// Grams of alcohol in the journal's entries from 12:00 yesterday to
// bedtime (evidence §5.2): last night's sleep onset, in minutes after that
// noon, or now when Health has none. Counted only for habits with an alcohol
// strength. Null when there is no such habit or the journal will not read;
// an entry whose strength is unknown counts nothing.
Future<double?> _alcoholGramsLastEvening(
  Ref ref,
  String uid,
  DateTime today,
  double? onsetMinutes,
) async {
  try {
    final List<Vice> vices = await ref.watch(
      viceListForUserProvider(uid).future,
    );
    final Map<String, HabitStrength> grams = <String, HabitStrength>{
      for (final Vice vice in vices)
        if (vice.strength case final HabitStrength s when s.unit.alcohol)
          vice.id: HabitStrength.alcohol(
            unit: StrengthUnit.grams,
            servingMl: s.servingMl!,
            abv: s.abv,
          ),
    };
    if (grams.isEmpty) return null;
    final DateTime yesterday = addDays(today, -1);
    final DateTime from = DateTime(
      yesterday.year,
      yesterday.month,
      yesterday.day,
      12,
    );
    final List<ViceActivity> entries = <ViceActivity>[
      ...await ref.watch(
        viceActivityDayForUserProvider((uid: uid, day: yesterday)).future,
      ),
      ...await ref.watch(
        viceActivityDayForUserProvider((uid: uid, day: today)).future,
      ),
    ];
    final DateTime? bedtime = onsetMinutes == null
        ? null
        : DateTime(
            from.year,
            from.month,
            from.day,
            from.hour,
            onsetMinutes.round(),
          );
    double total = 0;
    for (final ViceActivity entry in entries) {
      final HabitStrength? strength = grams[entry.viceID];
      final DateTime at = entry.createdAt.toDate();
      if (strength == null ||
          at.isBefore(from) ||
          (bedtime != null && !at.isBefore(bedtime))) {
        continue;
      }
      total += strength.of(entry) ?? 0;
    }
    return total;
  } catch (_) {
    return null;
  }
}

/// Today's readiness from the night's signals; [Readiness.unknown] while
/// they load, and where there are none.
final readinessProvider = Provider.autoDispose<Readiness>((ref) {
  final RecoveryInputs? inputs = ref.watch(recoveryInputsProvider).value;
  if (inputs == null) return const Readiness.unknown();
  return readinessFrom(inputs, ref.watch(todayProvider));
});

/// The coming week's sessions, readiness applied to today's; empty before
/// setup.
final upcomingSessionsProvider =
    Provider.autoDispose<AsyncValue<List<ScheduledSession>>>((ref) {
      ref.watch(todayProvider);
      final AsyncValue<TrainingProfile?> profile = ref.watch(
        trainingProfileProvider,
      );
      final AsyncValue<List<SessionLog>> logs = ref.watch(sessionLogsProvider);
      final Readiness readiness = ref.watch(readinessProvider);
      // The coach's weeks once its state has loaded; the table until then
      // and where it wrote none.
      final CoachState? coach = ref.watch(coachStateProvider).value;
      return _both(profile, logs, (TrainingProfile? p, List<SessionLog> l) {
        if (p == null) return const <ScheduledSession>[];
        return upcoming(
          profile: p,
          logs: l,
          readiness: readiness,
          now: clock.now(),
          authored: coach?.weeks ?? const <AuthoredWeek>[],
          menu: coach == null ? null : coachMenu(p.equipment, cardio: p.cardio),
          coachRuns: coach?.runsPlan ?? false,
        );
      });
    });

/// Where the person is in the programme. Loading until there is a profile:
/// before setup the screen shows setup, not this.
final trainStateProvider = Provider.autoDispose<AsyncValue<TrainState>>((ref) {
  ref.watch(todayProvider);
  final AsyncValue<TrainingProfile?> profile = ref.watch(
    trainingProfileProvider,
  );
  final AsyncValue<List<SessionLog>> logs = ref.watch(sessionLogsProvider);
  final AsyncValue<TrainState?> state = _both(
    profile,
    logs,
    (TrainingProfile? p, List<SessionLog> l) =>
        p == null ? null : trainState(profile: p, logs: l, now: clock.now()),
  );
  return switch (state) {
    AsyncData<TrainState?>(value: final TrainState s) => AsyncData<TrainState>(
      s,
    ),
    AsyncError<TrainState?>(
      :final Object error,
      :final StackTrace stackTrace,
    ) =>
      AsyncError<TrainState>(error, stackTrace),
    _ => const AsyncLoading<TrainState>(),
  };
});

// Both values, or the first error, or loading.
AsyncValue<R> _both<A, B, R>(
  AsyncValue<A> a,
  AsyncValue<B> b,
  R Function(A a, B b) combine,
) {
  if (a case AsyncError<A>(:final Object error, :final StackTrace stackTrace)) {
    return AsyncError<R>(error, stackTrace);
  }
  if (b case AsyncError<B>(:final Object error, :final StackTrace stackTrace)) {
    return AsyncError<R>(error, stackTrace);
  }
  if ((a, b) case (AsyncData<A>(), AsyncData<B>())) {
    try {
      return AsyncData<R>(combine(a.requireValue, b.requireValue));
    } catch (e, stack) {
      return AsyncError<R>(e, stack);
    }
  }
  return AsyncLoading<R>();
}
