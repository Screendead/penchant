// Train's coach (docs/architecture/training.md): on a tap, a short note on
// the last fortnight, or a few sentences answering one question, from Claude
// through the `coachTrain` callable (functions/coach.js). This file builds the
// one request, runs the server's checks again on the answer, and keeps the
// last note as a sealed device file. The engine stays the authority: nothing
// here changes the plan.

import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/firebase_init.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/train_setup.dart' show cardioWord;

// ---------------------------------------------------------------------------
// The shared checks: the same lists and rules as functions/coach.js, both
// run over functions/coach_fixture.json.

/// Evidence §1.4's warning signs as people write them (RED_FLAG_TERMS).
const List<String> coachRedFlagTerms = <String>[
  'chest pain*',
  'pain in my chest',
  'pains in my chest',
  'chest hurt*',
  'chest tight*',
  'tight chest',
  'tightness in my chest',
  'chest pressure',
  'pressure in my chest',
  'palpitat*',
  'heart flutter*',
  'fluttering heart',
  'irregular heart*',
  'irregular pulse',
  'heart skip*',
  'skipped beat*',
  'missed beat*',
  'fainted',
  'fainting',
  'feel faint',
  'felt faint',
  'feeling faint',
  'near faint*',
  'nearly fainted',
  'almost fainted',
  'nearly passed out',
  'almost passed out',
  'passed out',
  'pass out',
  'blacked out',
  'black out',
  'blackout',
  'light headed',
  'lightheaded*',
  'dizzy',
  'dizziness',
  'short of breath',
  'shortness of breath',
  'breathlessness',
  'unusually breathless',
  'unusual breathless*',
  "couldn't breathe",
  'could not breathe',
  "can't breathe",
  'cannot breathe',
  'struggling to breathe',
  'struggled to breathe',
  "couldn't catch my breath",
  'could not catch my breath',
  "can't catch my breath",
  'heart attack',
  'angina',
  'arrhythmi*',
];

/// A promise of results, a diagnosis or a medicine (DENIED_TERMS).
const List<String> coachDeniedTerms = <String>[
  'guarantee*',
  'promise*',
  'muscle memory',
  'regain*',
  'bounce back',
  'in no time',
  'back to your old',
  'back to where you were',
  'diagnos*',
  'tendinitis',
  'tendonitis',
  'tendinopathy',
  'meniscus',
  'ligament*',
  'cartilage',
  'arthritis',
  'bursitis',
  'sprain*',
  'torn',
  'ibuprofen',
  'paracetamol',
  'acetaminophen',
  'aspirin',
  'naproxen',
  'nsaid*',
  'painkiller*',
  'pain killer*',
  'anti inflammator*',
  'medication*',
  'medicine*',
  'pill',
  'pills',
  'tablet*',
  'prescri*',
  'steroid*',
];

/// Activities and exercises outside the programme (OFF_MENU_TERMS).
const List<String> coachOffMenuTerms = <String>[
  'swim*',
  'yoga',
  'pilates',
  'tennis',
  'football',
  'soccer',
  'basketball',
  'squash',
  'badminton',
  'boxing',
  'martial art*',
  'rock climbing',
  'bouldering',
  'crossfit',
  'hiit',
  'spin class*',
  'zumba',
  'dance class*',
  'aerobics',
  'skipping rope',
  'jump rope',
  'jumping jack*',
  'burpee*',
  'box jump*',
  'plyometric*',
  'bench press*',
  'barbell*',
  'leg press*',
  'leg extension*',
  'deadlift*',
  'dips',
  'crunches',
  'sit ups',
  'situps',
  'kettlebell clean*',
  'snatch*',
];

/// Numbers the reply may not write in words unless the request did
/// (NUMBER_WORDS).
const List<String> coachNumberWords = <String>[
  'zero',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
  'thirteen',
  'fourteen',
  'fifteen',
  'sixteen',
  'seventeen',
  'eighteen',
  'nineteen',
  'twenty',
  'thirty',
  'forty',
  'fifty',
  'sixty',
  'seventy',
  'eighty',
  'ninety',
  'hundred',
  'thousand',
  'dozen',
  'quarter',
  'twice',
  'thrice',
  'double',
  'triple',
];

/// Lower case, curly apostrophes straight, hyphens and dashes as spaces,
/// runs of space as one.
String coachNormalise(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[‘’ʼ`]'), "'")
    .replaceAll(RegExp('[-‐‑‒–—]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ');

final Map<String, RegExp> _patterns = <String, RegExp>{};

RegExp _termPattern(String term) {
  final bool open = term.endsWith('*');
  final String body = RegExp.escape(
    coachNormalise(open ? term.substring(0, term.length - 1) : term),
  );
  return RegExp('(?<![a-z])$body${open ? '' : '(?![a-z])'}');
}

/// The first of [terms] found in [text], or null. A trailing '*' matches any
/// ending.
/// A refusal to promise ("I can't promise") is not a promise
/// (DECLINED_PROMISE in functions/coach.js).
final RegExp _declinedPromise = RegExp(
  r"(?:can't|cant|cannot|can not|won't|will not|don't|do not|never) promise|no promises?",
);

/// "Don't double up" on a missed session is advice, not a figure
/// (DOUBLE_UP in functions/coach.js).
final RegExp _doubleUp = RegExp('doubl(?:e|ing) up');

/// Whether [x] names [term], or the first word of a term of several words
/// ("bench" for "bench press*"), as namedIn in functions/coach.js.
bool _namedIn(String x, String term) {
  final String first = term.split(' ').first;
  return firstCoachTerm(x, <String>[term]) != null ||
      (first != term && firstCoachTerm(x, <String>[first]) != null);
}

String? firstCoachTerm(String text, List<String> terms) {
  final String n = coachNormalise(text);
  for (final String term in terms) {
    if ((_patterns[term] ??= _termPattern(term)).hasMatch(n)) return term;
  }
  return null;
}

/// Whether [request] names a warning sign: the question, a note, or a
/// check-in that recorded one (redFlagIn). Such a request is never sent.
bool coachRedFlagIn(Map<String, Object?> request) {
  if (request['question'] case final String q
      when firstCoachTerm(q, coachRedFlagTerms) != null) {
    return true;
  }
  for (final Map<String, Object?> log in _maps(request['logs'])) {
    if (log['after'] == 'warningSign' || log['nextDay'] == 'warningSign') {
      return true;
    }
    if (log['note'] case final String note
        when firstCoachTerm(note, coachRedFlagTerms) != null) {
      return true;
    }
  }
  return false;
}

List<Map<String, Object?>> _maps(Object? value) => <Map<String, Object?>>[
  if (value is List)
    for (final Object? v in value)
      if (v is Map<String, Object?>) v,
];

void _strings(Object? value, List<String> out) {
  if (value is String) {
    out.add(value);
  } else if (value is List) {
    for (final Object? v in value) {
      _strings(v, out);
    }
  } else if (value is Map) {
    for (final Object? v in value.values) {
      _strings(v, out);
    }
  }
}

final RegExp _numeral = RegExp(r'\d+(?:[.:]\d+)*');
final RegExp _nonAsciiNumeral = RegExp(r'[^\P{N}0-9]', unicode: true);
final RegExp _control = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);
final RegExp _numberWord = RegExp(
  '(?<![a-z])(?:${coachNumberWords.join('|')})(?![a-z])',
);

List<String> _menuNames(Map<String, Object?> request) {
  final Object? menu = request['menu'];
  final List<String> out = <String>[];
  if (menu is Map) {
    _strings(menu['exercises'], out);
    _strings(menu['cardio'], out);
  }
  return out..sort((String a, String b) => b.length.compareTo(a.length));
}

/// Why [text] cannot be shown for [request], or `ok`: the rules of
/// `checkText` in functions/coach.js.
String checkCoachText(String text, Map<String, Object?> request) {
  if (_nonAsciiNumeral.hasMatch(text)) return 'number';
  final List<String> sent = <String>[];
  _strings(request, sent);
  final Set<String> numerals = <String>{
    for (final String s in sent)
      for (final Match m in _numeral.allMatches(s)) m[0]!,
  };
  for (final Match m in _numeral.allMatches(text)) {
    if (!numerals.contains(m[0])) return 'number';
  }
  final Set<String> words = <String>{
    for (final String s in sent)
      for (final Match m in _numberWord.allMatches(coachNormalise(s))) m[0]!,
  };
  for (final Match m in _numberWord.allMatches(
    coachNormalise(text).replaceAll(_doubleUp, ' '),
  )) {
    if (!words.contains(m[0])) return 'number_word';
  }
  final String? denied = firstCoachTerm(
    coachNormalise(text).replaceAll(_declinedPromise, ' '),
    coachDeniedTerms,
  );
  if (denied != null) return 'denied:$denied';
  String rest = coachNormalise(text);
  for (final String name in _menuNames(request)) {
    rest = rest.replaceAll(
      RegExp(
        '(?<![a-z])${RegExp.escape(coachNormalise(name))}(?:e?s)?(?![a-z])',
      ),
      ' ',
    );
  }
  final Object? menu = request['menu'];
  final List<String> onMenu = <String>[];
  if (menu is Map) _strings(menu['exercises'], onMenu);
  final String? offMenu = firstCoachTerm(rest, <String>[
    for (final String t in <String>[
      ...coachOffMenuTerms,
      for (final String e in programmeExercises()..sort())
        if (!onMenu.contains(e)) ...<String>[e, '${e}s'],
    ])
      if (!sent.any((String x) => _namedIn(x, t))) t,
  ]);
  if (offMenu != null) return 'off_menu:$offMenu';
  return 'ok';
}

const List<String> _weekFields = <String>['wentWell', 'watch', 'focus', 'meal'];

/// Why [reply] (the model's JSON) cannot be shown, or `ok`; `stop` when the
/// model saw a warning sign. The rules of `checkReply` in functions/coach.js.
String checkCoachReply(Object? reply, Map<String, Object?> request) {
  if (reply is! Map || reply['stop'] is! bool) return 'shape';
  if (reply['stop'] == true) return 'stop';
  final bool week = request['mode'] == 'week';
  for (final String key in week ? _weekFields : const <String>['answer']) {
    final Object? value = reply[key];
    if (value is! String) return 'shape';
    final int max = key == 'answer' ? 800 : 400;
    final String trimmed = value.trim();
    if (trimmed.isEmpty ? key != 'meal' : trimmed.length > max) {
      return 'length';
    }
    if (_control.hasMatch(value.replaceAll('\n', ''))) return 'shape';
    final String why = checkCoachText(value, request);
    if (why != 'ok') return why;
  }
  if (!week) {
    final Object? swap = reply['swapTo'];
    if (swap is! String) return 'shape';
    if (swap.isNotEmpty && !_menuNames(request).contains(swap)) return 'swap';
  }
  return 'ok';
}

// ---------------------------------------------------------------------------
// The request.

enum CoachMode { week, ask }

/// The most a question may be.
const int coachQuestionMax = 300;
const int _noteMax = 500;
const int _stepMax = 160;
const int _logDays = 14;
const int _maxLogs = 30;

/// What Health says while the person shares it with the coach: weekly means
/// (this week is the last 7 days) and the Watch's VO2max as 4-week medians,
/// never a single reading (evidence §8).
@immutable
class CoachHealth {
  const CoachHealth({
    this.hrvMs,
    this.hrvMsLastWeek,
    this.restingHr,
    this.restingHrLastWeek,
    this.sleepHours,
    this.sleepHoursLastWeek,
    this.vo2Max,
    this.vo2MaxBefore,
  });

  final double? hrvMs;
  final double? hrvMsLastWeek;
  final double? restingHr;
  final double? restingHrLastWeek;
  final double? sleepHours;
  final double? sleepHoursLastWeek;
  final double? vo2Max;
  final double? vo2MaxBefore;

  static String? _whole(double? v) =>
      v == null || !v.isFinite || v < 0 || v >= 10000 ? null : '${v.round()}';

  static String? _tenth(double? v) {
    if (v == null || !v.isFinite || v < 0 || v >= 10000) return null;
    final String s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'hrvMs': <String, Object?>{
      'thisWeek': _whole(hrvMs),
      'lastWeek': _whole(hrvMsLastWeek),
    },
    'restingHr': <String, Object?>{
      'thisWeek': _whole(restingHr),
      'lastWeek': _whole(restingHrLastWeek),
    },
    'sleepHours': <String, Object?>{
      'thisWeek': _tenth(sleepHours),
      'lastWeek': _tenth(sleepHoursLastWeek),
    },
    'vo2Max': <String, Object?>{
      'last4Weeks': _tenth(vo2Max),
      'previous4Weeks': _tenth(vo2MaxBefore),
    },
  };
}

/// [daily] values of each metric by local day, made into the coach's
/// summary for [today].
CoachHealth coachHealthFrom(
  Map<HealthMetric, Map<DateTime, double>> daily,
  DateTime today,
) {
  List<double> span(HealthMetric m, int fromBack, int toBack) => <double>[
    for (int d = fromBack; d >= toBack; d--)
      ?daily[m]?[startOfDay(addDays(today, -d))],
  ];
  double? mean(List<double> v) =>
      v.isEmpty ? null : v.reduce((double a, double b) => a + b) / v.length;
  double? median(List<double> v) {
    if (v.isEmpty) return null;
    final List<double> s = <double>[...v]..sort();
    final int mid = s.length ~/ 2;
    return s.length.isOdd ? s[mid] : (s[mid - 1] + s[mid]) / 2;
  }

  double? hours(double? minutes) => minutes == null ? null : minutes / 60;
  const HealthMetric hrv = HealthMetric.heartRateVariabilitySDNN;
  const HealthMetric rhr = HealthMetric.restingHeartRate;
  const HealthMetric sleep = HealthMetric.sleepAsleep;
  const HealthMetric vo2 = HealthMetric.vo2Max;
  return CoachHealth(
    hrvMs: mean(span(hrv, 6, 0)),
    hrvMsLastWeek: mean(span(hrv, 13, 7)),
    restingHr: mean(span(rhr, 6, 0)),
    restingHrLastWeek: mean(span(rhr, 13, 7)),
    sleepHours: hours(mean(span(sleep, 6, 0))),
    sleepHoursLastWeek: hours(mean(span(sleep, 13, 7))),
    vo2Max: median(span(vo2, 27, 0)),
    vo2MaxBefore: median(span(vo2, 55, 28)),
  );
}

const List<String> _weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _range(double low, double high, {double scale = 1}) {
  String n(double v) {
    final double x = v * scale;
    return x == x.roundToDouble() ? '${x.round()}' : x.toStringAsFixed(1);
  }

  return low == high ? n(low) : '${n(low)}–${n(high)}';
}

String? _targetWords(Target t) => switch (t.type) {
  TargetType.hrPctMax =>
    '${_range(t.low, t.high, scale: 100)} % of max heart rate',
  TargetType.rpe => 'effort ${_range(t.low, t.high)} of 20',
  TargetType.rir => '${_range(t.low, t.high)} reps in reserve',
  TargetType.none => null,
};

String _blockWords(Block b) {
  final Duration? d = b.duration;
  final int? rest = b.restSeconds;
  return <String>[
    <String>[
      b.name,
      if (b.reps case final String reps when reps.endsWith('each side'))
        'each side',
      if (d != null)
        d.inSeconds % 60 == 0 ? '${d.inMinutes} min' : '${d.inSeconds} s',
    ].join(' '),
    ?_targetWords(b.target),
    if (rest != null)
      rest % 60 == 0 ? 'rest ${rest ~/ 60} min' : 'rest $rest s',
  ].join(' · ');
}

// At most [_stepMax], cut at a whole part.
String _fit(String step) {
  String s = step;
  while (s.length > _stepMax) {
    final int cut = s.lastIndexOf(RegExp('[·;]'));
    if (cut <= 0) return s.substring(0, _stepMax);
    s = s.substring(0, cut).trimRight();
  }
  return s;
}

/// A session's steps as the coach reads them: one line a block, a repeated
/// group as "4 rounds: …", targets in words, never in bpm.
List<String> coachSteps(SessionPlan plan) => <String>[
  for (final Block b in plan.warmup) _fit(_blockWords(b)),
  for (final BlockGroup g in plan.groups)
    if (g.iterations > 1)
      _fit('${g.iterations} rounds: ${g.blocks.map(_blockWords).join('; ')}')
    else
      for (final Block b in g.blocks) _fit(_blockWords(b)),
  for (final Block b in plan.cooldown) _fit(_blockWords(b)),
].take(14).toList();

String _dayWord(DateTime at, DateTime today) =>
    switch (daysBetween(today, at)) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => _weekdays[at.weekday - 1],
    };

final RegExp _lineControl = RegExp(
  r'[\p{Cf}\x00-\x08\x0B-\x1F\x7F]',
  unicode: true,
);

String? _cleanNote(String? note) {
  if (note == null) return null;
  final String n = note.replaceAll('\t', ' ').replaceAll(_lineControl, '');
  final String t = n.trim();
  if (t.isEmpty) return null;
  return t.length <= _noteMax ? t : t.substring(0, _noteMax).trimRight();
}

String? _felt(Felt? f, {required bool after}) => switch (f) {
  null => null,
  // Straight after, a stored worse is a warning sign (plan.dart's table).
  Felt.worse when after => 'warningSign',
  final Felt f => f.name,
};

/// The one request the coach is sent. What it holds is all that leaves the
/// device: the plan as served (track, week, lighter week, readiness as a
/// word, the coming sessions' titles, minutes and steps), the last 14 days'
/// logs (outcome, effort, both check-ins, the person's note), the meal
/// guide's lines, the menu of substitutions their kit allows, the question,
/// and [health] only while [TrainingProfile.coachSeesHealth] is on. Never the
/// readiness reasons, the body weight, birth year, resting heart rate, a bpm,
/// an id or a date.
Map<String, Object?> coachRequest({
  required CoachMode mode,
  required TrainingProfile profile,
  required TrainState state,
  required List<ScheduledSession> upcoming,
  required List<SessionLog> logs,
  required Readiness readiness,
  required DateTime now,
  CoachHealth? health,
  String? question,
}) {
  final DateTime today = startOfDay(now);
  final List<ScheduledSession> coming = <ScheduledSession>[
    for (final ScheduledSession s in upcoming)
      if (s.plan.kind != SessionKind.snack && daysBetween(today, s.at) >= 0) s,
  ].take(10).toList();
  final bool strengthToday = coming.any(
    (ScheduledSession s) =>
        daysBetween(today, s.at) == 0 && s.plan.kind == SessionKind.strength,
  );
  final List<Map<String, Object?>> logged = <Map<String, Object?>>[];
  for (final SessionLog l in logs) {
    final int ago = daysBetween(l.plannedFor, today);
    if (ago < 0 || ago > _logDays) continue;
    final SessionPlan? plan = planForKey(l.sessionKey, profile);
    if (plan == null) continue;
    logged.add(<String, Object?>{
      'day': _weekdays[l.plannedFor.weekday - 1],
      'daysAgo': '$ago',
      'title': plan.title,
      'kind': plan.kind.name,
      'outcome': l.outcome.name,
      'effort': l.effort == null ? null : '${l.effort}',
      'after': _felt(l.feltAfter, after: true),
      'nextDay': _felt(l.feltNextDay, after: false),
      'note': _cleanNote(l.note),
    });
    if (logged.length == _maxLogs) break;
  }
  logged.sort(
    (Map<String, Object?> a, Map<String, Object?> b) =>
        int.parse(a['daysAgo']! as String) - int.parse(b['daysAgo']! as String),
  );
  return <String, Object?>{
    'mode': mode.name,
    'plan': <String, Object?>{
      'track': state.track.name,
      'week': '${state.week}',
      'weeks': state.track == Track.normal
          ? '${programmeWeeks(Track.normal)}'
          : null,
      'lighterWeek': state.lighterWeek,
      'readiness': readiness.level.name,
      'coming': <Map<String, Object?>>[
        for (final ScheduledSession s in coming)
          <String, Object?>{
            'day': _dayWord(s.at, today),
            'title': s.plan.title,
            'kind': s.plan.kind.name,
            'minutes': '${s.plan.minutes}',
            'steps': coachSteps(s.plan),
          },
      ],
    },
    'logs': logged,
    'meal': nutritionFor(profile, strengthDay: strengthToday).lines,
    'menu': <String, Object?>{
      'exercises': exercisesFor(profile.equipment),
      'cardio': <String>[
        for (final CardioActivity c in CardioActivity.values) cardioWord(c),
      ],
    },
    if (profile.coachSeesHealth && health != null) 'health': health.toJson(),
    if (mode == CoachMode.ask) 'question': question?.trim() ?? '',
  };
}

// ---------------------------------------------------------------------------
// The answer.

/// "This week, from your coach": the note, when it was written and whether
/// Health was in the request.
@immutable
class CoachNote {
  const CoachNote({
    required this.wentWell,
    required this.watch,
    required this.focus,
    required this.writtenAt,
    this.meal,
    this.sawHealth = false,
  });

  final String wentWell;
  final String watch;
  final String focus;
  final String? meal;
  final DateTime writtenAt;
  final bool sawHealth;

  Map<String, Object?> toJson() => <String, Object?>{
    'wentWell': wentWell,
    'watch': watch,
    'focus': focus,
    'meal': ?meal,
    'writtenAt': writtenAt.toUtc().millisecondsSinceEpoch,
    'sawHealth': sawHealth,
  };

  /// Null unless every field reads. Never throws.
  static CoachNote? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? wentWell = json['wentWell'];
    final Object? watch = json['watch'];
    final Object? focus = json['focus'];
    final Object? meal = json['meal'];
    final Object? at = json['writtenAt'];
    if (wentWell is! String || watch is! String || focus is! String) {
      return null;
    }
    if (at is! int || (meal != null && meal is! String)) return null;
    return CoachNote(
      wentWell: wentWell,
      watch: watch,
      focus: focus,
      meal: meal is String && meal.isNotEmpty ? meal : null,
      writtenAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true).toLocal(),
      sawHealth: json['sawHealth'] == true,
    );
  }
}

sealed class CoachAnswer {
  const CoachAnswer();
}

final class CoachWeekAnswer extends CoachAnswer {
  const CoachWeekAnswer(this.note);
  final CoachNote note;
}

final class CoachAskAnswer extends CoachAnswer {
  const CoachAskAnswer(this.text, {this.swapTo});
  final String text;

  /// A menu name, when the answer suggests a swap.
  final String? swapTo;
}

/// A warning sign: the device shows its stop-and-see-a-doctor message.
final class CoachStop extends CoachAnswer {
  const CoachStop();
}

enum CoachFailure { enough, offline, other }

final class CoachFailed extends CoachAnswer {
  const CoachFailed(this.why);
  final CoachFailure why;
}

/// Sends a request and reads the answer. Never throws.
class Coach {
  Coach(this.call);

  /// The `coachTrain` callable; throws as cloud_functions does.
  final Future<Object?> Function(Map<String, Object?> data) call;

  static const Duration timeout = Duration(seconds: 25);

  Future<CoachAnswer> ask(Map<String, Object?> request, DateTime now) async {
    if (coachRedFlagIn(request)) return const CoachStop();
    final Object? answer;
    try {
      answer = await call(request).timeout(timeout);
    } on FirebaseFunctionsException catch (e) {
      return CoachFailed(switch (e.code) {
        'resource-exhausted' => CoachFailure.enough,
        'unavailable' => CoachFailure.offline,
        _ => CoachFailure.other,
      });
    } catch (_) {
      return const CoachFailed(CoachFailure.other);
    }
    return read(answer, request, now);
  }

  /// [answer] as the callable returned it, checked again here.
  static CoachAnswer read(
    Object? answer,
    Map<String, Object?> request,
    DateTime now,
  ) {
    if (answer is! Map) return const CoachFailed(CoachFailure.other);
    final Object? reason = answer['reason'];
    if (reason == 'red_flag' || reason == 'stop') return const CoachStop();
    if (reason != 'ok') return const CoachFailed(CoachFailure.other);
    if (request['mode'] == 'week') {
      final Object? note = answer['note'];
      if (note is! Map) return const CoachFailed(CoachFailure.other);
      final Map<String, Object?> reply = <String, Object?>{
        'stop': false,
        for (final String k in _weekFields) k: note[k],
      };
      if (checkCoachReply(reply, request) != 'ok') {
        return const CoachFailed(CoachFailure.other);
      }
      final String meal = (note['meal']! as String).trim();
      return CoachWeekAnswer(
        CoachNote(
          wentWell: (note['wentWell']! as String).trim(),
          watch: (note['watch']! as String).trim(),
          focus: (note['focus']! as String).trim(),
          meal: meal.isEmpty ? null : meal,
          writtenAt: now,
          sawHealth: request.containsKey('health'),
        ),
      );
    }
    final Map<String, Object?> reply = <String, Object?>{
      'stop': false,
      'answer': answer['answer'],
      'swapTo': answer['swapTo'],
    };
    if (checkCoachReply(reply, request) != 'ok') {
      return const CoachFailed(CoachFailure.other);
    }
    final String swap = reply['swapTo']! as String;
    return CoachAskAnswer(
      (reply['answer']! as String).trim(),
      swapTo: swap.isEmpty ? null : swap,
    );
  }
}

/// Null where the coach cannot work: signed out, an account Claude refuses
/// (a guest or an unverified email), or an emulator build, which must never
/// reach the production function.
final Provider<Coach?> coachProvider = Provider<Coach?>((Ref ref) {
  if (useFirebaseEmulators) return null;
  if (ref.watch(userProvider).value == null) return null;
  if (!ref.watch(claudeAllowedProvider)) return null;
  return Coach(
    (Map<String, Object?> data) =>
        callClaude('coachTrain', Coach.timeout, data),
  );
});

/// The Health summary for a request, read only while the person shares it
/// with the coach; null on macOS, without Health, or with the switch off.
/// Each metric is read alone, so one never asked for (VO2max, for someone
/// who connected Health before it was read) costs only itself.
final coachHealthProvider = FutureProvider.autoDispose<CoachHealth?>((
  ref,
) async {
  if (defaultTargetPlatform == TargetPlatform.macOS) return null;
  final bool shares = ref.watch(
    trainingProfileProvider.select(
      (AsyncValue<TrainingProfile?> p) => p.value?.coachSeesHealth ?? false,
    ),
  );
  if (!shares) return null;
  final DateTime today = ref.watch(todayProvider);
  final HealthSource source = ref.watch(healthSourceProvider);
  try {
    if (!await ref.watch(healthConnectedProvider.future) ||
        !await source.isAvailable()) {
      return null;
    }
  } catch (_) {
    return null;
  }
  final Map<HealthMetric, Map<DateTime, double>> daily =
      <HealthMetric, Map<DateTime, double>>{};
  for (final HealthMetric m in const <HealthMetric>[
    HealthMetric.heartRateVariabilitySDNN,
    HealthMetric.restingHeartRate,
    HealthMetric.sleepAsleep,
    HealthMetric.vo2Max,
  ]) {
    try {
      final HealthRead read = await source.dailyValues(
        <HealthMetric>{m},
        addDays(today, -55),
        addDays(today, 1),
      );
      if (read is HealthValues) {
        daily[m] = <DateTime, double>{
          for (final DailyOutcome v in read.values)
            if (v.metricId == m.id) startOfDay(v.date): v.value,
        };
      }
    } catch (_) {
      // That metric goes as unknown.
    }
  }
  return coachHealthFrom(daily, today);
});

// ---------------------------------------------------------------------------
// The kept note.

/// The sealed file `coach-week` among the user's kept device files: the last
/// note, never the request. Cleared on sign-out and deletion with the rest.
class CoachNoteFile {
  CoachNoteFile(this._files);

  final SealedFiles _files;

  static const String name = 'coach-week';

  String get uid => _files.uid;

  Future<CoachNote?> load() async {
    final List<int>? bytes = await _files.read(name);
    if (bytes == null) return null;
    try {
      final Object? json = jsonDecode(utf8.decode(bytes));
      if (json is! Map || json['v'] != 1) return null;
      return CoachNote.fromJson(json['note']);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(CoachNote note) => _files.write(
    name,
    utf8.encode(jsonEncode(<String, Object?>{'v': 1, 'note': note.toJson()})),
  );
}

final coachNoteFileProvider = Provider<CoachNoteFile?>((ref) {
  final SealedFiles? files = ref.watch(keptSealedFilesProvider);
  return files == null ? null : CoachNoteFile(files);
});

/// The last note on this device; null before the first, or with no key.
final coachNoteProvider = AsyncNotifierProvider<CoachNotes, CoachNote?>(
  CoachNotes.new,
);

class CoachNotes extends AsyncNotifier<CoachNote?> {
  CoachNoteFile? _file;

  @override
  Future<CoachNote?> build() async {
    final CoachNoteFile? file = _file = ref.watch(coachNoteFileProvider);
    if (file == null) return null;
    return file.load();
  }

  /// Shows [note] at once and keeps it for [uid] only if that user's file is
  /// still the current one. A failed write leaves it shown until the app
  /// closes.
  Future<void> keep(CoachNote note, {required String uid}) async {
    await future;
    final CoachNoteFile? file = _file;
    if (file == null || file.uid != uid) return;
    state = AsyncData<CoachNote?>(note);
    try {
      await file.save(note);
    } catch (_) {
      // Shown, not kept.
    }
  }
}
