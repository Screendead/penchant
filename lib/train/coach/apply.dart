// Applies the coach's actions to its state (docs/fitness/coach-contract.md,
// "Actions"): the stateless checks (checkAction), then the checks against
// the stored plan, memory and ledger, then the change. Pure: the store runs
// it inside its transaction, so it may run more than once. A refused action
// changes nothing and says why; the rest of the reply still applies.

import 'dart:convert';

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/loads.dart';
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
  const _Refused(this.reason, [this.hint]);
  final String reason;

  /// What would have been taken, for a refusal that can say.
  final String? hint;
}

/// [actions] applied to [state] in order. [table] is the programme's plan
/// for today and the 13 days after (refs set, no authored week applied),
/// which a week is copied from the first time an action changes one of its
/// sessions. [newMessageId] names the messages a verdict or commendation
/// writes. A notification may name none of [habits]. A step's load must be
/// one of [loads], where the person set their kit's up; a `load` refusal's
/// summary names the two nearest. [live] is the session under way on a turn
/// from the player, whose own changes the player takes: in a reply to a
/// breach nothing here applies but a note. Each applied action but a verdict or
/// commendation (those stay, Jack's call) leaves an [UndoRecord].
Applied applyActions({
  required CoachState state,
  required List<CoachAction> actions,
  required CoachMenu menu,
  required DateTime now,
  required List<ScheduledSession> table,
  required List<SessionLog> logs,
  required String Function() newMessageId,
  Iterable<String> habits = const <String>[],
  CoachLoads? loads,
  LiveContext? live,
}) {
  CoachState s = state;
  final List<ActionOutcome> outcomes = <ActionOutcome>[];
  final List<ExtraMessage> extra = <ExtraMessage>[];
  for (final CoachAction a in actions) {
    final String? stateless = checkAction(
      a,
      menu,
      now,
      habits: habits,
      loads: loads,
      live: live,
    );
    if (stateless != null) {
      outcomes.add(
        ActionOutcome(
          type: a.type,
          applied: false,
          reason: stateless,
          summary: stateless == 'load' && a is SetWeek
              ? loadHint(
                  <StepSpec>[
                    for (final PlacedSession p in a.sessions)
                      ...p.session.steps,
                  ],
                  menu,
                  loads,
                )
              : null,
        ),
      );
      continue;
    }
    try {
      var (CoachState next, String summary, ExtraMessage? message) = _apply(
        s,
        a,
        menu,
        now,
        table,
        logs,
        newMessageId,
        loads,
      );
      final Map<String, Object?> changes = _changes(s, next);
      String? undo;
      if (changes.isNotEmpty && a is! WeeklyVerdict && a is! Commend) {
        undo = 'u${next.nextUndo}';
        final bool plan = _planFields.any(changes.containsKey);
        next = next.copyWith(
          nextUndo: next.nextUndo + 1,
          undos: <UndoRecord>[
            ...next.undos,
            UndoRecord(
              id: undo,
              at: now,
              until: plan
                  ? addDays(startOfDay(now), 1)
                  : now.add(const Duration(days: undoDays)),
              summary: summary,
              changes: changes,
            ),
          ],
        );
      }
      final (ChangeSide, ChangeSide)? sides = _sides(s, next, a, table);
      s = next;
      if (message != null) extra.add(message);
      outcomes.add(
        ActionOutcome(
          type: a.type,
          applied: true,
          summary: summary,
          undo: undo,
          link: a is SuggestPurchase ? a.url : null,
          was: sides?.$1,
          now: sides?.$2,
        ),
      );
    } on _Refused catch (r) {
      outcomes.add(
        ActionOutcome(
          type: a.type,
          applied: false,
          reason: r.reason,
          summary: r.hint,
        ),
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
    undos: _live(s.undos, now),
  );
}

/// Days a change outside the plan can be undone. A change to the plan can
/// be undone until midnight: after that a day it touched may have passed or
/// been logged.
const int undoDays = 7;

/// The fields a change to the plan touches.
const Set<String> _planFields = <String>{'weeks', 'ledger', 'moves'};

/// Fields an undo never restores: counters, bookkeeping and rewards the
/// device keeps on its own.
const Set<String> _notUndone = <String>{
  'v',
  'rev',
  'nextMemory',
  'nextPurchase',
  'nextUndo',
  'nextWorkout',
  'nextCommitment',
  'nextRetest',
  'undos',
  'lastContactAt',
  'closedThrough',
  'longestStreak',
  'bestLevel',
  'medals',
};

List<UndoRecord> _live(List<UndoRecord> undos, DateTime now) {
  final List<UndoRecord> live = <UndoRecord>[
    for (final UndoRecord u in undos)
      if (u.until.isAfter(now)) u,
  ];
  return live.length <= maxUndos ? live : live.sublist(live.length - maxUndos);
}

String _key(Object? json) => jsonEncode(json);

/// What turning [before] into [after] changed, as an [UndoRecord] holds it.
Map<String, Object?> _changes(CoachState before, CoachState after) {
  final Map<String, Object?> was = before.toJson();
  final Map<String, Object?> now = after.toJson();
  final Map<String, Object?> changes = <String, Object?>{};
  for (final String field in <String>{...was.keys, ...now.keys}) {
    if (_notUndone.contains(field)) continue;
    final Object? a = was[field];
    final Object? b = now[field];
    if (_key(a) == _key(b)) continue;
    if ((a == null || a is List) && (b == null || b is List)) {
      final List<Object?> from = (a as List<Object?>?) ?? const <Object?>[];
      final List<Object?> to = (b as List<Object?>?) ?? const <Object?>[];
      final Set<String> fromKeys = <String>{
        for (final Object? x in from) _key(x),
      };
      final Set<String> toKeys = <String>{for (final Object? x in to) _key(x)};
      changes[field] = <String, Object?>{
        'add': <Object?>[
          for (final Object? x in to)
            if (!fromKeys.contains(_key(x))) x,
        ],
        'drop': <Object?>[
          for (final (int i, Object? x) in from.indexed)
            if (!toKeys.contains(_key(x))) <String, Object?>{'i': i, 'v': x},
        ],
      };
    } else {
      changes[field] = <String, Object?>{'was': a, 'now': b};
    }
  }
  return changes;
}

/// [state] with the action behind undo record [id] taken back, and the
/// record's summary; throws [UndoRefused] when the record is gone or has
/// expired, or when anything it made has changed since.
(CoachState, String) undoAction(CoachState state, String id, DateTime now) {
  final UndoRecord? u = state.undos
      .where((UndoRecord u) => u.id == id)
      .firstOrNull;
  if (u == null || !u.until.isAfter(now)) throw const UndoRefused('gone');
  final Map<String, Object?> json = state.toJson();
  for (final MapEntry<String, Object?> e in u.changes.entries) {
    final Map<String, Object?> c = mapIn(e.value);
    final Object? current = json[e.key];
    if (c.containsKey('was')) {
      if (_key(current) != _key(c['now'])) throw const UndoRefused('changed');
      if (c['was'] == null) {
        json.remove(e.key);
      } else {
        json[e.key] = c['was'];
      }
      continue;
    }
    final List<Object?> list = <Object?>[
      ...((current is List) ? current : const <Object?>[]),
    ];
    for (final Object? added in (c['add'] as List<Object?>?) ?? <Object?>[]) {
      final int at = list.indexWhere((Object? x) => _key(x) == _key(added));
      if (at < 0) throw const UndoRefused('changed');
      list.removeAt(at);
    }
    for (final Object? dropped
        in (c['drop'] as List<Object?>?) ?? <Object?>[]) {
      final Map<String, Object?> d = mapIn(dropped);
      final int i = intIn(d['i'], 0, 1 << 20) ?? list.length;
      list.insert(i > list.length ? list.length : i, d['v']);
    }
    json[e.key] = list;
  }
  final CoachState undone = CoachState.fromJson(json);
  return (
    undone.copyWith(
      undos: <UndoRecord>[
        for (final UndoRecord x in state.undos)
          if (x.id != id) x,
      ],
    ),
    u.summary,
  );
}

/// Why an undo was not made: `gone` (expired or already undone) or
/// `changed` (something since has changed what it made).
class UndoRefused implements Exception {
  const UndoRefused(this.reason);
  final String reason;

  @override
  String toString() => 'UndoRefused($reason)';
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
  CoachLoads? loads,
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
      final SessionSpec changed = spec.withSteps(
        (int _, StepSpec x) =>
            x.variant == from ? x.swappedTo(to, menu[to]?.name) : x,
      );
      return (
        _replaced(t, p, changed, menu, loads),
        'Swapped ${menu[from]?.name ?? from} for ${menu[to]?.name ?? to} '
            'in ${spec.title}',
        null,
      );

    case AdjustDose():
      final CoachState t = _materialise(s, a.session.day, table);
      final PlannedSession p = _find(t, a.session);
      final SessionSpec spec = p.snapshot.spec;
      if (a.step >= spec.steps.length) throw const _Refused('no_step');
      StepSpec? changedStep;
      final SessionSpec changed = spec.withSteps(
        (int index, StepSpec x) =>
            index == a.step ? changedStep = adjusted(x, a) : x,
        rounds: (int _, GroupSpec g, List<StepSpec> steps) =>
            a.rounds != null &&
                steps.any((StepSpec x) => identical(x, changedStep))
            ? a.rounds!
            : g.rounds,
      );
      // A warm-up step has no group to repeat. A cool-down step's rounds
      // are passed over, as they always were.
      if (a.rounds != null && a.step < spec.warmup.length) {
        throw const _Refused('rounds');
      }
      return (
        _replaced(t, p, changed, menu, loads),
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

    case SuggestPurchase(
      :final String item,
      :final double? price,
      :final String currency,
      :final String? url,
    ):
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
        [
          'Suggested: $item',
          if (price != null) _price(price, currency),
          if (url != null) 'at ${Uri.tryParse(url)?.host ?? url}',
        ].join(', ').replaceFirst(', at', ' at'),
        null,
      );

    case Notify(
      :final String text,
      :final DateTime? at,
      :final CheckInTopic topic,
    ):
      if (at == null) {
        return (s.copyWith(quietNotice: text), 'Quiet notice: $text', null);
      }
      final List<PendingCheckIn> pending = <PendingCheckIn>[
        for (final PendingCheckIn c in s.checkIns)
          if (c.at.isAfter(now) && c.at != at) c,
      ];
      if (pending.length >= maxCheckIns) throw const _Refused('three_pending');
      return (
        s.copyWith(
          checkIns: <PendingCheckIn>[
            ...pending,
            PendingCheckIn(at, topic, text: text),
          ],
        ),
        'Check-in set for ${_day(at)} at ${_two(at.hour)}:${_two(at.minute)}',
        null,
      );

    case ScheduleCheckIn(:final DateTime at, :final CheckInTopic topic):
      final List<PendingCheckIn> pending = <PendingCheckIn>[
        for (final PendingCheckIn c in s.checkIns)
          if (c.at.isAfter(now) && c.at != at) c,
      ];
      if (pending.length >= maxCheckIns) throw const _Refused('three_pending');
      return (
        s.copyWith(
          checkIns: <PendingCheckIn>[...pending, PendingCheckIn(at, topic)],
        ),
        'Check-in set for ${_day(at)} at ${_two(at.hour)}:${_two(at.minute)}',
        null,
      );

    case CreditWorkout(:final String workout, :final SessionRef? session):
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
              ..[i] = w.credited(WorkoutCredit.bonus, null),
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
            ..[i] = w.credited(WorkoutCredit.counts, session),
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

    case SetBlock(
      :final DateTime start,
      :final int weeks,
      :final String goal,
      :final List<BlockPhase> phases,
      :final List<Retest> retests,
    ):
      final List<Retest> numbered = <Retest>[
        for (final (int i, Retest t) in retests.indexed)
          Retest(
            id: 't${s.nextRetest + i}',
            day: t.day,
            title: t.title,
            measure: t.measure,
          ),
      ];
      return (
        s.copyWith(
          block: TrainingBlock(
            start: start,
            weeks: weeks,
            goal: goal,
            phases: phases,
            retests: numbered,
            setAt: now,
          ),
          nextRetest: s.nextRetest + numbered.length,
        ),
        'Block set: $weeks weeks from ${_day(start)} ${_dateWord(start)}',
        null,
      );

    case RecordRetest(:final String retest, :final DateTime day):
      final Retest? test = s.block?.retests
          .where((Retest t) => t.id == retest)
          .firstOrNull;
      if (test == null) throw const _Refused('no_retest');
      if (s.retestResults.any((RetestResult r) => r.retest == retest)) {
        throw const _Refused('already_given');
      }
      if (s.retestResults.length >= maxRetestResults) {
        throw const _Refused('state_full');
      }
      return (
        s.copyWith(
          retestResults: <RetestResult>[
            ...s.retestResults,
            RetestResult(
              retest: retest,
              title: test.title,
              measure: test.measure,
              day: day,
              value: a.value,
              at: now,
            ),
          ],
        ),
        'Recorded: ${test.title}, ${retestValueWords(a.value, test.measure)}',
        null,
      );

    case EndSession():
      throw const _Refused('no_live');

    case Decide():
      throw const _Refused('no_breach');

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

String _price(double price, String currency) {
  final String amount = price == price.roundToDouble()
      ? price.toStringAsFixed(0)
      : price.toStringAsFixed(2);
  final String? sign = const <String, String>{
    'GBP': '£',
    'USD': r'$',
    'EUR': '€',
  }[currency];
  return sign == null ? '$amount $currency' : '$sign$amount';
}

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
  CoachLoads? loads,
) {
  final String? why = checkSession(spec, menu, loads: loads);
  if (why != null) {
    throw _Refused(
      why,
      why == 'load' ? loadHint(spec.steps, menu, loads) : null,
    );
  }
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
  final SessionSpec filled = spec.withSteps(
    (int _, StepSpec x) => x.copyWith(name: menu[x.variant]?.name),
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

/// [x] with [a]'s doses, load and bounds; a sequence of moves keeps its
/// shares of a new time (`movesFor`).
StepSpec adjusted(StepSpec x, AdjustDose a) => x.copyWith(
  sets: a.sets,
  reps: a.reps,
  restSec: a.restSec,
  seconds: a.seconds,
  zone: a.zone,
  kg: a.kg,
  bounds: a.bounds,
  moves: a.seconds == null ? null : movesFor(x.moves, a.seconds!),
);

/// What a dose change or a move replaced and what it became, for the chat's
/// was-and-now rows: only the parts that differ. Null for any other action,
/// or when the session cannot be found on both sides.
(ChangeSide, ChangeSide)? _sides(
  CoachState before,
  CoachState after,
  CoachAction a,
  List<ScheduledSession> table,
) {
  try {
    switch (a) {
      case MoveSession(:final SessionRef session, :final DateTime to):
        return (ChangeSide(day: session.day), ChangeSide(day: to));
      case AdjustDose(:final SessionRef session, :final int step):
        final SessionSpec was = _find(
          _materialise(before, session.day, table),
          session,
        ).snapshot.spec;
        final SessionSpec now = _find(after, session).snapshot.spec;
        if (step >= was.steps.length || step >= now.steps.length) return null;
        final StepSpec x = was.steps[step];
        final StepSpec y = now.steps[step];
        int? roundsOf(SessionSpec spec, StepSpec of) => <GroupSpec>[
          for (final GroupSpec g in spec.groups)
            if (g.steps.any((StepSpec z) => identical(z, of))) g,
        ].firstOrNull?.rounds;
        final bool dose = x.sets != y.sets || x.reps != y.reps;
        final int? r0 = roundsOf(was, x);
        final int? r1 = roundsOf(now, y);
        final ChangeSide from = ChangeSide(
          sets: dose ? x.sets : null,
          reps: dose ? x.reps : null,
          restSec: x.restSec != y.restSec ? x.restSec : null,
          seconds: x.seconds != y.seconds ? x.seconds : null,
          kg: x.kg != y.kg ? x.kg : null,
          rounds: r0 != r1 ? r0 : null,
        );
        final ChangeSide into = ChangeSide(
          sets: dose ? y.sets : null,
          reps: dose ? y.reps : null,
          restSec: x.restSec != y.restSec ? y.restSec : null,
          seconds: x.seconds != y.seconds ? y.seconds : null,
          kg: x.kg != y.kg ? y.kg : null,
          rounds: r0 != r1 ? r1 : null,
        );
        return from.isEmpty || into.isEmpty ? null : (from, into);
      default:
        return null;
    }
  } on _Refused {
    return null;
  }
}

String _kgWord(double kg) => kg == kg.roundToDouble() ? '${kg.round()}' : '$kg';

/// What a `load` refusal says beside its code: the first of [steps] whose
/// load the kit cannot be set to, with the two nearest it can. Null when
/// no step is at fault that way (a load on an exercise that takes none).
String? loadHint(List<StepSpec> steps, CoachMenu menu, CoachLoads? loads) {
  for (final StepSpec step in steps) {
    final double? kg = step.kg;
    final MenuItem? item = menu[step.variant];
    final LoadKind? kind = item?.load;
    final List<double>? list = loads?[kind];
    if (kg == null || kind == null || list == null) continue;
    if (loads!.allows(kind, kg)) continue;
    final List<double> near = nearestLoads(list, kg);
    if (near.isEmpty) return '${item!.name}: the kit has no load for it';
    return '${item!.name}: ${_kgWord(kg)} kg is not a load the kit makes; '
        'nearest ${near.map(_kgWord).join(' or ')} kg';
  }
  return null;
}
