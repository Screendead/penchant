// The session player's steps and its timekeeping, pure Dart. Every timer is
// an end time on the wall clock, so a step is right after the screen locks or
// the app sleeps: the next tick catches up through whatever ended meanwhile.
// The run also keeps what the session leaves behind: each set as done, and
// where the session was when.

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart' show coachMenu, variantForFigure;
import 'package:tracker/train/widgets/train_words.dart';

enum PlayerStepKind {
  /// Runs for [PlayerStep.duration] after a lead-in.
  timed,

  /// A strength set: ends when the person says it is done.
  set,

  /// Starts on its own after a set and runs for [PlayerStep.duration].
  rest,
}

class PlayerStep {
  const PlayerStep({
    required this.kind,
    required this.block,
    required this.section,
    this.duration,
    this.set,
    this.sets,
    this.side,
    this.stepIndex,
    this.slot = 0,
    this.part = 0,
    this.round = 1,
    this.place = StepPlace.main,
    this.boundsKind = StepKind.easy,
    this.cardio = true,
  });

  final PlayerStepKind kind;

  /// The block this step does; for a rest, the one done just before it.
  final Block block;

  /// "Warm-up", "Round 2 of 4", "Cool-down"; empty for the main part.
  final String section;
  final Duration? duration;

  /// 1-based set of [sets], for strength blocks.
  final int? set;
  final int? sets;

  /// 1 or 2 for a hold done on each side in turn.
  final int? side;

  /// The block's index among the served snapshot's steps (warm-up, each
  /// group's steps once, cool-down), which a set's result names; null past
  /// what a snapshot keeps.
  final int? stepIndex;

  /// A strength set or a timed hold: what a set result records.
  bool get recordable =>
      stepIndex != null &&
      (kind == PlayerStepKind.set ||
          (kind == PlayerStepKind.timed && set != null));

  /// The block's place in [SessionSpec.steps]: the index the coach's
  /// `adjust_dose` names.
  final int slot;

  /// 0 for the warm-up, 1 onwards for each group, then the cool-down.
  final int part;

  /// The group's round, 1-based.
  final int round;

  /// Whether the block is in the warm-up, the main part or the cool-down.
  final StepPlace place;

  /// What the block is for its bounds: the range it defaults to and how
  /// long its heart rate must stay outside one (`stepKind`).
  final StepKind boundsKind;

  /// False for breathing, mobility and stretching, which default to no low
  /// end of heart rate.
  final bool cardio;

  /// The block's index in `SessionSpec.steps` as a breach, a timeline mark
  /// and the request's `live.step` name it.
  int get specStep => stepIndex ?? slot.clamp(0, 19);
}

// Each timed menu id's class, whichever cardio activity the person picked.
final Map<String, VariantClass> _timedClass = <String, VariantClass>{
  for (final CardioActivity c in CardioActivity.values)
    for (final MenuItem m in coachMenu(
      const <Equipment>{},
      cardio: c,
    ).items.values)
      if (m.variantClass != VariantClass.strength) m.id: m.variantClass,
};

// A timed block is cardio unless its id says breathing, mobility or
// stretching; one with no id reads as the walk a snapshot would call it.
bool _isCardio(Block b) {
  if (b.duration == null) return false;
  final String? id = b.variant ?? variantForFigure(b.figure);
  return id == null || _timedClass[id] != VariantClass.mobility;
}

/// Whether [a] comes before (negative), at (0) or after [b] in a session,
/// whichever plan each was made from.
int stepOrder(PlayerStep a, PlayerStep b) {
  for (final (int x, int y) in <(int, int)>[
    (a.part, b.part),
    (a.round, b.round),
    (a.slot, b.slot),
    (a.set ?? 1, b.set ?? 1),
    (a.side ?? 1, b.side ?? 1),
    (
      a.kind == PlayerStepKind.rest ? 1 : 0,
      b.kind == PlayerStepKind.rest ? 1 : 0,
    ),
  ]) {
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

final RegExp _hold = RegExp(r'(\d+)(?:–(\d+))? s');

/// The plan as the steps the player walks through: warm-up, each group as
/// many times as it repeats, each strength block as its sets with a rest
/// after each but the session's last, then the cool-down. A hold ("20–40 s")
/// is timed at the top of its range, each side in turn where it is per side.
List<PlayerStep> playerSteps(SessionPlan plan) {
  final List<PlayerStep> steps = <PlayerStep>[];

  void add(
    Block b,
    String section,
    int? index,
    int slot,
    int part,
    int round, {
    StepPlace place = StepPlace.main,
    bool first = true,
  }) {
    final StepKind boundsKind = stepKind(
      session: plan.kind,
      place: place,
      block: b,
      first: first,
    );
    final bool cardio = _isCardio(b);
    if (b.duration case final Duration d) {
      steps.add(
        PlayerStep(
          kind: PlayerStepKind.timed,
          block: b,
          section: section,
          duration: d,
          stepIndex: index,
          slot: slot,
          part: part,
          round: round,
          place: place,
          boundsKind: boundsKind,
          cardio: cardio,
        ),
      );
      return;
    }
    final int sets = b.sets ?? 1;
    final String reps = b.reps ?? '';
    final RegExpMatch? hold = _hold.firstMatch(reps);
    final bool perSide = reps.contains('each side');
    for (int set = 1; set <= sets; set++) {
      if (hold != null) {
        final Duration d = Duration(
          seconds: int.parse(hold.group(2) ?? hold.group(1)!),
        );
        for (int side = 1; side <= (perSide ? 2 : 1); side++) {
          steps.add(
            PlayerStep(
              kind: PlayerStepKind.timed,
              block: b,
              section: section,
              duration: d,
              set: set,
              sets: sets,
              side: perSide ? side : null,
              stepIndex: index,
              slot: slot,
              part: part,
              round: round,
              place: place,
              boundsKind: boundsKind,
              cardio: cardio,
            ),
          );
        }
      } else {
        steps.add(
          PlayerStep(
            kind: PlayerStepKind.set,
            block: b,
            section: section,
            set: set,
            sets: sets,
            stepIndex: index,
            slot: slot,
            part: part,
            round: round,
            place: place,
            boundsKind: boundsKind,
            cardio: cardio,
          ),
        );
      }
      if (b.restSeconds case final int rest) {
        steps.add(
          PlayerStep(
            kind: PlayerStepKind.rest,
            block: b,
            section: section,
            duration: Duration(seconds: rest),
            set: set,
            sets: sets,
            stepIndex: index,
            slot: slot,
            part: part,
            round: round,
            place: place,
            boundsKind: boundsKind,
            cardio: cardio,
          ),
        );
      }
    }
  }

  // Indexes as snapshotOf (programme.dart) keeps them: at most 4 warm-up
  // steps, 8 groups of 8, 4 cool-down.
  int next = 0;
  int? indexOf(int i, int keep) => i < keep ? next++ : null;
  int slot = 0;
  for (final (int i, Block b) in plan.warmup.indexed) {
    add(b, 'Warm-up', indexOf(i, 4), slot++, 0, 1, place: StepPlace.warmup);
  }
  final List<List<int?>> groupIndex = <List<int?>>[
    for (final (int gi, BlockGroup g) in plan.groups.indexed)
      <int?>[
        for (final (int i, Block _) in g.blocks.indexed)
          gi < 8 ? indexOf(i, 8) : null,
      ],
  ];
  // A cardio plan's last work rep is a group of its own (no recovery after
  // it), so rounds count across the groups.
  final int rounds = plan.groups.fold(
    0,
    (int sum, BlockGroup g) => sum + g.iterations,
  );
  int round = 0;
  for (final (int gi, BlockGroup g) in plan.groups.indexed) {
    for (int i = 0; i < g.iterations; i++) {
      round++;
      for (final (int bi, Block b) in g.blocks.indexed) {
        add(
          b,
          rounds > 1 ? 'Round $round of $rounds' : '',
          groupIndex[gi][bi],
          slot + bi,
          gi + 1,
          i + 1,
          first: bi == 0,
        );
      }
    }
    slot += g.blocks.length;
  }
  // A rest is only ever between sets: none after the session's last.
  if (steps.isNotEmpty && steps.last.kind == PlayerStepKind.rest) {
    steps.removeLast();
  }
  for (final (int i, Block b) in plan.cooldown.indexed) {
    add(
      b,
      'Cool-down',
      indexOf(i, 4),
      slot++,
      plan.groups.length + 1,
      1,
      place: StepPlace.cooldown,
    );
  }
  return steps;
}

enum PlayerPhase {
  /// Not begun: the first step waits for Start.
  ready,

  /// The 3-2-1 before a timed step.
  leadIn,

  /// A timed step or a rest counting down.
  running,

  /// A set, waiting for Done.
  waiting,

  /// The session's last step, timed, past its planned time: it runs on
  /// until the person finishes it ([SessionRun.runsOn]).
  over,
  finished,
}

/// The last reps and load done of an exercise, to fill a set in with.
typedef LastDone = ({int? reps, double? kg});

/// The move under way of a timed step that holds several
/// ([SessionRun.move]): which of how many, how long it runs and has left,
/// when it ends on the wall clock (null while the clock is stopped), and
/// the move after it.
typedef MoveNow = ({
  int index,
  int count,
  BlockMove move,
  BlockMove? next,
  Duration length,
  Duration left,
  DateTime? endsAt,
});

/// A set the run holds as done: [at] is its player step.
typedef DoneSet = ({int at, SetLog log, bool struck});

final RegExp _firstNumber = RegExp(r'\d+');

/// Where the player is. Changes only through its methods, each of which reads
/// the injected clock.
class SessionRun {
  /// [kit] is the person's real loads, which a set's load steps through;
  /// [lastSets] what was done last time by variant id, which fills a set
  /// in; [inPounds] the unit a load steps by when the kit gives no list
  /// (5 lb, else 2.5 kg).
  /// [runsOn]: the last step, when timed, does not end the session at its
  /// planned time but runs on ([PlayerPhase.over]) until the person
  /// finishes; else the clock ends it.
  SessionRun(
    this.steps, {
    required DateTime Function() now,
    this.kit,
    this.lastSets = const <String, LastDone>{},
    this.inPounds = false,
    this.runsOn = false,
  }) : _now = now;

  static const Duration leadIn = Duration(seconds: 3);
  static const Duration moreRest = Duration(seconds: 15);

  final List<PlayerStep> steps;
  final DateTime Function() _now;
  final KitLoads? kit;
  final Map<String, LastDone> lastSets;
  final bool inPounds;
  final bool runsOn;

  int _index = 0;
  PlayerPhase _phase = PlayerPhase.ready;
  DateTime? _endsAt;
  Duration? _leftWhenPaused;
  DateTime? _startedAt;
  DateTime? _pausedAt;
  DateTime? _finishedAt;
  Duration _pausedFor = Duration.zero;
  bool _held = false;
  bool _endedEarly = false;
  bool _cut = false;

  // [elapsed] when the last step's planned time ran out.
  Duration? _overFrom;

  // By player step: each set as filled in, those confirmed (a set by Done,
  // a hold by its time), and those the person then said they did not do.
  final Map<int, SetLog> _entries = <int, SetLog>{};
  final Set<int> _confirmed = <int>{};
  final Set<int> _struck = <int>{};

  final List<StepMark> _marks = <StepMark>[];

  int get index => _index;
  PlayerPhase get phase => _phase;
  PlayerStep get step => steps[_index];
  PlayerStep? get nextStep =>
      _index + 1 < steps.length ? steps[_index + 1] : null;
  bool get started => _startedAt != null;
  bool get paused => _pausedAt != null;
  bool get finished => _phase == PlayerPhase.finished;
  bool get over => _phase == PlayerPhase.over;

  /// Whether the step under way is the last and will run on past its
  /// planned time.
  bool get lastRunsOn =>
      runsOn &&
      !finished &&
      steps.isNotEmpty &&
      _index == steps.length - 1 &&
      step.kind == PlayerStepKind.timed;

  /// How long the last step has run past its planned time, less pauses;
  /// null unless [over] (or finished from it).
  Duration? get overBy {
    final Duration? from = _overFrom;
    return from == null ? null : elapsed - from;
  }

  /// When the last step's planned time ran out, moved on by any pause since:
  /// counting up from here gives [overBy]. Null unless [over] and running.
  DateTime? get overSince {
    final DateTime? start = _startedAt;
    final Duration? from = _overFrom;
    if (!over || paused || start == null || from == null) return null;
    return start.add(_pausedFor + from);
  }

  /// When Start was tapped.
  DateTime? get startedAt => _startedAt;

  /// Paused by [hold]: only [release] (or a verdict's operation) moves it
  /// on, whatever asks to resume.
  bool get held => _held;

  /// Ended by [endEarly]: it cannot be resumed.
  bool get endedEarly => _endedEarly;

  /// How far the session went: done when it ran to its end, partial when
  /// it was ended early, cut short to the cool-down or is not over.
  SessionOutcome get outcome => finished && !_endedEarly && !_cut
      ? SessionOutcome.done
      : SessionOutcome.partial;

  /// Time left on the lead-in, step or rest; null for a set or when not
  /// counting.
  Duration? get remaining {
    if (_leftWhenPaused case final Duration left) return left;
    final DateTime? end = _endsAt;
    if (end == null) return null;
    final Duration left = end.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  /// When the lead-in, timed step or rest now counting ends; null for a set,
  /// while paused and when not counting.
  DateTime? get endsAt => paused || finished ? null : _endsAt;

  /// When the clock alone will move the player on, as long as nobody touches
  /// it: each step's start (`step` its index; `steps.length` for the end of
  /// the last step, which ends the session unless [lastRunsOn]), up to
  /// [within] from now and at most [max] of them. Stops at a set, which
  /// waits for Done; empty while paused, at a set or [over].
  List<({DateTime at, int step})> changesAhead(
    Duration within, {
    int max = 12,
  }) {
    final List<({DateTime at, int step})> out = <({DateTime at, int step})>[];
    final DateTime? end = endsAt;
    if (end == null) return out;
    final DateTime limit = _now().add(within);
    DateTime at = _phase == PlayerPhase.leadIn ? end.add(step.duration!) : end;
    for (int i = _index + 1; out.length < max && !at.isAfter(limit); i++) {
      out.add((at: at, step: i));
      if (i >= steps.length) break;
      final PlayerStep s = steps[i];
      switch (s.kind) {
        case PlayerStepKind.set:
          return out;
        case PlayerStepKind.rest:
          at = at.add(s.duration!);
        case PlayerStepKind.timed:
          at = at.add(leadIn + s.duration!);
      }
    }
    return out;
  }

  /// The share of the current timed step or rest gone, 0 to 1; 0 in the
  /// lead-in.
  double get stepDone {
    if (over) return 1;
    final Duration? d = step.duration;
    final Duration? left = remaining;
    if (_phase != PlayerPhase.running || d == null || left == null) return 0;
    if (d == Duration.zero) return 1;
    return (1 - left.inMilliseconds / d.inMilliseconds).clamp(0, 1);
  }

  /// The move under way when the current step is a timed one holding
  /// several: the first before Start and through the lead-in, then each in
  /// turn as its time comes, the last running to the step's end. Null for
  /// any other step and once finished. A move is never a step of its own.
  MoveNow? get move {
    if (finished || steps.isEmpty) return null;
    final List<BlockMove> moves = step.block.moves;
    final Duration? d = step.duration;
    if (moves.length < 2 || step.kind != PlayerStepKind.timed || d == null) {
      return null;
    }
    final Duration into = switch (_phase) {
      PlayerPhase.running => d - (remaining ?? Duration.zero),
      PlayerPhase.over => d,
      _ => Duration.zero,
    };
    final DateTime? end = started ? endsAt : null;
    Duration from = Duration.zero;
    for (final (int i, BlockMove m) in moves.indexed) {
      final bool last = i == moves.length - 1;
      Duration to = last ? d : from + m.duration;
      if (to > d) to = d;
      if (into < to || last) {
        final Duration left = to - into;
        return (
          index: i,
          count: moves.length,
          move: m,
          next: last ? null : moves[i + 1],
          length: to - from,
          left: left.isNegative ? Duration.zero : left,
          endsAt: end == null
              ? null
              : _phase == PlayerPhase.leadIn
              ? end.add(to)
              : end.subtract(d - to),
        );
      }
      from = to;
    }
    return null;
  }

  /// Steps done out of all of them.
  double get progress =>
      finished ? 1 : (steps.isEmpty ? 1 : _index / steps.length);

  /// Since Start, less the time paused.
  Duration get elapsed {
    final DateTime? start = _startedAt;
    if (start == null) return Duration.zero;
    final DateTime end = _finishedAt ?? _pausedAt ?? _now();
    return end.difference(start) - _pausedFor;
  }

  /// Where the session was from each moment on, for the log: a mark each
  /// time a step or a rest began, in seconds of wall-clock time since Start
  /// (pauses included, as the heart rate it shades has them). At most
  /// [maxTimelineMarks]: past that the rests go, each then part of its
  /// step.
  List<StepMark> get timeline {
    if (_marks.length <= maxTimelineMarks) {
      return List<StepMark>.unmodifiable(_marks);
    }
    final List<StepMark> work = <StepMark>[];
    for (final StepMark m in _marks) {
      if (m.rest || work.lastOrNull?.step == m.step) continue;
      work.add(m);
    }
    return work.take(maxTimelineMarks).toList();
  }

  void start() {
    if (started || steps.isEmpty) return;
    _startedAt = _now();
    _enter(0, _now());
  }

  /// Catches up with the clock: ends every lead-in, step and rest whose end
  /// has passed, stopping at a set (which waits for Done), at the last step
  /// running on ([lastRunsOn]) or the end.
  void tick() {
    if (paused) return;
    while (true) {
      final DateTime? end = _endsAt;
      if (end == null || _now().isBefore(end)) return;
      if (_phase == PlayerPhase.leadIn) {
        _phase = PlayerPhase.running;
        _endsAt = end.add(step.duration!);
      } else if (lastRunsOn && _phase == PlayerPhase.running) {
        _phase = PlayerPhase.over;
        _endsAt = null;
        _overFrom = end.difference(_startedAt!) - _pausedFor;
        return;
      } else {
        _keepHold(_index, step.duration);
        _advance(end);
      }
    }
  }

  /// A set is done: on to its rest, which starts at once. Over time, the
  /// session is finished.
  void done() {
    if (paused) return;
    // A Done from the Watch may arrive after a suspension the clock has not
    // caught up with.
    tick();
    if (_phase == PlayerPhase.over) {
      next();
      return;
    }
    if (_phase != PlayerPhase.waiting) return;
    _advance(_now());
  }

  void next() {
    if (!started || finished || _held) return;
    _keepHoldSoFar();
    _resume();
    _advance(_now());
  }

  /// Back one step, past any rest, to its start. A hold from there on is
  /// timed afresh.
  void previous() {
    if (!started || finished || _held) return;
    _resume();
    int i = _index - 1;
    while (i > 0 && steps[i].kind == PlayerStepKind.rest) {
      i--;
    }
    _enter(i < 0 ? 0 : i, _now());
    for (int j = _index; j < steps.length; j++) {
      if (steps[j].kind != PlayerStepKind.timed) continue;
      if (_confirmed.remove(j)) _entries.remove(j);
    }
  }

  /// Stops the clock. Asking twice is asking once: the Watch says a pause
  /// both as a command and as a change of state.
  void pause() {
    if (!started || finished || paused) return;
    tick();
    if (finished) return;
    _leftWhenPaused = remaining;
    _pausedAt = _now();
  }

  /// Starts the clock again; nothing while not paused, or while [held].
  void resume() {
    if (_held) return;
    _resume();
  }

  /// Pauses for a broken bound: [resume] does nothing until [release], so
  /// a Resume tapped on the Watch cannot restart the session under the
  /// breach panel.
  void hold() {
    if (!started || finished) return;
    pause();
    _held = paused;
  }

  /// Lifts [hold] and resumes.
  void release() {
    if (!_held) return;
    _held = false;
    _resume();
  }

  /// Fifteen more seconds of rest.
  void addRest() {
    if (step.kind != PlayerStepKind.rest || _phase != PlayerPhase.running) {
      return;
    }
    if (_leftWhenPaused case final Duration left) {
      _leftWhenPaused = left + moreRest;
    } else {
      _endsAt = _endsAt?.add(moreRest);
    }
  }

  /// Skips what is left of the exercise under way: its remaining sets,
  /// holds and rests, in this round and in any round still to come. Lifts
  /// a hold. Nothing left ends the session.
  void skipExercise() {
    if (!started || finished) return;
    final int slot = step.slot;
    _keepHoldSoFar();
    _removeAhead((int i) => steps[i].slot == slot);
    _held = false;
    _resume();
    _advance(_now());
  }

  /// Whether a cool-down is still to come.
  bool get cooldownAhead => steps
      .skip(_index + 1)
      .any((PlayerStep s) => s.place == StepPlace.cooldown);

  /// Whether the step under way is in the cool-down.
  bool get inCooldown =>
      steps.isNotEmpty && !finished && step.place == StepPlace.cooldown;

  /// Goes straight to the cool-down, dropping everything before it; in the
  /// cool-down already it carries on, and with none to come the session
  /// ends early. Lifts a hold.
  void toCooldown() {
    if (!started || finished) return;
    if (inCooldown) {
      release();
      resume();
      return;
    }
    if (!cooldownAhead) {
      endEarly();
      return;
    }
    _keepHoldSoFar();
    _cut = true;
    _removeAhead((int i) => steps[i].place != StepPlace.cooldown);
    _held = false;
    _resume();
    _advance(_now());
  }

  /// Ends the session where it is, as "Ended early": nothing resumes it.
  /// Over time it has run its whole plan, so it ends as done.
  void endEarly() {
    if (!started || finished) return;
    tick();
    if (finished) return;
    _keepHoldSoFar();
    _endedEarly = !over;
    finish();
  }

  /// The plan changed under the person: the steps done stay as they were
  /// and the rest come from [next], from the first at or after where they
  /// are. The step under way keeps its clock unless it changed; a changed
  /// one starts again, held if paused. Nothing left ends the session. What
  /// was filled in for a step still ahead goes, and so do the sets done of
  /// an exercise that was swapped: they would read as the new one's.
  void revise(List<PlayerStep> next) {
    if (finished) return;
    final Map<int, String?> was = <int, String?>{
      for (final PlayerStep s in steps)
        if (s.stepIndex case final int k) k: s.block.variant,
    };
    final Set<int> swapped = <int>{
      for (final PlayerStep s in next)
        if (s.stepIndex case final int k
            when was.containsKey(k) && was[k] != s.block.variant)
          k,
    };
    _entries.removeWhere(
      (int i, SetLog set) =>
          (i >= _index && !_confirmed.contains(i)) ||
          swapped.contains(set.step),
    );
    _confirmed.retainWhere(_entries.containsKey);
    _struck.retainWhere(_entries.containsKey);

    final PlayerStep here = step;
    final int from = next.indexWhere((PlayerStep s) => stepOrder(s, here) >= 0);
    if (from < 0) {
      steps.removeRange(_index + 1, steps.length);
      if (!started) return;
      finish();
      return;
    }
    steps.replaceRange(_index, steps.length, next.sublist(from));
    final PlayerStep now = step;
    // A rest is the same rest whatever its block became: its clock runs on.
    final bool same =
        now.kind == here.kind &&
        now.duration == here.duration &&
        stepOrder(now, here) == 0 &&
        (now.kind == PlayerStepKind.rest || identical(now.block, here.block));
    if (!started || same) return;
    _enter(_index, _now());
    if (paused) {
      _leftWhenPaused = _endsAt?.difference(_now());
    }
  }

  /// Stops the clock where it is, as ending early does.
  void finish() {
    if (!started || finished) return;
    _held = false;
    _resume();
    _phase = PlayerPhase.finished;
    _endsAt = null;
    _finishedAt = _now();
  }

  // --- Sets -------------------------------------------------------------

  /// Whether [block] takes a load.
  bool weighted(Block block) =>
      block.load != null ||
      block.needs.any(
        (Equipment e) =>
            e == Equipment.dumbbells ||
            e == Equipment.kettlebell ||
            e == Equipment.gym,
      );

  /// The loads the person's kit can make for [block], ascending; empty
  /// when the kit does not say, and a load then steps by a fixed amount.
  List<double> loadsOf(Block block) => loadsFor(block.load, kit);

  /// The set of player step [i] as it stands: as entered or confirmed,
  /// else as it starts. Its reps start at this exercise's last set today,
  /// else last time's, else the bottom of its rep range; its load at this
  /// exercise's last set today, else the step's own, else last time's
  /// moved to the nearest the kit makes. Null for a step that is not a
  /// strength set a log can name.
  SetLog? draft(int i) {
    if (i < 0 || i >= steps.length) return null;
    final PlayerStep s = steps[i];
    if (!s.recordable || s.kind != PlayerStepKind.set) return null;
    if (_entries[i] case final SetLog had) return had;
    for (int j = i - 1; j >= 0; j--) {
      if (steps[j].stepIndex != s.stepIndex ||
          !_confirmed.contains(j) ||
          _struck.contains(j)) {
        continue;
      }
      final SetLog before = _entries[j]!;
      if (before.reps != null) {
        return SetLog(step: s.stepIndex!, reps: before.reps, kg: before.kg);
      }
    }
    final LastDone? last = lastSets[s.block.variant];
    return SetLog(
      step: s.stepIndex!,
      reps:
          last?.reps ??
          int.tryParse(_firstNumber.stringMatch(s.block.reps ?? '') ?? '') ??
          10,
      kg: weighted(s.block)
          ? startingLoad(loadsOf(s.block), stepKg: s.block.kg, lastKg: last?.kg)
          : null,
    );
  }

  /// The reps and load of set [i] as given; a confirmed set stays
  /// confirmed, so this is also how one is corrected. [noLoad] clears its
  /// load.
  void fill(int i, {int? reps, double? kg, bool noLoad = false}) {
    final SetLog? set = draft(i);
    if (set == null) return;
    _entries[i] = SetLog(
      step: set.step,
      reps: (reps ?? set.reps)?.clamp(0, 500),
      kg: noLoad ? null : (kg ?? set.kg),
    );
  }

  /// [by] more reps (or fewer) on set [i].
  void bumpReps(int i, int by) {
    final SetLog? set = draft(i);
    if (set != null) fill(i, reps: (set.reps ?? 0) + by);
  }

  /// The load one step heavier ([up]) or lighter than set [i]'s: the next
  /// the kit makes, or with no list 2.5 kg or 5 lb on. Heavier than the
  /// heaviest stays there; lighter than the lightest is no load, which is
  /// null, as is a set that takes none.
  double? loadAfter(int i, {required bool up}) {
    final SetLog? set = draft(i);
    if (set == null || !weighted(steps[i].block)) return null;
    final List<double> list = loadsOf(steps[i].block);
    final double? kg = set.kg;
    if (list.isNotEmpty) {
      if (kg == null) return up ? list.first : null;
      return nextLoad(list, kg, up: up) ?? (up ? kg : null);
    }
    final double unit = inPounds ? kgPerPound : 1;
    final double shown = kg == null ? 0 : (kg / unit * 2).round() / 2;
    final double next = shown + (up ? 1 : -1) * (inPounds ? 5 : 2.5);
    return next <= 0 ? null : next * unit;
  }

  /// Steps set [i]'s load to [loadAfter].
  void bumpLoad(int i, {required bool up}) {
    if (draft(i) == null || !weighted(steps[i].block)) return;
    final double? next = loadAfter(i, up: up);
    fill(i, kg: next, noLoad: next == null);
  }

  /// Done on the set under way: it is kept as it stands and the run moves
  /// on to its rest. The set as kept, or null when it is not one a log can
  /// name (the run still moves on). Nothing while paused or not at a set.
  SetLog? confirm() {
    if (_phase != PlayerPhase.waiting || paused) return null;
    final int i = _index;
    final SetLog? set = draft(i);
    if (set != null) {
      _entries[i] = set;
      _confirmed.add(i);
      _struck.remove(i);
    }
    _advance(_now());
    return set;
  }

  bool isConfirmed(int i) => _confirmed.contains(i);

  /// "I didn't do this set": a confirmed set leaves the results; [restore]
  /// brings it back.
  void strike(int i) {
    if (_confirmed.contains(i)) _struck.add(i);
  }

  void restore(int i) => _struck.remove(i);

  /// Every set and hold confirmed so far, oldest first, struck ones
  /// marked.
  List<DoneSet> get doneSets => <DoneSet>[
    for (final int i in _confirmed.toList()..sort())
      (at: i, log: _entries[i]!, struck: _struck.contains(i)),
  ];

  /// The strength set confirmed last, which "Wrong number? Fix it"
  /// corrects; null before any.
  int? get lastSet {
    int? last;
    for (final int i in _confirmed) {
      if (steps[i].kind == PlayerStepKind.set && (last == null || i > last)) {
        last = i;
      }
    }
    return last;
  }

  /// The sets confirmed and the holds timed so far, in order, without
  /// those struck.
  List<SetLog> get sets => <SetLog>[
    for (final DoneSet s in doneSets)
      if (!s.struck) s.log,
  ];

  /// What the log keeps of [sets]: at most [maxSetResults].
  List<SetLog> get results => sets.take(maxSetResults).toList();

  // A hold timed to [held]; none for a lead-in skipped through.
  void _keepHold(int i, Duration? held) {
    final PlayerStep s = steps[i];
    if (!s.recordable || s.kind != PlayerStepKind.timed) return;
    if (_confirmed.contains(i) || held == null || held.inSeconds < 1) return;
    // A log reads no hold past an hour.
    _entries[i] = SetLog(
      step: s.stepIndex!,
      seconds: held.inSeconds.clamp(1, 3600),
    );
    _confirmed.add(i);
  }

  // Leaving a hold part-way keeps the seconds held so far, and over time
  // every second of it.
  void _keepHoldSoFar() {
    final Duration? d = step.duration;
    if (d == null) return;
    if (_phase == PlayerPhase.over) {
      _keepHold(_index, d + (overBy ?? Duration.zero));
      return;
    }
    if (_phase != PlayerPhase.running) return;
    _keepHold(_index, d - (remaining ?? Duration.zero));
  }

  // Drops each step after the current one that [gone] picks, up to the
  // first it does not when [gone] is about what comes before the
  // cool-down; what was filled in for a step ahead goes with them.
  void _removeAhead(bool Function(int i) gone) {
    final List<int> kept = <int>[
      for (int i = _index + 1; i < steps.length; i++)
        if (!gone(i)) i,
    ];
    final Map<int, int> moved = <int, int>{
      for (final (int n, int i) in kept.indexed) i: _index + 1 + n,
    };
    final Map<int, SetLog> entries = <int, SetLog>{};
    final Set<int> confirmed = <int>{};
    final Set<int> struck = <int>{};
    for (final int i in _confirmed) {
      final int? to = i <= _index ? i : moved[i];
      if (to == null) continue;
      entries[to] = _entries[i]!;
      confirmed.add(to);
      if (_struck.contains(i)) struck.add(to);
    }
    _entries
      ..clear()
      ..addAll(entries);
    _confirmed
      ..clear()
      ..addAll(confirmed);
    _struck
      ..clear()
      ..addAll(struck);
    final List<PlayerStep> rest = <PlayerStep>[
      for (final int i in kept) steps[i],
    ];
    steps.replaceRange(_index + 1, steps.length, rest);
  }

  void _resume() {
    final DateTime? at = _pausedAt;
    if (at == null) return;
    _pausedFor += _now().difference(at);
    if (_leftWhenPaused case final Duration left when _endsAt != null) {
      _endsAt = _now().add(left);
    }
    _pausedAt = null;
    _leftWhenPaused = null;
  }

  void _advance(DateTime at) {
    if (_index + 1 >= steps.length) {
      _phase = PlayerPhase.finished;
      _endsAt = null;
      _finishedAt = at;
      return;
    }
    _enter(_index + 1, at);
  }

  void _enter(int i, DateTime at) {
    _index = i;
    _overFrom = null;
    switch (steps[i].kind) {
      case PlayerStepKind.set:
        _phase = PlayerPhase.waiting;
        _endsAt = null;
      case PlayerStepKind.rest:
        _phase = PlayerPhase.running;
        _endsAt = at.add(steps[i].duration!);
      case PlayerStepKind.timed:
        _phase = PlayerPhase.leadIn;
        _endsAt = at.add(leadIn);
    }
    final int? k = steps[i].stepIndex;
    final DateTime? t0 = _startedAt;
    if (k == null || t0 == null) return;
    final bool rest = steps[i].kind == PlayerStepKind.rest;
    if (_marks.lastOrNull case final StepMark m
        when m.step == k && m.rest == rest) {
      return;
    }
    _marks.add(
      StepMark(
        step: k,
        atSec: at.difference(t0).inSeconds.clamp(0, 86400),
        rest: rest,
      ),
    );
  }
}

final RegExp _setsSuffix = RegExp(r'\s+\d+×.*$');

/// A block's name without its "2×8–12".
String stepName(Block b) =>
    b.sets == null ? b.name : b.name.replaceFirst(_setsSuffix, '');

/// "Round 2 of 4 · Set 1 of 3 · Side 2 of 2", or null when none applies.
String? stepLabel(PlayerStep step, {bool withSet = true}) {
  final List<String> parts = <String>[
    if (step.section.isNotEmpty) step.section,
    if (step.set case final int set when withSet) 'Set $set of ${step.sets}',
    if (step.side case final int side) 'Side $side of 2',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// What comes after: "Then: Squat, set 2 of 3", "Then: rest 1 min".
String nextLine(PlayerStep? next) {
  if (next == null) return 'Last step';
  if (next.kind == PlayerStepKind.rest) {
    return 'Then: rest ${durationWords(next.duration!)}';
  }
  final String? label = stepLabel(next);
  return 'Then: ${stepName(next.block)}${label == null ? '' : ', ${label.toLowerCase()}'}';
}
