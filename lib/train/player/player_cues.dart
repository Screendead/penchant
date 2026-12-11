import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/loads.dart' show loadWords;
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

/// What the Watch shows for where [run] is; null before Start. [bounds]
/// are the step's as they are judged now (`BoundsWatch.bounds`), whose
/// heart-rate range the Watch draws. A countdown is its end on the wall
/// clock, so the Watch ticks alone, and while paused the seconds held. A
/// step of several moves is cued move by move: send the cue again whenever
/// it differs from the last ([sameLiveCue]).
LiveCue? liveCue(SessionRun run, {LiveBounds? bounds, bool inPounds = false}) {
  if (!run.started) return null;
  if (run.finished) {
    return LiveCue(title: run.endedEarly ? 'Ended early' : 'Session done');
  }
  final PlayerStep step = run.step;
  // Over time the Watch shows the session's clock and a Done that finishes.
  if (run.over) {
    final int? low = bounds?.hr?.low?.round();
    final int? high = bounds?.hr?.high?.round();
    return LiveCue(
      title: stepName(step.block),
      label: 'Over time',
      bpmLow: low,
      bpmHigh: high,
      paused: run.paused,
    );
  }
  final PlayerStep? next = run.nextStep;
  final String? after = next == null
      ? null
      : next.kind == PlayerStepKind.rest
      ? 'Rest'
      : stepName(next.block);
  final Duration? left = run.remaining;
  final int? low = bounds?.hr?.low?.round();
  final int? high = bounds?.hr?.high?.round();
  switch (step.kind) {
    case PlayerStepKind.rest:
      return LiveCue(
        title: 'Rest',
        label: next == null
            ? null
            : <String>[
                stepName(next.block),
                if (next.set case final int set) 'set $set of ${next.sets}',
              ].join(', '),
        endsAt: run.endsAt,
        secondsLeft: run.paused && left != null ? _secondsUp(left) : null,
        totalSeconds: step.duration?.inSeconds,
        next: after,
        paused: run.paused,
      );
    case PlayerStepKind.set:
      final double? kg = run.draft(run.index)?.kg;
      return LiveCue(
        title: stepName(step.block),
        label: <String>[
          if (step.section.isNotEmpty) step.section,
          if (repsWords(step.block.reps) case final String r when r.isNotEmpty)
            r,
          if (kg != null) loadWords(kg, pounds: inPounds),
        ].join(' · ').emptyToNull,
        set: step.set,
        sets: step.sets,
        bpmLow: low,
        bpmHigh: high,
        next: after,
        paused: run.paused,
      );
    case PlayerStepKind.timed:
      final Duration d = step.duration!;
      final MoveNow? move = run.move;
      final bool leadIn = run.phase == PlayerPhase.leadIn;
      final DateTime? end = run.endsAt;
      final String? label = stepLabel(step);
      return LiveCue(
        title: move?.move.name ?? stepName(step.block),
        label: move != null
            ? '${stepName(step.block)} · ${move.index + 1} of ${move.count}'
            : label == stepName(step.block)
            ? null
            : label,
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
      );
  }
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
        a.paused == b.paused);
