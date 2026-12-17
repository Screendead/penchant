// The one thing that leaves the device for a coach turn
// (docs/fitness/coach-contract.md, "What is sent"). functions/coach_talk.js
// refuses any key not listed there, and test/train_coach_turn_test.dart pins
// the keys at every level. Never sent: the uid, the email, Firestore ids,
// readiness reasons, urges, check-ins or day notes.

import 'dart:typed_data';

import 'package:tracker/data/day.dart';
import 'package:tracker/data/usage_series.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/coach_mood.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart'
    show intakeQuestion, weekdayChoices;
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart' show SessionRef;
import 'package:tracker/train/coach/food_request.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart' show GuideItem;
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_actions.dart' show planForKey;

const int requestVersion = 1;

/// What this build reads beyond the first contract, so the server sends
/// newer shapes only to a build that takes them.
const List<String> requestCaps = <String>[
  'train2',
  'train3',
  'train4',
  'train5',
  'train6',
  'train7',
  'train8',
  'train9',
  'train10',
  'train11',
];
const int logDays = 28;
const int chatTurns = 20;

const List<String> _months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Monday": a weekday as the coach's words and the chat give it.
String weekdayName(DateTime d) => weekdayChoices[d.weekday - 1];

/// "9 December".
String dateWords(DateTime d) => '${d.day} ${_months[d.month - 1]}';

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

// A message's words, its photos named by the ids the coach knows them by.
String? _chatText(CoachMessage m, List<AlbumPhoto> album) {
  if (m.photos.isEmpty) return coachText(m.text, 1000, lines: true);
  final List<String> ids = <String>[
    for (final AlbumPhoto p in album)
      if (m.photos.contains(p.doc)) p.id,
  ];
  final int gone = m.photos.length - ids.length;
  final String sent =
      '[Photos: ${<String>[...ids, if (gone > 0) '$gone no longer kept'].join(', ')}]';
  final String? text = coachText(m.text, 1000 - sent.length - 1, lines: true);
  return text == null ? sent : '$text\n$sent';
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
    this.bodyKg = const <DateTime, double>{},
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

  /// Each week's mean body mass, by its Monday: [bodyKgWeeks] weeks to this
  /// one, a week with no weighing left out.
  final Map<DateTime, double> bodyKg;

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

  /// [words] is the Health wording the person last agreed to: the daily
  /// series go from [coachHealthSeriesWords], the weight trend from
  /// [coachHealthDetailWords].
  Map<String, Object?> toJson({int words = coachHealthWords}) =>
      <String, Object?>{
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
        if (words >= coachHealthSeriesWords) ...<String, Object?>{
          'steps': _series(steps),
          'workoutMinutes': _series(workoutMinutes),
        },
        if (words >= coachHealthDetailWords)
          'bodyKg': <Map<String, Object?>>[
            for (final DateTime w
                in (bodyKg.keys.toList()..sort()).reversed
                    .take(bodyKgWeeks)
                    .toList()
                    .reversed)
              if (bodyKg[w] case final double kg when kg >= 20 && kg <= 400)
                <String, Object?>{
                  'weekStart': dayKey(w),
                  'meanKg': double.parse(kg.toStringAsFixed(1)),
                },
          ],
      };
}

/// The weeks of body mass the coach is shown.
const int bodyKgWeeks = 12;

/// The days ahead whose busy times the coach is shown.
const int busyDays = 14;
const int maxBusySpans = 150;

typedef BusySpan = ({DateTime start, DateTime end});

/// [events]' times from [now] to [busyDays] days ahead as busy spans: clipped
/// to that window, overlapping or touching ones joined, nothing else of an
/// event kept.
List<BusySpan> busySpans(Iterable<BusySpan> events, DateTime now) {
  final DateTime end = addDays(startOfDay(now), busyDays + 1);
  final List<BusySpan> clipped = <BusySpan>[
    for (final BusySpan e in events)
      if (e.end.isAfter(now) && e.start.isBefore(end) && e.end.isAfter(e.start))
        (
          start: e.start.isBefore(now) ? now : e.start,
          end: e.end.isAfter(end) ? end : e.end,
        ),
  ]..sort((BusySpan a, BusySpan b) => a.start.compareTo(b.start));
  final List<BusySpan> joined = <BusySpan>[];
  for (final BusySpan e in clipped) {
    if (joined.isNotEmpty && !e.start.isAfter(joined.last.end)) {
      final BusySpan last = joined.removeLast();
      joined.add((
        start: last.start,
        end: e.end.isAfter(last.end) ? e.end : last.end,
      ));
    } else {
      joined.add(e);
    }
  }
  return joined.take(maxBusySpans).toList();
}

String _stamp(DateTime t) => '${dayKey(t)}T${_hhmm(t)}';

/// The Insights outcomes the coach may hear of: sleep, heart and training.
/// Every one but `trainMissed` is read from Health.
const List<String> coachFindingOutcomes = <String>[
  'sleepAsleep',
  'sleepInBed',
  'sleepAwake',
  'sleepCore',
  'sleepDeep',
  'sleepREM',
  'heartRateVariabilitySDNN',
  'restingHeartRate',
  'sleepingHeartRate',
  'workoutMinutes',
  'trainMissed',
];

/// One Insights finding as the coach reads it: what the page says, with its
/// size and how sure it is. Never an entry, a day or an id.
class CoachFinding {
  const CoachFinding({
    required this.habit,
    required this.outcome,
    required this.kind,
    required this.lagDays,
    required this.effect,
    required this.low,
    required this.high,
    required this.unit,
    required this.days,
    required this.pValue,
    required this.statement,
  });

  final String habit;

  /// One of [coachFindingOutcomes].
  final String outcome;
  final String kind;
  final int lagDays;

  /// In [unit], with its 95% interval [low] to [high].
  final double effect;
  final double low;
  final double high;
  final String unit;
  final int days;
  final double pValue;

  /// Insights' own sentence for it.
  final String statement;

  /// Whether it rests on Health, so goes only while Health is shared too.
  bool get fromHealth => outcome != 'trainMissed';

  static num _r(double v) {
    final double c = v.clamp(-100000, 100000).toDouble();
    final double r = (c * 100).round() / 100;
    return r == r.roundToDouble() ? r.round() : r;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'habit': coachText(habit, 60),
    'outcome': outcome,
    'kind': kind,
    'lagDays': lagDays.clamp(0, 7),
    'effect': _r(effect),
    'low': _r(low),
    'high': _r(high),
    'unit': coachText(unit, 30),
    'days': days.clamp(0, 100000),
    'pValue': double.parse(pValue.clamp(0, 1).toStringAsPrecision(2)),
    'statement': coachText(statement, 300),
  };
}

/// The block and every re-test result, as the coach reads them. A re-test is
/// placed when a session titled as it sits on its day in [upcoming].
Map<String, Object?> coachBlockJson(
  CoachState state,
  List<ScheduledSession> upcoming,
  DateTime today,
) {
  final TrainingBlock? b = state.block;
  return <String, Object?>{
    if (b != null) ...<String, Object?>{
      'start': dayKey(b.start),
      'weeks': b.weeks,
      'week': b.weekOf(today),
      'goal': coachText(b.goal, 200),
      'phases': <Map<String, Object?>>[
        for (final BlockPhase p in b.phases)
          <String, Object?>{
            'weeks': p.weeks,
            'name': coachText(p.name, 40),
            'focus': coachText(p.focus, 200),
          },
      ],
      'retests': <Map<String, Object?>>[
        for (final Retest t in b.retests)
          <String, Object?>{
            'id': t.id,
            'day': dayKey(t.day),
            'title': coachText(t.title, 40),
            'measure': t.measure.name,
            'placed': upcoming.any(
              (ScheduledSession s) =>
                  startOfDay(s.at) == t.day &&
                  s.plan.title.trim().toLowerCase() ==
                      t.title.trim().toLowerCase(),
            ),
            if (state.retestResults
                    .where((RetestResult r) => r.retest == t.id)
                    .firstOrNull
                case final RetestResult r)
              'result': r.value,
          },
      ],
    },
    'results': <Map<String, Object?>>[
      for (final RetestResult r
          in state.retestResults.reversed.take(30).toList().reversed)
        <String, Object?>{
          'title': coachText(r.title, 40),
          'measure': r.measure.name,
          'day': dayKey(r.day),
          'value': r.value,
        },
    ],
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

/// [live] as it may leave the device: its heart rate, and a breach whose
/// measured value is one, only with [heart].
Map<String, Object?>? _liveShared(
  Map<String, Object?>? live, {
  required bool heart,
}) {
  if (live == null || heart) return live;
  final bool heartBreach =
      BreachKind.read(mapIn(live['breach'])['kind'])?.heart ?? true;
  return <String, Object?>{
    for (final MapEntry<String, Object?> e in live.entries)
      if (e.key != 'hr' && (e.key != 'breach' || !heartBreach)) e.key: e.value,
  };
}

Map<String, Object?>? _specJson(SessionPlan plan) =>
    snapshotOf(plan)?.spec.toJson();

/// Everything the coach is sent for one turn. [upcoming] is the plan for
/// today and the 13 days after it, refs set; [chat] is oldest first.
/// [questions] are the intake bank's and the coach's questions by id, for
/// their wording. [health] goes only while the profile shares Health, and its
/// day-by-day series only once the person agreed to words naming them;
/// [habits] only while the coach state shares habits, [mood] only while it
/// shares mood under the words naming it. [live] is the session
/// under way as `liveJson` gives it: its heart rate, and a heart-rate
/// breach, go only while Health is shared under the words that name them.
/// A null [profile] is a person who never set Train up: `profile`, `plan`
/// and `block` are left out, and Health is not shared.
Map<String, Object?> coachTurnRequest({
  required List<CoachTrigger> triggers,
  required DateTime now,
  required TrainingProfile? profile,
  required CoachState state,
  required List<ScheduledSession> upcoming,
  required Readiness readiness,
  required List<SessionLog> logs,
  required List<CoachMessage> chat,
  required List<ActionOutcome> outcomes,
  required CoachMenu menu,
  required List<GuideItem> mealGuide,
  Map<String, IntakeQuestion> questions = const <String, IntakeQuestion>{},
  int? week,
  int? weeks,
  bool lighterWeek = false,
  CoachTrigger? retryOf,
  String? text,
  CheckInTopic? checkInTopic,
  CoachHealthShare? health,
  List<CoachHabitShare>? habits,
  List<CoachFinding>? findings,
  List<BusySpan>? busy,
  List<CoachMoodDay>? mood,
  CoachStats? stats,
  Map<SessionRef, EntryStatus>? statuses,
  List<CommitmentView>? commitments,
  Map<String, Object?>? live,
  List<LoggedMeal>? meals,
  List<(AlbumPhoto, Uint8List)> photos = const <(AlbumPhoto, Uint8List)>[],
  double? bodyKg,
  Map<String, Object?>? body,
  Map<String, Object?>? kitchen,
  Map<String, Object?>? household,
  List<Object?>? dependents,
  Map<String, Object?>? spend,
}) {
  final DateTime today = startOfDay(now);
  final DateTime monday = mondayOf(today);
  final Map<String, IntakeQuestion> asked = <String, IntakeQuestion>{
    ...questions,
    for (final IntakeQuestion q in state.intake.coachQuestions) q.id: q,
  };
  final Set<String> stale = state.intake.staleIds;
  final DateTime logsFrom = addDays(today, -logDays);
  final bool seesHealth = profile?.coachSeesHealth ?? false;
  final int healthSeen = profile?.coachHealthSeen ?? 0;
  final bool heart = seesHealth && healthSeen >= coachHealthDetailWords;
  final bool liveHeart = seesHealth && healthSeen >= coachHealthLiveWords;
  final int? age = profile == null ? null : now.year - profile.birthYear;
  return <String, Object?>{
    'v': requestVersion,
    'caps': requestCaps,
    'triggers': <String>[for (final CoachTrigger t in triggers) t.name],
    'retryOf': ?retryOf?.name,
    'text': ?coachText(text, maxPersonMessage, lines: true),
    'checkInTopic': ?checkInTopic?.name,
    'now': <String, Object?>{
      'date': dayKey(today),
      'weekday': weekdayName(today),
      'time': _hhmm(now),
    },
    if (profile != null)
      'profile': <String, Object?>{
        'age': age!.clamp(10, 110),
        if (bodyKg ?? profile.bodyKg case final double kg
            when kg >= 20 && kg <= 400)
          'bodyKg': double.parse(kg.toStringAsFixed(1)),
        if (profile.restingHr case final int hr when hr >= 20 && hr <= 150)
          'restingHr': hr,
        'weekdays': <String>[
          for (final int d in profile.weekdays.toList()..sort())
            weekdayChoices[d - 1],
        ],
        'time':
            '${_two(profile.trainAtMinute ~/ 60)}:${_two(profile.trainAtMinute % 60)}',
        'kit': <String>[for (final Equipment e in profile.equipment) e.name],
        'cardio': profile.cardio.name,
        'week': ?week,
        'weeks': ?weeks,
        'loads': ?coachLoads(profile.kit)?.toJson(),
      },
    'intake': <String, Object?>{
      'answers': <Map<String, Object?>>[
        for (final MapEntry<String, IntakeAnswer> e
            in state.intake.answers.entries)
          // An answer whose question no longer applies (a cycle answered
          // before a change of sex) stays on the device.
          if (intakeQuestion(e.key)?.asks(state.intake, age: age) ?? true)
            if (asked[e.key] case final IntakeQuestion? q)
              <String, Object?>{
                'id': e.key,
                'section': (q?.section ?? _sectionOf(e.key)).name,
                'q': ?coachText(q?.text, 200),
                if (e.value.skipped)
                  'skipped': true
                else
                  'a': coachText(_answerText(e.value), 1000, lines: true),
                'at': dayKey(e.value.at),
                if (stale.contains(e.key)) 'stale': true,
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
    if (profile != null)
      'plan': <String, Object?>{
        'lighterWeek': lighterWeek,
        'runsPlan': state.runsPlan,
        'readiness': readiness.level.name,
        'weekStarts': <String>[dayKey(monday), dayKey(addDays(monday, 7))],
        'authored': <String, Object?>{
          'thisWeek': state.weeks.any(
            (AuthoredWeek w) => w.weekStart == monday,
          ),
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
    // A movement snack's log is left out: the server names a log by its day
    // when it has no ref, reads the kind of none, and takes a day's last
    // listed log for the session just done, so a snack would read as the
    // day's session.
    'logs': <Map<String, Object?>>[
      for (final SessionLog l
          in logs
              .where(
                (SessionLog l) =>
                    !l.isSnack && !l.plannedFor.isBefore(logsFrom),
              )
              .take(60))
        <String, Object?>{
          'ref': ?l.ref,
          'day': dayKey(l.plannedFor),
          'title': _cut(
            l.served?.spec.title ??
                (profile == null
                    ? null
                    : planForKey(l.sessionKey, profile)?.title) ??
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
          if (heart) 'heart': ?_heartJson(l.heart),
          if (l.feedback case final SessionFeedback f when !f.isEmpty)
            'feedback': f.toRequest(),
          if (l.breaches.isNotEmpty)
            'breaches': <Map<String, Object?>>[
              for (final BreachRecord b in l.breaches.take(maxLogBreaches))
                b.toJson(value: liveHeart || !b.kind.heart),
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
      'items': <Map<String, Object?>>[
        for (final GuideItem i in mealGuide.take(10))
          <String, Object?>{
            for (final MapEntry<String, Object?> e in i.toJson().entries)
              if (_cut(e.value as String?, 300) case final String v) e.key: v,
          },
      ],
    },
    'chat': <Map<String, Object?>>[
      for (final CoachMessage m
          in chat
              .where((CoachMessage m) => m.text != null || m.photos.isNotEmpty)
              .toList()
              .reversed
              .take(chatTurns)
              .toList()
              .reversed)
        <String, Object?>{
          'role': m.role.name,
          'at': '${dayKey(m.at)} ${_hhmm(m.at)}',
          'text': _chatText(m, state.album),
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
          // It names the habit, which only sharing lets the coach see.
          if (o.type != 'log_habit' || state.seesHabits)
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
    'body': ?body,
    'kitchen': ?kitchen,
    'household': ?household,
    if (dependents != null && dependents.isNotEmpty) 'dependents': dependents,
    'spend': ?spend,
    if (seesHealth && health != null)
      'health': health.toJson(words: healthSeen),
    if (heart) 'workouts': _workouts(state, logs, today),
    if (state.seesHabits && habits != null)
      'habits': <Map<String, Object?>>[
        for (final CoachHabitShare h in habits.take(20)) h.toJson(),
      ],
    if (state.seesHabits &&
        state.habitsWords >= coachHabitsWords &&
        findings != null)
      'findings': <Map<String, Object?>>[
        for (final CoachFinding f
            in findings
                .where(
                  (CoachFinding f) =>
                      coachFindingOutcomes.contains(f.outcome) &&
                      (!f.fromHealth || seesHealth),
                )
                .take(12))
          f.toJson(),
      ],
    if (state.seesCalendar && busy != null)
      'calendar': <String, Object?>{
        'busy': <Map<String, Object?>>[
          for (final BusySpan b in busySpans(busy, now))
            <String, Object?>{'start': _stamp(b.start), 'end': _stamp(b.end)},
        ],
      },
    if (state.seesMood && state.moodWords >= coachMoodWords && mood != null)
      'mood': <String, Object?>{
        'days': <Map<String, Object?>>[
          for (final CoachMoodDay d in mood.take(moodDays)) d.toJson(),
        ],
      },
    if (profile != null &&
        (state.block != null || state.retestResults.isNotEmpty))
      'block': coachBlockJson(state, upcoming, today),
    'live': ?_liveShared(live, heart: liveHeart),
    if (meals != null)
      'food': foodRequest(
        state,
        meals,
        now,
        spoke: chat
            .where((CoachMessage m) => m.role == MessageRole.coach)
            .lastOrNull
            ?.at,
      ),
    if (state.album.isNotEmpty) 'album': albumRequest(state.album),
    if (photos.isNotEmpty)
      'photos': <Map<String, Object?>>[
        for (final (AlbumPhoto p, Uint8List jpeg) in photos)
          photoRequest(p, jpeg),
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

// A session's heart rate as `coach_talk.js` accepts it: minutes against the
// steps' targets only when the session had one.
Map<String, Object?>? _heartJson(SessionHeart? h) => h == null
    ? null
    : <String, Object?>{
        'minutes': h.minutes,
        'avgBpm': h.avgBpm,
        'maxBpm': h.maxBpm,
        if (h.targeted > 0) ...<String, Object?>{
          'belowMin': h.below,
          'inMin': h.within,
          'aboveMin': h.above,
        },
      };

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
  if (e.miss == MissCost.none && e.skip != SkipKind.owed) return 'missed';
  return 'owed';
}
