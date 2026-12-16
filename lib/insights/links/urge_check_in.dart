// `checkIn.before.use`: whether a habit is used later on more of the days
// whose check-ins before its usual first use ran above the person's usual
// (docs/design/mood/stage-2.md, section 5.3). The check-in's urge is the
// input and the habit's later use the response.

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/link_week.dart';
import 'package:tracker/insights/links/urge_copy.dart';
import 'package:tracker/insights/links/urge_rows.dart';
import 'package:tracker/insights/stats.dart';

const String checkInBeforeUseId = 'checkIn.before.use';

/// The smallest difference in the share of days with a later use worth
/// showing.
const double checkInBeforeUseFloor = 0.10;

// The card states the time the check-ins are read up to, to this many
// minutes, so the window read is the one stated.
const int _clockStep = 5;

// Clock minutes after [day]'s midnight, running on past 24:00 for a moment
// that belongs to the evening before, as a day's first use does.
int _minutesOn(DateTime day, DateTime at) =>
    at.hour * 60 +
    at.minute +
    (startOfDay(at) == day ? 0 : Duration.minutesPerDay);

/// [habitId]'s usual first use of the day: the median over the days of its
/// span with a use at a known time, in minutes after midnight to the nearest
/// five. Null when no day has one.
int? usualFirstUse(DailyHabitSeries habits, String habitId, DateTime through) {
  final ({DateTime start, DateTime end})? span = habitSpan(
    habits,
    habitId,
    through,
  );
  if (span == null) return null;
  final List<double> first = <double>[
    for (final DateTime d in daysFrom(span.start, span.end))
      if (habits.firstUseMinutes(habitId, d) case final int m) m.toDouble(),
  ];
  return first.isEmpty
      ? null
      : (median(first) / _clockStep).round() * _clockStep;
}

/// For each habit, whether it is used at or after T, its usual first use of
/// the day ([usualFirstUse]), on more of the days whose check-ins before T
/// ran above the person's median than of the other days.
///
/// Every day is read over the same hours, up to T: check-in urges rise
/// through the day, and a window that ended at the day's use would differ
/// between a day with a use and a day without for that alone. Only check-ins
/// at a drawn moment are read ([checkInAtDrawnMoment]): an answer hours late
/// is a moment the person chose. The rows are the days of the habit's span
/// with such a check-in answered before T and no use of the habit before T
/// (nor one at an unknown time); the median is over every day with such a
/// check-in, whatever the habit did. Held fixed beside the check-ins: how
/// often the habit is used at or after T on that weekday among the days
/// without an earlier use, a trend, a level per period, and whether it was
/// used the day before.
List<Link> checkInBeforeUse(LinkContext c) {
  final DateTime last = startOfDay(c.through);
  final Map<DateTime, List<({int minutes, int strength})>> answered =
      <DateTime, List<({int minutes, int strength})>>{};
  for (final CheckInMoment m in c.streams.checkIns) {
    if (!checkInAtDrawnMoment(m)) continue;
    final DateTime day = lateDayOf(m.at);
    if (day.isAfter(last)) continue;
    answered.putIfAbsent(day, () => <({int minutes, int strength})>[]).add((
      minutes: _minutesOn(day, m.at),
      strength: m.strength,
    ));
  }
  return <Link>[for (final String id in c.habitIds) _habit(id, answered, c)];
}

Link _habit(
  String id,
  Map<DateTime, List<({int minutes, int strength})>> answered,
  LinkContext c,
) {
  final DailyHabitSeries habits = c.habits;
  final int? before = usualFirstUse(habits, id, c.through);
  final ({DateTime start, DateTime end})? span = habitSpan(
    habits,
    id,
    c.through,
  );
  final List<DateTime> days = <DateTime>[];
  final Map<DateTime, double> strength = <DateTime, double>{};
  Map<int, double> usual = const <int, double>{};
  double later(DateTime day) => habits.lateDayTotal(id, day) > 0 ? 1 : 0;
  if (before != null && span != null) {
    // Whether the day's first use, if any, is known to be at or after T.
    bool open(DateTime day) => switch (habits.firstUseMinutes(id, day)) {
      final int first => first >= before,
      null => habits.lateDayTotal(id, day) == 0,
    };
    final List<DateTime> whole = daysFrom(span.start, span.end).toList();
    usual = usualByWeekday(<DateTime, double>{
      for (final DateTime d in whole)
        if (open(d)) d: later(d),
    });
    for (final DateTime d in whole) {
      final List<double> early = <double>[
        for (final ({int minutes, int strength}) a
            in answered[d] ?? const <({int minutes, int strength})>[])
          if (a.minutes < before) a.strength.toDouble(),
      ];
      if (early.isEmpty) continue;
      strength[d] = mean(early);
      if (open(d)) days.add(d);
    }
  }
  final double cut = strength.isEmpty ? 0 : median(strength.values.toList());
  final UrgeRows rows = (
    days: days,
    x: <double>[for (final DateTime d in days) strength[d]! > cut ? 1 : 0],
    y: <double>[for (final DateTime d in days) later(d)],
    usual: <double>[for (final DateTime d in days) usual[d.weekday]!],
    before: <double>[
      for (final DateTime d in days)
        habits.lateDayTotal(id, addDays(d, -1)) > 0 ? 1 : 0,
    ],
  );
  final double higher = sideMean(rows.x, rows.y, 1);
  final double other = sideMean(rows.x, rows.y, 0);
  return judgeUrgeRows(
    Link(
      test: checkInBeforeUseId,
      habitId: id,
      subject: 'checkIn',
      direction: LinkDirection.beforeHabit,
      units: days.length,
      exposed: rows.x.where((double v) => v == 1).length,
      shown: higher - other,
      floor: checkInBeforeUseFloor,
      figures: <String, double>{
        'higher': higher,
        'other': other,
        'cut': cut,
        'before': ?before?.toDouble(),
      },
    ),
    rows,
    c.gates,
  );
}

/// "On days when your check-ins before 6:45 PM ran higher than usual, you
/// logged Wine later on 80% of them, against 55% of the other days." Says
/// what goes together, never why.
LinkWords checkInBeforeUseWords(Link link, LinkNames names) {
  final String locale = names.locale;
  final String? before = switch (link.figures['before']) {
    final double minutes => urgeClock(minutes.round(), locale),
    null => null,
  };
  if (!link.found) {
    return LinkWords(
      headline: before == null
          ? 'Check-ins earlier in the day and ${names.habit} later'
          : 'Check-ins before $before and ${names.habit} later that day',
      detail: switch (link.refusal) {
        LinkRefusal.tooFewDays when before == null =>
          'its entries have no known time of day yet',
        LinkRefusal.tooFewDays => urgeTooFew(
          link,
          rows:
              'days with a check-in answered by then, before any '
              '${names.habit}',
          exposed: 'days with check-ins above your usual',
          other: 'days with check-ins at your usual or under',
        ),
        _ => linkRefusalReason(link, need: urgeMinDays),
      },
    );
  }
  return LinkWords(
    headline:
        'On days when your check-ins before $before ran higher than usual, '
        'you logged ${names.habit} later on '
        '${urgePercent(link.figures['higher']!, locale)} of them, against '
        '${urgePercent(link.figures['other']!, locale)} of the other days.',
    detail:
        'Over ${urgeCount(link.units, locale)} days with a check-in answered '
        'before $before, the time of your usual first ${names.habit}, and '
        'no ${names.habit} logged by then; '
        '${urgeCount(link.exposed, locale)} of them ran higher. Only '
        'check-ins answered within an hour of being asked are read. '
        '${urgeHeldFixed('whether you logged it the day before')}',
  );
}
