// What Train's home shows, worked out from the plan, the logs and the
// coach's state: a session's strip and words, the week as days, and the one
// inbox. Pure, so the places only draw it.

import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/intake/intake_card.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/train_words.dart';

// ---------------------------------------------------------------------------
// A session's strip and words.

// A counted set's time under load, for its share of the strip.
const double _setSeconds = 40;
const int _defaultRestSeconds = 60;

/// Within a repeated group, the easier steps between efforts: those whose
/// target sits below the group's hardest of the same kind.
bool isRecovery(Block b, BlockGroup g) {
  if (g.blocks.length < 2 || b.target.type == TargetType.none) return false;
  for (final Block other in g.blocks) {
    if (other.target.type == b.target.type &&
        other.target.high > b.target.high) {
      return true;
    }
  }
  return false;
}

/// The session in order for the step strip: warm-up, each effort (each set
/// of an exercise with its rest) and each recovery, cool-down.
List<TrainStepSegment> sessionSegments(SessionPlan plan) {
  final List<TrainStepSegment> out = <TrainStepSegment>[];
  void add(Block b, TrainPhase phase) {
    final double one = b.duration?.inSeconds.toDouble() ?? _setSeconds;
    final int? sets = b.sets;
    if (sets == null) {
      out.add(TrainStepSegment(phase, one));
      return;
    }
    final double rest = (b.restSeconds ?? _defaultRestSeconds).toDouble();
    for (int i = 0; i < sets; i++) {
      out.add(TrainStepSegment(phase, one));
      if (rest > 0) out.add(TrainStepSegment(TrainPhase.rest, rest));
    }
  }

  for (final Block b in plan.warmup) {
    add(b, TrainPhase.warmUp);
  }
  for (final BlockGroup g in plan.groups) {
    for (int i = 0; i < g.iterations; i++) {
      for (final Block b in g.blocks) {
        add(b, isRecovery(b, g) ? TrainPhase.rest : TrainPhase.work);
      }
    }
  }
  for (final Block b in plan.cooldown) {
    add(b, TrainPhase.coolDown);
  }
  return out;
}

String phaseWord(TrainPhase phase) => switch (phase) {
  TrainPhase.warmUp => 'Warm-up',
  TrainPhase.work => 'Work',
  TrainPhase.rest => 'Rest',
  TrainPhase.coolDown => 'Cool-down',
};

/// The strip in words, for a screen reader: "Warm-up 5 min, work 12 min".
String segmentsLabel(List<TrainStepSegment> segments) {
  final Map<TrainPhase, double> sum = <TrainPhase, double>{};
  for (final TrainStepSegment s in segments) {
    sum[s.phase] = (sum[s.phase] ?? 0) + s.seconds;
  }
  return <String>[
    for (final TrainPhase p in TrainPhase.values)
      if (sum[p] case final double seconds)
        '${phaseWord(p).toLowerCase()} about ${(seconds / 60).round().clamp(1, 999)} min',
  ].join(', ');
}

final RegExp _setsSuffix = RegExp(r'\s+\d+×.*$');

/// A step's name without the sets the Watch's short name carries ("Goblet
/// squat 3×8–15").
String stepName(Block b) =>
    b.sets == null ? b.name : b.name.replaceFirst(_setsSuffix, '');

/// "3 × 8–12", "2 × 30 s", "10 min"; null for a step with neither.
String? stepAmount(Block b) {
  if (b.duration case final Duration d) {
    return b.sets != null && b.sets! > 1
        ? '${b.sets} × ${durationWords(d)}'
        : durationWords(d);
  }
  if (b.sets != null && b.reps != null) return '${b.sets} × ${b.reps}';
  if (b.sets case final int sets) {
    return '$sets ${pluralWord(sets, one: 'set', other: 'sets')}';
  }
  return b.reps;
}

/// The session's efforts, each exercise once, in the order they come.
List<Block> sessionExercises(SessionPlan plan) {
  final Set<String> seen = <String>{};
  return <Block>[
    for (final BlockGroup g in plan.groups)
      for (final Block b in g.blocks)
        if (!isRecovery(b, g) && seen.add(b.variant ?? stepName(b))) b,
  ];
}

/// The figure a session is known by: its first lift, else its longest effort.
String mainFigure(SessionPlan plan) {
  final List<Block> all = sessionExercises(
    plan,
  ).where((Block b) => b.moves.isEmpty).toList();
  Duration long(Block b) => b.duration ?? Duration.zero;
  final Block? main =
      all.where((Block b) => b.sets != null).firstOrNull ??
      (all.isEmpty
          ? null
          : all.reduce((Block a, Block b) => long(b) > long(a) ? b : a));
  return main?.figure ?? 'generic';
}

/// The two lines beside a session's length: what it is made of, and how
/// hard. The second is null where the plan sets no target.
({String first, String? second}) sessionLines(SessionPlan plan, {int? hrMax}) {
  final List<Block> work = <Block>[
    for (final BlockGroup g in plan.groups)
      for (int i = 0; i < g.iterations; i++)
        for (final Block b in g.blocks)
          if (!isRecovery(b, g)) b,
  ];
  String? target(Block? b) {
    if (b == null) return null;
    final ({String before, String figure, String after}) t = targetWords(
      b.target,
      hrMax: hrMax,
    );
    final String words = '${t.before}${t.figure}${t.after}';
    return words.isEmpty ? null : words;
  }

  if (work.isEmpty) {
    return (first: '${plan.minutes} min', second: null);
  }
  if (work.any((Block b) => b.sets != null)) {
    final int exercises = sessionExercises(plan).length;
    final int sets = work.fold(0, (int n, Block b) => n + (b.sets ?? 1));
    return (
      first:
          '$exercises ${pluralWord(exercises, one: 'exercise', other: 'exercises')}'
          ' · $sets ${pluralWord(sets, one: 'set', other: 'sets')}',
      second: target(work.first),
    );
  }
  final Block hardest = work.reduce(
    (Block a, Block b) => b.target.high > a.target.high ? b : a,
  );
  final Duration? each = work.first.duration;
  final String first = work.length > 1 && each != null
      ? '${work.length} efforts of ${durationWords(each)}'
      : each != null
      ? '${durationWords(each)} steady'
      : stepName(work.first);
  return (first: first, second: target(hardest));
}

/// A log's session by name: as it was served, else from the table.
String logTitle(SessionLog log, TrainingProfile? profile) =>
    log.served?.spec.title ??
    (profile == null ? null : planForKey(log.sessionKey, profile)?.title) ??
    'Session';

/// What a log's session held, for its strip; null when nothing says.
SessionPlan? logPlan(SessionLog log, TrainingProfile profile, CoachMenu menu) =>
    log.served == null
    ? planForKey(log.sessionKey, profile)
    : planFromSnapshot(log.served!, menu);

// ---------------------------------------------------------------------------
// The week.

/// One session on one day of a week: planned, done, or left.
class PlanEntry {
  const PlanEntry({
    required this.day,
    required this.state,
    required this.title,
    this.minutes,
    this.plan,
    this.session,
    this.log,
    this.owed,
  });

  final DateTime day;
  final TrainSessionState state;
  final String title;
  final int? minutes;

  /// What it holds, for the strip and the preview.
  final SessionPlan? plan;

  /// Set while it is still to do on its day.
  final ScheduledSession? session;
  final SessionLog? log;

  /// Set when it was left and can be made up.
  final OwedSession? owed;
}

class PlanDay {
  const PlanDay(this.day, this.entries);

  final DateTime day;

  /// Empty on a rest day.
  final List<PlanEntry> entries;
}

TrainSessionState _stateOf(SessionOutcome outcome) => switch (outcome) {
  SessionOutcome.done => TrainSessionState.done,
  SessionOutcome.partial => TrainSessionState.partial,
  SessionOutcome.skipped => TrainSessionState.skipped,
};

/// The seven days from [monday]. A past day shows its logs and what the
/// record holds against it (owed, excused, written off); with neither, what
/// the plan had there, as left. Today and later show what is still to do
/// from [ahead] (today first, as `upcoming` gives it) beside what is logged.
List<PlanDay> planWeek({
  required DateTime monday,
  required DateTime now,
  required TrainingProfile profile,
  required List<SessionLog> logs,
  required List<ScheduledSession> ahead,
  required CoachMenu menu,
  List<(LedgerEntry, EntryStatus)> statuses =
      const <(LedgerEntry, EntryStatus)>[],
  List<OwedSession> owed = const <OwedSession>[],
  List<AuthoredWeek> authored = const <AuthoredWeek>[],
}) {
  final DateTime today = startOfDay(now);
  final List<PlanDay> out = <PlanDay>[];
  for (int i = 0; i < 7; i++) {
    final DateTime d = addDays(monday, i);
    final List<PlanEntry> entries = <PlanEntry>[];
    final Set<String> seen = <String>{};
    for (final SessionLog l in logs.reversed) {
      if (!sameDay(l.plannedFor, d)) continue;
      if (l.ref ?? l.makesUp case final String ref) seen.add(ref);
      final SessionPlan? plan = logPlan(l, profile, menu);
      entries.add(
        PlanEntry(
          day: d,
          state: _stateOf(l.outcome),
          title: logTitle(l, profile),
          minutes: l.served?.minutes ?? plan?.minutes,
          plan: plan,
          log: l,
        ),
      );
    }
    bool recorded = false;
    for (final (LedgerEntry e, EntryStatus s) in statuses) {
      if (e.ref.day != d) continue;
      recorded = true;
      if (seen.contains('${e.ref}') ||
          s == EntryStatus.kept ||
          s == EntryStatus.partial ||
          s == EntryStatus.madeUp) {
        continue;
      }
      final OwedSession? open = owed
          .where((OwedSession o) => o.ref == e.ref)
          .firstOrNull;
      entries.add(
        PlanEntry(
          day: d,
          state: s == EntryStatus.owed
              ? TrainSessionState.owed
              : TrainSessionState.skipped,
          title: e.snapshot?.spec.title ?? 'Session',
          minutes: e.snapshot?.minutes,
          plan: e.snapshot == null ? null : planFromSnapshot(e.snapshot!, menu),
          owed: open,
        ),
      );
    }
    if (!d.isBefore(today)) {
      for (final ScheduledSession s in ahead) {
        if (!sameDay(s.at, d)) continue;
        entries.add(
          PlanEntry(
            day: d,
            state: d == today
                ? TrainSessionState.today
                : TrainSessionState.planned,
            title: s.plan.title,
            minutes: s.plan.minutes,
            plan: s.plan,
            session: s,
          ),
        );
      }
    } else if (!recorded) {
      for (final ScheduledSession s in upcoming(
        profile: profile,
        logs: logs,
        readiness: const Readiness.unknown(),
        now: DateTime(d.year, d.month, d.day, 12),
        days: 1,
        authored: authored,
        menu: menu,
      )) {
        entries.add(
          PlanEntry(
            day: d,
            state: TrainSessionState.skipped,
            title: s.plan.title,
            minutes: s.plan.minutes,
            plan: s.plan,
          ),
        );
      }
    }
    out.add(PlanDay(d, entries));
  }
  return out;
}

// ---------------------------------------------------------------------------
// The inbox.

enum InboxKind {
  placement,
  healthAgain,
  nextDay,
  watchFinished,
  debrief,
  owed,
  commitment,
  intake,
  weekToStart,
  watchAsk,
}

/// One thing waiting on the person: a row of Today's inbox, with one action.
class InboxItem {
  const InboxItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.action,
    this.detail,
    this.log,
    this.session,
    this.owed,
    this.intake,
  });

  final InboxKind kind;

  /// Stable while the thing waits, so its row can fold away when answered.
  final String id;
  final String title;
  final String? detail;
  final String action;

  final SessionLog? log;
  final ScheduledSession? session;
  final OwedSession? owed;
  final IntakeCardState? intake;
}

// "today", "yesterday", then the weekday's name, for the middle of a line.
String _dayPhrase(DateTime day, DateTime today) =>
    switch (daysBetween(day, today)) {
      0 => 'today',
      1 => 'yesterday',
      _ => dayWord(day, today),
    };

/// How close a commitment's day must be to wait in the inbox.
const int commitmentDueDays = 1;

/// Everything that needs an answer, most pressing first.
List<InboxItem> inboxOf({
  required TrainingProfile profile,
  required List<SessionLog> logs,
  required DateTime now,
  List<ScheduledSession> finishedOnWatch = const <ScheduledSession>[],
  List<OwedSession> owed = const <OwedSession>[],
  List<CommitmentView> commitments = const <CommitmentView>[],
  IntakeCardState? intake,
  bool weekToStart = false,
  bool watchAsk = false,
  List<CoachMessage> messages = const <CoachMessage>[],
  bool coachOn = false,
}) {
  final DateTime today = startOfDay(now);
  final List<InboxItem> out = <InboxItem>[];
  if (profile.startWeek == null) {
    out.add(
      const InboxItem(
        kind: InboxKind.placement,
        id: 'placement',
        title: 'Where are you starting from?',
        detail: 'Your plan starts at your level',
        action: 'Answer',
      ),
    );
  }
  if (profile.coachSeesHealth && profile.coachHealthSeen < coachHealthWords) {
    out.add(
      const InboxItem(
        kind: InboxKind.healthAgain,
        id: 'health-again',
        title: 'Share more with your coach?',
        detail: 'What it reads from Health has grown',
        action: 'Review',
      ),
    );
  }
  if (awaitingNextDayCheck(logs, now) case final SessionLog log) {
    out.add(
      InboxItem(
        kind: InboxKind.nextDay,
        id: 'next-day-${log.id}',
        title: startOfDay(log.loggedAt ?? log.plannedFor) == today
            ? 'How do you feel now?'
            : 'How do you feel this morning?',
        detail: 'After ${logTitle(log, profile)}',
        action: 'Answer',
        log: log,
      ),
    );
  }
  for (final ScheduledSession s in finishedOnWatch) {
    out.add(
      InboxItem(
        kind: InboxKind.watchFinished,
        id: 'watch-${s.id}',
        title: 'Finished on your Watch',
        detail: '${s.plan.title} · ${dayWord(startOfDay(s.at), today)}',
        action: 'Log it',
        session: s,
      ),
    );
  }
  for (final SessionLog l in logs.reversed) {
    final DebriefWant want = debriefWant(
      l,
      messages: messages,
      now: now,
      coachOn: coachOn,
    );
    if (want == DebriefWant.nothing) continue;
    out.add(
      InboxItem(
        kind: InboxKind.debrief,
        id: 'debrief-${l.id}',
        title: want == DebriefWant.feedback
            ? 'How did it go?'
            : 'Your coach’s debrief',
        detail:
            '${logTitle(l, profile)} · '
            '${dayWord(startOfDay(l.loggedAt!), today)}',
        action: want == DebriefWant.feedback ? 'Finish' : 'Open',
        log: l,
      ),
    );
  }
  if (owed.isNotEmpty) {
    final OwedSession first = owed.first;
    out.add(
      InboxItem(
        kind: InboxKind.owed,
        id: 'owed',
        title: owed.length == 1
            ? 'One session owed'
            : '${owed.length} sessions owed',
        detail:
            '${first.title ?? 'Session'} from ${_dayPhrase(first.ref.day, today)}',
        action: first.entry.snapshot == null ? 'Plan it' : 'Make it up',
        owed: first,
      ),
    );
  }
  for (final CommitmentView c in commitments) {
    if (c.commitment.status != CommitStatus.open ||
        daysBetween(today, c.commitment.by) > commitmentDueDays) {
      continue;
    }
    out.add(
      InboxItem(
        kind: InboxKind.commitment,
        id: 'commitment-${c.commitment.id}',
        title: 'You said: ${c.commitment.what}',
        detail:
            '${commitmentProgressWords(c.commitment, c.have)}'
            ' · ${commitmentByWords(c.commitment.by, today)}',
        action: 'Update',
      ),
    );
  }
  if (intake != null) {
    out.add(
      InboxItem(
        kind: InboxKind.intake,
        id: 'intake',
        title: intake == IntakeCardState.reask
            ? 'Where are you now?'
            : 'Tell your coach about you',
        detail: switch (intake) {
          IntakeCardState.start => 'A few questions, so the plan fits',
          IntakeCardState.resume => 'Some questions are left',
          IntakeCardState.reask => 'A few answers to bring up to date',
        },
        action: switch (intake) {
          IntakeCardState.start => 'Start',
          IntakeCardState.resume => 'Go on',
          IntakeCardState.reask => 'Answer',
        },
        intake: intake,
      ),
    );
  }
  if (weekToStart) {
    out.add(
      const InboxItem(
        kind: InboxKind.weekToStart,
        id: 'week',
        title: 'Your week is not written yet',
        detail: 'Your coach plans it with you',
        action: 'Start it',
      ),
    );
  }
  if (watchAsk) {
    out.add(
      const InboxItem(
        kind: InboxKind.watchAsk,
        id: 'watch-ask',
        title: 'Sessions on your Apple Watch?',
        detail: 'Each day’s session, ready in the Workout app',
        action: 'Allow',
      ),
    );
  }
  return out;
}

/// The sessions finished on the Watch that have no log yet: today's and
/// yesterday's, which is as far back as the Watch reports.
List<ScheduledSession> finishedOnWatch({
  required Set<String> completed,
  required List<ScheduledSession> candidates,
  required List<SessionLog> logs,
}) => completed.isEmpty
    ? const <ScheduledSession>[]
    : <ScheduledSession>[
        for (final ScheduledSession s in candidates)
          if (completed.contains(s.id) && logFor(s, logs) == null) s,
      ];
