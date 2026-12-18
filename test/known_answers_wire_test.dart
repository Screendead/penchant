// Writes the known-answer vectors for what crosses between the iPhone app,
// its widgets and the Apple Watch app, from the real Dart code: the widgets'
// snapshot and the standing widget's (App Group), the log queue the widgets
// and the Watch leave for the app, today's sessions, a start and a cue for
// the Watch, and the events the Watch sends back. Skipped unless a directory
// is given:
//
//   TZ=Europe/London flutter test test/known_answers_wire_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// Each case records the exact text Dart hands the native side beside its
// decoded value: only the text says whether a number was written as 2 or
// 2.0. test/known_answers_reverse_test.dart makes these sets again in memory
// and compares them with the committed files.

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/queued_log.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/data/widget_snapshot.dart' show widgetSnapshot;
import 'package:tracker/train/live/live_wire.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/standing_widget.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _generator = 'test/known_answers_wire_test.dart';

Map<String, Object?> _set(String pins, List<Map<String, Object?>> cases) =>
    <String, Object?>{
      'generator': _generator,
      'zone':
          'Europe/London in January (UTC+0), so no case crosses a '
          'daylight-saving change; days are yyyy-MM-dd, local times '
          'yyyy-MM-ddTHH:mm, instants UTC epoch milliseconds',
      'pins': pins,
      'cases': cases,
    };

String _two(int n) => n.toString().padLeft(2, '0');

String _local(DateTime t) =>
    '${dayKey(t)}T${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

// Dart writes half a surrogate pair as an escape; Foundation's JSON parsers
// refuse the whole document over one, so a decoded value holding it would
// make this file unreadable to the Swift tests.
final RegExp _loneSurrogate = RegExp(
  r'\\ud[89ab][0-9a-f]{2}(?!\\ud[c-f])|(?<!\\ud[89ab][0-9a-f]{2})\\ud[c-f][0-9a-f]{2}',
);

// The exact text and what it decodes to.
Map<String, Object?> _wire(Object? value) {
  final String text = jsonEncode(value);
  final bool lone = _loneSurrogate.hasMatch(text);
  return <String, Object?>{
    'text': text,
    'utf8Bytes': utf8.encode(text).length,
    if (lone) 'loneSurrogate': true else 'value': jsonDecode(text),
  };
}

// ---------------------------------------------------------------------------
// 23: the widgets' snapshot and the standing widget's snapshot.

typedef _Habit = ({
  String id,
  String name,
  Unit unit,
  String? unitLabel,
  String? unitSingular,
  DateTime createdAt,
  bool archived,
  bool locked,
});

typedef _Log = ({String viceID, int quantity, double? amount, DateTime at});

_Habit _habit(
  String id,
  String name,
  int order, {
  Unit unit = Unit.item,
  String? unitLabel,
  String? unitSingular,
  bool archived = false,
  bool locked = false,
}) => (
  id: id,
  name: name,
  unit: unit,
  unitLabel: unitLabel,
  unitSingular: unitSingular,
  createdAt: DateTime(2025, 6, 1, 9).add(Duration(minutes: order)),
  archived: archived,
  locked: locked,
);

_Log _log(String viceID, DateTime at, {int quantity = 1, double? amount}) =>
    (viceID: viceID, quantity: quantity, amount: amount, at: at);

Map<String, Object?> _snapshotCase(
  String name,
  DateTime today,
  List<_Habit> habits,
  List<_Log> logs,
) {
  final List<Vice> vices = <Vice>[
    for (final _Habit h in habits)
      Vice(
        id: h.id,
        name: h.name,
        unit: h.unit,
        unitLabel: h.unitLabel,
        unitSingular: h.unitSingular,
        ownerID: 'owner-uid',
        createdAt: Timestamp.fromDate(h.createdAt),
        archived: h.archived,
        locked: h.locked,
      ),
  ];
  final List<ViceActivity> activities = <ViceActivity>[
    for (final (int i, _Log l) in logs.indexed)
      ViceActivity(
        id: 'entry-$i',
        viceID: l.viceID,
        quantity: l.quantity,
        amount: l.amount,
        ownerID: 'owner-uid',
        createdAt: Timestamp.fromDate(l.at),
      ),
  ];
  return <String, Object?>{
    'name': name,
    'input': <String, Object?>{
      'uid': 'owner-uid',
      'today': _local(today),
      'habits': <Object?>[
        for (final _Habit h in habits)
          <String, Object?>{
            'id': h.id,
            'name': h.name,
            'unit': h.unit.name,
            'unitLabel': ?h.unitLabel,
            'unitSingular': ?h.unitSingular,
            'createdAt': _local(h.createdAt),
            'archived': h.archived,
            'locked': h.locked,
          },
      ],
      'entries': <Object?>[
        for (final _Log l in logs)
          <String, Object?>{
            'viceID': l.viceID,
            'quantity': l.quantity,
            'amount': ?l.amount,
            'at': _local(l.at),
          },
      ],
    },
    'snapshot': _wire(
      widgetSnapshot(
        uid: 'owner-uid',
        vices: vices,
        activities: activities,
        today: today,
      ),
    ),
  };
}

CoachStats _stats({
  required int points,
  required int level,
  int streak = 0,
  int owed = 0,
}) => CoachStats(
  points: points,
  level: level,
  changeThisWeek: 0,
  bestLevel: level,
  streak: streak,
  longestStreak: streak,
  sessionsThisWeek: 0,
  minutesThisWeek: 0,
  sessionsLastWeek: 0,
  minutesLastWeek: 0,
  doneShare4Weeks: null,
  owed: owed,
  moves14Days: 0,
  medals14Days: const <String>[],
  nextMedals: const <MedalProgress>[],
);

ScheduledSession _session(
  String key,
  SessionKind kind,
  String title,
  int minutes,
  DateTime at,
) => ScheduledSession(
  plan: SessionPlan(key: key, kind: kind, title: title, minutes: minutes),
  at: at,
);

Map<String, Object?> _standingCase(
  String name,
  CoachStats stats,
  ScheduledSession? next,
) {
  final String text = standingSnapshot(stats, next);
  return <String, Object?>{
    'name': name,
    'input': <String, Object?>{
      'points': stats.points,
      'level': stats.level,
      'streak': stats.streak,
      'owed': stats.owed,
      'next': next == null
          ? null
          : <String, Object?>{
              'title': next.plan.title,
              'at': _local(next.at),
              'atMs': next.at.millisecondsSinceEpoch,
              'minutes': next.plan.minutes,
            },
    },
    'snapshot': <String, Object?>{
      'text': text,
      'utf8Bytes': utf8.encode(text).length,
      'value': jsonDecode(text),
    },
  };
}

Map<String, Object?> appGroupSnapshots() {
  final DateTime today = DateTime(2026, 1, 20, 15);
  final DateTime dayStart = DateTime(2026, 1, 20);
  // The window ends at tomorrow's midnight; the week starts 6 days before
  // today and the 30-day window 29 days before.
  final DateTime end = DateTime(2026, 1, 21);
  final DateTime weekStart = DateTime(2026, 1, 14);
  final DateTime topStart = DateTime(2025, 12, 22);
  final List<_Habit> twelve = <_Habit>[
    for (int i = 0; i < 12; i++)
      _habit('h${_two(i)}', 'Habit $i', i, archived: i == 5, locked: i == 10),
  ];
  final List<Map<String, Object?>> snapshots = <Map<String, Object?>>[
    _snapshotCase('no habits', today, const <_Habit>[], const <_Log>[]),
    _snapshotCase('one habit, no entries', today, <_Habit>[
      _habit('coffee', 'Coffee', 0, unit: Unit.drink),
    ], const <_Log>[]),
    _snapshotCase(
      'window edges',
      today,
      <_Habit>[_habit('coffee', 'Coffee', 0)],
      <_Log>[
        // Before the 30-day window: not counted anywhere.
        _log('coffee', topStart.subtract(const Duration(seconds: 1))),
        // At the 30-day window's start: counted in entries30 only.
        _log('coffee', topStart),
        // Just before the week: entries30 only.
        _log('coffee', weekStart.subtract(const Duration(seconds: 1))),
        // At the week's start: day 0.
        _log('coffee', weekStart),
        _log('coffee', dayStart),
        // The last second of today: day 6.
        _log('coffee', end.subtract(const Duration(seconds: 1))),
        // Tomorrow's midnight: outside.
        _log('coffee', end),
      ],
    ),
    _snapshotCase(
      'amounts, whole and fractional',
      today,
      <_Habit>[
        _habit(
          'wine',
          'Wine',
          0,
          unit: Unit.drink,
          unitLabel: 'glasses',
          unitSingular: 'glass',
        ),
      ],
      <_Log>[
        // measureOf: an amount is the measure only when quantity is
        // max(1, ceil(amount)).
        _log('wine', DateTime(2026, 1, 20, 9), quantity: 1, amount: 0.5),
        _log('wine', DateTime(2026, 1, 20, 10), quantity: 2, amount: 1.5),
        _log('wine', DateTime(2026, 1, 19, 10), quantity: 2, amount: 2.0),
        _log('wine', DateTime(2026, 1, 18, 10), quantity: 3, amount: 1.5),
        _log('wine', DateTime(2026, 1, 17, 10), quantity: 3),
        _log('wine', DateTime(2026, 1, 16, 10), quantity: 1, amount: 0.25),
        _log('wine', DateTime(2026, 1, 16, 11), quantity: 1, amount: 0.25),
      ],
    ),
    _snapshotCase(
      'twelve habits: archived and locked shift slot and style, top keeps 8',
      today,
      twelve,
      <_Log>[
        // h11 most, then h03 and h07 tied (creation order breaks it), the
        // archived h05 and the locked h10 never shown.
        for (int i = 0; i < 4; i++) _log('h11', DateTime(2026, 1, 10 + i, 12)),
        for (int i = 0; i < 2; i++) _log('h07', DateTime(2026, 1, 3 + i, 12)),
        for (int i = 0; i < 2; i++) _log('h03', DateTime(2026, 1, 5 + i, 12)),
        for (int i = 0; i < 9; i++) _log('h05', DateTime(2026, 1, 12 + i, 8)),
        for (int i = 0; i < 9; i++) _log('h10', DateTime(2026, 1, 12 + i, 8)),
        _log('h00', DateTime(2026, 1, 20, 7)),
        // Of a habit that does not exist.
        _log('gone', DateTime(2026, 1, 20, 7)),
      ],
    ),
    _snapshotCase(
      'names and units outside ASCII',
      today,
      <_Habit>[
        _habit(
          'café',
          'Café crème ☕',
          0,
          unitLabel: 'tasses',
          unitSingular: 'tasse',
        ),
        _habit('astral', '𝄞 practice 😀', 1, unit: Unit.minute),
        _habit('quote', 'Say "no" \\ back', 2, unit: Unit.hour),
      ],
      <_Log>[
        _log('astral', DateTime(2026, 1, 20, 8), quantity: 45),
        _log('quote', DateTime(2026, 1, 19, 8), quantity: 2, amount: 1.5),
      ],
    ),
  ];

  final DateTime next = DateTime.utc(2026, 1, 21, 18);
  final List<Map<String, Object?>> standing = <Map<String, Object?>>[
    _standingCase('no next session', _stats(points: 0, level: 0), null),
    _standingCase(
      'mid level with a next session',
      _stats(points: 275, level: 2, streak: 3, owed: 1),
      _session('w03-str', SessionKind.strength, 'Strength A', 45, next),
    ),
    _standingCase(
      'points under the level: progress clamps to 0',
      _stats(points: 150, level: 2),
      null,
    ),
    _standingCase(
      'points over the next level: progress clamps to 1',
      _stats(points: 400, level: 2),
      null,
    ),
    _standingCase(
      'the top level',
      _stats(points: 2000, level: 7, streak: 52, owed: 0),
      _session('w12-int', SessionKind.intervals, 'Intervals 4×4 😀', 38, next),
    ),
  ];

  return _set(
    'What the app writes to the App Group as text: the widgets\' snapshot '
    '(widgetSnapshot, key widgets.snapshot, read by '
    'ios/PenchantWidgets/Snapshot.swift and turned into the Watch\'s context '
    'by ios/Runner/WatchLink.swift) and the standing widget\'s '
    '(standingSnapshot, key train.standing, read as TrainStanding).',
    <Map<String, Object?>>[
      for (final Map<String, Object?> c in snapshots)
        <String, Object?>{'kind': 'widgets.snapshot', ...c},
      for (final Map<String, Object?> c in standing)
        <String, Object?>{'kind': 'train.standing', ...c},
    ],
  );
}

// ---------------------------------------------------------------------------
// 24: the log queue the widgets, controls, Siri and the Watch leave.

Object? _queued(QueuedLog l) => l.toJson();

Map<String, Object?> logQueue() {
  const String valid =
      '{"op":"log","id":"AbCdEfGhIjKlMnOpQrSt","uid":"owner-uid",'
      '"viceID":"coffee","createdAt":1768904100000}';
  const String validDelete =
      '{"op":"delete","id":"AbCdEfGhIjKlMnOpQrSt","uid":"owner-uid",'
      '"viceID":"coffee","createdAt":1768904100000}';
  const String watch =
      '{"op":"log","id":"ZyXwVuTsRqPoNmLkJiHg","uid":"owner-uid",'
      '"viceID":"wine","createdAt":1768904100123.5,"via":"watch"}';
  final List<(String, String)> texts = <(String, String)>[
    ('empty list', '[]'),
    ('not JSON', 'not json'),
    ('an object, not a list', valid),
    ('null', 'null'),
    ('one log', '[$valid]'),
    ('a log and its delete', '[$valid,$validDelete]'),
    ('a Watch log with a fractional time', '[$watch]'),
    (
      'createdAt as an integer and as a float',
      '[{"op":"log","id":"a","uid":"u","viceID":"v","createdAt":1},'
          '{"op":"log","id":"b","uid":"u","viceID":"v","createdAt":1.0},'
          '{"op":"log","id":"c","uid":"u","viceID":"v","createdAt":1e3}]',
    ),
    (
      'every refused entry, then a good one',
      '[1,"text",null,[],'
          '{"op":"undo","id":"a","uid":"u","viceID":"v","createdAt":1},'
          '{"id":"a","uid":"u","viceID":"v","createdAt":1},'
          '{"op":"log","id":"","uid":"u","viceID":"v","createdAt":1},'
          '{"op":"log","id":7,"uid":"u","viceID":"v","createdAt":1},'
          '{"op":"log","id":"a","viceID":"v","createdAt":1},'
          '{"op":"log","id":"a","uid":"u","viceID":"","createdAt":1},'
          '{"op":"log","id":"a","uid":"u","viceID":"v"},'
          '{"op":"log","id":"a","uid":"u","viceID":"v","createdAt":"1"},'
          '$valid]',
    ),
    (
      'an empty uid is kept; a non-string via is dropped; unknown keys '
          'ignored',
      '[{"op":"log","id":"a","uid":"","viceID":"v","createdAt":5,'
          '"via":3,"extra":true}]',
    ),
  ];

  final List<Map<String, Object?>> cases = <Map<String, Object?>>[
    for (final (String name, String text) in texts)
      <String, Object?>{
        'kind': 'decode',
        'name': name,
        'text': text,
        'decoded': <Object?>[
          for (final QueuedLog l in decodeQueuedLogs(text)) _queued(l),
        ],
      },
  ];

  // What the app hands back to removeLogs: the logs as it read them.
  final List<QueuedLog> done = decodeQueuedLogs('[$valid,$watch]');
  final String removeText = jsonEncode(<Object?>[
    for (final QueuedLog l in done) l.toJson(),
  ]);
  cases.add(<String, Object?>{
    'kind': 'removeLogs',
    'name': 'the removeLogs argument for a widget log and a Watch log',
    'text': removeText,
    'value': jsonDecode(removeText),
  });

  // Which logs a flush writes at a moment (queuedLogHold is 7 s).
  final DateTime t0 = DateTime.utc(2026, 1, 20, 10);
  QueuedLog q(
    String id,
    QueuedLogOp op,
    int secondsAfter, {
    String uid = 'owner-uid',
  }) => QueuedLog(
    op: op,
    id: id,
    uid: uid,
    viceID: 'coffee',
    createdAtMs: t0
        .add(Duration(seconds: secondsAfter))
        .millisecondsSinceEpoch
        .toDouble(),
  );
  final List<QueuedLog> queue = <QueuedLog>[
    q('old', QueuedLogOp.log, 0),
    q('edge', QueuedLogOp.log, 3),
    q('young', QueuedLogOp.log, 5),
    q('younger', QueuedLogOp.log, 8),
    q('undone', QueuedLogOp.log, 9),
    q('undone', QueuedLogOp.delete, 9),
    q('written', QueuedLogOp.delete, 10),
    q('other', QueuedLogOp.log, 0, uid: 'other-uid'),
  ];
  for (final (String name, Set<String> writeNow) in <(String, Set<String>)>[
    ('at 10 s', const <String>{}),
    ('at 10 s, with young written now', const <String>{'young'}),
  ]) {
    final DateTime now = t0.add(const Duration(seconds: 10));
    final ({List<QueuedLog> cancelled, DateTime? next, List<QueuedLog> ready})
    r = readyLogs(queue, uid: 'owner-uid', now: now, writeNow: writeNow);
    cases.add(<String, Object?>{
      'kind': 'readyLogs',
      'name': name,
      'queue': <Object?>[for (final QueuedLog l in queue) _queued(l)],
      'uid': 'owner-uid',
      'nowMs': now.millisecondsSinceEpoch,
      'writeNow': writeNow.toList(),
      'ready': <String>[
        for (final QueuedLog l in r.ready) '${l.op.name}:${l.id}',
      ],
      'cancelled': <String>[
        for (final QueuedLog l in r.cancelled) '${l.op.name}:${l.id}',
      ],
      'nextMs': r.next?.millisecondsSinceEpoch,
    });
  }

  return _set(
    'The log queue (ios/PenchantWidgets/LogQueue.swift QueuedLog, written by '
    'Swift with JSONEncoder) as the app reads it (decodeQueuedLogs, which '
    'skips any entry it cannot read), the removeLogs argument the app hands '
    'back, and which logs a flush writes (readyLogs, queuedLogHold 7 s).',
    cases,
  );
}

// ---------------------------------------------------------------------------
// 25: today's sessions, a start and cues, iPhone to Watch.

Map<String, Object?> _sessionInput(ScheduledSession s) => <String, Object?>{
  'key': s.plan.key,
  'kind': s.plan.kind.name,
  'title': s.plan.title,
  'minutes': s.plan.minutes,
  'at': _local(s.at),
};

Map<String, Object?> _cueInput(LiveCue c) => <String, Object?>{
  'title': c.title,
  'label': ?c.label,
  'endsAtMs': ?c.endsAt?.millisecondsSinceEpoch,
  'secondsLeft': ?c.secondsLeft,
  'totalSeconds': ?c.totalSeconds,
  'set': ?c.set,
  'sets': ?c.sets,
  'bpmLow': ?c.bpmLow,
  'bpmHigh': ?c.bpmHigh,
  'next': ?c.next,
  'paused': c.paused,
  'step': ?c.step,
  'sayNow': ?c.sayNow,
  'ahead': <Object?>[
    for (final LiveStep s in c.ahead)
      <String, Object?>{
        'step': s.step,
        'title': s.title,
        'label': ?s.label,
        'seconds': ?s.seconds,
        'lead': s.lead,
        'set': ?s.set,
        'sets': ?s.sets,
        'saySoon': ?s.saySoon,
        'sayNow': ?s.sayNow,
      },
  ],
  'more': c.more,
  'taps': c.taps,
};

Map<String, Object?> liveToWatch() {
  final DateTime now = DateTime(2026, 1, 20, 10);
  final String title80 = 'T' * 80;
  final String title81 = 'U' * 81;
  // 78 units, then a surrogate pair at 78 and 79: the cut at 79 keeps its
  // high half alone, which Swift's JSONDecoder refuses. 79 units, then a pair
  // at 79 and 80: the cut drops it whole.
  final String pairSplit = '${'a' * 78}😀bcd';
  final String pairDropped = '${'b' * 79}😀cd';

  List<ScheduledSession> many(int count) => <ScheduledSession>[
    for (int i = 0; i < count; i++)
      _session(
        'w05-$i',
        i.isEven ? SessionKind.walk : SessionKind.strength,
        'Session $i',
        10 + i,
        DateTime(2026, 1, 20, 6 + i),
      ),
  ];

  final List<
    ({
      String name,
      List<ScheduledSession> sessions,
      CardioActivity cardio,
      int? hrMax,
      int? stop,
    })
  >
  todays = [
    (
      name: 'no sessions, no maximum',
      sessions: <ScheduledSession>[],
      cardio: CardioActivity.walking,
      hrMax: null,
      stop: null,
    ),
    (
      name: 'seven today: six kept, in order',
      sessions: many(7),
      cardio: CardioActivity.cycling,
      hrMax: 190,
      stop: 175,
    ),
    (
      name: 'a snack is left out before the cut; other days are left out',
      sessions: <ScheduledSession>[
        _session(
          'snack',
          SessionKind.snack,
          'Snack',
          2,
          DateTime(2026, 1, 20, 7),
        ),
        ...many(6),
        _session(
          'yday',
          SessionKind.easy,
          'Easy',
          30,
          DateTime(2026, 1, 19, 23, 59),
        ),
        _session('tmrw', SessionKind.easy, 'Easy', 30, DateTime(2026, 1, 21)),
      ],
      cardio: CardioActivity.rowing,
      hrMax: 186,
      stop: null,
    ),
    (
      name: 'at 0 and 1439 minutes; every cardio kind',
      sessions: <ScheduledSession>[
        _session(
          'mid',
          SessionKind.easy,
          'Midnight',
          20,
          DateTime(2026, 1, 20),
        ),
        _session(
          'late',
          SessionKind.intervals,
          'Last minute',
          25,
          DateTime(2026, 1, 20, 23, 59),
        ),
        _session(
          'str',
          SessionKind.strength,
          'Strength',
          45,
          DateTime(2026, 1, 20, 12),
        ),
      ],
      cardio: CardioActivity.stairs,
      hrMax: 240,
      stop: 30,
    ),
    (
      name: 'titles of 80 and 81 units, and a surrogate pair at the cut',
      sessions: <ScheduledSession>[
        _session(
          't80',
          SessionKind.walk,
          title80,
          10,
          DateTime(2026, 1, 20, 8),
        ),
        _session(
          't81',
          SessionKind.walk,
          title81,
          10,
          DateTime(2026, 1, 20, 9),
        ),
        _session(
          'split',
          SessionKind.walk,
          pairSplit,
          10,
          DateTime(2026, 1, 20, 10),
        ),
        _session(
          'dropped',
          SessionKind.walk,
          pairDropped,
          10,
          DateTime(2026, 1, 20, 11),
        ),
      ],
      cardio: CardioActivity.elliptical,
      hrMax: null,
      stop: 160,
    ),
  ];

  final List<Map<String, Object?>> cases = <Map<String, Object?>>[
    for (final t in todays)
      <String, Object?>{
        'kind': 'today',
        'name': t.name,
        'input': <String, Object?>{
          'now': _local(now),
          'cardio': t.cardio.name,
          'hrMax': t.hrMax,
          'stopBpm': t.stop,
          'sessions': <Object?>[
            for (final ScheduledSession s in t.sessions) _sessionInput(s),
          ],
        },
        'wire': _wire(
          liveTodayWire(
            t.sessions,
            now: now,
            cardio: t.cardio,
            hrMax: t.hrMax,
            stopBpm: t.stop == null ? null : (ScheduledSession _) => t.stop,
          ),
        ),
      },
  ];

  for (final (String name, ScheduledSession s, int? hrMax, int? stop)
      in <(String, ScheduledSession, int?, int?)>[
        (
          'strength, no ceiling or maximum',
          _session('s', SessionKind.strength, 'Strength A', 45, now),
          null,
          null,
        ),
        (
          'intervals with both',
          _session('i', SessionKind.intervals, 'Intervals 4×4', 38, now),
          186,
          181,
        ),
        (
          'a long title is cut',
          _session('l', SessionKind.walk, title81, 30, now),
          null,
          120,
        ),
      ]) {
    cases.add(<String, Object?>{
      'kind': 'begin',
      'name': name,
      'input': <String, Object?>{
        'session': <String, Object?>{'id': s.id, ..._sessionInput(s)},
        'hrMax': hrMax,
        'stopBpm': stop,
      },
      'wire': _wire(liveBeginWire(s, hrMax: hrMax, stopBpm: stop)),
    });
  }

  final DateTime ends = DateTime.utc(2026, 1, 20, 10, 2, 32, 250);
  // A cue's n is the phone's clock in epoch milliseconds: past 2^31, so a
  // 32-bit Int on an arm64_32 watch cannot hold it.
  final int n = DateTime.utc(2026, 1, 20, 10).millisecondsSinceEpoch;
  final List<(String, LiveCue, int)> cues = <(String, LiveCue, int)>[
    (
      'a set: no countdown',
      const LiveCue(title: 'Goblet squat', set: 1, sets: 3),
      n,
    ),
    (
      'running countdown with a fractional end, a range, and steps ahead',
      LiveCue(
        title: 'Hard effort',
        label: 'Round 2 of 4',
        endsAt: ends,
        totalSeconds: 240,
        bpmLow: 158,
        bpmHigh: 171,
        next: 'Easy jog',
        step: '4.0',
        sayNow: 'Hard effort',
        ahead: const <LiveStep>[
          LiveStep(
            step: '5.0',
            title: 'Easy jog',
            seconds: 180,
            lead: 3,
            saySoon: 'Easy jog next, 3 minutes',
            sayNow: 'Easy jog',
          ),
          LiveStep(step: '6.0', title: 'Plank', seconds: 30),
          LiveStep(
            step: '7.0',
            title: 'Row',
            label: '10 reps',
            set: 2,
            sets: 3,
          ),
        ],
        more: true,
      ),
      n + 1,
    ),
    (
      'held: seconds left wins over the end',
      LiveCue(
        title: 'Rest',
        endsAt: ends,
        secondsLeft: 42,
        totalSeconds: 60,
        paused: true,
        step: '3.1',
      ),
      n + 2,
    ),
    (
      'paused with no seconds left keeps the end',
      LiveCue(title: 'Rest', endsAt: ends, paused: true),
      n + 3,
    ),
    (
      'one end of the range alone; taps off',
      const LiveCue(title: 'Easy', bpmHigh: 140, taps: false),
      n + 4,
    ),
    (
      'n at the largest integer JSON carries exactly',
      LiveCue(title: title81, label: 'Long'),
      9007199254740991,
    ),
  ];
  for (final (String name, LiveCue cue, int cueN) in cues) {
    cases.add(<String, Object?>{
      'kind': 'cue',
      'name': name,
      'input': <String, Object?>{'n': cueN, 'cue': _cueInput(cue)},
      'wire': _wire(liveCueWire(cue, n: cueN)),
    });
  }

  return _set(
    'What the app hands the native side for the Watch: today\'s sessions '
    '(liveTodayWire, TrainToday; under 4096 bytes and 6 sessions, stored at '
    'App Group key watch.train and sent under context key train), a start '
    '(liveBeginWire, LiveMessage begin) and cues (liveCueWire, LiveMessage '
    'cue; n is Int64 on the Watch). Titles over 80 UTF-16 units are cut to '
    '79 and an ellipsis.',
    cases,
  );
}

// ---------------------------------------------------------------------------
// 26: what the app reads back about the Watch.

Object? _event(LiveEvent? e) => e == null
    ? null
    : <String, Object?>{
        'state': e.state?.name,
        'sessionId': e.sessionId,
        'startedAtMs': e.startedAt?.millisecondsSinceEpoch,
        'startedOnWatch': e.startedOnWatch,
        'linked': e.linked,
        'sample': e.sample == null
            ? null
            : <String, Object?>{
                'atMs': e.sample!.at.millisecondsSinceEpoch,
                'bpm': e.sample!.bpm,
                'kcal': e.sample!.kcal,
              },
        'command': e.command == null
            ? null
            : <String, Object?>{
                'kind': e.command!.kind.name,
                'sessionId': e.command!.sessionId,
                'bpm': e.command!.bpm,
                'atMs': e.command!.at?.millisecondsSinceEpoch,
              },
        'summary': e.summary == null
            ? null
            : <String, Object?>{
                'sessionId': e.summary!.sessionId,
                'saved': e.summary!.saved,
                'lengthSeconds': e.summary!.length.inSeconds,
                'avgBpm': e.summary!.avgBpm,
                'peakBpm': e.summary!.peakBpm,
                'kcal': e.summary!.kcal,
              },
        'failed': e.failed,
        'problem': e.problem?.name,
      };

Map<String, Object?> liveFromWatch() {
  const double at = 1768903200.5;
  final String id128 = 'x' * 128;
  final String id129 = 'y' * 129;
  final List<(String, Object?)> inputs = <(String, Object?)>[
    ('not a map', <Object?>['s']),
    ('no kind', <String, Object?>{'st': 'running'}),
    ('an unknown kind', <String, Object?>{'t': 'zz', 'st': 'running'}),
    (
      'the Watch\'s mark is not for Dart',
      <String, Object?>{'t': 'm', 's': '4.0', 'w': 'soon'},
    ),
    (
      'state, started on the watch, with unknown keys',
      <String, Object?>{
        't': 's',
        'st': 'running',
        'id': 'session-1',
        't0': at,
        'by': 'watch',
        'linked': true,
        'future': <String, Object?>{'x': 1},
      },
    ),
    (
      'state with an unknown state, by, linked and t0 0',
      <String, Object?>{
        't': 's',
        'st': 'sleeping',
        'by': 'tv',
        'linked': 'yes',
        't0': 0,
      },
    ),
    (
      'state with a 128-character id',
      <String, Object?>{'t': 's', 'st': 'paused', 'id': id128},
    ),
    (
      'state with a 129-character id',
      <String, Object?>{'t': 's', 'st': 'paused', 'id': id129},
    ),
    (
      'state with an empty id',
      <String, Object?>{'t': 's', 'st': 'ended', 'id': ''},
    ),
    ('vitals at 29 bpm', <String, Object?>{'t': 'v', 'bpm': 29, 'at': at}),
    ('vitals at 30 bpm', <String, Object?>{'t': 'v', 'bpm': 30, 'at': at}),
    (
      'vitals at 240 bpm with energy',
      <String, Object?>{'t': 'v', 'bpm': 240, 'at': at, 'kcal': 12.5},
    ),
    ('vitals at 241 bpm', <String, Object?>{'t': 'v', 'bpm': 241, 'at': at}),
    (
      'vitals at 120.6 bpm rounds',
      <String, Object?>{'t': 'v', 'bpm': 120.6, 'at': at},
    ),
    (
      'vitals with negative energy',
      <String, Object?>{'t': 'v', 'bpm': 100, 'at': at, 'kcal': -1},
    ),
    ('vitals with no time', <String, Object?>{'t': 'v', 'bpm': 100}),
    ('vitals at time 0', <String, Object?>{'t': 'v', 'bpm': 100, 'at': 0}),
    (
      'vitals with bpm as text',
      <String, Object?>{'t': 'v', 'bpm': '100', 'at': at},
    ),
    for (final String c in <String>['pause', 'resume', 'done', 'next', 'end'])
      (
        'command $c',
        <String, Object?>{'t': 'c', 'c': c, 'at': at, 'id': 'session-1'},
      ),
    ('an unknown command', <String, Object?>{'t': 'c', 'c': 'skip', 'at': at}),
    ('a command with no time', <String, Object?>{'t': 'c', 'c': 'pause'}),
    ('stop at 181 bpm', <String, Object?>{'t': 'stop', 'bpm': 181, 'at': at}),
    ('stop at 241 bpm', <String, Object?>{'t': 'stop', 'bpm': 241, 'at': at}),
    (
      'ended and saved',
      <String, Object?>{
        't': 'e',
        'id': 'session-1',
        'save': true,
        'secs': 1834.6,
        'avg': 142,
        'peak': 178,
        'kcal': 301.25,
      },
    ),
    (
      'ended with bad figures',
      <String, Object?>{
        't': 'e',
        'save': 'yes',
        'secs': -5,
        'avg': 10,
        'peak': 300,
        'kcal': -3,
      },
    ),
    ('ended with nothing', <String, Object?>{'t': 'e'}),
    for (final String why in <String>[
      'noAnswer',
      'notLaunched',
      'phoneHealth',
      'watchHealth',
      'watchFailed',
      'other',
    ])
      ('failed: $why', <String, Object?>{'t': 'fail', 'why': why}),
  ];
  return _set(
    'What the app reads from the live channel about the Watch '
    '(liveEventFrom): ios/Runner/LiveWorkoutChannel.swift forwards the '
    'Watch\'s LiveMessage kinds v, c, stop and e as plain maps, and makes s '
    'from its own state and fail from the Watch\'s f (why health becomes '
    'watchHealth, anything else watchFailed) or from its own time-out. The '
    'Watch\'s m never reaches Dart. Times are seconds '
    'since the epoch. A kind or value the app cannot read gives null; '
    'unknown keys are ignored.',
    <Map<String, Object?>>[
      for (final (String name, Object? input) in inputs)
        <String, Object?>{
          'name': name,
          'input': input,
          'event': _event(liveEventFrom(input)),
        },
    ],
  );
}

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{
      '23-app-group-snapshots': appGroupSnapshots,
      '24-log-queue': logQueue,
      '25-live-to-watch': liveToWatch,
      '26-live-from-watch': liveFromWatch,
    };

void main() {
  test('writes the wire known-answer vectors', () async {
    expect(
      DateTime(2026, 7, 1).timeZoneName,
      'BST',
      reason: 'Run with TZ=Europe/London',
    );
    for (final MapEntry<String, Map<String, Object?> Function()> s
        in sets.entries) {
      final File file = File('$_dir/${s.key}.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(s.value())}\n',
      );
    }
  }, skip: _dir.isEmpty ? 'Set --dart-define=KNOWN_ANSWERS_DIR' : false);
}
