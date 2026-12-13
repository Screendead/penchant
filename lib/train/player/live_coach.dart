// The coach inside the player: what it is told about the session under way,
// and its changes to the steps still ahead. Pure: the player applies the
// plan this returns to its run in place.

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/apply.dart' show adjusted;
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/programme.dart' show blockForStep, snapshotOf;

/// What one of the coach's live changes did: the plan to serve from now on,
/// or why not.
typedef LiveEdit = ({SessionPlan? plan, String? reason, String? summary});

/// Most heart-rate points the request's `live.hr.series` carries: ten
/// minutes as one mean per ten seconds.
const int maxLiveHeartSeries = 60;

/// The heart rate of the session under way, from the workout running on the
/// Watch, in beats per minute.
class LiveHeart {
  const LiveHeart({
    required this.now,
    required this.mean30,
    required this.peak,
    required this.max,
    this.series = const <int>[],
  });

  /// The latest reading.
  final int now;

  /// The mean of the last 30 seconds.
  final int mean30;

  /// The session's highest so far.
  final int peak;

  /// The maximum the bounds' percentages are of.
  final int max;

  /// The last ten minutes as one mean per ten seconds, oldest first.
  final List<int> series;

  // Held to the bounds coach_talk.js takes: one figure out of them would
  // refuse the whole turn.
  Map<String, Object?> toJson() => <String, Object?>{
    'now': now.clamp(30, 240),
    'mean30': mean30.clamp(30, 240),
    'peak': peak.clamp(30, 240),
    'max': max.clamp(100, 240),
    'series': <int>[
      for (final int bpm in series.skip(
        series.length > maxLiveHeartSeries
            ? series.length - maxLiveHeartSeries
            : 0,
      ))
        bpm.clamp(30, 240),
    ],
  };
}

/// The session under way as the request's `live` carries it: the session as
/// served now, where the person is, and the sets done of each step. [sets]
/// are the sets confirmed so far, oldest first, with their reps and loads
/// (the last 24 go, under the key that holds the step's set count until
/// there is one);
/// [heart] the live heart rate, when the Watch is giving one; [breach] the
/// bound just broken, on a turn asked because of it. `coachTurnRequest`
/// leaves out the heart rate, and a heart-rate breach, unless the person
/// shares Health under the words that name them, so the caller passes what
/// it has.
Map<String, Object?>? liveJson({
  required String ref,
  required SessionPlan plan,
  required SessionRun run,
  List<SetLog> sets = const <SetLog>[],
  LiveHeart? heart,
  Breach? breach,
}) {
  final SessionSpec? spec = snapshotOf(plan)?.spec;
  if (spec == null || run.steps.isEmpty) return null;
  final PlayerStep here = run.step;
  final Map<int, Set<(int, int)>> done = <int, Set<(int, int)>>{};
  for (final PlayerStep s in run.steps.take(
    run.finished ? run.steps.length : run.index,
  )) {
    if (s.kind == PlayerStepKind.rest) continue;
    (done[s.slot] ??= <(int, int)>{}).add((s.round, s.set ?? 1));
  }
  final int rounds = here.part >= 1 && here.part <= plan.groups.length
      ? plan.groups[here.part - 1].iterations
      : 1;
  // Held to the bounds coach_talk.js takes, as the spec is by snapshotOf:
  // one figure out of them would refuse the whole turn.
  final int last = spec.steps.length - 1;
  final int current = here.slot.clamp(0, last);
  final List<Map<String, Object?>> confirmed = <Map<String, Object?>>[
    for (final SetLog s in sets.skip(
      sets.length > maxSetResults ? sets.length - maxSetResults : 0,
    ))
      if (s.step >= 0 && s.step <= last) s.toJson(),
  ];
  return <String, Object?>{
    'ref': ref,
    'spec': spec.toJson(),
    'step': current,
    'variant': spec.steps[current].variant,
    if (rounds > 1) ...<String, Object?>{
      'round': here.round.clamp(1, 12),
      'rounds': rounds.clamp(1, 12),
    },
    'set': ?here.set?.clamp(1, 6),
    // The sets confirmed so far once there are any, else the step's set
    // count, which the key held before it held the list.
    'sets': ?(confirmed.isNotEmpty ? confirmed : here.sets?.clamp(1, 6)),
    'side': ?here.side,
    'state': switch (run.phase) {
      _ when !run.started => 'ready',
      PlayerPhase.finished => 'finished',
      _ when run.paused => 'paused',
      _ when here.kind == PlayerStepKind.rest => 'resting',
      _ => 'working',
    },
    'elapsedSec': run.elapsed.inSeconds.clamp(0, 36000),
    'done': <Map<String, Object?>>[
      for (final int slot in done.keys.toList()..sort())
        if (slot <= last)
          <String, Object?>{
            'step': slot,
            'sets': done[slot]!.length.clamp(0, 72),
          },
    ],
    'hr': ?heart?.toJson(),
    'breach': ?breach?.toJson(),
  };
}

/// [action] applied to the steps of [plan] still ahead, the slots in
/// [ahead]: a swap changes every step of `from` still to come, a dose
/// change one step's sets (the step's total), reps, rest, time, effort or
/// its group's rounds, its load or its bounds. Steps done stay as they were
/// in the run. A load must be one of [loads], where the kit's were set up.
LiveEdit editLive({
  required SessionPlan plan,
  required CoachAction action,
  required CoachMenu menu,
  required Set<int> ahead,
  CoachLoads? loads,
}) {
  final SessionSpec? spec = snapshotOf(plan)?.spec;
  if (spec == null) return (plan: null, reason: 'no_session', summary: null);
  final List<StepSpec> steps = spec.steps;
  final Map<int, Block> changed = <int, Block>{};
  final Map<int, int> rounds = <int, int>{};
  String name(String variant, int slot) =>
      menu[variant]?.name ?? steps[slot].name ?? variant;

  switch (action) {
    case SwapExercise(:final String from, :final String to):
      final List<int> slots = <int>[
        for (int i = 0; i < steps.length; i++)
          if (steps[i].variant == from) i,
      ];
      if (slots.isEmpty) {
        return (plan: null, reason: 'not_in_session', summary: null);
      }
      final List<int> left = slots.where(ahead.contains).toList();
      if (left.isEmpty) {
        return (plan: null, reason: 'done_already', summary: null);
      }
      for (final int i in left) {
        final StepSpec swapped = steps[i].swappedTo(to, menu[to]?.name);
        final String? why = checkStep(swapped, menu, loads: loads);
        if (why != null) return (plan: null, reason: why, summary: null);
        changed[i] = blockForStep(swapped, menu);
      }
      return (
        plan: _rebuilt(plan, changed, rounds),
        reason: null,
        summary:
            'Swapped ${name(from, left.first)} for ${name(to, left.first)}',
      );

    case AdjustDose(:final int step):
      if (step >= steps.length) {
        return (plan: null, reason: 'no_step', summary: null);
      }
      if (!ahead.contains(step)) {
        return (plan: null, reason: 'done_already', summary: null);
      }
      final StepSpec x = steps[step];
      final StepSpec next = adjusted(x, action);
      if (menu[x.variant] != null) {
        // As the server checks it: the kit's loads only when it sets one.
        final String? why = checkStep(
          next,
          menu,
          loads: action.kg == null ? null : loads,
        );
        if (why != null) return (plan: null, reason: why, summary: null);
      }
      if (action.rounds case final int r) {
        int first = plan.warmup.length;
        int? group;
        for (final (int gi, BlockGroup g) in plan.groups.indexed) {
          if (step >= first && step < first + g.blocks.length) group = gi;
          first += g.blocks.length;
        }
        if (group == null) {
          return (plan: null, reason: 'rounds', summary: null);
        }
        rounds[group] = r;
      }
      if (next.toJson().toString() != x.toJson().toString()) {
        changed[step] = blockForStep(next, menu);
      } else if (rounds.isEmpty) {
        return (plan: null, reason: 'same', summary: null);
      }
      return (
        plan: _rebuilt(plan, changed, rounds),
        reason: null,
        summary: 'Changed ${name(x.variant, step)}',
      );

    default:
      return (plan: null, reason: 'no_live', summary: null);
  }
}

// [plan] with the blocks at [changed]'s slots replaced and [rounds]' groups
// repeated that many times; every other block is the same object, so the
// run can tell an unchanged step.
SessionPlan _rebuilt(
  SessionPlan plan,
  Map<int, Block> changed,
  Map<int, int> rounds,
) {
  int slot = 0;
  Block at(Block b) => changed[slot++] ?? b;
  final List<Block> warmup = <Block>[for (final Block b in plan.warmup) at(b)];
  final List<BlockGroup> groups = <BlockGroup>[
    for (final (int gi, BlockGroup g) in plan.groups.indexed)
      BlockGroup(
        blocks: <Block>[for (final Block b in g.blocks) at(b)],
        iterations: rounds[gi] ?? g.iterations,
      ),
  ];
  final List<Block> cooldown = <Block>[
    for (final Block b in plan.cooldown) at(b),
  ];
  return plan.copyWith(warmup: warmup, groups: groups, cooldown: cooldown);
}
