import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/body_days.dart';
import 'package:tracker/insights/links/body_judge.dart';
import 'package:tracker/insights/links/body_words.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';

import 'body_support.dart';
import 'synthetic_person.dart';

// The weight comparisons of the streams family on made-up people, whose
// weight is a random walk weighed with error on seven mornings in ten. The
// shares are measured, never tuned.

const List<String> _all = <String>[weightDayTrendId, weightAfterScaleId];

const int _people = 1000;
const int _powerPeople = 200;

WeightDays _days(SyntheticPerson p) =>
    weightDays(p.streams.weighIns, through: p.through);

Set<DateTime> _rising(SyntheticPerson p) {
  final Map<DateTime, double> trend = _days(p).trend;
  return <DateTime>{
    for (final MapEntry<DateTime, double> d in trend.entries)
      if (trend[addDays(d.key, -7)] case final double before)
        if (d.value > before) d.key,
  };
}

SyntheticPerson _weighIns(
  SyntheticPerson p,
  WeightMoment Function(WeightMoment w) change,
) => personWith(
  p,
  streams: streamsWith(
    p.streams,
    weighIns: <WeightMoment>[
      for (final WeightMoment w in p.streams.weighIns) change(w),
    ],
  ),
);

double Function(int k) _wave(Random r) {
  final double period = 60 + 90 * r.nextDouble();
  final double phase = 2 * pi * r.nextDouble();
  return (int k) => sin(2 * pi * k / period + phase);
}

// Slow drifts, each of its own: Wine and Snack are each logged less at the
// start than at the end and come and go on a wave two to five months long,
// and the weight climbs a little, speeding and slowing on another wave. No
// wave knows of another.
SyntheticPerson _drifting(SyntheticPerson p, Random r) {
  final int n = daysBetween(personStart, p.through) + 1;
  SyntheticPerson q = p;
  for (final String habit in <String>['wine', 'snack']) {
    final double Function(int k) wave = _wave(r);
    q = thinned(
      q,
      r,
      habit,
      (int k) => (0.5 + 0.5 * k / n) * (0.75 + 0.25 * wave(k)),
    );
  }
  final double Function(int k) slope = _wave(r);
  final List<double> drift = <double>[0];
  for (int k = 1; k < n; k++) {
    drift.add(drift.last + 0.01 + 0.04 * slope(k));
  }
  return _weighIns(
    q,
    (WeightMoment w) =>
        (at: w.at, kg: w.kg + drift[daysBetween(personStart, w.at)]),
  );
}

void main() {
  // Wine and Snack give a p-value each; Coffee is daily.
  test('with a random-walk weight and no link, each weight comparison '
      'rejects at its rate and shows few cards', () {
    final Random r = Random(20261222);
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
    final Random r = Random(20261223);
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

  test('a habit and a weight that each drift slowly, apart, are not taken '
      'for each other', () {
    final Random r = Random(20261224);
    final Map<String, Measured> got = <String, Measured>{
      for (final String id in _all) id: Measured(),
    };
    for (int p = 0; p < _people; p++) {
      final LinkContext c = contextFor(_drifting(syntheticPerson(r), r));
      for (final String id in _all) {
        got[id]!.add(bodyTest(id), c);
      }
    }
    expectNull('slow drifts', got, _people * 3 ~/ 2);
  });

  // The drift is real: with only an intercept, a trend that is rising goes
  // with the day's number in the span far more often than chance.
  test('the drifting weight does drift: nothing held fixed, its rising days '
      'follow the calendar', () {
    final Random r = Random(20261225);
    int under5 = 0;
    const int people = 200;
    for (int p = 0; p < people; p++) {
      final SyntheticPerson person = _drifting(syntheticPerson(r), r);
      final Set<DateTime> rising = _rising(person);
      final List<DateTime> days = _days(person).trend.keys.toList()..sort();
      final LinearFit fit = fitLeastSquares(
        <List<double>>[
          for (final DateTime d in days)
            <double>[1, sin(2 * pi * daysBetween(personStart, d) / 180)],
        ],
        <double>[for (final DateTime d in days) rising.contains(d) ? 1 : 0],
      )!;
      if (fit.pValue(1) < 0.05) under5++;
    }
    expect(under5 / people, greaterThan(0.5));
  });

  // Snack is a coin's days: 50% of days. Planted, it comes on 75% of the
  // days the trend is higher than a week before.
  test('a habit planted on 25 points more of the days the trend is rising '
      'is found most of the time', () {
    final Random r = Random(61);
    final Measured got = Measured();
    for (int p = 0; p < _powerPeople; p++) {
      final SyntheticPerson person = syntheticPerson(r);
      got.add(
        bodyTest(weightDayTrendId),
        contextFor(plantUse(person, r, _rising(person), chance: 0.5)),
      );
    }
    // ignore: avoid_print
    print(
      'power, Snack on 25 points more of the rising days: '
      '${got.foundShare}',
    );
    expect(got.foundShare, greaterThan(0.5));
  });

  // Weigh-ins sit about 0.45 kg from their trend here, so the floor is a
  // little over 0.2 kg.
  test('0.4 kg more on the scale the morning after a habit is found most of '
      'the time', () {
    final Random r = Random(62);
    final Measured got = Measured();
    for (int p = 0; p < _powerPeople; p++) {
      final SyntheticPerson person = syntheticPerson(r);
      final Set<DateTime> snack = useDays(person, 'snack');
      got.add(
        bodyTest(weightAfterScaleId),
        contextFor(
          _weighIns(
            person,
            (WeightMoment w) => snack.contains(addDays(startOfDay(w.at), -1))
                ? (at: w.at, kg: w.kg + 0.4)
                : w,
          ),
        ),
      );
    }
    // ignore: avoid_print
    print('power, 0.4 kg more the morning after Snack: ${got.foundShare}');
    expect(got.foundShare, greaterThan(0.5));
  });

  group('the rules of the stream', () {
    final SyntheticPerson person = syntheticPerson(Random(7));
    final List<WeightMoment> sorted = person.streams.weighIns.toList()
      ..sort((WeightMoment a, WeightMoment b) => a.at.compareTo(b.at));

    test('a morning weigh-in is set against the trend before it, which '
        'that weigh-in is no part of', () {
      final WeightDays base = _days(person);
      final WeightMoment one = sorted[40];
      final DateTime day = startOfDay(one.at);
      final WeightDays moved = _days(
        _weighIns(
          person,
          (WeightMoment w) => w == one ? (at: w.at, kg: w.kg + 5) : w,
        ),
      );
      expect(moved.morning[day]! - base.morning[day]!, closeTo(5, 1e-9));
      // The first weigh-in has no trend before it.
      expect(base.morning.containsKey(startOfDay(sorted.first.at)), isFalse);
      expect(base.weighIns, sorted.length);
    });

    test('an evening weigh-in is no morning, and a weigh-in after a gap of '
        'more than a week is set against nothing', () {
      final SyntheticPerson evenings = _weighIns(
        person,
        (WeightMoment w) =>
            (at: DateTime(w.at.year, w.at.month, w.at.day, 19), kg: w.kg),
      );
      expect(_days(evenings).morning, isEmpty);
      final Link scale = linkOf(
        runBody(weightAfterScaleId, contextFor(evenings)),
        'snack',
      );
      expect(scale.refusal, LinkRefusal.tooFewDays);
      expect(scale.pValue, isNull);
      expect(
        bodyWords(scale, (
          habit: 'Snack',
          unit: Unit.item,
          locale: 'en_GB',
          hour24: true,
        )).detail,
        'too few morning weigh-ins yet: 0 of 14',
      );
      // The trend still reads them.
      expect(_days(evenings).trend, isNotEmpty);

      final DateTime gapFrom = startOfDay(sorted[40].at);
      final DateTime gapTo = addDays(gapFrom, 9);
      final WeightDays gapped = _days(
        personWith(
          person,
          streams: streamsWith(
            person.streams,
            weighIns: <WeightMoment>[
              for (final WeightMoment w in sorted)
                if (!startOfDay(w.at).isAfter(gapFrom) ||
                    !startOfDay(w.at).isBefore(gapTo))
                  w,
            ],
          ),
        ),
      );
      final DateTime back = sorted
          .map((WeightMoment w) => startOfDay(w.at))
          .firstWhere((DateTime d) => !d.isBefore(gapTo));
      expect(_days(person).morning.containsKey(back), isTrue);
      expect(gapped.morning.containsKey(back), isFalse);
      expect(gapped.trend.containsKey(addDays(gapFrom, 6)), isTrue);
      expect(gapped.trend.containsKey(addDays(gapFrom, 7)), isFalse);
    });

    test('fewer than 14 weigh-ins is refused before it is tested, with what '
        'is short', () {
      final LinkContext c = contextFor(
        personWith(
          person,
          streams: streamsWith(
            person.streams,
            weighIns: <WeightMoment>[
              for (int i = 0; i < sorted.length; i += sorted.length ~/ 12)
                sorted[i],
            ],
          ),
        ),
      );
      for (final String id in _all) {
        for (final Link l in runBody(id, c)) {
          expect(l.refusal, LinkRefusal.tooFewDays, reason: id);
          expect(l.pValue, isNull, reason: id);
        }
      }
      // A weigh-in every other day for a month: days enough, weigh-ins not.
      final List<WeightMoment> month = <WeightMoment>[
        for (int k = 0; k < 26; k += 2)
          (
            at: addDays(personStart, 60 + k).add(const Duration(hours: 7)),
            kg: 78 + 0.1 * k,
          ),
      ];
      final Link trend = linkOf(
        runBody(
          weightDayTrendId,
          contextFor(
            personWith(
              person,
              streams: streamsWith(person.streams, weighIns: month),
            ),
          ),
        ),
        'snack',
      );
      expect(month, hasLength(13));
      expect(trend.units, greaterThanOrEqualTo(21));
      expect(trend.refusal, LinkRefusal.tooFewDays);
      expect(trend.figures[shortFigure], BodyShort.stream);
      expect(
        bodyWords(trend, (
          habit: 'Snack',
          unit: Unit.item,
          locale: 'en_GB',
          hour24: true,
        )).detail,
        'too few weigh-ins yet: 13 of 14',
      );
    });

    test('someone who weighs in on one weekday only is not refused for the '
        'weekday, which is the same for every day compared', () {
      final Set<DateTime> snack = useDays(person, 'snack');
      final List<WeightMoment> mondays = <WeightMoment>[
        for (final WeightMoment w in sorted)
          if (w.at.weekday == DateTime.monday)
            (
              at: w.at,
              kg:
                  w.kg +
                  (snack.contains(addDays(startOfDay(w.at), -1)) ? 1.5 : 0),
            ),
      ];
      // On three Mondays in ten the made-up person skips the scale; fill
      // them, so the weigh-in before is never more than a week old.
      final Set<DateTime> weighed = <DateTime>{
        for (final WeightMoment w in mondays) startOfDay(w.at),
      };
      final List<WeightMoment> every = <WeightMoment>[
        ...mondays,
        for (final DateTime d in daysFrom(personStart, person.through))
          if (d.weekday == DateTime.monday && !weighed.contains(d))
            (
              at: d.add(const Duration(hours: 7)),
              kg: 78 + (snack.contains(addDays(d, -1)) ? 1.5 : 0),
            ),
      ];
      final Link scale = linkOf(
        runBody(
          weightAfterScaleId,
          contextFor(
            personWith(
              person,
              streams: streamsWith(person.streams, weighIns: every),
            ),
          ),
        ),
        'snack',
      );
      expect(scale.units, greaterThanOrEqualTo(21));
      expect(scale.pValue, isNotNull);
      expect(scale.refusal, isNot(LinkRefusal.notHeld));
      expect(scale.found, isTrue);
      expect(scale.effect, greaterThan(1));
    });

    test('today is never a row: a weigh-in after the last whole day changes '
        'nothing', () {
      final SyntheticPerson withToday = personWith(
        person,
        streams: streamsWith(
          person.streams,
          weighIns: <WeightMoment>[
            ...person.streams.weighIns,
            (
              at: addDays(person.through, 1).add(const Duration(hours: 7)),
              kg: 120,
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
  });
}
