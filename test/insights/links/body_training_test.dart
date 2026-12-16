import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/links/body_days.dart';
import 'package:tracker/insights/links/body_judge.dart';
import 'package:tracker/insights/links/body_links.dart';
import 'package:tracker/insights/links/body_words.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

import 'body_support.dart';
import 'synthetic_person.dart';

// The training comparisons of the streams family on made-up people. The
// shares are measured, never tuned.

const List<String> _all = <String>[
  trainingDaySessionId,
  trainingDayEffortId,
  trainingAfterEffortId,
];

const int _people = 1000;
const int _powerPeople = 200;

SessionDays _days(SyntheticPerson p) =>
    sessionDays(p.streams.sessions, through: p.through);

SyntheticPerson _sessions(
  SyntheticPerson p,
  SessionMoment Function(SessionMoment s) change,
) => personWith(
  p,
  streams: streamsWith(
    p.streams,
    sessions: <SessionMoment>[
      for (final SessionMoment s in p.streams.sessions) change(s),
    ],
  ),
);

// The week Wine has, put into training: Friday's session is done on
// Saturday instead, the day after the heaviest evening and a heavy day
// itself, and Saturday's sessions feel three points harder.
SyntheticPerson _weekInTraining(SyntheticPerson p) => _sessions(
  p,
  (SessionMoment s) =>
      s.day.weekday != DateTime.friday || !addDays(s.day, 1).isBefore(p.through)
      ? s
      : (
          day: addDays(s.day, 1),
          at: s.at,
          outcome: s.outcome,
          effort: s.effort == null ? null : s.effort! + 3,
        ),
);

void main() {
  // Sessions are Monday, Wednesday and Friday and Wine is heavier on
  // Fridays, so the made-up person already carries the week for a session
  // day. Wine and Snack give a p-value each; Coffee is daily.
  test('with no link, each training comparison rejects at its rate and '
      'shows few cards', () {
    final Random r = Random(20261219);
    final Map<String, Measured> got = <String, Measured>{
      for (final String id in _all) id: Measured(),
    };
    for (int p = 0; p < _people; p++) {
      final LinkContext c = contextFor(syntheticPerson(r));
      for (final String id in _all) {
        got[id]!.add(bodyTest(id), c);
      }
    }
    expectNull('plain', got, _people * 3 ~/ 2);
  });

  test('on 90 days the rates hold too', () {
    final Random r = Random(20261220);
    final Map<String, Measured> got = <String, Measured>{
      for (final String id in _all) id: Measured(),
    };
    for (int p = 0; p < 600; p++) {
      final LinkContext c = contextFor(syntheticPerson(r, days: 90));
      for (final String id in _all) {
        got[id]!.add(bodyTest(id), c);
      }
    }
    expectNull('90 days', got, 900);
  });

  // Snack is given Wine's heavy days too, so both habits meet the confound.
  test('the week Wine has, put into which days are trained and how hard, is '
      'not taken for a habit', () {
    final Random r = Random(20261221);
    final Map<String, Measured> got = <String, Measured>{
      for (final String id in _all) id: Measured(),
    };
    int naiveUnder5 = 0;
    for (int p = 0; p < _people; p++) {
      final SyntheticPerson person = _weekInTraining(
        weekendSnack(syntheticPerson(r), r),
      );
      final LinkContext c = contextFor(person);
      for (final String id in _all) {
        got[id]!.add(bodyTest(id), c);
      }
      // The same sessions with nothing held fixed: Wine on the days trained
      // harder than usual.
      final Map<DateTime, double> effort = _days(person).doneEffort;
      final double cut = usualCut(effort.values.toList(), least: 7);
      final Set<DateTime> wine = useDays(person, 'wine');
      final List<DateTime> days = effort.keys.toList()..sort();
      final LinearFit naive = fitLeastSquares(
        <List<double>>[
          for (final DateTime d in days) <double>[1, effort[d]! > cut ? 1 : 0],
        ],
        <double>[for (final DateTime d in days) wine.contains(d) ? 1 : 0],
      )!;
      if (naive.pValue(1) < 0.05) naiveUnder5++;
    }
    // ignore: avoid_print
    print('the week, nothing held fixed: ${naiveUnder5 / _people}');
    expect(naiveUnder5 / _people, greaterThan(0.2));
    expectNull('the week', got, _people * 3 ~/ 2);
  });

  // Snack is a coin's days: 50% of days. Planted, it comes on 75% of the
  // days on the side stated for, 25 points more. A session day is set
  // against the same weekday's days without one, so with sessions on three
  // set weekdays the days compared are those sessions kept or missed: some
  // 58 against 19 over six months.
  test('a habit planted on 25 points more of the days trained, or trained '
      'harder, is found; how often depends on how many sessions there are', () {
    double power(String id, int days, int seed) {
      final Random r = Random(seed);
      final Measured got = Measured();
      for (int p = 0; p < _powerPeople; p++) {
        final SyntheticPerson person = syntheticPerson(r, days: days);
        final SessionDays s = _days(person);
        final Iterable<DateTime> side = id == trainingDaySessionId
            ? s.done
            : () {
                final double cut = usualCut(
                  s.doneEffort.values.toList(),
                  least: 7,
                );
                return <DateTime>[
                  for (final MapEntry<DateTime, double> e
                      in s.doneEffort.entries)
                    if (e.value > cut) e.key,
                ];
              }();
        got.add(
          bodyTest(id),
          contextFor(plantUse(person, r, side, chance: 0.5)),
        );
      }
      return got.foundShare;
    }

    final double session = power(trainingDaySessionId, 180, 51);
    final double effort180 = power(trainingDayEffortId, 180, 52);
    final double effort360 = power(trainingDayEffortId, 360, 53);
    // ignore: avoid_print
    print(
      'power, Snack on 25 points more of the days: session done (180 days) '
      '$session, harder sessions (180 days, about 58 sessions) $effort180, '
      '(360 days) $effort360',
    );
    expect(session, greaterThan(0.3));
    expect(effort180, greaterThan(0.2));
    expect(effort360, greaterThan(effort180));
  });

  // Efforts run 11 to 16 here, a standard deviation near 1.7, so the floor
  // is 1 point.
  test('a session two points harder the day after a habit is found most of '
      'the time', () {
    final Random r = Random(54);
    final Measured got = Measured();
    for (int p = 0; p < _powerPeople; p++) {
      final SyntheticPerson person = syntheticPerson(r);
      final Set<DateTime> snack = useDays(person, 'snack');
      got.add(
        bodyTest(trainingAfterEffortId),
        contextFor(
          _sessions(
            person,
            (SessionMoment s) =>
                s.effort == null || !snack.contains(addDays(s.day, -1))
                ? s
                : (
                    day: s.day,
                    at: s.at,
                    outcome: s.outcome,
                    effort: s.effort! + 2,
                  ),
          ),
        ),
      );
    }
    // ignore: avoid_print
    print('power, two points harder the day after Snack: ${got.foundShare}');
    expect(got.foundShare, greaterThan(0.5));
  });

  group('the rules of the stream', () {
    final SyntheticPerson person = syntheticPerson(Random(7));

    test('a day counts as trained only with a session done, between the '
        'first and last logged session', () {
      final SessionDays s = _days(person);
      final Link snack = linkOf(
        runBody(trainingDaySessionId, contextFor(person)),
        'snack',
      );
      expect(snack.exposed, lessThanOrEqualTo(s.done.length));
      expect(snack.exposed, greaterThan(s.done.length - 3));
      expect(
        snack.units,
        lessThanOrEqualTo(daysBetween(s.first!, s.last!) + 1),
      );
      // Sessions logged for the middle two months only.
      final DateTime from = addDays(personStart, 60);
      final DateTime to = addDays(personStart, 120);
      final Link middle = linkOf(
        runBody(
          trainingDaySessionId,
          contextFor(
            personWith(
              person,
              streams: streamsWith(
                person.streams,
                sessions: <SessionMoment>[
                  for (final SessionMoment m in person.streams.sessions)
                    if (!m.day.isBefore(from) && !m.day.isAfter(to)) m,
                ],
              ),
            ),
          ),
        ),
        'snack',
      );
      expect(middle.units, lessThanOrEqualTo(61));
      expect(middle.units, greaterThan(50));
    });

    test('sessions cut short or skipped are not days trained, and too few '
        'days trained is refused with what is short', () {
      final SyntheticPerson cut = _sessions(
        person,
        (SessionMoment s) => (
          day: s.day,
          at: s.at,
          outcome: s.outcome == SessionOutcome.done
              ? SessionOutcome.partial
              : s.outcome,
          effort: s.effort,
        ),
      );
      final LinkContext c = contextFor(cut);
      final Link session = linkOf(runBody(trainingDaySessionId, c), 'snack');
      expect(session.exposed, 0);
      expect(session.refusal, LinkRefusal.tooFewDays);
      expect(session.pValue, isNull);
      expect(session.figures[shortFigure], BodyShort.high);
      expect(session.figures[needFigure], minSessionDays);
      expect(
        bodyWords(session, (
          habit: 'Snack',
          unit: Unit.item,
          locale: 'en_GB',
          hour24: true,
        )).detail,
        'too few days with a session done yet: 0 of 14',
      );
      // No session done, so none to compare the effort of on the day; the
      // day after still reads the sessions cut short.
      final Link effort = linkOf(runBody(trainingDayEffortId, c), 'snack');
      expect(effort.units, 0);
      expect(effort.refusal, LinkRefusal.tooFewDays);
      expect(
        linkOf(runBody(trainingAfterEffortId, c), 'snack').pValue,
        isNotNull,
      );
    });

    test('sessions never missed, on the same weekdays every week, cannot be '
        'told from the weekday', () {
      final LinkContext c = contextFor(
        _sessions(
          person,
          (SessionMoment s) => (
            day: s.day,
            at: s.at,
            outcome: SessionOutcome.done,
            effort: s.effort ?? 13,
          ),
        ),
      );
      final Link session = linkOf(runBody(trainingDaySessionId, c), 'snack');
      expect(session.exposed, greaterThan(70));
      expect(session.refusal, LinkRefusal.entangled);
      expect(session.pValue, isNull);
      // How hard each felt still varies within a weekday.
      expect(
        linkOf(runBody(trainingDayEffortId, c), 'snack').pValue,
        isNotNull,
      );
    });

    test('today is never a row: a session after the last whole day changes '
        'nothing', () {
      final SyntheticPerson withToday = personWith(
        person,
        streams: streamsWith(
          person.streams,
          sessions: <SessionMoment>[
            ...person.streams.sessions,
            (
              day: addDays(person.through, 1),
              at: null,
              outcome: SessionOutcome.done,
              effort: 20,
            ),
          ],
        ),
      );
      for (final String id in _all) {
        final Link base = linkOf(runBody(id, contextFor(person)), 'snack');
        final Link got = linkOf(runBody(id, contextFor(withToday)), 'snack');
        expect(got.units, base.units, reason: id);
        expect(got.pValue, base.pValue, reason: id);
        expect(got.floor, base.floor, reason: id);
      }
    });

    test('with no sessions every habit is refused before it is tested', () {
      final LinkContext c = contextFor(
        personWith(
          person,
          streams: streamsWith(
            person.streams,
            sessions: const <SessionMoment>[],
          ),
        ),
      );
      for (final String id in _all) {
        final List<Link> links = runBody(id, c);
        expect(links, hasLength(3), reason: id);
        for (final Link l in links) {
          expect(l.refusal, LinkRefusal.tooFewDays, reason: id);
          expect(l.pValue, isNull, reason: id);
        }
      }
    });
  });
}
