// `urge.entry.amount`: a habit's day total on days when the urge noted at
// its entries ran above the person's usual, against the other days with an
// urge on an entry (docs/design/mood/stage-2.md, section 5.3). The urge is
// the input and the day's total the response.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/limits.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/links/link_week.dart';
import 'package:tracker/insights/links/urge_copy.dart';
import 'package:tracker/insights/links/urge_rows.dart';
import 'package:tracker/insights/stats.dart';

const String urgeEntryAmountId = 'urge.entry.amount';

/// The smallest difference in a day's total worth showing, as a share of the
/// other days' mean total.
const double urgeEntryAmountFloor = 0.2;

/// For each habit, its day total on the days whose mean urge at its entries
/// is above the person's median of such days, against its total on the other
/// days with an urge on an entry.
///
/// The rows are the days of the habit's span holding an entry of it with an
/// urge. Held fixed beside the urge: the habit's usual total on that weekday
/// over its whole span, days without it included, a trend, a level per
/// period and the day before's total.
List<Link> urgeEntryAmount(LinkContext c) {
  final DateTime last = startOfDay(c.through);
  final Map<String, Map<DateTime, List<int>>> urges =
      <String, Map<DateTime, List<int>>>{};
  for (final HabitUse u in c.uses) {
    final int? urge = u.urge;
    if (urge == null || u.amount <= 0 || u.day.isAfter(last)) continue;
    urges
        .putIfAbsent(u.habitId, () => <DateTime, List<int>>{})
        .putIfAbsent(u.day, () => <int>[])
        .add(urge);
  }
  return <Link>[
    for (final String id in c.habitIds)
      _habit(id, urges[id] ?? const <DateTime, List<int>>{}, c),
  ];
}

Link _habit(String id, Map<DateTime, List<int>> urges, LinkContext c) {
  final DailyHabitSeries habits = c.habits;
  double total(DateTime day) => habits.lateDayTotal(id, day);

  final List<DateTime> days = <DateTime>[];
  Map<int, double> usual = const <int, double>{};
  final ({DateTime start, DateTime end})? span = habitSpan(
    habits,
    id,
    c.through,
  );
  if (span != null) {
    final Iterable<DateTime> whole = daysFrom(span.start, span.end);
    usual = usualByWeekday(<DateTime, double>{
      for (final DateTime d in whole) d: total(d),
    });
    days.addAll(whole.where(urges.containsKey));
  }
  final List<double> urge = <double>[
    for (final DateTime d in days)
      mean(<double>[for (final int u in urges[d]!) u.toDouble()]),
  ];
  final double cut = urge.isEmpty ? 0 : median(urge);
  final UrgeRows rows = (
    days: days,
    x: <double>[for (final double u in urge) u > cut ? 1 : 0],
    y: <double>[for (final DateTime d in days) total(d)],
    usual: <double>[for (final DateTime d in days) usual[d.weekday]!],
    before: <double>[for (final DateTime d in days) total(addDays(d, -1))],
  );
  final double higher = sideMean(rows.x, rows.y, 1);
  final double other = sideMean(rows.x, rows.y, 0);
  return judgeUrgeRows(
    Link(
      test: urgeEntryAmountId,
      habitId: id,
      subject: 'entry',
      direction: LinkDirection.sameDay,
      units: days.length,
      exposed: rows.x.where((double v) => v == 1).length,
      shown: higher - other,
      floor: urgeEntryAmountFloor * other,
      figures: <String, double>{'higher': higher, 'other': other, 'cut': cut},
    ),
    rows,
    c.gates,
  );
}

/// "On days when the urge you noted at Wine ran above your usual, the day
/// came to 3.1 drinks, against 2.2 on your other days with an urge noted."
/// Says what goes together, never why.
LinkWords urgeEntryAmountWords(Link link, LinkNames names) {
  if (!link.found) {
    return LinkWords(
      headline: 'The urge noted at entries and ${names.habit}’s day total',
      detail: switch (link.refusal) {
        LinkRefusal.tooFewDays => urgeTooFew(
          link,
          none: 'no urge noted on an entry yet',
          rows: 'days with an urge noted on an entry',
          exposed: 'days with the urge above your usual',
          other: 'days with the urge at your usual or under',
        ),
        _ => linkRefusalReason(link, need: urgeMinDays),
      },
    );
  }
  final String locale = names.locale;
  final double cut = link.figures['cut']!;
  return LinkWords(
    headline:
        'On days when the urge you noted at ${names.habit} ran above your '
        'usual, the day came to '
        '${urgeAmount(link.figures['higher']!, names.unit, locale)}, against '
        '${urgeNumber(link.figures['other']!, locale)} on your other days '
        'with an urge noted.',
    detail:
        'Over ${urgeCount(link.units, locale)} days with an urge noted on an '
        'entry, ${urgeCount(link.exposed, locale)} of them above your usual '
        'of ${urgeNumber(cut, locale)} of $maxUrge. '
        '${urgeHeldFixed('the day before’s total')}',
  );
}
