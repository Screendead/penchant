import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/loads.dart' show loadWords;
import 'package:tracker/train/model.dart' show BlockMove;
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/widgets/train_words.dart';

/// The player outside the app (`PlayerCues` in
/// ios/Runner/WorkoutChannel.swift): a Live Activity on the Lock Screen and in
/// the Dynamic Island, and, while the app is in the background, an alert with
/// sound at each step change the clock alone will make. Exercise names and
/// counts only.
class PlayerCues {
  const PlayerCues([
    this._channel = const MethodChannel('com.screendead.penchant/workouts'),
  ]);

  /// For tests: does nothing.
  static const PlayerCues none = _NoCues();

  /// How far ahead alerts are set when the app goes to the background.
  static const Duration alertsAhead = Duration(minutes: 15);

  /// iOS keeps 64 pending notifications for the whole app.
  static const int maxAlerts = 12;

  final MethodChannel _channel;

  bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  void show(SessionCue cue) => _invoke('sessionCue', cue.toMap());

  /// Replaces any alerts set before; empty cancels them.
  void alerts(List<StepAlert> alerts) => _invoke('stepAlerts', <String, Object>{
    'alerts': <Object>[for (final StepAlert a in alerts) a.toMap()],
  });

  /// Sets the one "Still going?" alert for [at], replacing any set before;
  /// null cancels it. Kept apart from [alerts], which the player replaces
  /// on every return to the foreground.
  void stillGoing(DateTime? at) => _invoke('stillGoing', <String, Object?>{
    'at': at?.millisecondsSinceEpoch,
    'title': stillGoingTitle,
    'body': stillGoingBody,
  });

  /// Ends the Live Activity and cancels the alerts, "Still going?" too.
  void end() => _invoke('sessionEnd', null);

  void _invoke(String method, Object? args) {
    if (!_ios) return;
    _channel.invokeMethod<void>(method, args).catchError((Object _) {});
  }
}

class _NoCues extends PlayerCues {
  const _NoCues();

  @override
  void show(SessionCue cue) {}

  @override
  void alerts(List<StepAlert> alerts) {}

  @override
  void stillGoing(DateTime? at) {}

  @override
  void end() {}
}

/// What the Live Activity shows of the player.
@immutable
class SessionCue {
  const SessionCue({
    required this.title,
    required this.step,
    this.detail,
    this.next,
    this.from,
    this.ends,
    this.left,
    this.over,
    this.runsOn = false,
    this.done = false,
  });

  /// The session's title.
  final String title;
  final String step;
  final String? detail;
  final String? next;

  /// The countdown, counted by the system from the wall clock.
  final DateTime? from;
  final DateTime? ends;

  /// Seconds left while paused.
  final int? left;

  /// What is shown once the countdown has ended with no update (the app
  /// suspended): "Now: Squat, set 2 of 3", "Session done".
  final String? over;

  /// The step is the session's last and runs on past [ends] until the
  /// person finishes: past it the Live Activity counts the time over up.
  final bool runsOn;
  final bool done;

  Map<String, Object?> toMap() => <String, Object?>{
    'title': title,
    'step': step,
    'detail': detail,
    'next': next,
    'from': from?.millisecondsSinceEpoch,
    'ends': ends?.millisecondsSinceEpoch,
    'left': left,
    'over': over,
    'runsOn': runsOn,
    'done': done,
  };

  @override
  bool operator ==(Object other) =>
      other is SessionCue &&
      other.title == title &&
      other.step == step &&
      other.detail == detail &&
      other.next == next &&
      other.from == from &&
      other.ends == ends &&
      other.left == left &&
      other.over == over &&
      other.runsOn == runsOn &&
      other.done == done;

  @override
  int get hashCode => Object.hash(
    title,
    step,
    detail,
    next,
    from,
    ends,
    left,
    over,
    runsOn,
    done,
  );

  @override
  String toString() => 'SessionCue(${toMap()})';
}

/// One step change to sound while the app is in the background.
@immutable
class StepAlert {
  const StepAlert({required this.at, required this.title, this.body});

  final DateTime at;
  final String title;
  final String? body;

  Map<String, Object?> toMap() => <String, Object?>{
    'at': at.millisecondsSinceEpoch,
    'title': title,
    'body': body,
  };

  @override
  bool operator ==(Object other) =>
      other is StepAlert &&
      other.at == at &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(at, title, body);

  @override
  String toString() => 'StepAlert(${toMap()})';
}

/// What the Live Activity says once the last step's planned time is up.
const String overTimeLine = 'Over time: finish in Penchant when you stop';

/// The Live Activity's content for where [run] is; null before Start. The
/// last step, when it runs on, says so before its planned end, since the
/// app may be suspended when that comes.
SessionCue? sessionCue(SessionRun run, String title) {
  if (!run.started) return null;
  if (run.finished) return SessionCue(title: title, step: title, done: true);
  final PlayerStep step = run.step;
  final Duration? d = step.duration;
  if (run.over) {
    final DateTime? since = run.overSince;
    final Duration? held = run.paused ? run.overBy : null;
    return SessionCue(
      title: title,
      step: stepName(step.block),
      detail: run.paused ? 'Paused' : 'Over time',
      next: overTimeLine,
      from: since == null || d == null ? null : since.subtract(d),
      ends: since,
      left: held?.inSeconds,
      over: overTimeLine,
      runsOn: true,
    );
  }
  final bool rest = step.kind == PlayerStepKind.rest;
  final PlayerStep? next = run.nextStep;
  final DateTime? end = run.endsAt;
  final bool runsOn = run.lastRunsOn;
  final ({DateTime from, DateTime ends})? count = switch ((end, d)) {
    (final DateTime e, final Duration d) when run.phase == PlayerPhase.leadIn =>
      (from: e, ends: e.add(d)),
    (final DateTime e, final Duration d) => (from: e.subtract(d), ends: e),
    _ => null,
  };
  final Duration? left = run.paused ? run.remaining : null;
  return SessionCue(
    title: title,
    step: rest ? 'Rest' : stepName(step.block),
    detail: run.paused
        ? 'Paused'
        : rest
        ? null
        : <String>[
            if (run.phase == PlayerPhase.leadIn) 'Get ready',
            if (stepLabel(step) case final String label
                when label != stepName(step.block))
              label,
          ].join(' · ').emptyToNull,
    next: nextLine(next),
    over: runsOn
        ? overTimeLine
        : next == null
        ? 'Session done'
        : nextLine(next).replaceFirst('Then', 'Now'),
    from: count?.from,
    ends: count?.ends,
    left: left == null ? null : (left.inMilliseconds + 999) ~/ 1000,
    runsOn: runsOn,
  );
}

const String stillGoingTitle = 'Still going?';
const String stillGoingBody = 'Finish in Penchant when you stop';

/// How long past the last step's planned end "Still going?" comes.
const Duration stillGoingAfter = Duration(minutes: 30);

/// When "Still going?" should sound for [run]: [stillGoingAfter] past the
/// planned end of a last step that runs on, set from before that end since
/// the app may be suspended then. Null while paused, for a snack, or for
/// any other step; the session never ends by itself.
DateTime? stillGoingAt(SessionRun run) {
  if (run.paused || run.finished) return null;
  if (run.over) return run.overSince?.add(stillGoingAfter);
  if (!run.lastRunsOn) return null;
  final DateTime? end = run.endsAt;
  final Duration? d = run.step.duration;
  if (end == null || d == null) return null;
  final DateTime planned = run.phase == PlayerPhase.leadIn ? end.add(d) : end;
  return planned.add(stillGoingAfter);
}

/// The alerts for each step change in the next [PlayerCues.alertsAhead]:
/// the step that starts, and what it is.
List<StepAlert> stepAlerts(SessionRun run, String title) => <StepAlert>[
  for (final ({DateTime at, int step}) c in run.changesAhead(
    PlayerCues.alertsAhead,
    max: PlayerCues.maxAlerts,
  ))
    if (c.step >= run.steps.length)
      run.runsOn
          ? StepAlert(
              at: c.at,
              title: 'Time’s up: keep going',
              body: 'Finish in Penchant when you stop',
            )
          : StepAlert(at: c.at, title: 'Session done', body: title)
    else if (run.steps[c.step] case final PlayerStep s
        when s.kind == PlayerStepKind.rest)
      StepAlert(
        at: c.at,
        title: 'Rest ${durationWords(s.duration!)}',
        body: c.step + 1 < run.steps.length
            ? nextLine(run.steps[c.step + 1])
            : null,
      )
    else
      StepAlert(
        at: c.at,
        title: stepName(run.steps[c.step].block),
        body: stepLabel(run.steps[c.step]),
      ),
];

extension on String {
  String? get emptyToNull => isEmpty ? null : this;
}

int _secondsUp(Duration d) => (d.inMilliseconds + 999) ~/ 1000;

/// "8–12 reps", "10 reps each side"; empty when a block names none.
String repsWords(String? reps) {
  if (reps == null || reps.isEmpty) return '';
  if (reps.endsWith(' each side')) {
    return '${reps.replaceFirst(' each side', '')} reps each side';
  }
  return reps == 'AMRAP' ? 'As many as you can' : '$reps reps';
}

/// The most steps ahead a cue carries for the Watch to follow alone.
const int liveAheadMax = 24;

/// A step's identity in the session: its index, and for a timed step of
/// several moves the move's.
String liveStepId(int index, [int move = 0]) => '$index.$move';

/// A length as the voice says it: "45 seconds", "10 minutes",
/// "1 minute 30".
String spokenLength(Duration d) {
  final int minutes = d.inMinutes;
  final int seconds = d.inSeconds % 60;
  final String m = minutes == 1 ? '1 minute' : '$minutes minutes';
  if (minutes == 0) return seconds == 1 ? '1 second' : '$seconds seconds';
  return seconds == 0 ? m : '$m $seconds';
}

/// What the voice says a few seconds before a step and as it begins: "Brisk
/// walk next, 10 minutes" and "Brisk walk"; "Goblet squat next, set 1 of 3,
/// 8 to 12 reps" and "Goblet squat, set 1 of 3"; "Rest next, 90 seconds"
/// and "Rest, 90 seconds". [name] and [length] stand in for a move's.
({String soon, String now}) spokenStep(
  PlayerStep step, {
  String? name,
  Duration? length,
}) {
  final String what = step.kind == PlayerStepKind.rest
      ? 'Rest'
      : name ?? stepName(step.block);
  final String? set = step.set == null
      ? null
      : 'set ${step.set} of ${step.sets}';
  final String reps = repsWords(step.block.reps).replaceAll('–', ' to ');
  final Duration? d = length ?? step.duration;
  final List<String> detail = switch (step.kind) {
    PlayerStepKind.set => <String>[?set, if (reps.isNotEmpty) reps],
    _ => <String>[if (d != null) spokenLength(d)],
  };
  return (
    soon: <String>['$what next', ...detail].join(', '),
    now: switch (step.kind) {
      PlayerStepKind.set => <String>[what, ?set].join(', '),
      PlayerStepKind.rest => <String>[what, ...detail].join(', '),
      PlayerStepKind.timed => what,
    },
  );
}

/// How long before a timed step ends the Watch taps and the iPhone speaks
/// what comes next (`TrainTaps` on the Watch keeps the same two numbers).
const Duration stepWarnBefore = Duration(seconds: 5);

/// Steps shorter than this, in seconds, get no warning: it would land on
/// their start.
const int stepWarnMinimum = 15;

/// What the voice says a few seconds before the session's last step ends.
const String spokenLastSoon = 'Nearly done';

/// What it says as the session ends.
const String spokenDone = 'Session done';

// The length of each move of a timed step, as SessionRun.move cuts them:
// the last runs to the step's end.
List<Duration> _moveLengths(PlayerStep step) {
  final Duration d = step.duration ?? Duration.zero;
  final List<Duration> out = <Duration>[];
  Duration from = Duration.zero;
  for (final (int i, BlockMove m) in step.block.moves.indexed) {
    Duration to = i == step.block.moves.length - 1 ? d : from + m.duration;
    if (to > d) to = d;
    out.add(to - from);
    from = to;
  }
  return out;
}

String? _restLabel(PlayerStep? next) => next == null
    ? null
    : <String>[
        stepName(next.block),
        if (next.set case final int set) 'set $set of ${next.sets}',
      ].join(', ');

String? _setLabel(SessionRun run, int i, bool inPounds) {
  final PlayerStep step = run.steps[i];
  final double? kg = run.draft(i)?.kg;
  return <String>[
    if (step.section.isNotEmpty) step.section,
    if (repsWords(step.block.reps) case final String r when r.isNotEmpty) r,
    if (kg != null) loadWords(kg, pounds: inPounds),
  ].join(' · ').emptyToNull;
}

String? _timedLabel(PlayerStep step) {
  final String? label = stepLabel(step);
  return label == stepName(step.block) ? null : label;
}

String _moveLabel(PlayerStep step, int move) =>
    '${stepName(step.block)} · ${move + 1} of ${step.block.moves.length}';

bool _hasMoves(PlayerStep step) =>
    step.kind == PlayerStepKind.timed &&
    step.block.moves.length >= 2 &&
    step.duration != null;

/// The steps the clock alone will move [run] through after where it is, for
/// the Watch to follow while this device sleeps: the rest of a timed step's
/// moves, then each rest and timed step (its moves one by one), ending at
/// the next set, which waits for Done, or at the session's end. At most
/// [max]; `more` when there were more. None while paused at a set, over
/// time or finished, or before Start.
({List<LiveStep> steps, bool more}) liveAhead(
  SessionRun run, {
  bool inPounds = false,
  int max = liveAheadMax,
}) {
  final List<LiveStep> out = <LiveStep>[];
  if (!run.started || run.finished || run.over) {
    return (steps: out, more: false);
  }
  if (run.step.kind == PlayerStepKind.set) return (steps: out, more: false);
  final int lead = SessionRun.leadIn.inSeconds;
  bool add(LiveStep s) {
    if (out.length >= max) return false;
    out.add(s);
    return true;
  }

  LiveStep move(int i, PlayerStep step, int m, Duration length, int lead) {
    final BlockMove bm = step.block.moves[m];
    final ({String soon, String now}) say = spokenStep(
      step,
      name: bm.name,
      length: length,
    );
    return LiveStep(
      step: liveStepId(i, m),
      title: bm.name,
      label: _moveLabel(step, m),
      seconds: length.inSeconds,
      lead: lead,
      saySoon: say.soon,
      sayNow: say.now,
    );
  }

  if (run.move case final MoveNow now) {
    final List<Duration> lengths = _moveLengths(run.step);
    for (int m = now.index + 1; m < now.count; m++) {
      if (!add(move(run.index, run.step, m, lengths[m], 0))) {
        return (steps: out, more: true);
      }
    }
  }
  for (int i = run.index + 1; i < run.steps.length; i++) {
    final PlayerStep step = run.steps[i];
    final ({String soon, String now}) say = spokenStep(step);
    switch (step.kind) {
      case PlayerStepKind.set:
        final bool fits = add(
          LiveStep(
            step: liveStepId(i),
            title: stepName(step.block),
            label: _setLabel(run, i, inPounds),
            set: step.set,
            sets: step.sets,
            saySoon: say.soon,
            sayNow: say.now,
          ),
        );
        return (steps: out, more: !fits);
      case PlayerStepKind.rest:
        final bool fits = add(
          LiveStep(
            step: liveStepId(i),
            title: 'Rest',
            label: _restLabel(
              i + 1 < run.steps.length ? run.steps[i + 1] : null,
            ),
            seconds: step.duration?.inSeconds,
            saySoon: say.soon,
            sayNow: say.now,
          ),
        );
        if (!fits) return (steps: out, more: true);
      case PlayerStepKind.timed:
        if (_hasMoves(step)) {
          final List<Duration> lengths = _moveLengths(step);
          for (int m = 0; m < lengths.length; m++) {
            if (!add(move(i, step, m, lengths[m], m == 0 ? lead : 0))) {
              return (steps: out, more: true);
            }
          }
        } else {
          final bool fits = add(
            LiveStep(
              step: liveStepId(i),
              title: stepName(step.block),
              label: _timedLabel(step),
              seconds: step.duration?.inSeconds,
              lead: lead,
              saySoon: say.soon,
              sayNow: say.now,
            ),
          );
          if (!fits) return (steps: out, more: true);
        }
    }
  }
  return (steps: out, more: false);
}

/// What the Watch shows for where [run] is; null before Start. [bounds]
/// are the step's as they are judged now (`BoundsWatch.bounds`), whose
/// heart-rate range the Watch draws. A countdown is its end on the wall
/// clock, so the Watch ticks alone, and while paused the seconds held. A
/// step of several moves is cued move by move: send the cue again whenever
/// it differs from the last ([sameLiveCue]). The steps ahead let the Watch
/// move on by itself; [taps] says whether it taps the wrist as it does.
LiveCue? liveCue(
  SessionRun run, {
  LiveBounds? bounds,
  bool inPounds = false,
  bool taps = true,
}) {
  if (!run.started) return null;
  if (run.finished) {
    return LiveCue(
      title: run.endedEarly ? 'Ended early' : 'Session done',
      step: 'end',
      sayNow: spokenDone,
      taps: taps,
    );
  }
  final PlayerStep step = run.step;
  final int? low = bounds?.hr?.low?.round();
  final int? high = bounds?.hr?.high?.round();
  // Over time the Watch shows the session's clock and a Done that finishes.
  if (run.over) {
    return LiveCue(
      title: stepName(step.block),
      label: 'Over time',
      bpmLow: low,
      bpmHigh: high,
      paused: run.paused,
      step: liveStepId(run.index),
      taps: taps,
    );
  }
  final ({List<LiveStep> steps, bool more}) ahead = liveAhead(
    run,
    inPounds: inPounds,
  );
  final PlayerStep? next = run.nextStep;
  final String? after = next == null
      ? null
      : next.kind == PlayerStepKind.rest
      ? 'Rest'
      : stepName(next.block);
  final Duration? left = run.remaining;
  final ({String soon, String now}) say = spokenStep(step);
  switch (step.kind) {
    case PlayerStepKind.rest:
      return LiveCue(
        title: 'Rest',
        label: _restLabel(next),
        endsAt: run.endsAt,
        secondsLeft: run.paused && left != null ? _secondsUp(left) : null,
        totalSeconds: step.duration?.inSeconds,
        next: after,
        paused: run.paused,
        step: liveStepId(run.index),
        sayNow: say.now,
        ahead: ahead.steps,
        more: ahead.more,
        taps: taps,
      );
    case PlayerStepKind.set:
      return LiveCue(
        title: stepName(step.block),
        label: _setLabel(run, run.index, inPounds),
        set: step.set,
        sets: step.sets,
        bpmLow: low,
        bpmHigh: high,
        next: after,
        paused: run.paused,
        step: liveStepId(run.index),
        sayNow: say.now,
        taps: taps,
      );
    case PlayerStepKind.timed:
      final Duration d = step.duration!;
      final MoveNow? move = run.move;
      final bool leadIn = run.phase == PlayerPhase.leadIn;
      final DateTime? end = run.endsAt;
      return LiveCue(
        title: move?.move.name ?? stepName(step.block),
        label: move != null ? _moveLabel(step, move.index) : _timedLabel(step),
        endsAt: move != null
            ? move.endsAt
            : end == null
            ? null
            : leadIn
            ? end.add(d)
            : end,
        secondsLeft: !run.paused
            ? null
            : move != null
            ? _secondsUp(move.left)
            : leadIn || left == null
            ? d.inSeconds
            : _secondsUp(left),
        totalSeconds: (move?.length ?? d).inSeconds,
        bpmLow: low,
        bpmHigh: high,
        next: move?.next?.name ?? after,
        paused: run.paused,
        step: liveStepId(run.index, move?.index ?? 0),
        sayNow: move == null
            ? say.now
            : spokenStep(step, name: move.move.name).now,
        ahead: ahead.steps,
        more: ahead.more,
        taps: taps,
      );
  }
}

/// What the voice says a few seconds before [cue]'s step ends: the step
/// after it, or [spokenLastSoon] before the session's end.
String? spokenSoonAfter(LiveCue cue) {
  if (cue.ahead.isNotEmpty) return cue.ahead.first.saySoon;
  return cue.next == null && !cue.more ? spokenLastSoon : null;
}

/// Whether two cues would show the same thing, so the second need not be
/// sent.
bool sameLiveCue(LiveCue? a, LiveCue? b) =>
    identical(a, b) ||
    (a != null &&
        b != null &&
        a.title == b.title &&
        a.label == b.label &&
        a.endsAt == b.endsAt &&
        a.secondsLeft == b.secondsLeft &&
        a.totalSeconds == b.totalSeconds &&
        a.set == b.set &&
        a.sets == b.sets &&
        a.bpmLow == b.bpmLow &&
        a.bpmHigh == b.bpmHigh &&
        a.next == b.next &&
        a.paused == b.paused &&
        a.step == b.step &&
        a.sayNow == b.sayNow &&
        listEquals(a.ahead, b.ahead) &&
        a.more == b.more &&
        a.taps == b.taps);
