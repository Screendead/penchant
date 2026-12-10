// What the session player says and where its strip's marker sits, pure: the
// words of each step and the session's shape, off the screen.

import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/loads.dart' show loadWords;
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_cues.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/timed_menu.dart';
import 'package:tracker/train/ui/train_step_strip.dart';
import 'package:tracker/train/widgets/train_words.dart';

/// "6:40", "1:02:03".
String clockWords(Duration d) {
  final int s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final String ss = (s % 60).toString().padLeft(2, '0');
  if (s >= 3600) {
    final String mm = ((s ~/ 60) % 60).toString().padLeft(2, '0');
    return '${s ~/ 3600}:$mm:$ss';
  }
  return '${s ~/ 60}:$ss';
}

/// A countdown's seconds as shown: the second under way counts whole.
int secondsUp(Duration d) => (d.inMilliseconds + 999) ~/ 1000;

/// "1 minute 13 seconds", for a screen reader.
String spokenTime(Duration d) {
  final int s = secondsUp(d);
  final int m = s ~/ 60;
  final int r = s % 60;
  return <String>[
    if (m > 0) '$m ${m == 1 ? 'minute' : 'minutes'}',
    if (r > 0 || m == 0) '$r ${r == 1 ? 'second' : 'seconds'}',
  ].join(' ');
}

/// The phase a step is drawn in: its place in the session, a rest between
/// sets or an interval's recovery as rest.
TrainPhase phaseOf(PlayerStep step) {
  if (step.place == StepPlace.warmup) return TrainPhase.warmUp;
  if (step.place == StepPlace.cooldown) return TrainPhase.coolDown;
  if (step.kind == PlayerStepKind.rest ||
      step.boundsKind == StepKind.recovery) {
    return TrainPhase.rest;
  }
  return TrainPhase.work;
}

String phaseWord(TrainPhase phase) => switch (phase) {
  TrainPhase.warmUp => 'Warm-up',
  TrainPhase.work => 'Work',
  TrainPhase.rest => 'Recover',
  TrainPhase.coolDown => 'Cool-down',
};

/// How long a set is taken to last where the strip needs a length for it.
const Duration stripSetLength = Duration(seconds: 40);

Duration _lengthOf(PlayerStep step) => step.duration ?? stripSetLength;

/// The session's steps as the strip draws them.
List<TrainStepSegment> stripSegments(List<PlayerStep> steps) =>
    <TrainStepSegment>[
      for (final PlayerStep s in steps)
        TrainStepSegment(phaseOf(s), _lengthOf(s).inSeconds.toDouble()),
    ];

/// Where the strip's marker sits, 0 to 1 of a strip [width] wide, for a run
/// at step [index] with [within] (0 to 1) of it gone. `TrainStepStrip`
/// gives every segment 3 pt and a 2 pt gap before it shares the rest by
/// time, and places its marker at a plain share of the width; this is the
/// share that lands inside the step under way.
double stripProgress(
  List<TrainStepSegment> segments, {
  required int index,
  required double within,
  required double width,
}) {
  if (segments.isEmpty || width <= 0) return 0;
  if (index >= segments.length) return 1;
  const double gap = 2;
  const double least = 3;
  double total = 0;
  for (final TrainStepSegment s in segments) {
    total += s.seconds < 0 ? 0 : s.seconds;
  }
  if (total <= 0) return 0;
  final double room = width - gap * (segments.length - 1);
  final double spare = room - least * segments.length;
  double x = 0;
  for (int i = 0; i < index; i++) {
    x += least + (spare < 0 ? 0 : spare) * segments[i].seconds / total + gap;
  }
  final double w =
      least + (spare < 0 ? 0 : spare) * segments[index].seconds / total;
  return ((x + w * within.clamp(0, 1)) / width).clamp(0, 1);
}

/// "Work · set 2 of 3", "Warm-up · move 2 of 4", "Work · round 2 of 4":
/// the phase, then where in it. [move] is the move under way of a step
/// that holds several.
String stepEyebrow(PlayerStep step, {MoveNow? move}) => <String>[
  phaseWord(phaseOf(step)),
  if (step.section.startsWith('Round')) step.section.toLowerCase(),
  if (step.set case final int set) 'set $set of ${step.sets}',
  if (step.side case final int side) 'side $side of 2',
  if (move != null) 'move ${move.index + 1} of ${move.count}',
].join(' · ');

/// A step's target as one line: "151–160 bpm", "Somewhat hard · effort
/// 12–14 of 20"; null for none.
String? targetLine(Block block, {int? hrMax}) {
  final ({String before, String figure, String after}) t = targetWords(
    block.target,
    hrMax: hrMax,
  );
  final String out = '${t.before}${t.figure}${t.after}';
  return out.isEmpty ? null : out;
}

/// A cue for a step whose heart rate is live: the table's "No heart rate?
/// Go by feel: ..." sentence, which closes a cardio step's cue, is left
/// off. Null when nothing else was said.
String? withHeartLive(String? cue) {
  if (cue == null) return null;
  final int at = cue.indexOf('No heart rate?');
  final String kept = (at < 0 ? cue : cue.substring(0, at)).trim();
  return kept.isEmpty ? null : kept;
}

/// The line under a step's name: what to do and how hard.
String? stepDose(PlayerStep step, {int? hrMax}) {
  final String amount = switch (step.kind) {
    PlayerStepKind.timed =>
      step.set == null
          ? durationWords(step.duration!)
          : (step.block.reps ?? durationWords(step.duration!)),
    PlayerStepKind.set => repsWords(step.block.reps),
    PlayerStepKind.rest => '',
  };
  // A hold has no reps to stop short of.
  final bool hold = step.kind == PlayerStepKind.timed && step.set != null;
  final bool byReps = step.block.target.type == TargetType.rir;
  final String out = <String>[
    if (amount.isNotEmpty) amount,
    if (!(hold && byReps)) ?targetLine(step.block, hrMax: hrMax),
  ].join(' · ');
  return out.isEmpty ? null : out;
}

/// A load's number as the stepper shows it, without its unit: "12.5",
/// "35" (pounds to the half).
String loadNumber(double kg, {bool inPounds = false}) {
  final String words = loadWords(kg, pounds: inPounds);
  return words.substring(0, words.lastIndexOf(' '));
}

/// "10 reps at 12.5 kg", "10 reps", "30 s".
String setWords(SetLog set, {bool inPounds = false}) {
  if (set.seconds case final int s) return '$s s';
  final int reps = set.reps ?? 0;
  final String count = '$reps ${reps == 1 ? 'rep' : 'reps'}';
  return set.kg == null
      ? count
      : '$count at ${loadWords(set.kg!, pounds: inPounds)}';
}

/// What was done last time of [block]'s exercise, or null: "9 reps at
/// 10 kg".
String? lastTimeWords(
  Block block,
  Map<String, LastDone> lastSets, {
  bool inPounds = false,
}) {
  final LastDone? last = lastSets[block.variant];
  if (last == null || last.reps == null) return null;
  return setWords(
    SetLog(step: 0, reps: last.reps, kg: last.kg),
    inPounds: inPounds,
  );
}

/// The how-to lines for what is on screen: the block's own, else its menu
/// move's.
List<String> howToOf(Block block, {BlockMove? move}) {
  if (move != null) {
    return timedMove(move.variant)?.howTo ?? const <String>[];
  }
  if (block.howTo.isNotEmpty) return block.howTo;
  final String? id = block.variant;
  return id == null
      ? const <String>[]
      : timedMove(id)?.howTo ?? const <String>[];
}

/// One row of the session at a glance.
typedef GlanceRow = ({String name, String dose, String? figure});

/// One part of the session at a glance: its heading and rows.
typedef GlancePart = ({TrainPhase phase, String label, List<GlanceRow> rows});

GlanceRow _glance(Block b, {bool inPounds = false}) {
  final String dose;
  if (b.duration case final Duration d) {
    dose = durationWords(d);
  } else {
    dose = <String>[
      if (b.sets != null && b.reps != null)
        '${b.sets} × ${b.reps}'
      else if (b.reps != null)
        b.reps!,
      if (b.kg case final double kg) loadWords(kg, pounds: inPounds),
    ].join(' · ');
  }
  return (name: stepName(b), dose: dose, figure: b.figure);
}

/// What a session holds, part by part, for the screen before Start.
List<GlancePart> sessionGlance(SessionPlan plan, {bool inPounds = false}) {
  final int rounds = plan.groups.fold(
    0,
    (int sum, BlockGroup g) => sum + g.iterations,
  );
  final List<GlanceRow> main = <GlanceRow>[];
  for (final BlockGroup g in plan.groups) {
    for (final Block b in g.blocks) {
      final GlanceRow row = _glance(b, inPounds: inPounds);
      if (main.any((GlanceRow r) => r.name == row.name && r.dose == row.dose)) {
        continue;
      }
      main.add(row);
    }
  }
  return <GlancePart>[
    if (plan.warmup.isNotEmpty)
      (
        phase: TrainPhase.warmUp,
        label: 'Warm-up',
        rows: <GlanceRow>[
          for (final Block b in plan.warmup) _glance(b, inPounds: inPounds),
        ],
      ),
    if (main.isNotEmpty)
      (
        phase: TrainPhase.work,
        label: rounds > 1 ? '$rounds rounds' : 'Main part',
        rows: main,
      ),
    if (plan.cooldown.isNotEmpty)
      (
        phase: TrainPhase.coolDown,
        label: 'Cool-down',
        rows: <GlanceRow>[
          for (final Block b in plan.cooldown) _glance(b, inPounds: inPounds),
        ],
      ),
  ];
}

/// How long each part of the run's steps lasts (warm-up, main, cool-down),
/// in seconds, for the ring before Start.
List<({TrainPhase phase, double seconds})> partLengths(List<PlayerStep> steps) {
  double of(StepPlace place) => steps
      .where((PlayerStep s) => s.place == place)
      .fold(0, (double sum, PlayerStep s) => sum + _lengthOf(s).inSeconds);
  return <({TrainPhase phase, double seconds})>[
    for (final (StepPlace place, TrainPhase phase) in <(StepPlace, TrainPhase)>[
      (StepPlace.warmup, TrainPhase.warmUp),
      (StepPlace.main, TrainPhase.work),
      (StepPlace.cooldown, TrainPhase.coolDown),
    ])
      if (of(place) > 0) (phase: phase, seconds: of(place)),
  ];
}
