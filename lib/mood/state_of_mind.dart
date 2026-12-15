import 'package:clock/clock.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/mood.dart';
import 'package:tracker/health_write/health_write.dart'
    show healthWriteSupported;
import 'package:tracker/mood/mood_point.dart';

// Writing mood logs to Apple Health as State of Mind (iOS 18 and later), per
// device and signed-in user, off by default. Health keeps less than the log:
// a valence, Apple's labels and a few associations, never energy, strength,
// the exact word or a habit. HealthChannel's mood read skips Penchant's own
// samples (HealthDays.ownMood), so a log is never read back as Health's.

/// The vocabulary's ids, words and families, as the nearest of Apple's 38
/// State of Mind labels (HKStateOfMind.Label's Swift case names). An id with
/// no fair match writes no label, only the valence. Claude's mapping, made
/// for the first build; a test holds every key to the vocabulary and every
/// value to HealthDays.stateOfMindLabels.
const Map<String, String> stateOfMindLabels = <String, String>{
  // Families, for a feeling with no word.
  'surprise': 'surprised',
  'joy': 'happy',
  'flat': 'indifferent',
  'sadness': 'sad',
  'fear': 'scared',
  'anger': 'angry',
  // Surprise.
  'stunned': 'surprised',
  'shocked': 'surprised',
  'startled': 'surprised',
  'disillusioned': 'disappointed',
  'amazed': 'amazed',
  'astonished': 'amazed',
  'awestruck': 'amazed',
  'speechless': 'surprised',
  'astounded': 'amazed',
  // Joy.
  'content': 'content',
  'pleased': 'satisfied',
  'satisfied': 'satisfied',
  'happy': 'happy',
  'amused': 'amused',
  'delighted': 'joyful',
  'cheerful': 'happy',
  'jovial': 'happy',
  'blissful': 'joyful',
  'proud': 'proud',
  'triumphant': 'proud',
  'confident': 'confident',
  'optimistic': 'hopeful',
  'eager': 'excited',
  'hopeful': 'hopeful',
  'enthusiastic': 'excited',
  'excited': 'excited',
  'driven': 'passionate',
  'elated': 'joyful',
  'euphoric': 'joyful',
  'jubilant': 'joyful',
  // Love.
  'peaceful': 'peaceful',
  'relieved': 'relieved',
  'calm': 'calm',
  'relaxed': 'calm',
  'desire': 'passionate',
  'infatuated': 'passionate',
  'passionate': 'passionate',
  // Flat.
  'tired': 'drained',
  'drained': 'drained',
  'bored': 'indifferent',
  'listless': 'indifferent',
  'numb': 'indifferent',
  'detached': 'indifferent',
  'meh': 'indifferent',
  'indifferent': 'indifferent',
  'unmotivated': 'discouraged',
  // Sadness.
  'suffering': 'sad',
  'agonised': 'sad',
  'hurt': 'sad',
  'sad': 'sad',
  'depressed': 'sad',
  'sorrowful': 'sad',
  'disappointed': 'disappointed',
  'dismayed': 'disappointed',
  'displeased': 'disappointed',
  'ashamed': 'ashamed',
  'regretful': 'guilty',
  'guilty': 'guilty',
  'neglected': 'lonely',
  'isolated': 'lonely',
  'lonely': 'lonely',
  'despairing': 'hopeless',
  'grieving': 'sad',
  'powerless': 'hopeless',
  // Fear.
  'scared': 'scared',
  'helpless': 'scared',
  'frightened': 'scared',
  'terrified': 'scared',
  'panicked': 'scared',
  'inadequate': 'discouraged',
  'nervous': 'anxious',
  'worried': 'worried',
  'anxious': 'anxious',
  'stressed': 'stressed',
  'overwhelmed': 'overwhelmed',
  'pressured': 'stressed',
  'horrified': 'scared',
  'mortified': 'embarrassed',
  'dread': 'worried',
  // Anger.
  'furious': 'angry',
  'hateful': 'angry',
  'hostile': 'angry',
  'exasperated': 'frustrated',
  'agitated': 'irritated',
  'frustrated': 'frustrated',
  'irritable': 'irritated',
  'annoyed': 'annoyed',
  'aggravated': 'irritated',
  'envious': 'jealous',
  'jealous': 'jealous',
  'disgusted': 'disgusted',
  'contemptuous': 'disgusted',
  'revolted': 'disgusted',
};

/// The about tags with a plain match among Apple's associations; the rest,
/// habits included, write none.
const Map<String, String> stateOfMindAssociations = <String, String>{
  'work': 'work',
  'training': 'fitness',
  'body': 'health',
};

/// What one log puts in Health.
typedef StateOfMindSample = ({
  DateTime at,
  bool daily,
  double valence,
  List<String> labels,
  List<String> associations,
});

/// The State of Mind sample for a log, or null for a miss, a locked
/// document, "can't say" or a log naming nothing this build knows. Valence
/// is the log's pleasantness (`moodLogPoint`); a "today overall" log is
/// Apple's daily mood, placed on the day it describes (at its last minute
/// when written after it), any other a momentary emotion at its time.
StateOfMindSample? stateOfMindOf(Mood mood) {
  final MoodLog? log = mood.log;
  if (log == null) return null;
  final MoodPoint? point = moodLogPoint(log);
  if (point == null) return null;
  final bool daily = log.span == MoodSpan.today;
  DateTime at = mood.at;
  if (log.day case final String day when daily && day != dayKey(at)) {
    final DateTime? start = DateTime.tryParse(day);
    if (start != null) {
      at = addDays(startOfDay(start), 1).subtract(const Duration(minutes: 1));
    }
  }
  return (
    at: at,
    daily: daily,
    valence: point.pleasantness.clamp(-1.0, 1.0),
    labels: <String>{
      for (final MoodFeeling f in log.feelings)
        if (moodFeelingId(f) case final String id) ?stateOfMindLabels[id],
    }.toList(),
    associations: <String>{
      for (final String tag in log.about) ?stateOfMindAssociations[tag],
    }.toList(),
  );
}

/// The sync identifier HealthKit replaces a sample by. Mood ids are random
/// and say nothing of the journal.
String stateOfMindID(String moodID) => 'penchant.mood.$moodID';

class StateOfMindWriter {
  const StateOfMindWriter({
    MethodChannel channel = const MethodChannel(
      'com.screendead.penchant/health',
    ),
  }) : _channel = channel;

  final MethodChannel _channel;

  Future<Object?> _call(String method, [Map<String, Object>? args]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, args);
    } catch (_) {
      // Unavailable, refused, or no channel (the headless engine).
      return null;
    }
  }

  /// Whether this iPhone has State of Mind (iOS 18 and later).
  Future<bool> available() async => await _call('stateOfMindAvailable') == true;

  /// Asks to write State of Mind alone. True only when Health says Penchant
  /// may.
  Future<bool> requestWrite() async => await _call('requestMoodWrite') == true;

  /// Saves or replaces the log's sample. The version is the device clock, so
  /// a later write replaces an earlier one.
  Future<void> write(String moodID, StateOfMindSample sample) =>
      _call('writeMood', <String, Object>{
        'syncID': stateOfMindID(moodID),
        'version': clock.now().millisecondsSinceEpoch,
        'at': sample.at.millisecondsSinceEpoch,
        'kind': sample.daily ? 'daily' : 'momentary',
        'valence': sample.valence,
        'labels': sample.labels,
        'associations': sample.associations,
      });

  /// Removes the log's sample, if Penchant wrote one.
  Future<void> delete(String moodID) =>
      _call('deleteMood', <String, Object>{'syncID': stateOfMindID(moodID)});

  /// Removes every State of Mind sample Penchant wrote.
  Future<void> deleteAll() => _call('deleteMoods');
}

final stateOfMindWriterProvider = Provider<StateOfMindWriter>(
  (ref) => const StateOfMindWriter(),
);

/// Whether Settings offers the switch: an iPhone on iOS 18 or later. Tests
/// and renders override it.
final stateOfMindSupportedProvider = FutureProvider<bool>(
  (ref) async =>
      healthWriteSupported &&
      await ref.watch(stateOfMindWriterProvider).available(),
);

/// Whether this device writes the signed-in user's mood logs to Health: a
/// choice about this device's Health store, not journal content, so it stays
/// in shared_preferences beside the habits' Health switches.
final stateOfMindChoiceProvider =
    NotifierProvider.family<StateOfMindChoice, bool, String>(
      StateOfMindChoice.new,
    );

class StateOfMindChoice extends Notifier<bool> {
  StateOfMindChoice(this.uid);

  final String uid;

  static String keyOf(String uid) => 'healthStateOfMind.$uid';

  bool _chosen = false;

  @override
  bool build() {
    _load();
    return false;
  }

  // A failed read leaves it off.
  Future<void> _load() async {
    final bool? saved;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      saved = prefs.getBool(keyOf(uid));
    } catch (_) {
      return;
    }
    if (saved != null && !_chosen) state = saved;
  }

  Future<void> choose({required bool on}) async {
    _chosen = true;
    state = on;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(keyOf(uid), on);
    } catch (_) {
      // The choice holds until the app closes.
    }
  }
}
