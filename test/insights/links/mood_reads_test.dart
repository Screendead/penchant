import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/mood_links.dart';
import 'package:tracker/insights/links/mood_moments.dart';

import 'mood_people.dart';
import 'synthetic_person.dart';

// Which mood logs each comparison may read: only a log at a moment the app
// drew makes a day's mood or stands for an hour without the habit, and only
// the comparison of entries reads an entry's log.

List<Link> _links(SyntheticPerson p) =>
    runLinkTests(contextFor(p), tests: moodLinkTests);

List<String> _results(SyntheticPerson p, {bool entries = true}) => <String>[
  for (final Link l in _links(p))
    if (entries || l.test != moodAtEntryId) resultOf(l),
];

MoodMoment _log(
  DateTime at, {
  required MoodSource source,
  DateTime? promptedAt,
  bool overall = false,
  String? habitId,
}) => (
  at: at,
  day: startOfDay(at),
  valence: -1,
  energy: -1,
  source: source,
  overall: overall,
  habitId: habitId,
  odds: null,
  promptedAt: promptedAt,
);

void main() {
  final SyntheticPerson person = syntheticPerson(Random(5));

  test('every comparison answers for each habit and subject, a refusal '
      'included', () {
    final List<Link> links = _links(person);
    expect(links, hasLength(moodLinkTests.length * 3 * 2));
    expect(<String>{
      for (final Link l in links) '${l.test} ${l.habitId} ${l.subject}',
    }, hasLength(links.length));
    expect(links.where((Link l) => l.pValue != null), isNotEmpty);
  });

  test('an entry’s log changes nothing but the comparison of entries', () {
    final SyntheticPerson withEntries = withMoods(person, <MoodMoment>[
      for (final MoodMoment m in person.streams.moods)
        m.source == MoodSource.entry ? moved(m, valence: -1, energy: -1) : m,
      for (final HabitUse u in person.uses)
        if (u.habitId == 'snack')
          _log(u.at, source: MoodSource.entry, habitId: 'snack'),
    ]);
    expect(
      _results(withEntries, entries: false),
      _results(person, entries: false),
    );
    expect(_results(withEntries), isNot(_results(person)));
  });

  test('a prompt answered long after it came, one with no moment kept, a '
      'log about the whole day, one the person started and one the coach '
      'asked for change nothing', () {
    final SyntheticPerson withOthers = withMoods(person, <MoodMoment>[
      ...person.streams.moods,
      for (final DateTime day in daysFrom(personStart, person.through)) ...[
        _log(
          day.add(const Duration(hours: 17)),
          source: MoodSource.checkIn,
          promptedAt: day.add(const Duration(hours: 14)),
        ),
        _log(
          day.add(const Duration(hours: 17, minutes: 10)),
          source: MoodSource.checkIn,
        ),
        _log(
          day.add(const Duration(hours: 17, minutes: 20)),
          source: MoodSource.checkIn,
          promptedAt: day.add(const Duration(hours: 17, minutes: 15)),
          overall: true,
        ),
        _log(
          day.add(const Duration(hours: 17, minutes: 30)),
          source: MoodSource.self,
        ),
        _log(
          day.add(const Duration(hours: 17, minutes: 40)),
          source: MoodSource.coach,
          promptedAt: day.add(const Duration(hours: 17, minutes: 35)),
        ),
      ],
    ]);
    expect(_results(withOthers), _results(person));
  });

  test('with under two weeks of mood at drawn moments nothing is fitted', () {
    final DateTime until = addDays(personStart, 9);
    final SyntheticPerson thin = withMoods(person, <MoodMoment>[
      for (final MoodMoment m in person.streams.moods)
        if (!m.day.isAfter(until)) m,
    ]);
    final List<Link> links = _links(thin);
    expect(links, hasLength(moodLinkTests.length * 3 * 2));
    for (final Link l in links) {
      expect(l.refusal, LinkRefusal.tooFewDays);
      expect(l.pValue, isNull);
    }
  });
}
