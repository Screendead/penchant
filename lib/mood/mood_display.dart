import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/mood/mood_vocabulary.dart';

/// The wheel's five strength bands, as words.
const List<String> moodStrengthWords = <String>[
  'A little',
  'Somewhat',
  'Quite',
  'Very',
  'Extremely',
];

/// Null for no strength or one out of range.
String? moodStrengthWord(int? strength) =>
    strength != null &&
        strength >= minMoodStrength &&
        strength <= maxMoodStrength
    ? moodStrengthWords[strength - 1]
    : null;

const String moodCantSayLabel = 'Can’t say';

// A family or word id a later build added has no label here.
const String _unknownFeeling = 'A feeling';

/// How one feeling reads: its family's colours and name, its word if one was
/// picked, its strength.
@immutable
class MoodFeelingDisplay {
  const MoodFeelingDisplay({
    required this.family,
    required this.familyLabel,
    required this.label,
    required this.strength,
    required this.hue,
  });

  final String family;
  final String familyLabel;

  /// The word if one was picked, else the family.
  final String label;
  final int? strength;
  final MoodHue hue;

  String? get strengthWord => moodStrengthWord(strength);

  /// "Anxious, quite" or "Fear".
  String get text =>
      strengthWord == null ? label : '$label, ${strengthWord!.toLowerCase()}';
}

String moodFamilyLabel(String family) =>
    moodFamily(family)?.label ?? _unknownFeeling;

/// [feeling] read against the vocabulary, coloured from [colors].
MoodFeelingDisplay moodFeelingDisplay(MoodFeeling feeling, MoodColors colors) {
  final String familyLabel = moodFamilyLabel(feeling.family);
  final String? word = feeling.word;
  return MoodFeelingDisplay(
    family: feeling.family,
    familyLabel: familyLabel,
    label: word == null ? familyLabel : moodWord(word)?.label ?? familyLabel,
    strength: feeling.strength,
    hue: colors.family(feeling.family),
  );
}

/// Each feeling of [log] as it reads in [context]'s theme.
List<MoodFeelingDisplay> moodLogDisplay(BuildContext context, MoodLog log) {
  final MoodColors colors = MoodColors.of(context);
  return <MoodFeelingDisplay>[
    if (!log.cantSay)
      for (final MoodFeeling f in log.feelings) moodFeelingDisplay(f, colors),
  ];
}

/// A log in words: "Anxious, quite and Tired", or "Can’t say".
String describeMoodLog(MoodLog log) {
  if (log.cantSay || log.feelings.isEmpty) return moodCantSayLabel;
  return <String>[
    for (final MoodFeeling f in log.feelings)
      moodFeelingDisplay(f, MoodColors.light).text,
  ].join(' and ');
}
