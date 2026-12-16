import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/streams_from.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/check_in_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/model.dart' show SessionLog;

// What the streams family reads (docs/design/mood/stage-2.md, "Streams"):
// each collection once per open of Insights, with a get and no listener, by
// a query shape the app already makes, so no index is new. Nothing is read
// while the Mood switch is off.

/// How far back the streams family reads its streams, in days: over a year,
/// so a whole year of days can be compared.
const int insightStreamDays = 400;

typedef _Since = ({String uid, DateTime since});

final _moodsOnceProvider = FutureProvider.autoDispose
    .family<List<Mood>, _Since>((ref, key) async {
      final SealedOpener opener = SealedOpener(ref.watch(sealerProvider));
      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await FirebaseFirestore.instance
              .collection('moods')
              .where('ownerID', isEqualTo: key.uid)
              .where(
                'createdAt',
                isGreaterThanOrEqualTo: Timestamp.fromDate(key.since),
              )
              .orderBy('createdAt', descending: true)
              .get();
      return Future.wait(<Future<Mood>>[
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
            in snapshot.docs)
          Mood.open(doc, doc.data(), opener),
      ]);
    });

final _urgesOnceProvider = FutureProvider.autoDispose
    .family<List<Urge>, _Since>((ref, key) async {
      final SealedOpener opener = SealedOpener(ref.watch(sealerProvider));
      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await FirebaseFirestore.instance
              .collection('urges')
              .where('ownerID', isEqualTo: key.uid)
              .where(
                'createdAt',
                isGreaterThanOrEqualTo: Timestamp.fromDate(key.since),
              )
              .orderBy('createdAt', descending: true)
              .get();
      return Future.wait(<Future<Urge>>[
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
            in snapshot.docs)
          Urge.open(doc, doc.data(), opener),
      ]);
    });

final _mealsOnceProvider = FutureProvider.autoDispose
    .family<List<LoggedMeal>, _Since>((ref, key) async {
      final SealedOpener opener = SealedOpener(ref.watch(sealerProvider));
      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await FirebaseFirestore.instance
              .collection('meals')
              .where('ownerID', isEqualTo: key.uid)
              .where(
                'createdAt',
                isGreaterThanOrEqualTo: Timestamp.fromDate(key.since),
              )
              .orderBy('createdAt', descending: true)
              .get();
      return opener.openSnapshot(snapshot.docs, (
        String id,
        Map<String, dynamic> data,
      ) async {
        final MealEntry? entry = MealEntry.fromJson(
          await opener.open(mealsCollection, id, data),
        );
        return entry == null
            ? null
            : LoggedMeal(entry, id: id, createdAt: entry.at);
      });
    });

final _sessionsOnceProvider = FutureProvider.autoDispose
    .family<List<SessionLog>, _Since>((ref, key) async {
      final SealedOpener opener = SealedOpener(ref.watch(sealerProvider));
      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await FirebaseFirestore.instance
              .collection('trainingSessions')
              .where('ownerID', isEqualTo: key.uid)
              .where(
                'createdAt',
                isGreaterThanOrEqualTo: Timestamp.fromDate(key.since),
              )
              .orderBy('createdAt', descending: true)
              .get();
      return opener.openSnapshot(
        snapshot.docs,
        (String id, Map<String, dynamic> data) async =>
            switch (await opener.open(trainingSessionsCollection, id, data)) {
              final Map<String, Object?> opened => SessionLogContent.read(
                id,
                opened,
              )?.log,
              null => null,
            },
      );
    });

// By owner alone, never windowed: a weigh-in's own time is inside its
// envelope and an edit may move it (lib/train/body/weigh_in_store.dart).
final _weighInsOnceProvider = FutureProvider.autoDispose
    .family<List<WeighIn>, String>((ref, uid) async {
      final SealedOpener opener = SealedOpener(ref.watch(sealerProvider));
      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await FirebaseFirestore.instance
              .collection('weighIns')
              .where('ownerID', isEqualTo: uid)
              .get();
      return opener.openSnapshot(
        snapshot.docs,
        (String id, Map<String, dynamic> data) async =>
            WeighIn.fromJson(await opener.open(weighInsCollection, id, data)),
      );
    });

/// The streams family's inputs for the signed-in person, read once per open:
/// null in `value` while the Mood switch is off (nothing is read then) or
/// nobody is signed in. A stream whose read fails is left empty rather than
/// failing the page; [journal] names the habit of each entry's mood log.
final insightStreamsProvider = Provider.autoDispose
    .family<AsyncValue<InsightStreams?>, List<ViceActivity>>((ref, journal) {
      if (!ref.watch(moodPreviewProvider)) {
        return const AsyncData<InsightStreams?>(null);
      }
      final String? uid = ref.watch(insightsUidProvider);
      if (uid == null) return const AsyncData<InsightStreams?>(null);
      final DateTime today = ref.watch(todayProvider);
      final _Since key = (
        uid: uid,
        since: addDays(startOfDay(today), -insightStreamDays),
      );
      final AsyncValue<List<Mood>> moods = ref.watch(_moodsOnceProvider(key));
      final AsyncValue<List<Urge>> urges = ref.watch(_urgesOnceProvider(key));
      final AsyncValue<List<LoggedMeal>> meals = ref.watch(
        _mealsOnceProvider(key),
      );
      final AsyncValue<List<SessionLog>> sessions = ref.watch(
        _sessionsOnceProvider(key),
      );
      final AsyncValue<List<WeighIn>> weighIns = ref.watch(
        _weighInsOnceProvider(uid),
      );
      final AsyncValue<List<CheckInMoment>> checkIns = ref.watch(
        allCheckInMomentsProvider,
      );
      // Every read is started before any is waited for, so they overlap.
      bool waiting(AsyncValue<Object?> read) =>
          read.isLoading && !read.hasValue;
      if (waiting(moods) ||
          waiting(urges) ||
          waiting(meals) ||
          waiting(sessions) ||
          waiting(weighIns) ||
          waiting(checkIns)) {
        return const AsyncLoading<InsightStreams?>();
      }
      final DateTime since = key.since;
      // The page waits for the habits itself before it reads the journal.
      final ({List<String> alcohol, List<String> caffeine}) substances =
          habitSubstances(ref.watch(viceListProvider).value ?? const <Vice>[]);
      return AsyncData<InsightStreams?>(
        InsightStreams(
          alcoholHabits: substances.alcohol,
          caffeineHabits: substances.caffeine,
          moods: moodMomentsFrom(
            moods.value ?? const <Mood>[],
            journal: journal,
          ),
          food: foodItemsFrom(meals.value ?? const <LoggedMeal>[]),
          sessions: sessionMomentsFrom(sessions.value ?? const <SessionLog>[]),
          weighIns: <WeightMoment>[
            for (final WeightMoment w in weightMomentsFrom(
              weighIns.value ?? const <WeighIn>[],
            ))
              if (!w.at.isBefore(since)) w,
          ],
          urges: urgeMomentsFrom(urges.value ?? const <Urge>[]),
          checkIns: <CheckInMoment>[
            for (final CheckInMoment c
                in checkIns.value ?? const <CheckInMoment>[])
              if (!c.at.isBefore(since)) c,
          ],
        ),
      );
    });
