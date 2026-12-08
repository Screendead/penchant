// Applies the coach's actions to its state (docs/fitness/coach-contract.md,
// "Actions"): the stateless checks (checkAction), then the checks against
// the stored plan, memory and ledger, then the change. Pure: the store runs
// it inside its transaction, so it may run more than once. A refused action
// changes nothing and says why; the rest of the reply still applies.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart' show authoredWeekFor;
import 'package:tracker/train/programme.dart' show snapshotOf;
import 'package:tracker/train/coach/turn.dart' show weekdayName;

/// Meals kept, in days.
const int mealDays = 14;

/// Moves kept, in days.
const int moveDays = 28;
const int purchasesPerWeek = 2;

/// A message the reply adds beside its chat text: a verdict's paragraph or a
/// commendation's words, under the id its record points at.
class ExtraMessage {
  const ExtraMessage(this.id, this.message);

  final String id;
  final CoachMessage message;
}

class Applied {
  const Applied(this.state, this.outcomes, this.extra);

  final CoachState state;
  final List<ActionOutcome> outcomes;
  final List<ExtraMessage> extra;
}

class _Refused implements Exception {
  const _Refused(this.reason);
  final String reason;
}

/// [actions] applied to [state] in order. [table] is the programme's plan
/// for today and the 13 days after (refs set, no authored week applied),
/// which a week is copied from the first time an action changes one of its
/// sessions. [newMessageId] names the messages a verdict or commendation
/// writes.
Applied applyActions({
  required CoachState state,
  required List<CoachAction> actions,
  required CoachMenu menu,
  required DateTime now,
  required List<ScheduledSession> table,
  required List<SessionLog> logs,
  required String Function() newMessageId,
}) {
  CoachState s = state;
  final List<ActionOutcome> outcomes = <ActionOutcome>[];
  final List<ExtraMessage> extra = <ExtraMessage>[];
  for (final CoachAction a in actions) {
    final String? stateless = checkAction(a, menu, now);
    if (stateless != null) {
      outcomes.add(
        ActionOutcome(type: a.type, applied: false, reason: stateless),
      );
      continue;
    }
    try {
      final (CoachState next, String summary, ExtraMessage? message) = _apply(
        s,
        a,
        menu,
        now,
        table,
        logs,
        newMessageId,
      );
      s = next;
      if (message != null) extra.add(message);
      outcomes.add(
        ActionOutcome(type: a.type, applied: true, summary: summary),
      );
    } on _Refused catch (r) {
      outcomes.add(
        ActionOutcome(type: a.type, applied: false, reason: r.reason),
      );
    }
  }
  return Applied(_pruned(s, now), outcomes, extra);
}

CoachState _pruned(CoachState s, DateTime now) {
  final DateTime today = startOfDay(now);
  final DateTime lastMonday = addDays(mondayOf(today), -7);
  return s.copyWith(
    meals: <MealRecord>[
      for (final MealRecord m in s.meals)
        if (daysBetween(m.day, today) < mealDays) m,
    ],
    moves: <MoveRecord>[
      for (final MoveRecord m in s.moves)
        if (now.difference(m.at).inDays < moveDays) m,
    ],
    weeks: <AuthoredWeek>[
      for (final AuthoredWeek w in s.weeks)
        if (!w.weekStart.isBefore(lastMonday)) w,
    ],
  );
}

String _day(DateTime d) => weekdayName(d);

(CoachState, String, ExtraMessage?) _apply(
  CoachState s,
  CoachAction a,
  CoachMenu menu,
  DateTime now,
  List<ScheduledSession> table,
  List<SessionLog> logs,
  String Function() newMessageId,
) {
  final DateTime today = startOfDay(now);
  switch (a) {
    case SetWeek(
      :final DateTime weekStart,
      :final List<PlacedSession> sessions,
      :final String why,
    ):
      final AuthoredWeek? old = authoredWeekFor(s.weeks, weekStart);
      final List<PlannedSession> base =
          old?.sessions ?? _tableWeek(table, weekStart);
      final Set<String> logged = <String>{
        for (final SessionLog l in logs) ?l.ref,
      };
      // Past days, and today's sessions already logged, stay as they were.
      final List<PlannedSession> kept = <PlannedSession>[
        for (final PlannedSession p in base)
          if (p.ref.day.isBefore(today) ||
              (p.ref.day == today && logged.contains('${p.ref}')))
            p,
      ];
      final Map<DateTime, int> next = <DateTime, int>{};
      int ordinalFor(DateTime day) {
        final int n = next[day] ?? _highestOrdinal(s, day, also: base) + 1;
        next[day] = n + 1;
        return n;
      }

      final List<PlannedSession> placed = <PlannedSession>[
        for (final PlacedSession p in sessions)
          _placed(p.session, SessionRef(p.day, ordinalFor(p.day)), menu),
      ];
      for (final DateTime day in <DateTime>{
        for (final PlannedSession p in placed) p.ref.day,
      }) {
        final int count = <PlannedSession>[
          ...kept,
          ...placed,
        ].where((PlannedSession p) => p.ref.day == day).length;
        if (count > 2) throw const _Refused('per_day');
      }
      final AuthoredWeek week = AuthoredWeek(
        weekStart: weekStart,
        sessions: <PlannedSession>[...kept, ...placed]
          ..sort(
            (PlannedSession x, PlannedSession y) =>
                x.ref.day.compareTo(y.ref.day),
          ),
        setAt: now,
        why: why,
      );
      return (
        _withWeek(s, week),
        '${sessions.length} sessions set for the week of ${_dateWord(weekStart)}',
        null,
      );

    case MoveSession(:final SessionRef session, :final DateTime to):
      CoachState t = _materialise(s, session.day, table);
      t = _materialise(t, to, table);
      final PlannedSession p = _find(t, session);
      final AuthoredWeek target = authoredWeekFor(t.weeks, to)!;
      if (target.sessions.where((PlannedSession q) => q.ref.day == to).length >=
          2) {
        throw const _Refused('per_day');
      }
      final SessionRef moved = SessionRef(to, _highestOrdinal(t, to) + 1);
      t = _withoutSession(t, session);
      final AuthoredWeek dest = authoredWeekFor(t.weeks, to)!;
      t = _withWeek(
        t,
        AuthoredWeek(
          weekStart: dest.weekStart,
          sessions: <PlannedSession>[
            ...dest.sessions,
            PlannedSession(moved, p.snapshot),
          ],
          setAt: dest.setAt,
          why: dest.why,
        ),
      );
      t = t.copyWith(
        moves: <MoveRecord>[...t.moves, MoveRecord(session, moved, now)],
      );
      return (t, 'Moved ${p.snapshot.spec.title} to ${_day(to)}', null);

    case SkipSession(
      :final SessionRef session,
      :final bool owed,
      :final String why,
    ):
      CoachState t = _materialise(s, session.day, table);
      final PlannedSession p = _find(t, session);
      t = _withoutSession(t, session);
      t = t.copyWith(
        ledger: <LedgerEntry>[
          ...t.ledger,
          LedgerEntry(
            ref: session,
            snapshot: p.snapshot,
            closedAt: now,
            skip: owed ? SkipKind.owed : SkipKind.excused,
            skipWhy: why,
          ),
        ],
      );
      return (
        t,
        '${p.snapshot.spec.title} on ${_day(session.day)} '
            '${owed ? 'skipped, owed' : 'excused'}',
        null,
      );

    case SwapExercise(
      :final SessionRef session,
      :final String from,
      :final String to,
    ):
      final CoachState t = _materialise(s, session.day, table);
      final PlannedSession p = _find(t, session);
      final SessionSpec spec = p.snapshot.spec;
      if (!spec.steps.any((StepSpec x) => x.variant == from)) {
        throw const _Refused('not_in_session');
      }
      StepSpec swap(StepSpec x) => x.variant == from
          ? StepSpec(
              variant: to,
              name: menu[to]?.name,
              sets: x.sets,
              reps: x.reps,
              restSec: x.restSec,
              seconds: x.seconds,
              zone: x.zone,
            )
          : x;
      final SessionSpec changed = SessionSpec(
        kind: spec.kind,
        title: spec.title,
        warmup: spec.warmup.map(swap).toList(),
        groups: <GroupSpec>[
          for (final GroupSpec g in spec.groups)
            GroupSpec(rounds: g.rounds, steps: g.steps.map(swap).toList()),
        ],
        cooldown: spec.cooldown.map(swap).toList(),
        why: spec.why,
      );
      return (
        _replaced(t, p, changed, menu),
        'Swapped ${menu[from]?.name ?? from} for ${menu[to]?.name ?? to} '
            'in ${spec.title}',
        null,
      );

    case AdjustDose():
      final CoachState t = _materialise(s, a.session.day, table);
      final PlannedSession p = _find(t, a.session);
      final SessionSpec spec = p.snapshot.spec;
      if (a.step >= spec.steps.length) throw const _Refused('no_step');
      int index = 0;
      StepSpec? changedStep;
      StepSpec adjust(StepSpec x) {
        if (index++ != a.step) return x;
        return changedStep = StepSpec(
          variant: x.variant,
          name: x.name,
          sets: a.sets ?? x.sets,
          reps: a.reps ?? x.reps,
          restSec: a.restSec ?? x.restSec,
          seconds: a.seconds ?? x.seconds,
          zone: a.zone ?? x.zone,
          cue: x.cue,
        );
      }

      final List<StepSpec> warmup = spec.warmup.map(adjust).toList();
      final List<GroupSpec> groups = <GroupSpec>[
        for (final GroupSpec g in spec.groups)
          () {
            final List<StepSpec> steps = g.steps.map(adjust).toList();
            final bool holds = steps.any(
              (StepSpec x) => identical(x, changedStep),
            );
            return GroupSpec(
              rounds: holds && a.rounds != null ? a.rounds! : g.rounds,
              steps: steps,
            );
          }(),
      ];
      if (a.rounds != null &&
          changedStep != null &&
          !groups.any(
            (GroupSpec g) =>
                g.steps.any((StepSpec x) => identical(x, changedStep)),
          )) {
        throw const _Refused('rounds');
      }
      final List<StepSpec> cooldown = spec.cooldown.map(adjust).toList();
      final SessionSpec changed = SessionSpec(
        kind: spec.kind,
        title: spec.title,
        warmup: warmup,
        groups: groups,
        cooldown: cooldown,
        why: spec.why,
      );
      return (
        _replaced(t, p, changed, menu),
        'Changed ${changedStep?.name ?? menu[changedStep!.variant]?.name ?? 'a step'} '
            'in ${spec.title}',
        null,
      );

    case LogMeal(:final DateTime day, :final String text):
      return (
        s.copyWith(
          meals: <MealRecord>[
            ...s.meals,
            MealRecord(
              day: day,
              text: text,
              at: now,
              time: a.time,
              proteinG: a.proteinG,
              kcal: a.kcal,
            ),
          ],
        ),
        'Logged a meal',
        null,
      );

    case Remember(:final String note, :final MemoryTopic topic):
      if (s.memory.length >= maxMemory) throw const _Refused('memory_full');
      return (
        s.copyWith(
          memory: <MemoryNote>[
            ...s.memory,
            MemoryNote(
              id: 'm${s.nextMemory}',
              note: note,
              topic: topic,
              at: now,
            ),
          ],
          nextMemory: s.nextMemory + 1,
        ),
        'Noted: $note',
        null,
      );

    case Forget(:final String memoryId):
      if (!s.memory.any((MemoryNote n) => n.id == memoryId)) {
        throw const _Refused('no_memory');
      }
      return (
        s.copyWith(
          memory: <MemoryNote>[
            for (final MemoryNote n in s.memory)
              if (n.id != memoryId) n,
          ],
        ),
        'Forgot a note',
        null,
      );

    case AskIntake(:final IntakeQuestion question):
      final IntakeState intake = s.intake;
      final int open = intake.coachQuestions
          .where((IntakeQuestion q) => !intake.answers.containsKey(q.id))
          .length;
      if (open >= maxOpenCoachQuestions ||
          intake.coachQuestions.length >= maxCoachQuestions) {
        throw const _Refused('too_many_questions');
      }
      final String id = 'c${intake.nextCoachQuestion}';
      final IntakeQuestion asked = IntakeQuestion.fromJson(<String, Object?>{
        ...question.toJson(),
        'id': id,
      }, coachAdded: true)!;
      return (
        s.copyWith(
          intake: IntakeState(
            answers: intake.answers,
            history: intake.history,
            coachQuestions: <IntakeQuestion>[...intake.coachQuestions, asked],
            nextCoachQuestion: intake.nextCoachQuestion + 1,
            finishedAt: intake.finishedAt,
            reaskedAt: intake.reaskedAt,
          ),
        ),
        'Asked: ${question.text}',
        null,
      );

    case Commend(:final String title, :final String text):
      final DateTime week = mondayOf(today);
      if (s.commendations.any((CommendationRecord c) => c.week == week)) {
        throw const _Refused('one_a_week');
      }
      final String id = newMessageId();
      return (
        s.copyWith(
          commendations: <CommendationRecord>[
            ...s.commendations,
            CommendationRecord(
              week: week,
              title: title,
              at: now,
              messageId: id,
            ),
          ],
        ),
        'Commended: $title',
        ExtraMessage(
          id,
          CoachMessage(
            role: MessageRole.coach,
            at: now,
            text: text,
            commendation: title,
          ),
        ),
      );

    case WeeklyVerdict(
      :final DateTime week,
      :final Grade grade,
      :final String text,
    ):
      if (s.verdicts.any((VerdictRecord v) => v.week == week)) {
        throw const _Refused('already_given');
      }
      final String id = newMessageId();
      return (
        s.copyWith(
          verdicts: <VerdictRecord>[
            ...s.verdicts,
            VerdictRecord(week: week, grade: grade, at: now, messageId: id),
          ],
        ),
        'Week of ${_dateWord(week)}: ${grade.letter}',
        ExtraMessage(
          id,
          CoachMessage(
            role: MessageRole.coach,
            at: now,
            text: text,
            verdictWeek: week,
            verdictGrade: grade,
          ),
        ),
      );

    case WriteOffOwed(:final SessionRef owed, :final String why):
      final int i = s.ledger.indexWhere((LedgerEntry e) => e.ref == owed);
      if (i < 0) throw const _Refused('no_entry');
      final LedgerEntry e = s.ledger[i];
      if (e.skip == SkipKind.excused || e.writtenOffAt != null) {
        throw const _Refused('not_owed');
      }
      if (logs.any(
        (SessionLog l) =>
            (l.ref == '$owed' || l.makesUp == '$owed') &&
            l.outcome != SessionOutcome.skipped,
      )) {
        throw const _Refused('not_owed');
      }
      return (
        s.copyWith(
          ledger: <LedgerEntry>[...s.ledger]..[i] = e.writtenOff(now, why),
        ),
        'Wrote off ${e.snapshot?.spec.title ?? 'a session'} from '
            '${_day(owed.day)}',
        null,
      );

    case SuggestPurchase(:final String item):
      final DateTime week = mondayOf(today);
      final int thisWeek = s.purchases
          .where((PurchaseRecord p) => !p.at.isBefore(week))
          .length;
      if (thisWeek >= purchasesPerWeek) throw const _Refused('two_a_week');
      if (s.purchases.any(
        (PurchaseRecord p) =>
            p.status == PurchaseStatus.open &&
            p.suggestion.item.toLowerCase() == item.toLowerCase(),
      )) {
        throw const _Refused('already_open');
      }
      return (
        s.copyWith(
          purchases: <PurchaseRecord>[
            ...s.purchases,
            PurchaseRecord(id: 'p${s.nextPurchase}', suggestion: a, at: now),
          ],
          nextPurchase: s.nextPurchase + 1,
        ),
        'Suggested: $item',
        null,
      );

    case ScheduleCheckIn(:final DateTime at, :final CheckInTopic topic):
      final List<PendingCheckIn> pending = <PendingCheckIn>[
        for (final PendingCheckIn c in s.checkIns)
          if (c.at.isAfter(now)) c,
      ];
      if (pending.length >= maxCheckIns) throw const _Refused('three_pending');
      return (
        s.copyWith(
          checkIns: <PendingCheckIn>[...pending, PendingCheckIn(at, topic)],
        ),
        'Check-in set for ${_day(at)} at ${_two(at.hour)}:${_two(at.minute)}',
        null,
      );

    case CreditWorkout(
      :final String workout,
      :final SessionRef? session,
      :final String why,
    ):
      final int i = s.workouts.indexWhere((WorkoutRecord w) => w.id == workout);
      if (i < 0) throw const _Refused('no_workout');
      final WorkoutRecord w = s.workouts[i];
      if (w.credit != null) throw const _Refused('already_credited');
      if (plannedWorkout(w, logTimes(logs))) {
        throw const _Refused('logged_session');
      }
      final String what = '${w.activity}, ${w.minutes} min';
      if (session == null) {
        return (
          s.copyWith(
            workouts: <WorkoutRecord>[...s.workouts]
              ..[i] = w.credited(WorkoutCredit.bonus, null, why),
          ),
          'Rewarded on top: $what',
          null,
        );
      }
      if (daysBetween(session.day, startOfDay(w.start)).abs() > 6) {
        throw const _Refused('too_far');
      }
      if (s.workouts.any((WorkoutRecord x) => x.creditRef == session)) {
        throw const _Refused('already_credited');
      }
      if (logs.any(
        (SessionLog l) =>
            (l.ref == '$session' || l.makesUp == '$session') &&
            l.outcome != SessionOutcome.skipped,
      )) {
        throw const _Refused('kept');
      }
      final LedgerEntry? entry = s.ledger
          .where((LedgerEntry e) => e.ref == session)
          .firstOrNull;
      final bool isToday = session.day == today;
      if (entry == null && !(isToday && _inPlan(s, table, session))) {
        throw const _Refused('no_session');
      }
      if (entry != null &&
          (entry.skip == SkipKind.excused || entry.writtenOffAt != null)) {
        throw const _Refused('not_owed');
      }
      return (
        s.copyWith(
          workouts: <WorkoutRecord>[...s.workouts]
            ..[i] = w.credited(WorkoutCredit.counts, session, why),
        ),
        'Counted $what as ${_day(session.day)}’s session',
        null,
      );

    case Commit(
      :final String what,
      :final DateTime by,
      :final String measure,
      :final int target,
    ):
      final int open = s.commitments
          .where((Commitment c) => c.status == CommitStatus.open)
          .length;
      if (open >= maxOpenCommitments) throw const _Refused('too_many_open');
      return (
        s.copyWith(
          commitments: <Commitment>[
            ...s.commitments,
            Commitment(
              id: 'k${s.nextCommitment}',
              what: what,
              made: now,
              by: by,
              measure: CommitMeasure.values.byName(measure),
              target: target,
            ),
          ],
          nextCommitment: s.nextCommitment + 1,
        ),
        'Holding you to: $what, by ${_day(by)} ${_dateWord(by)}',
        null,
      );

    case RefusedAction(:final String reason):
      throw _Refused(reason);
  }
}

// Whether [ref] is in today's plan: the authored week's, or the table's.
bool _inPlan(CoachState s, List<ScheduledSession> table, SessionRef ref) {
  if (authoredWeekFor(s.weeks, ref.day) case final AuthoredWeek w) {
    return w.sessions.any((PlannedSession p) => p.ref == ref);
  }
  return table.any((ScheduledSession t) => t.ref == '$ref');
}

String _two(int n) => n.toString().padLeft(2, '0');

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

String _dateWord(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// The table's sessions of the week starting [monday], as the coach's.
List<PlannedSession> _tableWeek(
  List<ScheduledSession> table,
  DateTime monday,
) => <PlannedSession>[
  for (final ScheduledSession t in table)
    if (daysBetween(monday, startOfDay(t.at)) case final int o
        when o >= 0 && o < 7)
      if (SessionRef.parse(t.ref) case final SessionRef ref)
        if (snapshotOf(t.plan) case final SessionSnapshot snap)
          PlannedSession(ref, snap),
];

/// [s] with the week holding [day] copied from the table, unless the coach
/// already wrote it.
CoachState _materialise(
  CoachState s,
  DateTime day,
  List<ScheduledSession> table,
) {
  if (authoredWeekFor(s.weeks, day) != null) return s;
  final DateTime monday = mondayOf(day);
  return _withWeek(
    s,
    AuthoredWeek(
      weekStart: monday,
      sessions: _tableWeek(table, monday),
      setAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
  );
}

CoachState _withWeek(CoachState s, AuthoredWeek week) {
  final List<AuthoredWeek> weeks =
      <AuthoredWeek>[
        for (final AuthoredWeek w in s.weeks)
          if (w.weekStart != week.weekStart) w,
        week,
      ]..sort(
        (AuthoredWeek a, AuthoredWeek b) => a.weekStart.compareTo(b.weekStart),
      );
  return s.copyWith(
    weeks: weeks.length > maxAuthoredWeeks
        ? weeks.sublist(weeks.length - maxAuthoredWeeks)
        : weeks,
  );
}

PlannedSession _find(CoachState s, SessionRef ref) {
  for (final AuthoredWeek w in s.weeks) {
    for (final PlannedSession p in w.sessions) {
      if (p.ref == ref) return p;
    }
  }
  throw const _Refused('no_session');
}

CoachState _withoutSession(CoachState s, SessionRef ref) => s.copyWith(
  weeks: <AuthoredWeek>[
    for (final AuthoredWeek w in s.weeks)
      AuthoredWeek(
        weekStart: w.weekStart,
        sessions: <PlannedSession>[
          for (final PlannedSession p in w.sessions)
            if (p.ref != ref) p,
        ],
        setAt: w.setAt,
        why: w.why,
      ),
  ],
);

/// [p] with [spec] in place of its session, refused unless it still passes
/// the session's bounds.
CoachState _replaced(
  CoachState s,
  PlannedSession p,
  SessionSpec spec,
  CoachMenu menu,
) {
  final String? why = checkSession(spec, menu);
  if (why != null) throw _Refused(why);
  final PlannedSession next = PlannedSession(
    p.ref,
    SessionSnapshot(
      key: p.snapshot.key,
      spec: spec,
      minutes: estimateMinutes(spec, menu),
    ),
  );
  return s.copyWith(
    weeks: <AuthoredWeek>[
      for (final AuthoredWeek w in s.weeks)
        AuthoredWeek(
          weekStart: w.weekStart,
          sessions: <PlannedSession>[
            for (final PlannedSession q in w.sessions)
              q.ref == p.ref ? next : q,
          ],
          setAt: w.setAt,
          why: w.why,
        ),
    ],
  );
}

/// The highest ordinal [day] has had in the plan or the ledger, so a new one
/// is never a reused handle.
int _highestOrdinal(
  CoachState s,
  DateTime day, {
  List<PlannedSession> also = const <PlannedSession>[],
}) {
  int high = 0;
  for (final SessionRef r in <SessionRef>[
    for (final AuthoredWeek w in s.weeks)
      for (final PlannedSession p in w.sessions) p.ref,
    for (final PlannedSession p in also) p.ref,
    for (final LedgerEntry e in s.ledger) e.ref,
    for (final MoveRecord m in s.moves) ...<SessionRef>[m.from, m.to],
  ]) {
    if (r.day == day && r.ordinal > high) high = r.ordinal;
  }
  return high;
}

/// A coach's session placed under [ref], its names filled in from the menu
/// so the snapshot reads even if a variant is withdrawn.
PlannedSession _placed(SessionSpec spec, SessionRef ref, CoachMenu menu) {
  StepSpec named(StepSpec x) => StepSpec(
    variant: x.variant,
    name: menu[x.variant]?.name ?? x.name,
    sets: x.sets,
    reps: x.reps,
    restSec: x.restSec,
    seconds: x.seconds,
    zone: x.zone,
    cue: x.cue,
  );
  final SessionSpec filled = SessionSpec(
    kind: spec.kind,
    title: spec.title,
    warmup: spec.warmup.map(named).toList(),
    groups: <GroupSpec>[
      for (final GroupSpec g in spec.groups)
        GroupSpec(rounds: g.rounds, steps: g.steps.map(named).toList()),
    ],
    cooldown: spec.cooldown.map(named).toList(),
    why: spec.why,
  );
  final DateTime d = ref.day;
  return PlannedSession(
    ref,
    SessionSnapshot(
      key: 'c-${d.year}${_two(d.month)}${_two(d.day)}-${ref.ordinal}',
      spec: filled,
      minutes: estimateMinutes(spec, menu),
    ),
  );
}
