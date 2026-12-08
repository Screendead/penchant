// The one thing that leaves the device for a coach turn
// (docs/fitness/coach-contract.md, "What is sent"). functions/coach_talk.js
// refuses any key not listed there, and test/train_coach_turn_test.dart pins
// the keys at every level. Never sent: the uid, the email, Firestore ids,
// readiness reasons, urges, check-ins or day notes.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/usage_series.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart' show SessionRef;
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_actions.dart' show planForKey;

const int requestVersion = 1;
const int logDays = 28;
const int chatTurns = 20;

const List<String> _weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String weekdayName(DateTime d) => _weekdays[d.weekday - 1];

String _two(int n) => n.toString().padLeft(2, '0');

String _hhmm(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

// The server counts UTF-16 units, so a cut never leaves half a pair.
String? _cut(String? s, int max) {
  if (s == null || s.length <= max) return s;
  final int end = (s.codeUnitAt(max - 1) & 0xFC00) == 0xD800 ? max - 1 : max;
  return s.substring(0, end);
}

// What functions/coach_talk.js refuses in a string; a line break is the
// one control a multi-line field accepts.
final RegExp _control = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);
final RegExp _breaks = RegExp(r'\r\n?|\n');

/// [s] as the coach's server accepts it: control and format characters
/// (a zero-width joiner, a bidi mark, a tab) removed, line breaks kept as
/// `\n` where [lines] allows them and made spaces where not, cut to [max].
/// The server refuses the whole request over one such character.
String? coachText(String? s, int max, {bool lines = false}) {
  if (s == null) return null;
  final String clean = s
      .split(_breaks)
      .map((String line) => line.replaceAll(_control, ''))
      .join(lines ? '\n' : ' ');
  return _cut(clean, max);
}

/// One day's Health figures the coach is shown while the person shares
/// Health: weekly means, VO2max medians, and 14 days of steps and workout
/// minutes.
class CoachHealthShare {
  const CoachHealthShare({
    this.hrvMs,
    this.hrvMsLastWeek,
    this.restingHr,
    this.restingHrLastWeek,
    this.sleepHours,
    this.sleepHoursLastWeek,
    this.vo2Max,
    this.vo2MaxBefore,
    this.steps = const <DateTime, double>{},
    this.workoutMinutes = const <DateTime, double>{},
  });

  final double? hrvMs;
  final double? hrvMsLastWeek;
  final double? restingHr;
  final double? restingHrLastWeek;
  final double? sleepHours;
  final double? sleepHoursLastWeek;
  final double? vo2Max;
  final double? vo2MaxBefore;
  final Map<DateTime, double> steps;
  final Map<DateTime, double> workoutMinutes;

  static double? _n(double? v, {int places = 0}) {
    if (v == null || !v.isFinite || v < 0 || v > 100000) return null;
    return double.parse(v.toStringAsFixed(places));
  }

  static List<Map<String, Object?>> _series(Map<DateTime, double> s) {
    final List<DateTime> days = s.keys.toList()..sort();
    return <Map<String, Object?>>[
      for (final DateTime d in days.skip(
        days.length > 14 ? days.length - 14 : 0,
      ))
        if (_n(s[d]) case final double v)
          <String, Object?>{'date': dayKey(d), 'value': v},
    ];
  }

  /// [series] is false until the person has agreed to the words that name
  /// steps and workout minutes.
  Map<String, Object?> toJson({bool series = true}) => <String, Object?>{
    'hrvMs': <String, Object?>{
      'thisWeek': _n(hrvMs),
      'lastWeek': _n(hrvMsLastWeek),
    },
    'restingHr': <String, Object?>{
      'thisWeek': _n(restingHr),
      'lastWeek': _n(restingHrLastWeek),
    },
    'sleepHours': <String, Object?>{
      'thisWeek': _n(sleepHours, places: 1),
      'lastWeek': _n(sleepHoursLastWeek, places: 1),
    },
    'vo2Max': <String, Object?>{
      'last4Weeks': _n(vo2Max, places: 1),
      'previous4Weeks': _n(vo2MaxBefore, places: 1),
    },
    if (series) ...<String, Object?>{
      'steps': _series(steps),
      'workoutMinutes': _series(workoutMinutes),
    },
  };
}

/// The days of outside workouts the coach is shown.
const int workoutDays = 14;

/// The days of habit totals the coach is shown.
const int habitDays = 28;

/// One unarchived habit's daily totals, as the person named it.
class CoachHabitShare {
  const CoachHabitShare({
    required this.name,
    required this.unit,
    required this.days,
  });

  final String name;
  final String unit;
  final Map<DateTime, double> days;

  static num _total(double v) {
    if (!v.isFinite || v <= 0) return 0;
    final double r = (v.clamp(0, 1000000) * 100).round() / 100;
    return r == r.roundToDouble() ? r.round() : r;
  }

  Map<String, Object?> toJson() {
    final List<DateTime> sorted = days.keys.toList()..sort();
    return <String, Object?>{
      'name': coachText(name, 60),
      'unit': coachText(unit, 20),
      'days': <Map<String, Object?>>[
        for (final DateTime d in sorted.skip(
          sorted.length > habitDays ? sorted.length - habitDays : 0,
        ))
          <String, Object?>{'date': dayKey(d), 'total': _total(days[d]!)},
      ],
    };
  }
}

/// Each unarchived habit the device can read, oldest first, with its total
/// on each of the [habitDays] days to [today] (0 on a day with none), from
/// the day it was made. Totals count as Trends does; nothing else of an
/// entry is read.
List<CoachHabitShare> coachHabitShares({
  required List<Vice> habits,
  required List<ViceActivity> activities,
  required DateTime today,
}) {
  final UsageRange range = usageRange(today, habitDays, 1);
  final List<Vice> shown =
      habits.where((Vice v) => !v.archived && !v.locked).toList()
        ..sort((Vice a, Vice b) => a.createdAt.compareTo(b.createdAt));
  return <CoachHabitShare>[
    for (final Vice v in shown)
      CoachHabitShare(
        name: v.name,
        unit: v.units.plural,
        days: () {
          final List<double> totals = bucketTotals(
            range,
            activities.where((ViceActivity a) => a.viceID == v.id),
          );
          final DateTime made = startOfDay(v.createdAt.toDate());
          return <DateTime, double>{
            for (int i = 0; i < totals.length; i++)
              if (!range.bucketStart(i).isBefore(made))
                range.bucketStart(i): totals[i],
          };
        }(),
      ),
  ];
}

String _answerText(IntakeAnswer a) {
  if (a.text case final String t) return t;
  if (a.choices case final List<String> c) return c.join(', ');
  if (a.number case final num n) return '$n';
  if (a.yes case final bool y) return y ? 'Yes' : 'No';
  return '';
}

String _outcome(SessionOutcome o) => o.name;

Map<String, Object?>? _specJson(SessionPlan plan) =>
    snapshotOf(plan)?.spec.toJson();

/// Everything the coach is sent for one turn. [upcoming] is the plan for
/// today and the 13 days after it, refs set; [chat] is oldest first.
/// [questions] are the intake bank's and the coach's questions by id, for
/// their wording. [health] goes only while the profile shares Health, and its
/// day-by-day series only once the person agreed to words naming them;
/// [habits] only while the coach state shares habits.
Map<String, Object?> coachTurnRequest({
  required List<CoachTrigger> triggers,
  required DateTime now,
  required TrainingProfile profile,
  required CoachState state,
  required List<ScheduledSession> upcoming,
  required Readiness readiness,
  required List<SessionLog> logs,
  required List<CoachMessage> chat,
  required List<ActionOutcome> outcomes,
  required CoachMenu menu,
  required List<String> mealGuide,
  Map<String, IntakeQuestion> questions = const <String, IntakeQuestion>{},
  int? week,
  int? weeks,
  bool lighterWeek = false,
  CoachTrigger? retryOf,
  String? text,
  CheckInTopic? checkInTopic,
  CoachHealthShare? health,
  List<CoachHabitShare>? habits,
  CoachStats? stats,
  Map<SessionRef, EntryStatus>? statuses,
  List<CommitmentView>? commitments,
}) {
  final DateTime today = startOfDay(now);
  final DateTime monday = mondayOf(today);
  final Map<String, IntakeQuestion> asked = <String, IntakeQuestion>{
    ...questions,
    for (final IntakeQuestion q in state.intake.coachQuestions) q.id: q,
  };
  final DateTime logsFrom = addDays(today, -logDays);
  return <String, Object?>{
    'v': requestVersion,
    'triggers': <String>[for (final CoachTrigger t in triggers) t.name],
    'retryOf': ?retryOf?.name,
    'text': ?coachText(text, maxPersonMessage, lines: true),
    'checkInTopic': ?checkInTopic?.name,
    'now': <String, Object?>{
      'date': dayKey(today),
      'weekday': weekdayName(today),
      'time': _hhmm(now),
    },
    'profile': <String, Object?>{
      'age': (now.year - profile.birthYear).clamp(10, 110),
      if (profile.bodyKg case final double kg when kg >= 20 && kg <= 400)
        'bodyKg': double.parse(kg.toStringAsFixed(1)),
      if (profile.restingHr case final int hr when hr >= 20 && hr <= 150)
        'restingHr': hr,
      'weekdays': <String>[
        for (final int d in profile.weekdays.toList()..sort()) _weekdays[d - 1],
      ],
      'time':
          '${_two(profile.trainAtMinute ~/ 60)}:${_two(profile.trainAtMinute % 60)}',
      'kit': <String>[for (final Equipment e in profile.equipment) e.name],
      'cardio': profile.cardio.name,
      'week': ?week,
      'weeks': ?weeks,
    },
    'intake': <String, Object?>{
      'answers': <Map<String, Object?>>[
        for (final MapEntry<String, IntakeAnswer> e
            in state.intake.answers.entries)
          if (asked[e.key] case final IntakeQuestion? q)
            <String, Object?>{
              'id': e.key,
              'section': (q?.section ?? _sectionOf(e.key)).name,
              'q': ?coachText(q?.text, 200),
              if (e.value.skipped)
                'skipped': true
              else
                'a': coachText(_answerText(e.value), 1000, lines: true),
            },
      ],
      'coachQuestions': <Map<String, Object?>>[
        for (final IntakeQuestion q in state.intake.coachQuestions)
          <String, Object?>{
            'id': q.id,
            'section': q.section.name,
            'q': coachText(q.text, 200),
            'state': switch (state.intake.answers[q.id]) {
              null => 'open',
              IntakeAnswer(skipped: true) => 'skipped',
              _ => 'answered',
            },
          },
      ],
      'finished': state.intake.finishedAt != null,
      'reaskDue': state.intake.reaskDue(now),
    },
    'memory': <Map<String, Object?>>[
      for (final MemoryNote n in state.memory)
        <String, Object?>{
          'id': n.id,
          'topic': n.topic.name,
          'note': coachText(n.note, 200),
          'at': dayKey(n.at),
        },
    ],
    'plan': <String, Object?>{
      'lighterWeek': lighterWeek,
      'runsPlan': state.runsPlan,
      'readiness': readiness.level.name,
      'weekStarts': <String>[dayKey(monday), dayKey(addDays(monday, 7))],
      'authored': <String, Object?>{
        'thisWeek': state.weeks.any((AuthoredWeek w) => w.weekStart == monday),
        'nextWeek': state.weeks.any(
          (AuthoredWeek w) => w.weekStart == addDays(monday, 7),
        ),
      },
      'days': <Map<String, Object?>>[
        for (int i = 0; i <= planAheadDays; i++)
          <String, Object?>{
            'date': dayKey(addDays(today, i)),
            'weekday': weekdayName(addDays(today, i)),
            'sessions': <Map<String, Object?>>[
              for (final ScheduledSession s in upcoming)
                if (startOfDay(s.at) == addDays(today, i) && s.ref != null)
                  <String, Object?>{
                    'ref': s.ref,
                    'key': _cut(s.plan.key, 60),
                    'title': _cut(s.plan.title, 60),
                    'kind': s.plan.kind.name,
                    'minutes': s.plan.minutes.clamp(0, 600),
                    'spec': ?_specJson(s.plan),
                  },
            ].take(4).toList(),
          },
      ],
    },
    'logs': <Map<String, Object?>>[
      for (final SessionLog l
          in logs
              .where((SessionLog l) => !l.plannedFor.isBefore(logsFrom))
              .take(60))
        <String, Object?>{
          'ref': ?l.ref,
          'day': dayKey(l.plannedFor),
          'title': _cut(
            l.served?.spec.title ??
                planForKey(l.sessionKey, profile)?.title ??
                'Session',
            60,
          ),
          'kind': ?l.served?.spec.kind.name,
          'outcome': _outcome(l.outcome),
          if (l.effort case final int e when e >= 6 && e <= 20) 'effort': e,
          'after': ?l.feltAfter?.name,
          'nextDay': ?l.feltNextDay?.name,
          'note': ?coachText(l.note, 500, lines: true),
          if (l.served?.minutes case final int m) 'minutes': m.clamp(0, 600),
          'makesUp': ?l.makesUp,
          'spec': ?l.served?.spec.toJson(),
          if (l.results.isNotEmpty)
            'results': <Map<String, Object?>>[
              for (final SetLog r in l.results.take(maxSetResults)) r.toJson(),
            ],
        },
    ],
    'ledger': <Map<String, Object?>>[
      for (final LedgerEntry e
          in state.ledger
              .where(
                (LedgerEntry e) =>
                    !e.ref.day.isBefore(logsFrom) ||
                    (e.skip == SkipKind.owed && e.writtenOffAt == null),
              )
              .take(200))
        <String, Object?>{
          'ref': '${e.ref}',
          'title': ?_cut(e.snapshot?.spec.title, 60),
          'status': statuses?[e.ref]?.name ?? _status(e, logs),
          'why': ?e.skipWhy,
        },
    ],
    'stats': stats == null ? null : coachStatsJson(stats),
    'records': <String, Object?>{
      'verdicts': <Map<String, Object?>>[
        for (final v in state.verdicts.reversed.take(8))
          <String, Object?>{'week': dayKey(v.week), 'grade': v.grade.letter},
      ],
      'commendations': <String>[
        for (final c in state.commendations.reversed.take(4)) c.title,
      ],
      'purchases': <Map<String, Object?>>[
        for (final PurchaseRecord p in state.purchases)
          <String, Object?>{
            'id': p.id,
            'item': p.suggestion.item,
            'costLow': p.suggestion.costLow,
            'costHigh': p.suggestion.costHigh,
            'currency': p.suggestion.currency,
            'status': p.status.name,
          },
      ],
      'checkIns': <Map<String, Object?>>[
        for (final PendingCheckIn c in state.checkIns)
          <String, Object?>{
            'at': '${dayKey(c.at)}T${_hhmm(c.at)}',
            'topic': c.topic.name,
          },
      ],
    },
    'meals': <String, Object?>{
      'recent': <Map<String, Object?>>[
        for (final MealRecord m in state.meals.where(
          (MealRecord m) => daysBetween(m.day, today) < 7,
        ))
          <String, Object?>{
            'day': dayKey(m.day),
            'time': ?m.time,
            'text': coachText(m.text, 300),
            'proteinG': ?m.proteinG,
            'kcal': ?m.kcal,
          },
      ],
      'guide': <String>[
        for (final String l in mealGuide.take(10)) ?_cut(l, 300),
      ],
    },
    'chat': <Map<String, Object?>>[
      for (final CoachMessage m
          in chat
              .where((CoachMessage m) => m.text != null)
              .toList()
              .reversed
              .take(chatTurns)
              .toList()
              .reversed)
        <String, Object?>{
          'role': m.role.name,
          'at': '${dayKey(m.at)} ${_hhmm(m.at)}',
          'text': coachText(m.text, 1000, lines: true),
        },
    ],
    'refused': <Map<String, Object?>>[
      for (final ActionOutcome o
          in outcomes
              .where((ActionOutcome o) => !o.applied)
              .take(maxActionsPerReply))
        <String, Object?>{'type': o.type, 'reason': o.reason ?? 'refused'},
    ],
    'applied': <Map<String, Object?>>[
      for (final ActionOutcome o
          in outcomes
              .where((ActionOutcome o) => o.applied)
              .take(maxActionsPerReply))
        <String, Object?>{
          'type': o.type,
          'summary': ?coachText(o.summary, 200),
        },
    ],
    'commitments': <Map<String, Object?>>[
      for (final CommitmentView c
          in (commitments ??
                  <CommitmentView>[
                    for (final Commitment c in state.commitments)
                      (commitment: c, status: c.status, have: c.have ?? 0),
                  ])
              .reversed
              .take(20))
        <String, Object?>{
          'id': c.commitment.id,
          'what': coachText(c.commitment.what, 200),
          'made': dayKey(c.commitment.made),
          'by': dayKey(c.commitment.by),
          'measure': c.commitment.measure.name,
          'target': c.commitment.target,
          'have': c.have.clamp(0, 100000),
          'status': c.status.name,
        },
    ],
    'menu': menu.toJson(),
    if (profile.coachSeesHealth && health != null)
      'health': health.toJson(
        series: profile.coachHealthSeen >= coachHealthSeriesWords,
      ),
    if (profile.coachSeesHealth && profile.coachHealthSeen >= coachHealthWords)
      'workouts': _workouts(state, logs, today),
    if (state.seesHabits && habits != null)
      'habits': <Map<String, Object?>>[
        for (final CoachHabitShare h in habits.take(20)) h.toJson(),
      ],
  };
}

// The last [workoutDays] days of Health's workouts, newest first: whether a
// log made each one a planned session, and how the coach credited it.
List<Map<String, Object?>> _workouts(
  CoachState state,
  List<SessionLog> logs,
  DateTime today,
) {
  final DateTime from = addDays(today, -workoutDays);
  final List<LogFact> times = logTimes(logs);
  return <Map<String, Object?>>[
    for (final WorkoutRecord w
        in state.workouts.reversed
            .where((WorkoutRecord w) => !w.start.isBefore(from))
            .take(40))
      <String, Object?>{
        'id': w.id,
        'date': dayKey(w.start),
        'time': _hhmm(w.start),
        'activity': coachText(w.activity, 30),
        'minutes': w.minutes.clamp(1, 1440),
        if (w.km case final double km) 'km': (km * 10).round() / 10,
        'avgHr': ?w.avgHr,
        'planned': w.credit != WorkoutCredit.counts && plannedWorkout(w, times),
        'credit': ?w.credit?.name,
        if (w.creditRef case final SessionRef r) 'creditRef': '$r',
      },
  ];
}

int _within(int v, int low, int high) => v.clamp(low, high);

/// [stats] in the shape `coach_talk.js` accepts: flat, each figure in its
/// range, the share left out when there is none.
Map<String, Object?> coachStatsJson(CoachStats stats) => <String, Object?>{
  'points': _within(stats.points, 0, 1000),
  'level': _cut(stats.levelName, 40),
  'changeThisWeek': _within(stats.changeThisWeek, -1000, 1000),
  'streak': _within(stats.streak, 0, 10000),
  'longestStreak': _within(stats.longestStreak, 0, 10000),
  'sessionsThisWeek': _within(stats.sessionsThisWeek, 0, 100),
  'sessionsLastWeek': _within(stats.sessionsLastWeek, 0, 100),
  'minutesThisWeek': _within(stats.minutesThisWeek, 0, 10000),
  'minutesLastWeek': _within(stats.minutesLastWeek, 0, 10000),
  if (stats.doneShare4Weeks case final double share when share.isFinite)
    'doneShare4Weeks': (share.clamp(0, 1) * 100).round() / 100,
  'owed': _within(stats.owed, 0, 1000),
  'moves14Days': _within(stats.moves14Days, 0, 1000),
  'medals14Days': <String>[
    for (final String m in stats.medals14Days.take(20)) ?_cut(m, 60),
  ],
  'nextMedals': <Map<String, Object?>>[
    for (final MedalProgress m in stats.nextMedals.take(2))
      <String, Object?>{
        'id': _cut(m.rule.id, 60),
        'title': _cut(m.rule.title, 60),
        'progress': _cut(_progressWords(m), 60),
      },
  ],
};

String _progressWords(MedalProgress m) {
  String n(num v) => v is int || v == v.roundToDouble()
      ? '${v.round()}'
      : v.toStringAsFixed(1);
  return '${n(m.have)} of ${n(m.need)} ${m.unit}'.trim();
}

IntakeSection _sectionOf(String id) =>
    IntakeSection.values
        .where((IntakeSection s) => id.startsWith('${s.name}.'))
        .firstOrNull ??
    IntakeSection.now;

/// A ledger entry's status when the engine's reading is not to hand.
String _status(LedgerEntry e, List<SessionLog> logs) {
  if (e.skip == SkipKind.excused) return 'excused';
  final String ref = '${e.ref}';
  for (final SessionLog l in logs) {
    if (l.ref == ref) {
      if (l.outcome == SessionOutcome.done) return 'kept';
      if (l.outcome == SessionOutcome.partial) return 'partial';
    }
  }
  if (logs.any(
    (SessionLog l) => l.makesUp == ref && l.outcome != SessionOutcome.skipped,
  )) {
    return 'madeUp';
  }
  if (e.writtenOffAt != null) return 'writtenOff';
  return 'owed';
}
