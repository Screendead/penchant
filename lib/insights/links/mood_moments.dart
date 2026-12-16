// Mood at the moment: in the hours before a day's first use, and on the
// habit's own entries, each against random moments at the same time of day
// with no use around them (docs/design/mood/stage-2.md, section 5.1, as
// departed from in docs/design/mood/stage-2-mood.md).

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_recorder.dart' show TraceGate;
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/mood_base.dart';
import 'package:tracker/insights/links/mood_copy.dart';

const String moodBeforeMomentId = 'mood.before.moment';
const String moodAtEntryId = 'mood.at.entry';

/// How long before a day's first use a log counts as before it, and how long
/// after a moment a use must stay away for the moment to be one without it.
const int beforeUseMinutes = 180;

/// How far apart on the clock, and in days, a moment may be from a log it
/// is set against.
const int sameClockMinutes = 90;
const int nearbyDays = 14;

/// The fewest days with a log before a use, or on an entry.
const int minMomentDays = 14;

/// [Link.figures]: the days on the other side.
const String otherDaysFigure = 'otherDays';

const LinkTest moodBeforeMoment = LinkTest(
  id: moodBeforeMomentId,
  run: _beforeMoment,
  words: moodBeforeMomentWords,
);

const LinkTest moodAtEntry = LinkTest(
  id: moodAtEntryId,
  run: _atEntry,
  words: moodAtEntryWords,
);

List<Link> _beforeMoment(LinkContext c) =>
    _moments(c, moodBeforeMomentId, entries: false);

List<Link> _atEntry(LinkContext c) => _moments(c, moodAtEntryId, entries: true);

// A log's place: the day its evening belongs to, as a use's day is, and its
// clock minutes after that day's midnight (past 1440 after the next one), so
// a change of the clocks moves nothing.
typedef _Moment = ({DateTime day, int minute, double valence, double energy});

int _minuteOn(DateTime day, DateTime at) =>
    at.hour * 60 +
    at.minute +
    (startOfDay(at) == day ? 0 : Duration.minutesPerDay);

_Moment _momentOf(MoodMoment m) {
  final DateTime day = lateDayOf(m.at);
  return (
    day: day,
    minute: _minuteOn(day, m.at),
    valence: m.valence,
    energy: m.energy,
  );
}

double _value(_Moment m, String subject) =>
    subject == valenceSubject ? m.valence : m.energy;

// One habit's timed uses by day, and the days whose times are not known.
class _Uses {
  _Uses(LinkContext c, String id) {
    for (final HabitUse u in c.uses) {
      if (u.habitId != id || u.amount <= 0) continue;
      if (u.caughtUp) {
        untimed.add(u.day);
      } else {
        minutes.putIfAbsent(u.day, () => <int>[]).add(_minuteOn(u.day, u.at));
      }
    }
  }

  final Map<DateTime, List<int>> minutes = <DateTime, List<int>>{};
  final Set<DateTime> untimed = <DateTime>{};

  int? first(DateTime day) => untimed.contains(day)
      ? null
      : minutes[day]?.reduce((int a, int b) => a < b ? a : b);

  // Whether [m] is a moment with none of the habit around it: none yet that
  // day, and none in the [beforeUseMinutes] after it. A moment after a use
  // is not what that hour is like without one, and a day whose times were
  // caught up later cannot say.
  bool clearOf(_Moment m) {
    if (untimed.contains(m.day)) return false;
    final int until = m.minute + beforeUseMinutes;
    if (minutes[m.day]?.any((int u) => u <= until) ?? false) return false;
    final DateTime next = addDays(m.day, 1);
    if (untimed.contains(next) &&
        until >= Duration.minutesPerDay + lateUseCutoffHour * 60) {
      return false;
    }
    return !(minutes[next]?.any(
          (int u) => u + Duration.minutesPerDay <= until,
        ) ??
        false);
  }
}

List<Link> _moments(LinkContext c, String test, {required bool entries}) {
  final DateTime through = startOfDay(c.through);
  final Map<DateTime, List<_Moment>> drawn = <DateTime, List<_Moment>>{};
  final Map<String, Map<DateTime, List<_Moment>>> onEntries =
      <String, Map<DateTime, List<_Moment>>>{};
  for (final MoodMoment m in c.streams.moods) {
    final Map<DateTime, List<_Moment>>? into = moodAtDrawnMoment(m)
        ? drawn
        : entries &&
              m.source == MoodSource.entry &&
              !m.overall &&
              m.habitId != null
        ? onEntries.putIfAbsent(m.habitId!, () => <DateTime, List<_Moment>>{})
        : null;
    if (into == null) continue;
    final _Moment moment = _momentOf(m);
    if (moment.day.isAfter(through)) continue;
    into.putIfAbsent(moment.day, () => <_Moment>[]).add(moment);
  }
  final Map<String, _Sides> sides = <String, _Sides>{
    for (final String id in c.habitIds)
      id: _sidesOf(
        c,
        id,
        drawn,
        entries ? onEntries[id] ?? const <DateTime, List<_Moment>>{} : null,
      ),
  };
  return <Link>[
    for (final MoodSeries series in moodSeries(c))
      for (final String id in c.habitIds)
        series.refusal(
              test: test,
              habitId: id,
              direction: LinkDirection.beforeHabit,
            ) ??
            _judge(c, test, series, id, sides[id]!),
  ];
}

// The days compared for one habit, each with the one moment it gives: on
// the habit's side ([of]) the day's first log that counts, and on the
// [other] days the moment clear of the habit that is nearest on the clock to
// a log it is set against.
//
// One moment a day on both sides: a day's mean over several logs is steadier
// than a single log, and the side with fewer logs a day would then be the
// noisier one, which a fit that gives every day the same weight reads as a
// difference too often (stage-2-mood.md). The first, because the later ones
// sit nearer the use: an entry's later logs come after more of the habit,
// and a prompt answered with the phone in hand for the first glass is the
// last log before it.
typedef _Sides = ({
  List<DateTime> span,
  Map<DateTime, _Moment> of,
  Map<DateTime, _Moment> other,
});

_Sides _sidesOf(
  LinkContext c,
  String id,
  Map<DateTime, List<_Moment>> drawn,
  Map<DateTime, List<_Moment>>? entryLogs,
) {
  final _Uses uses = _Uses(c, id);
  final List<DateTime> span = habitSpan(c, id);
  _Moment earlier(_Moment a, _Moment b) => a.minute <= b.minute ? a : b;
  final Map<DateTime, _Moment> of = <DateTime, _Moment>{};
  for (final DateTime day in span) {
    if (entryLogs != null) {
      if (uses.untimed.contains(day)) continue;
      if (entryLogs[day] case final List<_Moment> logs) {
        of[day] = logs.reduce(earlier);
      }
    } else if (uses.first(day) case final int first) {
      final Iterable<_Moment> before = (drawn[day] ?? const <_Moment>[]).where(
        (_Moment m) => m.minute < first && m.minute >= first - beforeUseMinutes,
      );
      if (before.isNotEmpty) of[day] = before.reduce(earlier);
    }
  }
  final Map<DateTime, _Moment> other = <DateTime, _Moment>{};
  for (final DateTime day in span) {
    if (of.containsKey(day)) continue;
    final List<int> clocks = <int>[
      for (int k = -nearbyDays; k <= nearbyDays; k++)
        if (k != 0)
          if (of[addDays(day, k)] case final _Moment t) t.minute,
    ];
    if (clocks.isEmpty) continue;
    int apart(_Moment m) => clocks
        .map((int t) => (t - m.minute).abs())
        .reduce((int a, int b) => a < b ? a : b);
    _Moment? nearest;
    for (final _Moment m in drawn[day] ?? const <_Moment>[]) {
      if (!uses.clearOf(m) || apart(m) > sameClockMinutes) continue;
      if (nearest == null ||
          apart(m) < apart(nearest) ||
          (apart(m) == apart(nearest) && m.minute < nearest.minute)) {
        nearest = m;
      }
    }
    if (nearest != null) other[day] = nearest;
  }
  return (span: span, of: of, other: other);
}

Link _judge(
  LinkContext c,
  String test,
  MoodSeries series,
  String id,
  _Sides sides,
) {
  // An entry's day may fall on a weekday with no drawn moment at all: its
  // week cannot be held, so it is not a row.
  final List<DateTime> days = <DateTime>[
    for (final DateTime d in sides.span)
      if (series.usual.containsKey(d.weekday) &&
          (sides.of.containsKey(d) || sides.other.containsKey(d)))
        d,
  ];
  final int with_ = days.where(sides.of.containsKey).length;
  final int without = days.length - with_;
  final List<TraceGate> checks = <TraceGate>[
    series.gate,
    TraceGate(
      'withDays',
      with_ >= minMomentDays,
      value: with_,
      limit: minMomentDays,
    ),
    TraceGate(
      'withoutDays',
      without >= c.gates.minUnexposedDays,
      value: without,
      limit: c.gates.minUnexposedDays,
    ),
  ];
  Link link({LinkRefusal? refusal, MoodJudged? judged}) => Link(
    test: test,
    habitId: id,
    subject: series.subject,
    direction: LinkDirection.beforeHabit,
    units: days.length,
    exposed: with_,
    effect: judged?.effect,
    interval: judged?.interval,
    pValue: judged?.pValue,
    floor: series.floor,
    figures: <String, double>{
      ...series.figures,
      otherDaysFigure: without.toDouble(),
    },
    refusal: refusal ?? judged?.refusal,
    checks: <TraceGate>[...checks, ...?judged?.checks],
  );

  if (checks.any((TraceGate g) => g.pass == false)) {
    return link(refusal: LinkRefusal.tooFewDays);
  }
  _Moment at(DateTime d) => sides.of[d] ?? sides.other[d]!;
  final Map<int, double> usualUse = usualUseByWeekday(c, id, sides.span);
  return link(
    judged: judgeMoodColumn(
      days: days,
      y: <double>[for (final DateTime d in days) _value(at(d), series.subject)],
      x: <double>[
        for (final DateTime d in days) sides.of.containsKey(d) ? 1 : 0,
      ],
      fixed: <List<double>>[
        <double>[for (final DateTime d in days) at(d).minute.toDouble()],
        <double>[for (final DateTime d in days) series.usual[d.weekday]!],
        <double>[for (final DateTime d in days) usualUse[d.weekday]!],
        <double>[
          for (final DateTime d in days)
            c.habits.lateDayTotal(id, addDays(d, -1)) > 0 ? 1 : 0,
        ],
      ],
      gates: c.gates,
    ),
  );
}
