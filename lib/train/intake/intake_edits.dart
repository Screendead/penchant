// The intake's changes to the coach's state, as pure functions, so the store
// can re-apply each one to a fresh read inside its transaction.

import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/model.dart';

/// Which questions the intake asks.
enum IntakeMode {
  /// Every section, then the last page.
  full,

  /// The "where you are now" questions only.
  reask,

  /// Opens on the answers, every section reachable from them.
  review,
}

/// One change the intake makes to [CoachState].
typedef CoachEdit = CoachState Function(CoachState state);

IntakeState _intake(
  IntakeState s, {
  Map<String, IntakeAnswer>? answers,
  Map<String, List<IntakeAnswer>>? history,
  DateTime? finishedAt,
  DateTime? reaskedAt,
  Map<String, DateTime>? stale,
}) => IntakeState(
  answers: answers ?? s.answers,
  history: history ?? s.history,
  coachQuestions: s.coachQuestions,
  nextCoachQuestion: s.nextCoachQuestion,
  finishedAt: finishedAt ?? s.finishedAt,
  reaskedAt: reaskedAt ?? s.reaskedAt,
  stale: stale ?? s.stale,
);

/// [s] with [id]'s answer set to [answer], or cleared when null. In a re-ask
/// round that began at [roundStart], an answer from before the round moves
/// to the question's history (the last 6) rather than being overwritten, so
/// a typo fixed within the round uses no slot; skipping in the round keeps,
/// or puts back, the answer from before it.
IntakeState withAnswer(
  IntakeState s,
  String id,
  IntakeAnswer? answer, {
  DateTime? roundStart,
}) {
  final Map<String, IntakeAnswer> answers = <String, IntakeAnswer>{
    ...s.answers,
  };
  Map<String, List<IntakeAnswer>>? history;
  final IntakeAnswer? before = answers[id];
  if (roundStart != null && answer != null && answer.skipped && given(before)) {
    if (before!.at.isBefore(roundStart)) return s;
    // Skipping an answer given in this round puts back the one before it.
    final List<IntakeAnswer> earlier = <IntakeAnswer>[...?s.history[id]];
    if (earlier.isNotEmpty && earlier.last.at.isBefore(roundStart)) {
      return _intake(
        s,
        answers: <String, IntakeAnswer>{...answers, id: earlier.removeLast()},
        history: <String, List<IntakeAnswer>>{...s.history, id: earlier},
      );
    }
  }
  if (roundStart != null &&
      before != null &&
      !before.skipped &&
      before.at.isBefore(roundStart)) {
    final List<IntakeAnswer> earlier = <IntakeAnswer>[
      ...?s.history[id],
      before,
    ];
    history = <String, List<IntakeAnswer>>{
      ...s.history,
      id: earlier.sublist(earlier.length > 6 ? earlier.length - 6 : 0),
    };
  }
  if (answer == null) {
    answers.remove(id);
  } else {
    answers[id] = answer;
  }
  return _intake(s, answers: answers, history: history);
}

/// [s] marked as reached the end: the first full run sets `finishedAt`. A
/// re-ask round that began at [roundStart] sets `reaskedAt` when the 8-week
/// questions were [due] then, and clears the marks made before it: it asked
/// those questions, answered or skipped.
IntakeState finished(
  IntakeState s,
  DateTime now, {
  required bool reask,
  bool due = true,
  DateTime? roundStart,
}) => reask
    ? _intake(
        s,
        reaskedAt: due ? now : null,
        stale: <String, DateTime>{
          for (final MapEntry<String, DateTime> e in s.stale.entries)
            if (roundStart != null && e.value.isAfter(roundStart))
              e.key: e.value,
        },
      )
    : _intake(s, finishedAt: s.finishedAt ?? now);

/// [state] with its intake replaced and the switches the intake sets. The
/// round trip through JSON keeps every field, including ones added after
/// this was written.
CoachState withIntake(
  CoachState state,
  IntakeState intake, {
  bool? seesHabits,
  bool? runsPlan,
  DateTime? now,
}) {
  final bool takingOver = runsPlan == true && state.takenOverAt == null;
  return CoachState.fromJson(<String, Object?>{
    ...state.toJson(),
    'intake': intake.toJson(),
    'seesHabits': ?seesHabits,
    // The question's words and the switch's both name the findings.
    if (seesHabits ?? false) 'habitsWords': coachHabitsWords,
    'runsPlan': ?runsPlan,
    if (takingOver && now != null) 'takenOverAt': now.millisecondsSinceEpoch,
  });
}

/// The edit that answers [id]: "Let the coach see your habits" also sets
/// `seesHabits`.
CoachEdit answerEdit(String id, IntakeAnswer? answer, {DateTime? roundStart}) =>
    (CoachState c) => withIntake(
      c,
      withAnswer(c.intake, id, answer, roundStart: roundStart),
      // A cleared answer turns sharing off; a skip leaves it as it was.
      seesHabits: id != habitsShareId || (answer?.skipped ?? false)
          ? null
          : answer?.yes ?? false,
    );

CoachEdit finishEdit(
  DateTime now, {
  required bool reask,
  bool due = true,
  DateTime? roundStart,
}) =>
    (CoachState c) => withIntake(
      c,
      finished(c.intake, now, reask: reask, due: due, roundStart: roundStart),
    );

CoachEdit runsPlanEdit(bool on, DateTime now) =>
    (CoachState c) => withIntake(c, c.intake, runsPlan: on, now: now);

const String habitsShareId = 'habits.share';

/// Questions asked in [mode], in order: those that apply to [state] and
/// [age], or with [all] every one the mode holds, for pages that show or
/// hide questions as answers change. A re-ask round asks the 8-week
/// questions while they are [due], and the answers in [stale].
List<IntakeQuestion> askedIn(
  IntakeMode mode,
  IntakeState state, {
  int? age,
  bool all = false,
  bool due = true,
  Set<String> stale = const <String>{},
}) => <IntakeQuestion>[
  for (final IntakeQuestion q in intakeBank)
    if ((mode != IntakeMode.reask ||
            (due && q.reask) ||
            stale.contains(q.id)) &&
        (all || q.asks(state, age: age)))
      q,
  for (final IntakeQuestion q in state.coachQuestions)
    if (mode != IntakeMode.reask || stale.contains(q.id)) q,
];

/// Whether [a] holds an answer, as opposed to a skip.
bool given(IntakeAnswer? a) => a != null && !a.skipped;

const Map<String, Equipment> _kit = <String, Equipment>{
  kitPullUpBar: Equipment.pullUpBar,
  kitDumbbells: Equipment.dumbbells,
  kitKettlebell: Equipment.kettlebell,
  kitBand: Equipment.band,
  kitBench: Equipment.bench,
};

const Map<String, int> _trainAt = <String, int>{
  'Early, before 8 am': 7 * 60,
  'Morning, 8 to 11': 9 * 60,
  'Around lunch': 12 * 60 + 30,
  'Afternoon, 2 to 5': 15 * 60 + 30,
  'Evening, 5 to 8': 18 * 60,
  'Late, after 8 pm': 20 * 60 + 30,
};

/// [p] with what the answers say about weight, resting heart rate, kit,
/// days and time; null when nothing changes.
TrainingProfile? profileFromIntake(
  TrainingProfile p,
  Map<String, IntakeAnswer> answers,
) {
  final IntakeAnswer? weight = answers['body.weight'];
  final IntakeAnswer? hr = answers['health.restingHr'];
  final IntakeAnswer? kit = answers['kit.have'];
  final IntakeAnswer? days = answers['schedule.days'];
  final IntakeAnswer? time = answers['schedule.time'];

  final double? bodyKg = weight?.number?.toDouble();
  final int? restingHr = hr?.number?.round();
  final bool? gym = given(answers['kit.gym']) ? answers['kit.gym']!.yes : null;
  final Set<Equipment>? equipment = kit?.choices == null && gym == null
      ? null
      : <Equipment>{
          if (kit?.choices == null)
            ...p.equipment.where((Equipment e) => e != Equipment.gym)
          else
            for (final String c in kit!.choices!)
              if (_kit[c] case final Equipment e) e,
          // "What kit do you have at home?" leaves the gym to its own question.
          if (gym ?? p.equipment.contains(Equipment.gym)) Equipment.gym,
        };
  final Set<int>? weekdays = days?.choices == null
      ? null
      : <int>{
          for (final String c in days!.choices!)
            if (weekdayChoices.indexOf(c) case final int i when i >= 0) i + 1,
        };
  final int? trainAt = time?.choices == null
      ? null
      : _trainAt[time!.choices!.first];

  final bool changed =
      (bodyKg != null && bodyKg != p.bodyKg) ||
      (restingHr != null && restingHr != p.restingHr) ||
      (equipment != null && !_same(equipment, p.equipment)) ||
      (weekdays != null &&
          weekdays.isNotEmpty &&
          !_same(weekdays, p.weekdays)) ||
      (trainAt != null && trainAt != p.trainAtMinute);
  if (!changed) return null;
  return p.copyWith(
    bodyKg: bodyKg,
    restingHr: restingHr,
    equipment: equipment,
    weekdays: weekdays == null || weekdays.isEmpty ? null : weekdays,
    trainAtMinute: trainAt,
  );
}

bool _same<T>(Set<T> a, Set<T> b) => a.length == b.length && a.containsAll(b);
