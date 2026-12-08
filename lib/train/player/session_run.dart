// The session player's steps and its timekeeping, pure Dart. Every timer is
// an end time on the wall clock, so a step is right after the screen locks or
// the app sleeps: the next tick catches up through whatever ended meanwhile.

import 'package:tracker/train/model.dart';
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

  void add(Block b, String section, int? index, int slot, int part, int round) {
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
    add(b, 'Warm-up', indexOf(i, 4), slot++, 0, 1);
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
    add(b, 'Cool-down', indexOf(i, 4), slot++, plan.groups.length + 1, 1);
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
  finished,
}

/// Where the player is. Changes only through its methods, each of which reads
/// the injected clock.
class SessionRun {
  SessionRun(this.steps, {required DateTime Function() now}) : _now = now;

  static const Duration leadIn = Duration(seconds: 3);
  static const Duration moreRest = Duration(seconds: 15);

  final List<PlayerStep> steps;
  final DateTime Function() _now;

  int _index = 0;
  PlayerPhase _phase = PlayerPhase.ready;
  DateTime? _endsAt;
  Duration? _leftWhenPaused;
  DateTime? _startedAt;
  DateTime? _pausedAt;
  DateTime? _finishedAt;
  Duration _pausedFor = Duration.zero;

  int get index => _index;
  PlayerPhase get phase => _phase;
  PlayerStep get step => steps[_index];
  PlayerStep? get nextStep =>
      _index + 1 < steps.length ? steps[_index + 1] : null;
  bool get started => _startedAt != null;
  bool get paused => _pausedAt != null;
  bool get finished => _phase == PlayerPhase.finished;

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
  /// the session), up to [within] from now and at most [max] of them. Stops
  /// at a set, which waits for Done; empty while paused or at a set.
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
    final Duration? d = step.duration;
    final Duration? left = remaining;
    if (_phase != PlayerPhase.running || d == null || left == null) return 0;
    if (d == Duration.zero) return 1;
    return (1 - left.inMilliseconds / d.inMilliseconds).clamp(0, 1);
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

  void start() {
    if (started || steps.isEmpty) return;
    _startedAt = _now();
    _enter(0, _now());
  }

  /// Catches up with the clock: ends every lead-in, step and rest whose end
  /// has passed, stopping at a set (which waits for Done) or the end.
  void tick() {
    if (paused) return;
    while (true) {
      final DateTime? end = _endsAt;
      if (end == null || _now().isBefore(end)) return;
      if (_phase == PlayerPhase.leadIn) {
        _phase = PlayerPhase.running;
        _endsAt = end.add(step.duration!);
      } else {
        _advance(end);
      }
    }
  }

  /// A set is done: on to its rest, which starts at once.
  void done() {
    if (_phase != PlayerPhase.waiting || paused) return;
    _advance(_now());
  }

  void next() {
    if (!started || finished) return;
    _resume();
    _advance(_now());
  }

  /// Back one step, past any rest, to its start.
  void previous() {
    if (!started || finished) return;
    _resume();
    int i = _index - 1;
    while (i > 0 && steps[i].kind == PlayerStepKind.rest) {
      i--;
    }
    _enter(i < 0 ? 0 : i, _now());
  }

  void pause() {
    if (!started || finished || paused) return;
    tick();
    _leftWhenPaused = remaining;
    _pausedAt = _now();
  }

  void resume() => _resume();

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

  /// The plan changed under the person: the steps done stay as they were
  /// and the rest come from [next], from the first at or after where they
  /// are. The step under way keeps its clock unless it changed; a changed
  /// one starts again, held if paused. Nothing left ends the session.
  void revise(List<PlayerStep> next) {
    if (finished) return;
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
    _resume();
    _phase = PlayerPhase.finished;
    _endsAt = null;
    _finishedAt = _now();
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
