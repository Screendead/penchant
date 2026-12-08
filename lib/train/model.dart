// The shapes Train is built from: the programme's sessions as the engine,
// the screen, the notifications and the Watch hand-off all read them. The
// session shape mirrors WorkoutKit's CustomWorkout (warm-up, repeated
// groups, cool-down) so the Watch hand-off is a direct translation.

/// What a session trains. `snack` is a few minutes of movement in the day,
/// never sent to the Watch.
enum SessionKind { walk, easy, intervals, strength, snack }

/// The Watch activity a session runs as. Walks and easy cardio default to
/// walking; the person may pick another in Train's setup.
enum CardioActivity { walking, running, cycling, elliptical, rowing, stairs }

enum TargetType {
  /// Heart rate as a share of the person's maximum, `low` and `high` 0 to 1.
  hrPctMax,

  /// Rate of perceived exertion on Borg's 6 to 20 scale, as the evidence
  /// (docs/fitness/evidence.md) states it; shown with Borg's words.
  rpe,

  /// Reps in reserve at the end of a set.
  rir,
  none,
}

class Target {
  const Target(this.type, [this.low = 0, this.high = 0]);
  const Target.none() : this(TargetType.none);

  final TargetType type;
  final double low;
  final double high;
}

/// One step: a timed stretch of work or rest, or one strength exercise.
class Block {
  const Block({
    required this.name,
    this.duration,
    this.sets,
    this.reps,
    this.restSeconds,
    this.target = const Target.none(),
    this.needs = const <Equipment>{},
    this.cue,
    this.figure,
    this.howTo = const <String>[],
  });

  /// Shown on the Watch as the step's name, so short: "Easy pace",
  /// "Goblet squat 3×10".
  final String name;

  /// Null for a strength exercise, which ends when the person moves on.
  final Duration? duration;
  final int? sets;

  /// "8–12" or "AMRAP"; text because ranges are the point.
  final String? reps;
  final int? restSeconds;
  final Target target;
  final Set<Equipment> needs;

  /// One line of form or feel, shown under the block in the app only.
  final String? cue;

  /// The drawing the session player shows: one of `figureIds`
  /// (lib/train/figures/exercise_figure.dart). Null draws the generic one.
  final String? figure;

  /// Two to four short steps on how to do it, for the session player.
  final List<String> howTo;
}

/// Blocks repeated `iterations` times, as WorkoutKit's IntervalBlock.
class BlockGroup {
  const BlockGroup({required this.blocks, this.iterations = 1});
  final List<Block> blocks;
  final int iterations;
}

/// One session of the programme, before it has a date.
class SessionPlan {
  const SessionPlan({
    required this.key,
    required this.kind,
    required this.title,
    required this.minutes,
    this.warmup = const <Block>[],
    this.groups = const <BlockGroup>[],
    this.cooldown = const <Block>[],
    this.why,
  });

  /// Stable across releases, e.g. `n-w03-int`: logs refer to it.
  final String key;
  final SessionKind kind;

  /// "Easy 30", "4×4 intervals", "Strength A".
  final String title;
  final int minutes;
  final List<Block> warmup;
  final List<BlockGroup> groups;
  final List<Block> cooldown;

  /// One or two sentences on why this session, today, in plain words.
  final String? why;
}

/// The programme's tracks, set by the safety screen.
enum Track {
  /// The progressive programme.
  normal,

  /// Symptom-led pacing: no progression by the calendar, only by how the
  /// person feels the day after.
  pacing,
}

/// What the first-run screen concluded.
enum GateOutcome { normal, pacing, seeDoctor }

enum Equipment { pullUpBar, dumbbells, kettlebell, band, bench }

/// Train's settings, synced as one sealed document per person.
class TrainingProfile {
  const TrainingProfile({
    required this.gate,
    required this.screenedAt,
    required this.startedOn,
    required this.birthYear,
    this.restingHr,
    this.bodyKg,
    this.trainAtMinute = 18 * 60,
    this.weekdays = const <int>{1, 3, 5},
    this.equipment = const <Equipment>{},
    this.cardio = CardioActivity.walking,
    this.notify = true,
    this.coachSeesHealth = false,
    this.pacingFromMinutes,
    this.pacingSeen = false,
  });

  final GateOutcome gate;
  final DateTime screenedAt;

  /// The local midnight the programme began; weeks count from here.
  final DateTime startedOn;
  final int birthYear;

  /// Typed in when Health has none; Health's resting HR wins when present.
  final int? restingHr;

  /// For the readiness rule's alcohol bands and the protein target.
  final double? bodyKg;

  /// Minutes after local midnight for the session's notification.
  final int trainAtMinute;

  /// ISO weekdays (1 Monday … 7 Sunday) for the main sessions.
  final Set<int> weekdays;
  final Set<Equipment> equipment;
  final CardioActivity cardio;
  final bool notify;

  /// Whether a request to the coach (lib/train/coach.dart) carries a weekly
  /// summary of Health's figures. Off unless the person turns it on.
  final bool coachSeesHealth;

  /// How long he said he can walk easily and feel no worse the next day,
  /// asked when the screen paces; pacing starts there. Null starts it at the
  /// shortest walk.
  final int? pacingFromMinutes;

  /// Pacing that a check-in chose (worse the day after a session) and a
  /// re-screen kept: clear answers alone do not end it.
  final bool pacingSeen;

  Track get track => gate == GateOutcome.pacing ? Track.pacing : Track.normal;
}

enum SessionOutcome { done, partial, skipped }

/// How the person felt: straight after, and the next day (the check that
/// catches post-exertional symptoms).
enum Felt { good, fine, drained, worse }

/// A logged session: what was planned, what happened, how it felt.
class SessionLog {
  const SessionLog({
    required this.id,
    required this.sessionKey,
    required this.plannedFor,
    required this.outcome,
    this.loggedAt,
    this.effort,
    this.feltAfter,
    this.feltNextDay,
    this.note,
  });

  final String id;
  final String sessionKey;

  /// The local day the session was planned for.
  final DateTime plannedFor;
  final SessionOutcome outcome;
  final DateTime? loggedAt;

  /// Borg 6 to 20.
  final int? effort;
  final Felt? feltAfter;
  final Felt? feltNextDay;
  final String? note;
}

/// Today's call from the night's recovery signals.
enum ReadinessLevel { go, easy, rest }

class Readiness {
  const Readiness(this.level, [this.reasons = const <String>[]]);
  const Readiness.unknown() : this(ReadinessLevel.go);

  final ReadinessLevel level;

  /// Plain sentences, no figures read from Health: "Your heart was working
  /// harder overnight than usual." Shown on the device only: the coach is
  /// sent [level] alone.
  final List<String> reasons;
}

/// A session with its day and time.
class ScheduledSession {
  const ScheduledSession({
    required this.plan,
    required this.at,
    this.swappedFrom,
  });

  final SessionPlan plan;
  final DateTime at;

  /// The session readiness replaced, when it did.
  final SessionPlan? swappedFrom;

  /// Stable per day and session, so the Watch, the notification and the log
  /// agree: `2026-12-08_n-w03-int`.
  String get id {
    final String d =
        '${at.year.toString().padLeft(4, '0')}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';
    return '${d}_${plan.key}';
  }
}

/// The first-run screen's conclusion and why, in plain words.
class GateResult {
  const GateResult(
    this.outcome, {
    this.waitDays = 0,
    this.reasons = const <String>[],
    this.pacingMinutes,
  });

  final GateOutcome outcome;

  /// Days to wait symptom-free before starting (recent infection symptoms).
  final int waitDays;
  final List<String> reasons;

  /// Pacing's starting walk, from [gatePacingFrom]'s answer; null when the
  /// outcome is not pacing or it was not answered.
  final int? pacingMinutes;
}
