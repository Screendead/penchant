import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/coach_state.dart'
    show CommitMeasure, Commitment;
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/model.dart';

// How Train says its numbers: effort in Borg's words, heart-rate targets in
// beats, reps in reserve as plain advice. One place, so the hero, the block
// list and the check-in agree.

/// Borg's anchor for one rating on his 6 to 20 scale. The even ratings between
/// two anchors read as the span between them.
String borgWords(int rating) {
  final int r = rating.clamp(6, 20);
  if (r == 6) {
    return 'No exertion';
  }
  if (r == 20) {
    return 'Maximal';
  }
  if (r.isOdd) {
    return _borgAnchor(r);
  }
  if (r == 8) {
    return 'Extremely light to very light';
  }
  return '${_borgAnchor(r - 1)} to ${_borgAnchor(r + 1).toLowerCase()}';
}

String _borgAnchor(int odd) => switch (odd) {
  7 => 'Extremely light',
  9 => 'Very light',
  11 => 'Light',
  13 => 'Somewhat hard',
  15 => 'Hard',
  17 => 'Very hard',
  _ => 'Extremely hard',
};

/// Borg's words for a range of ratings: "Somewhat hard" for 12 to 14,
/// "Very light to light" for 9 to 11.
String borgRangeWords(int low, int high) {
  if (low >= high) {
    return borgWords(low);
  }
  int anchor(int r, {required bool up}) {
    final int c = r.clamp(7, 19);
    return c.isOdd ? c : (up ? c + 1 : c - 1);
  }

  final int a = anchor(low, up: true);
  final int b = anchor(high, up: false);
  if (a >= b) {
    return _borgAnchor(a);
  }
  return '${_borgAnchor(a)} to ${_borgAnchor(b).toLowerCase()}';
}

String _range(int low, int high) => low == high ? '$low' : '$low–$high';

/// A block's target in three parts, the middle one a figure for the Mono
/// face: ("", "131–140", " bpm"), ("Somewhat hard · effort ", "12–14",
/// " of 20"), ("Stop 2 reps short of failure", "", ""). All empty for none.
({String before, String figure, String after}) targetWords(
  Target target, {
  int? hrMax,
}) {
  switch (target.type) {
    case TargetType.hrPctMax:
      if (hrMax != null) {
        final ({int low, int high}) bpm = bpmFor(target, hrMax);
        return (before: '', figure: _range(bpm.low, bpm.high), after: ' bpm');
      }
      return (
        before: '',
        figure:
            '${_range((target.low * 100).round(), (target.high * 100).round())}%',
        after: ' of your top heart rate',
      );
    case TargetType.rpe:
      final int low = target.low.round();
      final int high = target.high.round();
      return (
        before: '${borgRangeWords(low, high)} · effort ',
        figure: _range(low, high),
        after: ' of 20',
      );
    case TargetType.rir:
      final int low = target.low.round();
      final int high = target.high.round();
      final String reps = low == high && low == 1 ? 'rep' : 'reps';
      return (
        before: 'Stop ${_range(low, high)} $reps short of failure',
        figure: '',
        after: '',
      );
    case TargetType.none:
      return (before: '', figure: '', after: '');
  }
}

/// "40 s", "4 min", "1 min 30 s".
String durationWords(Duration d) {
  final int minutes = d.inMinutes;
  final int seconds = d.inSeconds % 60;
  if (minutes == 0) {
    return '$seconds s';
  }
  return seconds == 0 ? '$minutes min' : '$minutes min $seconds s';
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The log for a scheduled session, if one was written.
SessionLog? logFor(ScheduledSession session, List<SessionLog> logs) {
  for (final SessionLog log in logs) {
    if (log.sessionKey == session.plan.key &&
        sameDay(log.plannedFor, session.at)) {
      return log;
    }
  }
  return null;
}

/// When a planned session is, in one line: "Today · 6:00 PM",
/// "Tomorrow · 18:00", "Fri 11 · 6:00 PM".
String sessionWhenWords(DateTime at, DateTime today, {required bool h24}) {
  final DateTime day = startOfDay(at);
  final String name = switch (daysBetween(today, day)) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    _ => '${formatWeekdayShort(day)} ${day.day}',
  };
  return '$name · ${formatTime(at, alwaysUse24HourFormat: h24)}';
}

/// "Week of 30 Nov".
String weekWords(DateTime monday) => 'Week of ${formatShortDay(monday)}';

/// What a commitment counts, in words: "2 of 3 sessions".
String commitmentProgressWords(Commitment c, int have) {
  final String unit = switch (c.measure) {
    CommitMeasure.sessions => c.target == 1 ? 'session' : 'sessions',
    CommitMeasure.workouts => c.target == 1 ? 'workout' : 'workouts',
    CommitMeasure.minutes => 'min',
    CommitMeasure.km => 'km',
  };
  return '${have.clamp(0, 100000)} of ${c.target} $unit';
}

/// When a commitment is due, in words: "due today", "due tomorrow",
/// "by Sunday", "by 3 Jan".
String commitmentByWords(DateTime by, DateTime today) {
  final int ahead = daysBetween(startOfDay(today), startOfDay(by));
  if (ahead == 0) return 'due today';
  if (ahead == 1) return 'due tomorrow';
  if (ahead > 1 && ahead < 7) return 'by ${dayWord(by, today)}';
  return 'by ${formatShortDay(by)}';
}
