// The intake: the questions the person answers before the coach plans, the
// coach's own follow-ups, and the answers (docs/fitness/coach-contract.md,
// "Intake"). The bank is lib/train/coach/intake_bank.dart; the screens are
// lib/train/intake/.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/read.dart';

enum IntakeSection {
  goals,
  history,
  health,
  body,
  activity,
  strength,
  diet,
  sleep,
  habits,
  schedule,
  kit,
  push,
  style,
  motivation,
  now,
}

enum IntakeKind {
  /// Free text, up to [IntakeQuestion.maxText] characters.
  text,

  /// One of [IntakeQuestion.choices].
  choice,

  /// Any of [IntakeQuestion.choices].
  multi,

  /// A whole number from [IntakeQuestion.low] to [IntakeQuestion.high],
  /// with words for each end.
  scale,

  /// A number in [IntakeQuestion.unit], [IntakeQuestion.low] to
  /// [IntakeQuestion.high].
  number,

  yesNo,
}

/// Bank ids: `<section>.<word>` ("push.cardio"); the coach's: `c<n>`.
final RegExp intakeIdPattern = RegExp(
  r'^(?:[a-z]+\.[a-z][a-zA-Z0-9]{0,30}|c\d{1,4})$',
);

class IntakeQuestion {
  const IntakeQuestion({
    required this.id,
    required this.section,
    required this.kind,
    required this.text,
    this.choices = const <String>[],
    this.low,
    this.high,
    this.lowWord,
    this.highWord,
    this.unit,
    this.reask = false,
    this.askIf,
  });

  final String id;
  final IntakeSection section;
  final IntakeKind kind;

  /// Up to 200 characters.
  final String text;

  /// 2 to 8 choices of up to 60 characters, for [IntakeKind.choice] and
  /// [IntakeKind.multi]. Never more than 8: [IntakeAnswer.fromJson] keeps 8
  /// choices, here and in builds already installed.
  final List<String> choices;
  final int? low;
  final int? high;
  final String? lowWord;
  final String? highWord;
  final String? unit;

  /// Asked again every [intakeReaskWeeks] ("where you are now").
  final bool reask;

  /// Whether the question applies, from the answers so far and the person's
  /// age when known; null asks it of everyone. Never stored or sent.
  final bool Function(IntakeState state, int? age)? askIf;

  bool asks(IntakeState state, {int? age}) => askIf?.call(state, age) ?? true;

  static const int maxText = 1000;

  bool get coachAdded => id.startsWith('c');

  Map<String, Object?> toJson({bool withId = true}) => <String, Object?>{
    if (withId) 'id': id,
    'section': section.name,
    'kind': kind.name,
    'text': text,
    if (choices.isNotEmpty) 'choices': choices,
    'low': ?low,
    'high': ?high,
    'lowWord': ?lowWord,
    'highWord': ?highWord,
    'unit': ?unit,
    if (reask) 'reask': true,
  };

  /// Null unless the question can be asked as described. [coachAdded]
  /// questions have no unit longer than 20 characters and never re-ask.
  static IntakeQuestion? fromJson(Object? json, {bool coachAdded = false}) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final IntakeSection? section = byName(IntakeSection.values, m['section']);
    final IntakeKind? kind = byName(IntakeKind.values, m['kind']);
    final String? text = textIn(m['text'], 200);
    if (id is! String || !intakeIdPattern.hasMatch(id)) return null;
    if (section == null || kind == null || text == null) return null;
    final List<String> choices = listOf<String>(
      m['choices'],
      (Object? c) => textIn(c, 60),
    );
    final bool choosing = kind == IntakeKind.choice || kind == IntakeKind.multi;
    if (choosing &&
        (choices.length < 2 ||
            choices.length > 8 ||
            choices.length != listIn(m['choices']).length)) {
      return null;
    }
    final int? low = intIn(m['low'], -100000, 100000);
    final int? high = intIn(m['high'], -100000, 100000);
    final bool ranged = kind == IntakeKind.scale || kind == IntakeKind.number;
    if (ranged && (low == null || high == null || low >= high)) return null;
    if (kind == IntakeKind.scale && high! - low! > 10) return null;
    return IntakeQuestion(
      id: id,
      section: section,
      kind: kind,
      text: text,
      choices: choosing ? choices : const <String>[],
      low: ranged ? low : null,
      high: ranged ? high : null,
      lowWord: kind == IntakeKind.scale ? textIn(m['lowWord'], 40) : null,
      highWord: kind == IntakeKind.scale ? textIn(m['highWord'], 40) : null,
      unit: kind == IntakeKind.number ? textIn(m['unit'], 20) : null,
      reask: !coachAdded && m['reask'] == true,
    );
  }
}

/// One answer. Exactly one of the values is set unless [skipped].
class IntakeAnswer {
  const IntakeAnswer({
    required this.at,
    this.text,
    this.choices,
    this.number,
    this.yes,
    this.skipped = false,
  });

  const IntakeAnswer.skipped(this.at)
    : text = null,
      choices = null,
      number = null,
      yes = null,
      skipped = true;

  final DateTime at;
  final String? text;

  /// The chosen choices' text, so an answer survives a reworded bank.
  final List<String>? choices;

  /// A scale's or number's value.
  final num? number;
  final bool? yes;
  final bool skipped;

  Map<String, Object?> toJson() => <String, Object?>{
    'at': instantOut(at),
    'text': ?text,
    'choices': ?choices,
    'number': ?number,
    'yes': ?yes,
    if (skipped) 'skipped': true,
  };

  static IntakeAnswer? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? at = instantIn(m['at']);
    if (at == null) return null;
    if (m['skipped'] == true) return IntakeAnswer.skipped(at);
    final String? text = textIn(
      m['text'],
      IntakeQuestion.maxText,
      allowNewlines: true,
    );
    final List<String> choices = listOf<String>(
      m['choices'],
      (Object? c) => textIn(c, 60),
      max: 8,
    );
    final Object? number = m['number'];
    final Object? yes = m['yes'];
    final int given = <bool>[
      text != null,
      choices.isNotEmpty,
      number is num && number.isFinite,
      yes is bool,
    ].where((bool b) => b).length;
    if (given != 1) return null;
    return IntakeAnswer(
      at: at,
      text: text,
      choices: choices.isEmpty ? null : choices,
      number: number is num && number.isFinite ? number : null,
      yes: yes is bool ? yes : null,
    );
  }
}

/// Weeks between the "where you are now" re-asks.
const int intakeReaskWeeks = 8;

/// Most coach-added questions kept, answered or not.
const int maxCoachQuestions = 40;

/// Most coach-added questions open (unanswered, unskipped) at once.
const int maxOpenCoachQuestions = 10;

class IntakeState {
  const IntakeState({
    this.answers = const <String, IntakeAnswer>{},
    this.history = const <String, List<IntakeAnswer>>{},
    this.coachQuestions = const <IntakeQuestion>[],
    this.nextCoachQuestion = 1,
    this.finishedAt,
    this.reaskedAt,
    this.stale = const <String, DateTime>{},
  });

  /// The current answer to each question by id.
  final Map<String, IntakeAnswer> answers;

  /// Earlier answers to re-asked questions, oldest first, at most 6 each.
  final Map<String, List<IntakeAnswer>> history;
  final List<IntakeQuestion> coachQuestions;
  final int nextCoachQuestion;

  /// When the person first reached the end, answering or skipping.
  final DateTime? finishedAt;

  /// When the re-ask questions were last answered or skipped as a set.
  final DateTime? reaskedAt;

  /// When the coach marked each answer out of date (`mark_stale`). A mark
  /// holds until an answer newer than it is given or a re-ask round asks it.
  final Map<String, DateTime> stale;

  /// The answers marked out of date and not answered since, by id.
  Set<String> get staleIds => <String>{
    for (final MapEntry<String, DateTime> e in stale.entries)
      if (answers[e.key] case final IntakeAnswer a
          when !a.skipped && !a.at.isAfter(e.value))
        e.key,
  };

  /// [this] with [stale]'s marks replaced by [to].
  IntakeState withStale(Map<String, DateTime> to) => IntakeState(
    answers: answers,
    history: history,
    coachQuestions: coachQuestions,
    nextCoachQuestion: nextCoachQuestion,
    finishedAt: finishedAt,
    reaskedAt: reaskedAt,
    stale: to,
  );

  /// Whether the "where you are now" questions are due again.
  bool reaskDue(DateTime now) {
    final DateTime? since = reaskedAt ?? finishedAt;
    if (since == null) return false;
    return daysBetween(startOfDay(since), startOfDay(now)) >=
        intakeReaskWeeks * 7;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'answers': <String, Object?>{
      for (final MapEntry<String, IntakeAnswer> e in answers.entries)
        e.key: e.value.toJson(),
    },
    if (history.isNotEmpty)
      'history': <String, Object?>{
        for (final MapEntry<String, List<IntakeAnswer>> e in history.entries)
          e.key: <Object?>[for (final IntakeAnswer a in e.value) a.toJson()],
      },
    'coachQuestions': <Object?>[
      for (final IntakeQuestion q in coachQuestions) q.toJson(),
    ],
    'nextCoachQuestion': nextCoachQuestion,
    if (finishedAt != null) 'finishedAt': instantOut(finishedAt!),
    if (reaskedAt != null) 'reaskedAt': instantOut(reaskedAt!),
    if (stale.isNotEmpty)
      'stale': <String, Object?>{
        for (final MapEntry<String, DateTime> e in stale.entries)
          e.key: instantOut(e.value),
      },
  };

  static IntakeState fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Map<String, IntakeAnswer> answers = <String, IntakeAnswer>{
      for (final MapEntry<String, Object?> e in mapIn(m['answers']).entries)
        if (intakeIdPattern.hasMatch(e.key))
          if (IntakeAnswer.fromJson(e.value) case final IntakeAnswer a)
            e.key: a,
    };
    final Map<String, List<IntakeAnswer>> history =
        <String, List<IntakeAnswer>>{
          for (final MapEntry<String, Object?> e in mapIn(m['history']).entries)
            if (intakeIdPattern.hasMatch(e.key))
              e.key: listOf<IntakeAnswer>(
                e.value,
                IntakeAnswer.fromJson,
                max: 6,
              ),
        };
    final List<IntakeQuestion> coach = listOf<IntakeQuestion>(
      m['coachQuestions'],
      (Object? q) => IntakeQuestion.fromJson(q, coachAdded: true),
      max: maxCoachQuestions,
    ).where((IntakeQuestion q) => q.coachAdded).toList();
    return IntakeState(
      answers: answers,
      history: history,
      coachQuestions: coach,
      nextCoachQuestion: intIn(m['nextCoachQuestion'], 1, 9999) ?? 1,
      finishedAt: instantIn(m['finishedAt']),
      reaskedAt: instantIn(m['reaskedAt']),
      stale: <String, DateTime>{
        for (final MapEntry<String, Object?> e in mapIn(m['stale']).entries)
          if (intakeIdPattern.hasMatch(e.key))
            if (instantIn(e.value) case final DateTime at) e.key: at,
      },
    );
  }
}
