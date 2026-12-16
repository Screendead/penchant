// What the Insights engine was given and what it made, as a Full debug
// bundle carries them, so tools/debug-bundle/ runs the same engine on the
// same input and compares (docs/architecture/diagnostics.md).

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/urge.dart' show UrgeOutcome;
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/day_tags.dart';
import 'package:tracker/insights/daylight.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/places.dart';
import 'package:tracker/insights/report_codec.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

/// Raised with any change to what [engineInputsOut] writes.
const int engineInputsFormat = 2;

/// The format before the streams family's inputs, which [engineInputsIn]
/// still reads, as a run without them.
const int _formatBeforeStreams = 1;

int _t(DateTime d) => d.microsecondsSinceEpoch;

DateTime _at(Object? micros) =>
    DateTime.fromMicrosecondsSinceEpoch(micros! as int);

DateTime? _atOrNull(Object? micros) => micros == null ? null : _at(micros);

Object _d(double v) => v.isFinite ? v : v.toString();

double _num(Object? v) => switch (v) {
  final num n => n.toDouble(),
  final String s => double.parse(s),
  _ => throw FormatException('not a number: ${v.runtimeType}'),
};

List<Object> _outcomesOut(List<DailyOutcome> values) => <Object>[
  for (final DailyOutcome o in values)
    <Object>[_t(o.date), o.metricId, _d(o.value)],
];

List<DailyOutcome> _outcomesIn(Object? rows) => <DailyOutcome>[
  for (final Object? row in rows! as List<Object?>)
    if (row case [final Object? at, final String id, final Object? v])
      DailyOutcome(_at(at), id, _num(v)),
];

/// Times are microseconds since the epoch, read back in the reader's time
/// zone: run the replay in the phone's (the bundle's `utcOffsetMinutes`).
Map<String, Object?> engineInputsOut(EngineInputs inputs) => <String, Object?>{
  'format': engineInputsFormat,
  'today': _t(inputs.today),
  'archived': inputs.archived,
  // Only what the engine reads of an entry (habitUsesFrom).
  'activities': <Object?>[
    for (final ViceActivity a in inputs.activities)
      <String, Object?>{
        'id': a.id,
        'viceID': a.viceID,
        'quantity': a.quantity,
        'amount': ?a.amount,
        'at': <int>[a.createdAt.seconds, a.createdAt.nanoseconds],
        if (a.triggers.isNotEmpty) 'triggers': a.triggers,
        'urge': ?a.urge,
        'loggedVia': ?a.loggedVia?.name,
        if (a.locked) 'locked': true,
      },
  ],
  'health': _outcomesOut(inputs.health),
  'samples': <String, Object?>{
    for (final MapEntry<String, List<HealthSample>> e in inputs.samples.entries)
      e.key: <Object>[
        for (final HealthSample s in e.value)
          <Object>[_t(s.start), _t(s.end), _d(s.value)],
      ],
  },
  'events': <Object>[
    for (final CalendarEvent e in inputs.events)
      <int>[_t(e.start), _t(e.end), e.attendees],
  ],
  'reminders': _outcomesOut(inputs.reminders),
  'training': _outcomesOut(inputs.training),
  'stays': <Object>[
    for (final PlaceStay s in inputs.stays)
      <Object?>[
        s.placeId,
        _t(s.arrival),
        s.departure == null ? null : _t(s.departure!),
        s.source.name,
      ],
  ],
  'location': switch (inputs.location) {
    null => null,
    final RoughLocation l => <double>[l.latitude, l.longitude],
  },
  'dayTags': <Object>[
    for (final DayTags t in inputs.dayTags) <Object>[_t(t.day), t.triggers],
  ],
  'checkIns': <Object>[
    for (final CheckInAnswer c in inputs.checkIns) <int>[_t(c.at), c.strength],
  ],
  'streams': switch (inputs.streams) {
    null => null,
    final InsightStreams s => _streamsOut(s),
  },
};

// Figures and times alone, as the engine reads them: never a word, a note or
// what a meal was.
Map<String, Object?> _streamsOut(InsightStreams s) => <String, Object?>{
  'alcoholHabits': s.alcoholHabits,
  'caffeineHabits': s.caffeineHabits,
  'moods': <Object>[
    for (final MoodMoment m in s.moods)
      <Object?>[
        _t(m.at),
        _t(m.day),
        _d(m.valence),
        _d(m.energy),
        m.source.name,
        m.overall,
        m.habitId,
        m.odds == null ? null : _d(m.odds!),
        m.promptedAt == null ? null : _t(m.promptedAt!),
      ],
  ],
  'food': <Object>[
    for (final FoodItem f in s.food)
      <Object?>[
        _t(f.day),
        f.minutes,
        f.kcal == null ? null : _d(f.kcal!),
        f.caffeineMg == null ? null : _d(f.caffeineMg!),
        f.alcoholG == null ? null : _d(f.alcoholG!),
        f.countsAs,
      ],
  ],
  'sessions': <Object>[
    for (final SessionMoment x in s.sessions)
      <Object?>[
        _t(x.day),
        x.at == null ? null : _t(x.at!),
        x.outcome.name,
        x.effort,
      ],
  ],
  'weighIns': <Object>[
    for (final WeightMoment w in s.weighIns) <Object>[_t(w.at), _d(w.kg)],
  ],
  'urges': <Object>[
    for (final UrgeMoment u in s.urges)
      <Object?>[
        _t(u.at),
        u.habitId,
        u.strength,
        u.outcome?.name,
        u.outcomeAt == null ? null : _t(u.outcomeAt!),
      ],
  ],
  'checkIns': <Object>[
    for (final CheckInMoment c in s.checkIns)
      <Object?>[
        _t(c.at),
        c.promptedAt == null ? null : _t(c.promptedAt!),
        c.strength,
      ],
  ],
};

double? _numOrNull(Object? v) => v == null ? null : _num(v);

List<Object?> _rows(Map<String, Object?> m, String key) =>
    m[key]! as List<Object?>;

InsightStreams _streamsIn(Map<String, Object?> m) => InsightStreams(
  alcoholHabits: <String>[
    for (final Object? id in _rows(m, 'alcoholHabits')) id! as String,
  ],
  caffeineHabits: <String>[
    for (final Object? id in _rows(m, 'caffeineHabits')) id! as String,
  ],
  moods: <MoodMoment>[
    for (final Object? row in _rows(m, 'moods'))
      if (row case [
        final Object? at,
        final Object? day,
        final Object? valence,
        final Object? energy,
        final String source,
        final bool overall,
        final String? habitId,
        final Object? odds,
        final Object? promptedAt,
      ])
        (
          at: _at(at),
          day: _at(day),
          valence: _num(valence),
          energy: _num(energy),
          source: MoodSource.values.byName(source),
          overall: overall,
          habitId: habitId,
          odds: _numOrNull(odds),
          promptedAt: _atOrNull(promptedAt),
        ),
  ],
  food: <FoodItem>[
    for (final Object? row in _rows(m, 'food'))
      if (row case [
        final Object? day,
        final int? minutes,
        final Object? kcal,
        final Object? caffeineMg,
        final Object? alcoholG,
        final String countsAs,
      ])
        (
          day: _at(day),
          minutes: minutes,
          kcal: _numOrNull(kcal),
          caffeineMg: _numOrNull(caffeineMg),
          alcoholG: _numOrNull(alcoholG),
          countsAs: countsAs,
        ),
  ],
  sessions: <SessionMoment>[
    for (final Object? row in _rows(m, 'sessions'))
      if (row case [
        final Object? day,
        final Object? at,
        final String outcome,
        final int? effort,
      ])
        (
          day: _at(day),
          at: _atOrNull(at),
          outcome: SessionOutcome.values.byName(outcome),
          effort: effort,
        ),
  ],
  weighIns: <WeightMoment>[
    for (final Object? row in _rows(m, 'weighIns'))
      if (row case [final Object? at, final Object? kg])
        (at: _at(at), kg: _num(kg)),
  ],
  urges: <UrgeMoment>[
    for (final Object? row in _rows(m, 'urges'))
      if (row case [
        final Object? at,
        final String habitId,
        final int strength,
        final String? outcome,
        final Object? outcomeAt,
      ])
        (
          at: _at(at),
          habitId: habitId,
          strength: strength,
          outcome: outcome == null ? null : UrgeOutcome.values.byName(outcome),
          outcomeAt: _atOrNull(outcomeAt),
        ),
  ],
  checkIns: <CheckInMoment>[
    for (final Object? row in _rows(m, 'checkIns'))
      if (row case [
        final Object? at,
        final Object? promptedAt,
        final int strength,
      ])
        (at: _at(at), promptedAt: _atOrNull(promptedAt), strength: strength),
  ],
);

/// What [engineInputsOut] wrote. Throws [FormatException] for anything
/// else, or a newer format.
EngineInputs engineInputsIn(Object? json) {
  try {
    final Map<String, Object?> m = json! as Map<String, Object?>;
    if (m['format'] != engineInputsFormat &&
        m['format'] != _formatBeforeStreams) {
      throw const FormatException('another engine inputs format');
    }
    return EngineInputs(
      today: _at(m['today']),
      archived: m['archived']! as String,
      activities: <ViceActivity>[
        for (final Object? row in m['activities']! as List<Object?>)
          if (row case final Map<String, Object?> a)
            ViceActivity(
              id: a['id']! as String,
              viceID: a['viceID']! as String,
              quantity: a['quantity']! as int,
              amount: a['amount'] == null ? null : _num(a['amount']),
              ownerID: '',
              createdAt: switch (a['at']) {
                [final int s, final int ns] => Timestamp(s, ns),
                _ => throw const FormatException('an entry without a time'),
              },
              triggers: <String>[
                for (final Object? t in a['triggers'] as List<Object?>? ?? [])
                  t! as String,
              ],
              urge: a['urge'] as int?,
              loggedVia: switch (a['loggedVia']) {
                final String name => LoggedVia.values.asNameMap()[name],
                _ => null,
              },
              locked: a['locked'] == true,
            ),
      ],
      health: _outcomesIn(m['health']),
      samples: <String, List<HealthSample>>{
        for (final MapEntry<String, Object?> e
            in (m['samples']! as Map<String, Object?>).entries)
          e.key: <HealthSample>[
            for (final Object? row in e.value! as List<Object?>)
              if (row case [
                final Object? s,
                final Object? end,
                final Object? v,
              ])
                HealthSample(_at(s), _at(end), _num(v)),
          ],
      },
      events: <CalendarEvent>[
        for (final Object? row in m['events']! as List<Object?>)
          if (row case [final Object? s, final Object? e, final int people])
            CalendarEvent(_at(s), _at(e), attendees: people),
      ],
      reminders: _outcomesIn(m['reminders']),
      training: _outcomesIn(m['training']),
      stays: <PlaceStay>[
        for (final Object? row in m['stays']! as List<Object?>)
          if (row case [
            final int place,
            final Object? from,
            final Object? to,
            final String source,
          ])
            PlaceStay(
              place,
              _at(from),
              _atOrNull(to),
              source: PlaceSource.values.byName(source),
            ),
      ],
      location: switch (m['location']) {
        [final num lat, final num lng] => RoughLocation(
          lat.toDouble(),
          lng.toDouble(),
        ),
        _ => null,
      },
      dayTags: <DayTags>[
        for (final Object? row in m['dayTags']! as List<Object?>)
          if (row case [final Object? day, final List<Object?> tags])
            (
              day: _at(day),
              triggers: <String>[for (final t in tags) t! as String],
            ),
      ],
      checkIns: <CheckInAnswer>[
        for (final Object? row in m['checkIns']! as List<Object?>)
          if (row case [final Object? at, final int strength])
            (at: _at(at), strength: strength),
      ],
      streams: switch (m['streams']) {
        final Map<String, Object?> streams => _streamsIn(streams),
        _ => null,
      },
    );
  } on FormatException {
    rethrow;
  } catch (e) {
    throw FormatException('not engine inputs: ${e.runtimeType}');
  }
}

/// [result] as the sealed last-report file would hold it, without the
/// Health values [EngineInputs.health] already carries: `firstDays` and
/// `report`, the shape tools/debug-bundle/ compares.
Map<String, Object?> insightsReportOut(
  EngineInputs inputs,
  InsightsComputed result,
) {
  final Map<String, Object?> view =
      jsonDecode(
            utf8.decode(
              encodeInsightsView((
                health: HealthReady(inputs.health),
                result: result,
                hoursPending: false,
                updating: false,
              ))!,
            ),
          )
          as Map<String, Object?>;
  return <String, Object?>{
    'format': view['version'],
    'firstDays': view['firstDays'],
    'report': view['report'],
  };
}
