import 'package:tracker/data/trigger_tree.dart' show triggerPathSeparator;
import 'package:tracker/mood/vocabulary.dart';
import 'package:tracker/mood/vocabulary_types.dart';

export 'package:tracker/mood/vocabulary.dart';
export 'package:tracker/mood/vocabulary_types.dart';

final Map<String, MoodFamilyDef> _families = <String, MoodFamilyDef>{
  for (final MoodFamilyDef f in moodFamilies) f.id: f,
};

final Map<String, MoodWordDef> _words = <String, MoodWordDef>{
  for (final MoodWordDef w in moodWords) w.id: w,
};

/// Null for an id this build does not know (a later build's).
MoodFamilyDef? moodFamily(String id) => _families[id];

MoodWordDef? moodWord(String id) => _words[id];

/// A family's words in vocabulary order.
List<MoodWordDef> moodWordsOf(String family) => <MoodWordDef>[
  for (final MoodWordDef w in moodWords)
    if (w.family == family) w,
];

/// What an old habit entry's Feeling tag reads as: its family and, where one
/// fits, its word.
typedef MoodTarget = ({String family, String? word});

const String _familyTarget = 'family:';
const String _feelingArea = 'feeling';

/// The vocabulary target for a stored trigger path such as `feeling/low`, or
/// null for any other trigger or an unmapped tag.
MoodTarget? moodOfFeelingTag(String triggerPath) {
  final List<String> parts = triggerPath.split(triggerPathSeparator);
  if (parts.length != 2 || parts.first != _feelingArea) return null;
  final String? target = entryFeelingTagMoods[parts.last];
  if (target == null) return null;
  if (target.startsWith(_familyTarget)) {
    final String family = target.substring(_familyTarget.length);
    return moodFamily(family) == null ? null : (family: family, word: null);
  }
  final MoodWordDef? word = moodWord(target);
  return word == null ? null : (family: word.family, word: word.id);
}
