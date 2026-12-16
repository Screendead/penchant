// The streams family's mood comparisons (docs/design/mood/stage-2.md,
// "Mood"). Owned by the mood piece.

import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/mood_after.dart';
import 'package:tracker/insights/links/mood_before_day.dart';
import 'package:tracker/insights/links/mood_moments.dart';

const List<LinkTest> moodLinkTests = <LinkTest>[
  moodAfterUse,
  moodAfterAmount,
  moodBeforeDay,
  moodBeforeMoment,
  moodAtEntry,
];
