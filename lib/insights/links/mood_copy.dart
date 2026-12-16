// The mood comparisons in words. Mood is said in words, never numbers; a
// card says what goes together and what it rests on, never why.

import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/links/mood_base.dart';
import 'package:tracker/insights/links/mood_moments.dart';
import 'package:tracker/insights/what_follows.dart' show InsightGates;

const InsightGates _gates = InsightGates();

bool _energy(Link l) => l.subject == energySubject;

// How large, by how many floors the difference is.
String _howMuch(Link l) =>
    l.size < 2 ? 'a little' : (l.size < 3 ? 'noticeably' : 'much');

String _way(Link l) => (l.effect ?? 0) < 0 ? 'less' : 'more';

// "your mood at check-ins was a little less pleasant", "you had much more
// energy at check-ins".
String _atCheckIns(Link l) => _energy(l)
    ? 'you had ${_howMuch(l)} ${_way(l)} energy at check-ins'
    : 'your mood at check-ins was ${_howMuch(l)} ${_way(l)} pleasant';

String _what(Link l) => _energy(l) ? 'Energy' : 'Mood';

int _figure(Link l, String name) => (l.figures[name] ?? 0).round();

// "your other habits, the weekday and the month", without the habits when
// none could be held.
String _heldWithHabits(Link l) =>
    '${_figure(l, othersHeldFigure) > 0 ? 'your other habits, ' : ''}'
    'the weekday and the month';

// The stream itself too thin or too flat to compare with anything.
String? _streamRefusal(Link l) {
  if (l.floor != null) return null;
  return l.refusal == LinkRefusal.steady
      ? 'your ${_energy(l) ? 'energy' : 'mood'} at check-ins has been the '
            'same every day so far'
      : 'too few days with a mood at a check-in yet: ${l.units} of '
            '$minMoodStreamDays';
}

// Too few days, said by which count is short.
String _tooFew(
  Link l, {
  required String days,
  required String withIt,
  required String withoutIt,
  required String noneWithout,
}) {
  final int without = l.units - l.exposed;
  if (l.units < _gates.minDays) {
    return 'too few $days yet: ${l.units} of ${_gates.minDays}';
  }
  if (l.exposed < _gates.minExposedDays) {
    return 'too few $withIt yet: ${l.exposed} of ${_gates.minExposedDays}';
  }
  if (without == 0) return noneWithout;
  if (without < _gates.minUnexposedDays) {
    return 'too few $withoutIt yet: $without of ${_gates.minUnexposedDays}';
  }
  return _tooFewToHold;
}

const String _tooFewToHold = 'too few days once the rest is held fixed';

// What the day-after comparisons hold beside the rest: the same subject on
// the habit's own day.
const String _thatDay = 'how you felt on the day itself';

// Which check-ins a day-after comparison reads on each of its two days.
String _readBefore(LinkNames n) =>
    'Each day is read from its check-ins before the first ${n.habit}, or '
    'before the time it usually comes.';

const String _afterNotHeld =
    'the weekday, or how you felt on the day itself, could not be held fixed '
    'on these days yet';

LinkWords moodAfterUseWords(Link l, LinkNames n) {
  if (l.found) {
    return LinkWords(
      headline: 'The day after ${n.habit}, ${_atCheckIns(l)}.',
      detail:
          'Over ${l.units} days, ${l.exposed} of them with ${n.habit}, with '
          '$_thatDay, ${_heldWithHabits(l)} held fixed. '
          '${_readBefore(n)}',
    );
  }
  return LinkWords(
    headline: '${_what(l)} the day after ${n.habit}',
    detail:
        _streamRefusal(l) ??
        switch (l.refusal) {
          LinkRefusal.tooFewDays => _tooFew(
            l,
            days:
                'days with a check-in before ${n.habit} that day and the next',
            withIt: 'of them with ${n.habit}',
            withoutIt: 'of them without ${n.habit}',
            noneWithout: 'no days without ${n.habit} to set it against',
          ),
          LinkRefusal.notHeld => _afterNotHeld,
          _ => linkRefusalReason(l, need: _gates.minDays),
        },
  );
}

LinkWords moodAfterAmountWords(Link l, LinkNames n) {
  if (l.found) {
    return LinkWords(
      headline:
          'After days with more ${n.habit}, ${_atCheckIns(l)} the next '
          'day.',
      detail:
          'Over ${l.units} days with ${n.habit}, sized between one of your '
          'lighter days and one of your heavier ones, with $_thatDay, '
          '${_heldWithHabits(l)} held fixed. ${_readBefore(n)}',
    );
  }
  return LinkWords(
    headline: '${_what(l)} the day after more ${n.habit}',
    detail:
        _streamRefusal(l) ??
        switch (l.refusal) {
          LinkRefusal.tooFewDays =>
            'too few days with ${n.habit} and a check-in before it that day '
                'and the next yet: ${l.units} of ${_gates.minDays}',
          LinkRefusal.steady =>
            'the amount is too steady from day to day to compare',
          LinkRefusal.notHeld => _afterNotHeld,
          _ => linkRefusalReason(l, need: _gates.minDays),
        },
  );
}

LinkWords moodBeforeDayWords(Link l, LinkNames n) {
  if (l.found) {
    return LinkWords(
      headline: 'The day before a day with ${n.habit}, ${_atCheckIns(l)}.',
      detail:
          'Over ${l.units} days with a mood at a check-in the day before, '
          '${l.exposed} of them with ${n.habit}, with the habits and mood of '
          'the days before, the weekday and the month held fixed.',
    );
  }
  return LinkWords(
    headline: '${_what(l)} the day before ${n.habit}',
    detail:
        _streamRefusal(l) ??
        switch (l.refusal) {
          LinkRefusal.tooFewDays => _tooFew(
            l,
            days: 'days with a mood at a check-in on the two days before',
            withIt: 'of them with ${n.habit}',
            withoutIt: 'of them without ${n.habit}',
            noneWithout: 'no days without ${n.habit} to set it against',
          ),
          _ => linkRefusalReason(l, need: _gates.minDays),
        },
  );
}

// "check-ins at the same time of day on 44 other days with no Wine around
// them".
String _against(Link l, LinkNames n) {
  final int other = _figure(l, otherDaysFigure);
  return 'check-ins at the same time of day on $other other '
      '${other == 1 ? 'day' : 'days'} with no ${n.habit} around them';
}

String _heldAtMoments(LinkNames n) =>
    'the time of day, the weekday, the month and ${n.habit} the day before';

String _momentRefusal(Link l, LinkNames n, {required String withIt}) {
  if (_streamRefusal(l) case final String stream) return stream;
  if (l.refusal != LinkRefusal.tooFewDays) {
    return linkRefusalReason(l, need: minMomentDays);
  }
  if (l.exposed < minMomentDays) {
    return 'too few $withIt yet: ${l.exposed} of $minMomentDays';
  }
  final int other = _figure(l, otherDaysFigure);
  if (other < _gates.minUnexposedDays) {
    return 'too few other days with a check-in at that time of day and no '
        '${n.habit} around it yet: $other of ${_gates.minUnexposedDays}';
  }
  return _tooFewToHold;
}

LinkWords moodBeforeMomentWords(Link l, LinkNames n) {
  if (l.found) {
    return LinkWords(
      headline:
          'In the 3 hours before your first ${n.habit} of the day, '
          '${_atCheckIns(l)} than at that time on other days.',
      detail:
          'Over ${l.exposed} days with a check-in in those hours, against '
          '${_against(l, n)}, with ${_heldAtMoments(n)} held fixed.',
    );
  }
  return LinkWords(
    headline: '${_what(l)} in the 3 hours before ${n.habit}',
    detail: _momentRefusal(
      l,
      n,
      withIt: 'days with a check-in in the 3 hours before it',
    ),
  );
}

LinkWords moodAtEntryWords(Link l, LinkNames n) {
  if (l.found) {
    return LinkWords(
      headline: _energy(l)
          ? 'When you log ${n.habit}, you have ${_howMuch(l)} ${_way(l)} '
                'energy than at check-ins at that time of day.'
          : 'When you log ${n.habit}, your mood is ${_howMuch(l)} ${_way(l)} '
                'pleasant than at check-ins at that time of day.',
      detail:
          'Over ${l.exposed} days with a feeling logged on ${n.habit}, '
          'against ${_against(l, n)}, with ${_heldAtMoments(n)} held '
          'fixed. It is how you feel as you log it, not which came first.',
    );
  }
  return LinkWords(
    headline: '${_what(l)} when you log ${n.habit}',
    detail: _momentRefusal(
      l,
      n,
      withIt: 'days with a feeling logged on ${n.habit}',
    ),
  );
}
