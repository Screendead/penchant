import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';

/// Local midnights: [start] inclusive, [end] exclusive.
typedef MoodWindow = ({DateTime start, DateTime end});

/// The window of the local day holding [day].
MoodWindow moodDayWindow(DateTime day) {
  final DateTime start = startOfDay(day);
  return (start: start, end: addDays(start, 1));
}

// Every mood document of the user created in [start, end), newest first:
// logs and unanswered prompts alike, since only the envelope tells them
// apart. Bounded by the window like the urge and day queries (index `moods`:
// ownerID, createdAt desc). `createdAt` is the device clock, so a log made
// offline still matches.
final moodsForUserProvider = StreamProvider.autoDispose
    .family<List<Mood>, ({String uid, MoodWindow window})>(
      retry: firestoreRetry,
      (ref, key) {
        final SealedOpener opener = SealedOpener(ref.watch(sealerProvider));
        return FirebaseFirestore.instance
            .collection('moods')
            .where('ownerID', isEqualTo: key.uid)
            .where(
              'createdAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(key.window.start),
            )
            .where('createdAt', isLessThan: Timestamp.fromDate(key.window.end))
            .orderBy('createdAt', descending: true)
            // The acknowledgement changes only metadata, and clears the
            // pending mark.
            .snapshots(includeMetadataChanges: true)
            .asyncMap(
              (QuerySnapshot<Map<String, dynamic>> snapshot) => opener.snapshot(
                () => Future.wait(<Future<Mood>>[
                  for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
                      in snapshot.docs)
                    Mood.open(doc, doc.data(), opener),
                ]),
              ),
            );
      },
    );

/// Every mood document in [window], logs and misses, locked ones included.
final moodRecordsProvider = Provider.autoDispose
    .family<AsyncValue<List<Mood>>, MoodWindow>(
      (ref, window) => watchForSignedInUser(
        ref,
        (String uid) => moodsForUserProvider((uid: uid, window: window)),
      ),
    );

/// The logs created in [window], newest first; misses and envelopes that
/// will not open are left out.
final moodsProvider = Provider.autoDispose
    .family<AsyncValue<List<Mood>>, MoodWindow>(
      (ref, window) =>
          ref.watch(moodRecordsProvider(window)).whenData(moodLogsOf),
    );

/// The logs of the local day holding [day], newest first. A "today overall"
/// log written after midnight about the day before belongs to that day, so
/// the query reaches into the next morning and keeps what counts here.
final dayMoodsProvider = Provider.autoDispose
    .family<AsyncValue<List<Mood>>, DateTime>((ref, day) {
      final MoodWindow own = moodDayWindow(day);
      final MoodWindow reach = (start: own.start, end: addDays(own.start, 2));
      return ref
          .watch(moodRecordsProvider(reach))
          .whenData((List<Mood> all) => moodsOfDay(all, own.start));
    });

/// The prompts in [window] nobody answered, newest first.
final unansweredMoodPromptsProvider = Provider.autoDispose
    .family<AsyncValue<List<Mood>>, MoodWindow>(
      (ref, window) => ref
          .watch(moodRecordsProvider(window))
          .whenData(
            (List<Mood> all) => <Mood>[
              for (final Mood m in all)
                if (m.miss != null) m,
            ],
          ),
    );

/// The logs among [records], in their order.
List<Mood> moodLogsOf(List<Mood> records) => <Mood>[
  for (final Mood m in records)
    if (m.log != null) m,
];

/// The logs among [records] that count on the local day starting [day].
List<Mood> moodsOfDay(List<Mood> records, DateTime day) {
  final String key = dayKey(day);
  return <Mood>[
    for (final Mood m in moodLogsOf(records))
      if (m.dayKeyOf == key) m,
  ];
}
