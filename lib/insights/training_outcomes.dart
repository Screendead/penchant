// Train's logged sessions as an Insights outcome: on each day with a logged
// session, the share of that day's sessions skipped or cut short. A day with
// none logged has no value, so a rest day never reads as a kept one; a
// session never logged at all is not counted either.

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/health_source.dart' as hs;
import 'package:tracker/train/model.dart';

const String trainMissedId = 'trainMissed';

/// The fewest days with a logged session before [trainMissedId] is judged:
/// fewer would only add comparisons to the false-discovery family.
const int minTrainingDays = 14;

List<hs.DailyOutcome> trainingOutcomes(Iterable<SessionLog> logs) {
  final Map<DateTime, ({int all, int missed})> days =
      <DateTime, ({int all, int missed})>{};
  for (final SessionLog l in logs) {
    final DateTime day = startOfDay(l.plannedFor);
    final ({int all, int missed}) d = days[day] ?? (all: 0, missed: 0);
    days[day] = (
      all: d.all + 1,
      missed: d.missed + (l.outcome == SessionOutcome.done ? 0 : 1),
    );
  }
  return <hs.DailyOutcome>[
    for (final MapEntry<DateTime, ({int all, int missed})> d in days.entries)
      hs.DailyOutcome(d.key, trainMissedId, d.value.missed / d.value.all),
  ];
}
