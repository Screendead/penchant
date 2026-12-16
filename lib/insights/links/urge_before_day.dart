// `urge.before.day`: whether a habit is used on more of the days after a day
// with an urge for it noted (docs/design/mood/stage-2.md, section 5.3). The
// urge is the input and the habit's use the response, never the other way.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/urge.dart' show UrgeOutcome;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_recorder.dart' show TraceGate;
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/link_week.dart';
import 'package:tracker/insights/links/urge_copy.dart';
import 'package:tracker/insights/links/urge_rows.dart';

const String urgeBeforeDayId = 'urge.before.day';

/// An urge followed by an entry of its habit within this long is that use,
/// not an urge noted apart from one.
const Duration urgeBecameUse = Duration(minutes: 30);

/// The fewest days after a noted urge before the comparison is made.
const int urgeBeforeDayMinUrgeDays = 14;

/// The smallest difference in the share of days with a use worth showing.
const double urgeBeforeDayFloor = 0.10;

// The figure `urges`: what the habit's urges came to, for a refusal's words.
const double _noUrges = 0, _allBecameUse = 1, _someNoted = 2;

/// Per habit, the days ([lateDayOf]) up to [through] holding an urge noted
/// for it that did not become a use: not one whose outcome is
/// [UrgeOutcome.hadOne], nor one with an entry of the habit in the
/// [urgeBecameUse] after it. A caught-up entry's time of day is a guess and
/// decides nothing.
Map<String, Set<DateTime>> notedUrgeDays(
  Iterable<UrgeMoment> urges,
  Iterable<HabitUse> uses, {
  required DateTime through,
}) {
  final DateTime last = startOfDay(through);
  final Map<String, List<DateTime>> entries = <String, List<DateTime>>{};
  for (final HabitUse u in uses) {
    if (u.amount <= 0 || u.caughtUp) continue;
    entries.putIfAbsent(u.habitId, () => <DateTime>[]).add(u.at);
  }
  final Map<String, Set<DateTime>> noted = <String, Set<DateTime>>{};
  for (final UrgeMoment u in urges) {
    if (u.outcome == UrgeOutcome.hadOne) continue;
    final DateTime day = lateDayOf(u.at);
    if (day.isAfter(last)) continue;
    final DateTime until = u.at.add(urgeBecameUse);
    final bool becameUse = (entries[u.habitId] ?? const <DateTime>[]).any(
      (DateTime at) => !at.isBefore(u.at) && !at.isAfter(until),
    );
    if (becameUse) continue;
    noted.putIfAbsent(u.habitId, () => <DateTime>{}).add(day);
  }
  return noted;
}

/// For each habit, whether it is used on more of the days after a day with a
/// noted urge for it ([notedUrgeDays]) than of the other days.
///
/// The rows are the days of the habit's span that follow the day of its
/// first noted urge: before the person noted one, a day without an urge is
/// not known to be without one. Held fixed beside the urge: how often the
/// habit is used on that weekday over its whole span (urges and use share a
/// week), a trend, a level per period, and whether it was used the day
/// before (a day with an urge is often a day with a use, and use comes in
/// runs).
List<Link> urgeBeforeDay(LinkContext c) {
  final Map<String, Set<DateTime>> noted = notedUrgeDays(
    c.streams.urges,
    c.uses,
    through: c.through,
  );
  return <Link>[
    for (final String id in c.habitIds)
      _habit(id, noted[id] ?? const <DateTime>{}, c),
  ];
}

Link _habit(String id, Set<DateTime> noted, LinkContext c) {
  final DailyHabitSeries habits = c.habits;
  double used(DateTime day) => habits.lateDayTotal(id, day) > 0 ? 1 : 0;

  final List<DateTime> days = <DateTime>[];
  Map<int, double> usual = const <int, double>{};
  final ({DateTime start, DateTime end})? span = habitSpan(
    habits,
    id,
    c.through,
  );
  if (span != null && noted.isNotEmpty) {
    usual = usualByWeekday(<DateTime, double>{
      for (final DateTime d in daysFrom(span.start, span.end)) d: used(d),
    });
    final DateTime first = addDays(
      noted.reduce((DateTime a, DateTime b) => a.isBefore(b) ? a : b),
      1,
    );
    days.addAll(
      daysFrom(first.isBefore(span.start) ? span.start : first, span.end),
    );
  }
  final UrgeRows rows = (
    days: days,
    x: <double>[
      for (final DateTime d in days) noted.contains(addDays(d, -1)) ? 1 : 0,
    ],
    y: <double>[for (final DateTime d in days) used(d)],
    usual: <double>[for (final DateTime d in days) usual[d.weekday]!],
    before: <double>[for (final DateTime d in days) used(addDays(d, -1))],
  );
  final int after = rows.x.where((double v) => v == 1).length;
  final double afterShare = sideMean(rows.x, rows.y, 1);
  final double otherShare = sideMean(rows.x, rows.y, 0);
  final bool enough = after >= urgeBeforeDayMinUrgeDays;
  final bool any = c.streams.urges.any(
    (UrgeMoment u) =>
        u.habitId == id && !lateDayOf(u.at).isAfter(startOfDay(c.through)),
  );
  final Link link = Link(
    test: urgeBeforeDayId,
    habitId: id,
    subject: 'noted',
    direction: LinkDirection.beforeHabit,
    units: days.length,
    exposed: after,
    shown: afterShare - otherShare,
    floor: urgeBeforeDayFloor,
    figures: <String, double>{
      'after': afterShare,
      'other': otherShare,
      'urges': noted.isNotEmpty
          ? _someNoted
          : any
          ? _allBecameUse
          : _noUrges,
    },
    refusal: enough ? null : LinkRefusal.tooFewDays,
    checks: <TraceGate>[
      TraceGate(
        'daysAfterUrge',
        enough,
        value: after,
        limit: urgeBeforeDayMinUrgeDays,
      ),
    ],
  );
  return enough ? judgeUrgeRows(link, rows, c.gates) : link;
}

/// "You logged Wine on 70% of the days after noting an urge for it, against
/// 45% of the other days." Says what goes together, never why.
LinkWords urgeBeforeDayWords(Link link, LinkNames names) {
  if (!link.found) {
    return LinkWords(
      headline: 'Noted urges and ${names.habit} the next day',
      detail: switch (link.refusal) {
        LinkRefusal.tooFewDays when link.figures['urges'] == _noUrges =>
          'no urges noted for it yet',
        LinkRefusal.tooFewDays when link.figures['urges'] == _allBecameUse =>
          'every urge noted for it so far became an entry',
        LinkRefusal.tooFewDays => urgeTooFew(
          link,
          rows: 'days since your first noted urge',
          exposed: 'days after a noted urge',
          exposedNeed: urgeBeforeDayMinUrgeDays,
          other: 'days after a day without one',
        ),
        _ => linkRefusalReason(link, need: urgeMinDays),
      },
    );
  }
  final String locale = names.locale;
  return LinkWords(
    headline:
        'You logged ${names.habit} on '
        '${urgePercent(link.figures['after']!, locale)} of the days after '
        'noting an urge for it, against '
        '${urgePercent(link.figures['other']!, locale)} of the other days.',
    detail:
        'Over ${urgeCount(link.units, locale)} days since your first noted '
        'urge, ${urgeCount(link.exposed, locale)} of them the day after one. '
        'An urge that became an entry is left out. '
        '${urgeHeldFixed('whether you logged it the day before')}',
  );
}
