// The ledger of what was scheduled, medals, standing and verdict records
// (docs/fitness/coach-contract.md, "Ledger" and "Rewards and standing").
// Every number here is Claude's choice, not the evidence's. The engine that
// derives owed sessions, streaks, standing and new medals from the ledger and
// the logs is lib/train/coach/ledger_engine.dart (PR 3).

import 'package:tracker/train/coach/actions.dart' show Grade;
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/session_spec.dart';

/// Why a ledger entry was taken off the plan before its day ended.
enum SkipKind {
  /// Owed until made up or written off.
  owed,

  /// Excused by the coach: no standing lost, nothing owed.
  excused,
}

/// What a missed session costs, as the person asked in the intake, frozen on
/// each ledger entry when it is made so a later answer never re-prices it.
enum MissCost {
  /// Standing falls by [standingMissed], the session is owed and the week's
  /// streak breaks: Train as it was before the intake could ask.
  full,

  /// Standing falls by [standingMissedLight], which a make-up wins back; owed
  /// and the streak as [full].
  light,

  /// Nothing lost: no standing, nothing owed, the week judged on the rest.
  none,
}

/// The cost the intake asks for. `style.skip` is the question about exactly
/// this, so its two ends decide; then a yes to `push.noExcuses`, or wanting
/// excuses called out, asks to be held hard; anything else, no answer
/// included, is [MissCost.light].
MissCost missCostFor(IntakeState intake) {
  switch (intakeChoice(intake, 'style.skip')) {
    case skipOwe:
      return MissCost.full;
    case skipLetGo:
      return MissCost.none;
  }
  if (intakeYes(intake, 'push.noExcuses') ?? false) return MissCost.full;
  if (intakeChoice(intake, 'style.excuses') == excusesCallOut) {
    return MissCost.full;
  }
  return MissCost.light;
}

/// One scheduled session, frozen when its day closed or when it was
/// skipped. Whether it was kept is never stored: it is read from the logs.
class LedgerEntry {
  const LedgerEntry({
    required this.ref,
    required this.snapshot,
    required this.closedAt,
    this.skip,
    this.skipWhy,
    this.writtenOffAt,
    this.writeOffWhy,
    this.miss = MissCost.full,
  });

  final SessionRef ref;

  /// Dropped (null) once a done or partial log for [ref] holds its own.
  final SessionSnapshot? snapshot;
  final DateTime closedAt;
  final SkipKind? skip;
  final String? skipWhy;
  final DateTime? writtenOffAt;
  final String? writeOffWhy;

  /// Stamped when the entry is made; an entry stored without one costs
  /// [MissCost.full], as every entry did before.
  final MissCost miss;

  LedgerEntry withoutSnapshot() => LedgerEntry(
    ref: ref,
    snapshot: null,
    closedAt: closedAt,
    skip: skip,
    skipWhy: skipWhy,
    writtenOffAt: writtenOffAt,
    writeOffWhy: writeOffWhy,
    miss: miss,
  );

  LedgerEntry writtenOff(DateTime at, String why) => LedgerEntry(
    ref: ref,
    snapshot: snapshot,
    closedAt: closedAt,
    skip: skip,
    skipWhy: skipWhy,
    writtenOffAt: at,
    writeOffWhy: why,
    miss: miss,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'ref': '$ref',
    'snapshot': ?snapshot?.toJson(),
    'closedAt': instantOut(closedAt),
    'skip': ?skip?.name,
    'skipWhy': ?skipWhy,
    if (writtenOffAt != null) 'writtenOffAt': instantOut(writtenOffAt!),
    'writeOffWhy': ?writeOffWhy,
    if (miss != MissCost.full) 'miss': miss.name,
  };

  static LedgerEntry? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final SessionRef? ref = SessionRef.parse(m['ref']);
    final DateTime? closedAt = instantIn(m['closedAt']);
    if (ref == null || closedAt == null) return null;
    final DateTime? off = instantIn(m['writtenOffAt']);
    return LedgerEntry(
      ref: ref,
      snapshot: SessionSnapshot.fromJson(m['snapshot']),
      closedAt: closedAt,
      skip: byName(SkipKind.values, m['skip']),
      skipWhy: textIn(m['skipWhy'], 200),
      writtenOffAt: off,
      writeOffWhy: off == null ? null : textIn(m['writeOffWhy'], 200),
      miss: byName(MissCost.values, m['miss']) ?? MissCost.full,
    );
  }
}

/// The fixed medals. An id with a trailing `-` takes a count
/// ("streak-12", "block-3", "pb-squat-db"); the rest are awarded once.
class MedalRule {
  const MedalRule(this.id, this.title, this.rule);

  final String id;
  final String title;

  /// The rule in words, as the medals page shows it.
  final String rule;
}

const List<MedalRule> medalRules = <MedalRule>[
  MedalRule('first-session', 'First session', 'Finish your first session.'),
  MedalRule(
    'first-full-week',
    'First full week',
    'Keep every session of a week.',
  ),
  MedalRule('streak-4', 'Four weeks', 'Keep four weeks in a row.'),
  MedalRule('streak-12', 'Twelve weeks', 'Keep twelve weeks in a row.'),
  MedalRule('streak-26', 'Half a year', 'Keep twenty-six weeks in a row.'),
  MedalRule('streak-52', 'A year', 'Keep fifty-two weeks in a row.'),
  MedalRule('sessions-10', 'Ten sessions', 'Finish ten sessions.'),
  MedalRule('sessions-50', 'Fifty sessions', 'Finish fifty sessions.'),
  MedalRule('sessions-100', 'A hundred sessions', 'Finish a hundred sessions.'),
  MedalRule('hours-10', 'Ten hours', 'Train for ten hours in all.'),
  MedalRule('hours-25', 'Twenty-five hours', 'Train for twenty-five hours.'),
  MedalRule('hours-50', 'Fifty hours', 'Train for fifty hours.'),
  MedalRule('hours-100', 'A hundred hours', 'Train for a hundred hours.'),
  MedalRule('km-50', 'Fifty kilometres', 'Cover fifty km in workouts.'),
  MedalRule('km-100', 'A hundred kilometres', 'Cover a hundred km.'),
  MedalRule(
    'km-250',
    'Two hundred and fifty km',
    'Cover two hundred and fifty km.',
  ),
  MedalRule('km-500', 'Five hundred kilometres', 'Cover five hundred km.'),
  MedalRule('block-', 'Block finished', 'Finish a four-week block.'),
  MedalRule('pb-', 'Personal best', 'Beat your best at an exercise.'),
  MedalRule('made-good', 'Made good', 'Make up five owed sessions.'),
];

final RegExp medalIdPattern = RegExp(r'^[a-z][a-z0-9-]{1,50}$');

/// Whether [id] is one of [medalRules] or a counted instance of one.
bool knownMedal(String id) =>
    medalIdPattern.hasMatch(id) &&
    medalRules.any(
      (MedalRule r) => r.id.endsWith('-')
          ? id.startsWith(r.id) && id.length > r.id.length
          : r.id == id,
    );

/// A medal once awarded: kept even if the logs that earned it are deleted.
class MedalAward {
  const MedalAward(this.id, this.at, {this.detail});

  final String id;
  final DateTime at;

  /// A few words: "Goblet squat, 3×14".
  final String? detail;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'at': instantOut(at),
    'detail': ?detail,
  };

  static MedalAward? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final DateTime? at = instantIn(m['at']);
    if (id is! String || !knownMedal(id) || at == null) return null;
    return MedalAward(id, at, detail: textIn(m['detail'], 80));
  }
}

/// A verdict's place in the record; its paragraph is the coachMessages
/// document it was written in, which is never updated.
class VerdictRecord {
  const VerdictRecord({
    required this.week,
    required this.grade,
    required this.at,
    this.messageId,
  });

  final DateTime week;
  final Grade grade;
  final DateTime at;

  /// The coachMessages document holding the paragraph; null while its write
  /// is pending.
  final String? messageId;

  Map<String, Object?> toJson() => <String, Object?>{
    'week': dayOut(week),
    'grade': grade.letter,
    'at': instantOut(at),
    'messageId': ?messageId,
  };

  static VerdictRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? week = dayIn(m['week']);
    final Grade? grade = Grade.read(m['grade']);
    final DateTime? at = instantIn(m['at']);
    if (week == null || grade == null || at == null) return null;
    final Object? id = m['messageId'];
    return VerdictRecord(
      week: week,
      grade: grade,
      at: at,
      messageId: id is String && id.length <= 64 ? id : null,
    );
  }
}

/// A commendation's place in the record, as [VerdictRecord].
class CommendationRecord {
  const CommendationRecord({
    required this.week,
    required this.title,
    required this.at,
    this.messageId,
  });

  /// The Monday of the week it was given in: one a week.
  final DateTime week;
  final String title;
  final DateTime at;
  final String? messageId;

  Map<String, Object?> toJson() => <String, Object?>{
    'week': dayOut(week),
    'title': title,
    'at': instantOut(at),
    'messageId': ?messageId,
  };

  static CommendationRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? week = dayIn(m['week']);
    final String? title = textIn(m['title'], 60);
    final DateTime? at = instantIn(m['at']);
    if (week == null || title == null || at == null) return null;
    final Object? id = m['messageId'];
    return CommendationRecord(
      week: week,
      title: title,
      at: at,
      messageId: id is String && id.length <= 64 ? id : null,
    );
  }
}

// ---------------------------------------------------------------------------
// Standing (Claude's choice): points 0 to 1000, replayed over the ledger in
// day order. Held hard ([MissCost.full]), a miss costs twice what a kept
// session earns, so climbing back takes twice the sessions the fall did.
// By default ([MissCost.light]) it costs half a kept session and a make-up
// wins it all back: evidence.md §7 finds rewarding a return after a miss
// among the best-working programmes and nothing showing that a loss works.

const int standingMax = 1000;
const int standingKept = 20;
const int standingPartial = 5;
const int standingMissed = -40;
const int standingMissedLight = -10;
const int standingMadeUp = 10;
const int standingFullWeek = 20;

/// A workout outside the plan, 20 minutes or more, at most three a week; one
/// the coach rewards on top earns a kept session's points.
const int standingOutside = 10;
const int standingOutsideBonus = 20;

/// A commitment kept or broken: as a session kept or missed when held hard,
/// whatever [MissCost] the person chose, since they gave their word for it.
const int standingCommitKept = 20;
const int standingCommitBroken = -40;

/// What one closed ledger entry (or a kept week, an outside workout or a
/// settled commitment) did.
enum StandingEvent {
  kept,
  partial,
  missed,
  missedLight,
  excused,
  madeUp,
  fullWeek,
  outside,
  outsideBonus,
  commitKept,
  commitBroken,
}

int standingStep(int points, StandingEvent event) {
  final int delta = switch (event) {
    StandingEvent.kept => standingKept,
    StandingEvent.partial => standingPartial,
    StandingEvent.missed => standingMissed,
    StandingEvent.missedLight => standingMissedLight,
    StandingEvent.excused => 0,
    StandingEvent.madeUp => standingMadeUp,
    StandingEvent.fullWeek => standingFullWeek,
    StandingEvent.outside => standingOutside,
    StandingEvent.outsideBonus => standingOutsideBonus,
    StandingEvent.commitKept => standingCommitKept,
    StandingEvent.commitBroken => standingCommitBroken,
  };
  return (points + delta).clamp(0, standingMax);
}

/// The ranks, lowest first, and the points each starts at.
const List<({String name, int from})> standingLevels =
    <({String name, int from})>[
      (name: 'Unproven', from: 0),
      (name: 'Showing up', from: 100),
      (name: 'Regular', from: 200),
      (name: 'Committed', from: 350),
      (name: 'Consistent', from: 500),
      (name: 'Disciplined', from: 650),
      (name: 'Relentless', from: 800),
      (name: 'Unbreakable', from: 950),
    ];

/// The index into [standingLevels] for [points].
int standingLevel(int points) {
  int level = 0;
  for (int i = 0; i < standingLevels.length; i++) {
    if (points >= standingLevels[i].from) level = i;
  }
  return level;
}
