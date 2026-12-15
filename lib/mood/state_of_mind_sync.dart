import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/health_write/health_write.dart'
    show healthWriteSupported;
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/state_of_mind.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';

/// The days of mood logs kept in step with Health: a log is written when the
/// running app sees it, and an Undo inside them removes its sample.
const int stateOfMindWindowDays = 7;

typedef StateOfMindStep = ({
  Map<String, StateOfMindSample> write,
  Set<String> delete,
});

/// What Health needs so that it matches [moods], the window's documents: a
/// sample for each log with one, rewritten when it changed since [written],
/// and none for a log [written] holds that is gone from a window still
/// covering its time, or now has no sample ("can't say" after an edit).
StateOfMindStep stateOfMindStep({
  required Iterable<Mood> moods,
  required DateTime windowStart,
  required Map<String, StateOfMindSample> written,
}) {
  final Map<String, StateOfMindSample> write = <String, StateOfMindSample>{};
  final Set<String> delete = <String>{};
  final Set<String> seen = <String>{};
  for (final Mood m in moods) {
    seen.add(m.id);
    if (m.locked) continue;
    final StateOfMindSample? sample = stateOfMindOf(m);
    final StateOfMindSample? before = written[m.id];
    if (sample == null) {
      if (before != null) delete.add(m.id);
      continue;
    }
    if (before == null || !_same(before, sample)) write[m.id] = sample;
  }
  for (final MapEntry<String, StateOfMindSample>(:key, :value)
      in written.entries) {
    if (!seen.contains(key) && !value.at.isBefore(windowStart)) {
      delete.add(key);
    }
  }
  return (write: write, delete: delete);
}

bool _same(StateOfMindSample a, StateOfMindSample b) =>
    a.at == b.at &&
    a.daily == b.daily &&
    a.valence == b.valence &&
    a.labels.join(',') == b.labels.join(',');

/// Keeps Health in step with the signed-in user's mood logs of the last
/// [stateOfMindWindowDays] days while this device's switch and the Mood
/// preview are on, whichever
/// device logged them. What it last wrote is held in memory only, so each
/// launch rewrites the window once, unchanged. iOS only.
final stateOfMindSyncProvider = Provider<void>((ref) {
  if (!healthWriteSupported) return;
  final _Written memory = ref.watch(_writtenProvider);
  final String? uid = ref.watch(
    userProvider.select((AsyncValue<User?> u) => u.value?.uid),
  );
  if (uid != memory.uid) {
    memory
      ..uid = uid
      ..samples.clear();
  }
  if (uid == null) return;
  // Off with the preview: its switch shows only while Mood does.
  if (!ref.watch(moodPreviewProvider) ||
      !ref.watch(stateOfMindChoiceProvider(uid))) {
    memory.samples.clear();
    return;
  }
  final DateTime today = ref.watch(todayProvider);
  final DateTime start = addDays(today, 1 - stateOfMindWindowDays);
  final List<Mood>? moods = ref
      .watch(
        moodsForUserProvider((
          uid: uid,
          window: (start: start, end: addDays(today, 2)),
        )),
      )
      .value;
  if (moods == null) return;
  final StateOfMindStep step = stateOfMindStep(
    moods: moods,
    windowStart: start,
    written: memory.samples,
  );
  final StateOfMindWriter writer = ref.read(stateOfMindWriterProvider);
  for (final MapEntry<String, StateOfMindSample>(:key, :value)
      in step.write.entries) {
    memory.samples[key] = value;
    memory.then(() => writer.write(key, value));
  }
  for (final String id in step.delete) {
    memory.samples.remove(id);
    memory.then(() => writer.delete(id));
  }
});

final _writtenProvider = Provider<_Written>((ref) => _Written());

class _Written {
  String? uid;
  final Map<String, StateOfMindSample> samples = <String, StateOfMindSample>{};
  // One call at a time, in order: a delete sent while its log's save is
  // still in flight would find nothing and leave the sample.
  Future<void> _queue = Future<void>.value();

  void then(Future<void> Function() call) {
    _queue = _queue.then((_) => call());
  }
}
