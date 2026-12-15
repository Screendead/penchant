import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_vocabulary.dart';

/// Pleasantness and energy, each -1 to 1, from the vocabulary's fixed
/// coordinates: never stored, so a later vocabulary can move them.
typedef MoodPoint = ({double pleasantness, double energy});

/// A feeling's point: its word's, else its family's. Null for ids this build
/// does not know.
MoodPoint? moodFeelingPoint(MoodFeeling feeling) {
  if (feeling.word case final String id) {
    final MoodWordDef? word = moodWord(id);
    if (word != null && word.family == feeling.family) {
      return (pleasantness: word.pleasantness, energy: word.energy);
    }
  }
  final MoodFamilyDef? family = moodFamily(feeling.family);
  return family == null
      ? null
      : (pleasantness: family.pleasantness, energy: family.energy);
}

/// A log's point: the mean of its known feelings', a mixed log being both at
/// once. Null for "can't say" or when no feeling is known here.
MoodPoint? moodLogPoint(MoodLog log) {
  final List<MoodPoint> points = <MoodPoint>[
    for (final MoodFeeling f in log.feelings) ?moodFeelingPoint(f),
  ];
  if (log.cantSay || points.isEmpty) return null;
  double p = 0;
  double e = 0;
  for (final MoodPoint x in points) {
    p += x.pleasantness;
    e += x.energy;
  }
  return (pleasantness: p / points.length, energy: e / points.length);
}

/// The id a feeling is named by: its word when known, else its family; null
/// when neither is known here.
String? moodFeelingId(MoodFeeling feeling) {
  if (feeling.word case final String id) {
    final MoodWordDef? word = moodWord(id);
    if (word != null && word.family == feeling.family) return id;
  }
  return moodFamily(feeling.family)?.id;
}
