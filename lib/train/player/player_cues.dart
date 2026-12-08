import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

  /// Ends the Live Activity and cancels the alerts.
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
      other.done == done;

  @override
  int get hashCode =>
      Object.hash(title, step, detail, next, from, ends, left, over, done);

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

/// The Live Activity's content for where [run] is; null before Start.
SessionCue? sessionCue(SessionRun run, String title) {
  if (!run.started) return null;
  if (run.finished) return SessionCue(title: title, step: title, done: true);
  final PlayerStep step = run.step;
  final bool rest = step.kind == PlayerStepKind.rest;
  final PlayerStep? next = run.nextStep;
  final DateTime? end = run.endsAt;
  final Duration? d = step.duration;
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
    over: next == null
        ? 'Session done'
        : nextLine(next).replaceFirst('Then', 'Now'),
    from: count?.from,
    ends: count?.ends,
    left: left == null ? null : (left.inMilliseconds + 999) ~/ 1000,
  );
}

/// The alerts for each step change in the next [PlayerCues.alertsAhead]:
/// the step that starts, and what it is.
List<StepAlert> stepAlerts(SessionRun run, String title) => <StepAlert>[
  for (final ({DateTime at, int step}) c in run.changesAhead(
    PlayerCues.alertsAhead,
    max: PlayerCues.maxAlerts,
  ))
    if (c.step >= run.steps.length)
      StepAlert(at: c.at, title: 'Session done', body: title)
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
