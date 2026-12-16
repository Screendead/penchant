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
  required int need,
  required String withIt,
  required int needWith,
  required String withoutIt,
  required String noneWithout,
  int? without,
}) {
  final int other = without ?? l.units - l.exposed;
  if (l.exposed < needWith && needWith >= need) {
    return 'too few $withIt yet: ${l.exposed} of $needWith';
  }
  if (l.units < need) return 'too few $days yet: ${l.units} of $need';
  if (l.exposed < needWith) {
    return 'too few $withIt yet: ${l.exposed} of $needWith';
  }
  if (other == 0) return noneWithout;
  if (other < _gates.minUnexposedDays) {
    return 'too few $withoutIt yet: $other of ${_gates.minUnexposedDays}';
  }
  return 'too few days once the rest is held fixed';
}

LinkWords moodAfterUseWords(Link l, LinkNames n) {
  if (l.found) {
    return LinkWords(
      headline: 'The day after ${n.habit}, ${_atCheckIns(l)}.',
      detail:
          'Over ${l.units} days with a mood at a check-in, ${l.exposed} of '
          'them after ${n.habit}, with ${_heldWithHabits(l)} held fixed.',
    );
  }
  return LinkWords(
    headline: '${_what(l)} the day after ${n.habit}',
    detail:
        _streamRefusal(l) ??
        switch (l.refusal) {
          LinkRefusal.tooFewDays => _tooFew(
            l,
            days: 'days with a mood at a check-in the day after',
            need: _gates.minDays,
            withIt: 'of them after ${n.habit}',
            needWith: _gates.minExposedDays,
            withoutIt: 'of them after a day without ${n.habit}',
            noneWithout: 'no days without ${n.habit} to set it against',
          ),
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
          'Over ${l.units} days with ${n.habit} and a mood at a check-in the '
          'day after, with ${_heldWithHabits(l)} held fixed. The size is from '
          'one of your lighter days to one of your heavier ones.',
    );
  }
  return LinkWords(
    headline: '${_what(l)} the day after more ${n.habit}',
    detail:
        _streamRefusal(l) ??
        switch (l.refusal) {
          LinkRefusal.tooFewDays =>
            'too few days with ${n.habit} and a mood at a check-in the day '
                'after yet: ${l.units} of ${_gates.minDays}',
          LinkRefusal.steady =>
            'the amount is too steady from day to day to compare',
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
            need: _gates.minDays,
            withIt: 'of them with ${n.habit}',
            needWith: _gates.minExposedDays,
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

String _momentRefusal(Link l, LinkNames n, {required String withIt}) =>
    _streamRefusal(l) ??
    switch (l.refusal) {
      LinkRefusal.tooFewDays => _tooFew(
        l,
        days: 'days',
        need: 0,
        withIt: withIt,
        needWith: minMomentDays,
        withoutIt:
            'other days with a check-in at that time of day and no '
            '${n.habit} around it',
        noneWithout:
            'no other days with a check-in at that time of day and no '
            '${n.habit} around it',
        without: _figure(l, otherDaysFigure),
      ),
      _ => linkRefusalReason(l, need: minMomentDays),
    };

LinkWords moodBeforeMomentWords(Link l, LinkNames n) {
  if (l.found) {
    return LinkWords(
      headline:
          'In the 3 hours before your first ${n.habit} of the day, '
          '${_atCheckIns(l)} than at that time on other days.',
      detail:
          'Over ${l.exposed} days with a check-in in those hours, against '
          '${_against(l, n)}, with the time of day, the weekday and the '
          'month held fixed.',
    );
  }
  return LinkWords(
    headline: '${_what(l)} in the 3 hours before ${n.habit}',
    detail: _momentRefusal(
      l,
      n,
      withIt: 'days with a check-in in the 3 hours before ${n.habit}',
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
          'against ${_against(l, n)}, with the time of day, the weekday and '
          'the month held fixed. It is how you feel as you log it, not which '
          'came first.',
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
