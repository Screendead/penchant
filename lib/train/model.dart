// The shapes Train is built from: the programme's sessions as the engine,
// the screen, the notifications and the Watch hand-off all read them. The
// session shape mirrors WorkoutKit's CustomWorkout (warm-up, repeated
// groups, cool-down) so the Watch hand-off is a direct translation.

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/read.dart' show intIn, mapIn;
import 'package:tracker/train/coach/session_spec.dart' show SessionSnapshot;
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/supermarket.dart';
import 'package:tracker/train/loads.dart';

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

/// One move of a timed step that holds several, shown in turn inside the
/// one step (docs/fitness/coach-contract.md, "Moves").
class BlockMove {
  const BlockMove({
    required this.variant,
    required this.name,
    required this.duration,
    this.figure,
    this.cue,
  });

  /// The move's menu id.
  final String variant;
  final String name;
  final Duration duration;

  /// One of `figureIds`; null draws the generic one.
  final String? figure;
  final String? cue;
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
    this.variant,
    this.kg,
    this.load,
    this.bounds,
    this.moves = const <BlockMove>[],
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

  /// The coach's menu id (lib/train/coach/menu.dart); null on a block built
  /// before ids, which snapshotOf reads from its figure.
  final String? variant;

  /// The load the coach set for one implement, in kilograms: each dumbbell
  /// or kettlebell, a bar with its plates, a machine's stack.
  final double? kg;

  /// Which of the kit's loads the exercise takes; null for bodyweight, a
  /// band or a timed step.
  final LoadKind? load;

  /// The ranges the coach holds the step to; null leaves it to the
  /// device's defaults.
  final StepBounds? bounds;

  /// A timed step's moves in turn, their lengths adding up to [duration];
  /// empty for a step that is one move.
  final List<BlockMove> moves;

  /// This block with the doses given; everything else it holds stays.
  Block copyWith({String? name, int? sets, Target? target}) => Block(
    name: name ?? this.name,
    duration: duration,
    sets: sets ?? this.sets,
    reps: reps,
    restSeconds: restSeconds,
    target: target ?? this.target,
    needs: needs,
    cue: cue,
    figure: figure,
    howTo: howTo,
    variant: variant,
    kg: kg,
    load: load,
    bounds: bounds,
    moves: moves,
  );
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
    this.hrStop,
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

  /// The heart rate at which the session stops whatever the step, in whole
  /// percent of the person's maximum; null leaves it to the device's
  /// default.
  final int? hrStop;

  /// This session with the parts given; everything else it holds stays.
  SessionPlan copyWith({
    String? key,
    int? minutes,
    List<Block>? warmup,
    List<BlockGroup>? groups,
    List<Block>? cooldown,
    String? why,
  }) => SessionPlan(
    key: key ?? this.key,
    kind: kind,
    title: title,
    minutes: minutes ?? this.minutes,
    warmup: warmup ?? this.warmup,
    groups: groups ?? this.groups,
    cooldown: cooldown ?? this.cooldown,
    why: why ?? this.why,
    hrStop: hrStop,
  );
}

enum Equipment {
  pullUpBar,
  dumbbells,
  kettlebell,
  band,
  bench,

  /// A gym: barbells and a rack, cable stations and machines, as well as
  /// dumbbells and benches. Only the coach's gym menu (gym_menu.dart) needs
  /// it; the table programme serves home exercises.
  gym,
}

/// The Health switch's words: 1 named the weekly summary, 2 adds daily steps
/// and workout minutes, 3 each workout (type, time, minutes, distance and
/// average heart rate), each session's heart rate against its target and
/// the weekly body weight trend, 4 the heart rate during a session when it
/// leaves the range the coach set, 5 a scale's latest body fat.
const int coachHealthWords = 5;

/// The words version that daily steps and workout minutes need.
const int coachHealthSeriesWords = 2;

/// The words version that each workout, each session's heart rate against
/// its target and the weight trend need.
const int coachHealthDetailWords = 3;

/// The words version that the heart rate during a session needs: the
/// request's `live.hr`, and the measured value of a heart-rate breach.
const int coachHealthLiveWords = 4;

/// The words version that a scale's body fat from Health needs: one of the
/// request's `body.fat`.
const int coachHealthBodyFatWords = 5;

/// A part of a household member's summary that goes to the other member's
/// phone, sealed, and from there to their coach (docs/design/household.md).
enum HouseholdShare { diet, targets, cooking }

/// The "What you share" page's words: 1 names diet and allergies (pattern,
/// avoids, allergies, dislikes, meals a day), nutrition targets (calories,
/// protein and the other targets the coach set) and cooking (skill, time on
/// a weeknight and at the weekend, what the person is willing to make). A
/// wider version is agreed to again before more goes.
const int householdShareWords = 1;

/// The longest household name kept.
const int householdNameMax = 40;

/// Train's settings, synced as one sealed document per person.
class TrainingProfile {
  const TrainingProfile({
    required this.weekSetAt,
    required this.startedOn,
    required this.birthYear,
    this.startWeek,
    this.restingHr,
    this.bodyKg,
    this.trainAtMinute = 18 * 60,
    this.weekdays = const <int>{1, 3, 5},
    this.equipment = const <Equipment>{},
    this.cardio = CardioActivity.walking,
    this.notify = true,
    this.coachSeesHealth = false,
    this.coachHealthSeen = 0,
    this.liftsInPounds = false,
    this.kit,
    this.householdName,
    this.buying,
    this.foodBudget,
    this.supermarket,
    this.householdShares = HouseholdShare.values,
    this.householdShareSeen = 0,
  });

  /// When the plan was last placed at [startWeek]: the replay starts here,
  /// and logs from before it are history.
  final DateTime weekSetAt;

  /// The local midnight the programme began.
  final DateTime startedOn;
  final int birthYear;

  /// The programme week the plan starts from at [weekSetAt], 1 to
  /// `programmeWeeks()`. Null in profiles saved before it existed: the
  /// person has not been asked yet.
  final int? startWeek;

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

  /// Whether a request to the coach (lib/train/coach/turn.dart) carries a weekly
  /// summary of Health's figures. Off unless the person turns it on.
  final bool coachSeesHealth;

  /// The version of the Health switch's words the person last agreed to:
  /// the coach gets only what the words at that version named.
  final int coachHealthSeen;

  /// Weights in the session player in pounds; stored in kilograms either way.
  final bool liftsInPounds;

  /// The loads the dumbbells and kettlebells can be set to; null until the
  /// person sets them up, and then any load is taken.
  final KitLoads? kit;

  /// The first name or nickname a household's other member sees, at most
  /// [householdNameMax] characters.
  final String? householdName;

  /// How much a meal plan may buy; null for not said.
  final BuyingLevel? buying;

  /// The weekly food budget; null for none.
  final FoodBudget? foodBudget;

  /// Where the shopping list's lines search; null for none.
  final Supermarket? supermarket;

  /// The household switches that are on; all of them unless the person
  /// turned one off.
  final List<HouseholdShare> householdShares;

  /// The version of the household words the person last agreed to: a part
  /// goes only while its switch is on and this is at least
  /// [householdShareWords].
  final int householdShareSeen;

  bool sharesWithHousehold(HouseholdShare part) =>
      householdShareSeen >= householdShareWords &&
      householdShares.contains(part);

  TrainingProfile copyWith({
    DateTime? weekSetAt,
    DateTime? startedOn,
    int? birthYear,
    int? startWeek,
    int? restingHr,
    double? bodyKg,
    int? trainAtMinute,
    Set<int>? weekdays,
    Set<Equipment>? equipment,
    CardioActivity? cardio,
    bool? notify,
    bool? coachSeesHealth,
    int? coachHealthSeen,
    bool? liftsInPounds,
    KitLoads? kit,
    String? Function()? householdName,
    BuyingLevel? Function()? buying,
    FoodBudget? Function()? foodBudget,
    Supermarket? Function()? supermarket,
    List<HouseholdShare>? householdShares,
    int? householdShareSeen,
  }) => TrainingProfile(
    weekSetAt: weekSetAt ?? this.weekSetAt,
    startedOn: startedOn ?? this.startedOn,
    birthYear: birthYear ?? this.birthYear,
    startWeek: startWeek ?? this.startWeek,
    restingHr: restingHr ?? this.restingHr,
    bodyKg: bodyKg ?? this.bodyKg,
    trainAtMinute: trainAtMinute ?? this.trainAtMinute,
    weekdays: weekdays ?? this.weekdays,
    equipment: equipment ?? this.equipment,
    cardio: cardio ?? this.cardio,
    notify: notify ?? this.notify,
    coachSeesHealth: coachSeesHealth ?? this.coachSeesHealth,
    coachHealthSeen: coachHealthSeen ?? this.coachHealthSeen,
    liftsInPounds: liftsInPounds ?? this.liftsInPounds,
    kit: kit ?? this.kit,
    householdName: householdName == null ? this.householdName : householdName(),
    buying: buying == null ? this.buying : buying(),
    foodBudget: foodBudget == null ? this.foodBudget : foodBudget(),
    supermarket: supermarket == null ? this.supermarket : supermarket(),
    householdShares: householdShares ?? this.householdShares,
    householdShareSeen: householdShareSeen ?? this.householdShareSeen,
  );
}

/// Kilograms in a pound.
const double kgPerPound = 0.45359237;

/// Most set results one log keeps (docs/fitness/coach-contract.md).
const int maxSetResults = 24;

/// One set as done: a strength set's reps and load, or a hold's seconds.
/// [step] indexes the served snapshot's steps (warm-up, each group's steps
/// once, cool-down).
class SetLog {
  const SetLog({required this.step, this.reps, this.kg, this.seconds});

  final int step;
  final int? reps;

  /// Always kilograms; a profile in pounds converts at the edges.
  final double? kg;
  final int? seconds;

  Map<String, Object?> toJson() => <String, Object?>{
    'step': step,
    'reps': ?reps,
    if (kg case final double k) 'kg': (k * 100).round() / 100,
    'seconds': ?seconds,
  };

  /// Null when the step will not read or the set holds nothing.
  static SetLog? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? step = json['step'];
    final Object? reps = json['reps'];
    final Object? kg = json['kg'];
    final Object? seconds = json['seconds'];
    if (step is! int || step < 0 || step > 19) return null;
    final SetLog s = SetLog(
      step: step,
      reps: reps is int && reps >= 0 && reps <= 500 ? reps : null,
      kg: kg is num && kg.isFinite && kg >= 0 && kg <= 1000
          ? kg.toDouble()
          : null,
      seconds: seconds is int && seconds > 0 && seconds <= 3600
          ? seconds
          : null,
    );
    return s.reps == null && s.seconds == null ? null : s;
  }
}

enum SessionOutcome { done, partial, skipped }

/// Most marks a log's timeline keeps.
const int maxTimelineMarks = 80;

/// What a session was doing from [atSec] seconds after its start: the step
/// at [step] in `SessionSpec.steps`, or with [rest] the rest that followed
/// it.
class StepMark {
  const StepMark({required this.step, required this.atSec, this.rest = false});

  final int step;
  final int atSec;
  final bool rest;

  /// The log's `tl`: for each mark its step (plus 100 for a rest) and its
  /// seconds, one flat list.
  static List<int> toStored(List<StepMark> marks) => <int>[
    for (final StepMark m in marks.take(maxTimelineMarks))
      if (m.step >= 0 &&
          m.step <= 19 &&
          m.atSec >= 0 &&
          m.atSec <= 86400) ...<int>[m.rest ? m.step + 100 : m.step, m.atSec],
  ];

  /// Never throws; a pair that will not read is left out.
  static List<StepMark> fromStored(Object? json) {
    if (json is! List) return const <StepMark>[];
    final List<StepMark> out = <StepMark>[];
    for (
      int i = 0;
      i + 1 < json.length && out.length < maxTimelineMarks;
      i += 2
    ) {
      final int? at = intIn(json[i + 1], 0, 86400);
      final int? step = intIn(json[i], 0, 19) ?? intIn(json[i], 100, 119);
      if (at == null || step == null) continue;
      out.add(StepMark(step: step % 100, atSec: at, rest: step >= 100));
    }
    return out;
  }
}

/// A session's heart rate from its Health workout, read on the device:
/// minutes against each step's heart-rate target, and the beats per minute.
class SessionHeart {
  const SessionHeart({
    required this.minutes,
    required this.avgBpm,
    required this.maxBpm,
    this.below = 0,
    this.within = 0,
    this.above = 0,
  });

  /// The workout's length.
  final int minutes;
  final int avgBpm;
  final int maxBpm;

  /// Minutes of steps with a heart-rate target, by where the minute's mean
  /// fell; zero all three when the session had no such step.
  final int below;
  final int within;
  final int above;

  int get targeted => below + within + above;

  // Short keys: the log's whole envelope must stay inside the sealed field's
  // 4 KiB.
  Map<String, Object?> toJson() => <String, Object?>{
    'm': minutes,
    'a': avgBpm,
    'x': maxBpm,
    if (targeted > 0) ...<String, Object?>{'b': below, 'i': within, 'o': above},
  };

  /// Never throws; null for anything out of range.
  static SessionHeart? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final int? minutes = intIn(m['m'], 1, 600);
    final int? avg = intIn(m['a'], 30, 250);
    final int? max = intIn(m['x'], 30, 250);
    if (minutes == null || avg == null || max == null || max < avg) {
      return null;
    }
    final int below = intIn(m['b'], 0, 600) ?? 0;
    final int within = intIn(m['i'], 0, 600) ?? 0;
    final int above = intIn(m['o'], 0, 600) ?? 0;
    if (below + within + above > minutes) return null;
    return SessionHeart(
      minutes: minutes,
      avgBpm: avg,
      maxBpm: max,
      below: below,
      within: within,
      above: above,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SessionHeart &&
      other.minutes == minutes &&
      other.avgBpm == avgBpm &&
      other.maxBpm == maxBpm &&
      other.below == below &&
      other.within == within &&
      other.above == above;

  @override
  int get hashCode =>
      Object.hash(minutes, avgBpm, maxBpm, below, within, above);
}

/// How the person felt: straight after, and the next morning.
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
    this.served,
    this.ref,
    this.makesUp,
    this.results = const <SetLog>[],
    this.heart,
    this.feedback,
    this.breaches = const <BreachRecord>[],
    this.startedAt,
    this.timeline = const <StepMark>[],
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

  /// The session as it was served; absent on logs from before snapshots,
  /// which rebuild from [sessionKey].
  final SessionSnapshot? served;

  /// The coach's handle for the scheduled session, `2026-12-10/1`.
  final String? ref;

  /// The ref of the owed session this one makes up.
  final String? makesUp;

  /// The sets as done, at most [maxSetResults]; personal bests read these.
  final List<SetLog> results;

  /// Heart rate from the matching Health workout, once one was found.
  final SessionHeart? heart;

  /// What the person said of the session afterwards.
  final SessionFeedback? feedback;

  /// The bounds broken during the session and what was decided, at most
  /// [maxLogBreaches].
  final List<BreachRecord> breaches;

  /// When Start was tapped in the player; null on a session logged without
  /// it.
  final DateTime? startedAt;

  /// Where the session was from [startedAt] on, at most
  /// [maxTimelineMarks]: what the history graph shades the heart rate by.
  /// Never sent.
  final List<StepMark> timeline;

  /// A movement snack's (`snackSession`, `stairSnackSession`): not a
  /// session of the plan, so nothing counts it as one, asks how it went or
  /// takes it for the day's session.
  bool get isSnack => sessionKey == 'snack' || sessionKey.startsWith('snack-');

  SessionLog withNextDay(Felt felt) => _with(feltNextDay: felt);

  SessionLog withHeart(SessionHeart heart) => _with(heart: heart);

  /// This log with its sets corrected.
  SessionLog withResults(List<SetLog> results) =>
      _with(results: results.take(maxSetResults).toList());

  SessionLog withFeedback(SessionFeedback feedback) =>
      _with(feedback: feedback);

  /// This log with [note] as its note; null or blank removes it.
  SessionLog withNote(String? note) =>
      _with(note: (note == null || note.trim().isEmpty ? null : note.trim(),));

  SessionLog _with({
    Felt? feltNextDay,
    SessionHeart? heart,
    List<SetLog>? results,
    SessionFeedback? feedback,
    (String?,)? note,
  }) => SessionLog(
    id: id,
    sessionKey: sessionKey,
    plannedFor: plannedFor,
    outcome: outcome,
    loggedAt: loggedAt,
    effort: effort,
    feltAfter: feltAfter,
    feltNextDay: feltNextDay ?? this.feltNextDay,
    note: note == null ? this.note : note.$1,
    served: served,
    ref: ref,
    makesUp: makesUp,
    results: results ?? this.results,
    heart: heart ?? this.heart,
    feedback: feedback ?? this.feedback,
    breaches: breaches,
    startedAt: startedAt,
    timeline: timeline,
  );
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
    this.ref,
  });

  final SessionPlan plan;
  final DateTime at;

  /// The coach's handle for it, `2026-12-10/1`: the authored week's, or
  /// the table's day and its place in the day.
  final String? ref;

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
