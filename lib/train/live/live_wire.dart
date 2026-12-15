import 'package:flutter/foundation.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/widget_snapshot.dart' show dayKey;
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';

// What crosses to the Apple Watch app and back, as the plain maps the
// channel carries (ios/Runner/LiveWorkoutChannel.swift). The Swift side of
// every shape is ios/PenchantWatch/TrainModel.swift (TrainToday, TrainCue,
// LiveMessage); test/train_live_fixture.json holds one of each, read by this
// side's test and by tools/watch-model.test.sh.

/// The most sessions the Watch app's list holds (`TrainToday.maxSessions`).
const int liveTodayMax = 6;

/// The longest title sent: the list rides in an application context kept
/// under 4 KiB (`TrainToday.maxBytes`).
const int liveTitleMax = 80;

String _title(String title) => title.length <= liveTitleMax
    ? title
    : '${title.substring(0, liveTitleMax - 1)}…';

/// The Watch activity a session runs as: strength training for a strength
/// session, the person's own cardio activity for any other.
({String name, bool indoor}) liveActivity(
  SessionKind kind,
  CardioActivity cardio,
) {
  if (kind == SessionKind.strength) return (name: 'strength', indoor: true);
  return (
    name: cardio.name,
    indoor:
        cardio == CardioActivity.elliptical ||
        cardio == CardioActivity.rowing ||
        cardio == CardioActivity.stairs,
  );
}

/// The Watch app's list for [now]'s day (`TrainToday`): everything it is
/// told about today's sessions, and nothing of any other day.
Map<String, Object?> liveTodayWire(
  List<ScheduledSession> sessions, {
  required DateTime now,
  required CardioActivity cardio,
  int? hrMax,
  int? Function(ScheduledSession session)? stopBpm,
}) {
  final DateTime day = startOfDay(now);
  return <String, Object?>{
    'day': dayKey(day),
    'max': ?hrMax,
    'sessions': <Map<String, Object?>>[
      for (final ScheduledSession s
          in sessions
              .where(
                (ScheduledSession s) =>
                    s.plan.kind != SessionKind.snack && startOfDay(s.at) == day,
              )
              .take(liveTodayMax))
        <String, Object?>{
          'id': s.id,
          'title': _title(s.plan.title),
          'kind': s.plan.kind.name,
          if (s.plan.kind != SessionKind.strength) 'activity': cardio.name,
          'minutes': s.plan.minutes,
          'at': s.at.hour * 60 + s.at.minute,
          'stop': ?stopBpm?.call(s),
        },
    ],
  };
}

/// What a start from this device tells the Watch about the session
/// (`LiveMessage` of kind `begin`).
Map<String, Object?> liveBeginWire(
  ScheduledSession session, {
  int? hrMax,
  int? stopBpm,
}) => <String, Object?>{
  't': 'begin',
  'id': session.id,
  'title': _title(session.plan.title),
  'kind': session.plan.kind.name,
  'ceiling': ?stopBpm,
  'max': ?hrMax,
};

/// [cue] as the Watch reads it (`LiveMessage` of kind `cue`). [n] orders
/// cues: the Watch keeps the highest it has seen.
Map<String, Object?> liveCueWire(LiveCue cue, {required int n}) =>
    <String, Object?>{
      't': 'cue',
      'cue': <String, Object?>{
        'n': n,
        'title': _title(cue.title),
        'label': ?cue.label,
        if (cue.secondsLeft == null && cue.endsAt != null)
          'ends': cue.endsAt!.millisecondsSinceEpoch / 1000,
        'left': ?cue.secondsLeft,
        'total': ?cue.totalSeconds,
        'set': ?cue.set,
        'sets': ?cue.sets,
        'lo': ?cue.bpmLow,
        'hi': ?cue.bpmHigh,
        'next': ?cue.next,
        if (cue.paused) 'paused': true,
        's': ?cue.step,
        'now': ?cue.sayNow,
        if (cue.ahead.isNotEmpty)
          'ahead': <Object?>[for (final LiveStep s in cue.ahead) s.toWire()],
        if (cue.more) 'more': true,
        if (!cue.taps) 'taps': false,
      },
    };

/// One thing heard from the Watch, or from the channel about it.
@immutable
class LiveEvent {
  const LiveEvent({
    this.state,
    this.sessionId,
    this.startedAt,
    this.startedOnWatch,
    this.linked,
    this.sample,
    this.command,
    this.summary,
    this.failed = false,
    this.problem,
  });

  /// The workout's state, when the event says.
  final LiveWorkoutState? state;
  final String? sessionId;
  final DateTime? startedAt;
  final bool? startedOnWatch;
  final bool? linked;
  final VitalSample? sample;
  final RemoteCommand? command;
  final LiveSummary? summary;

  /// A start from this device that did not reach a workout on the Watch.
  final bool failed;

  /// Why, when [failed] and the native side said.
  final LiveStartProblem? problem;
}

DateTime? _time(Object? seconds) => seconds is num && seconds > 0
    ? DateTime.fromMillisecondsSinceEpoch((seconds * 1000).round())
    : null;

int? _whole(Object? value) =>
    value is num && value.isFinite ? value.round() : null;

/// A plausible heart rate, as the coach's contract bounds one.
int? _bpm(Object? value) {
  final int? bpm = _whole(value);
  return bpm != null && bpm >= 30 && bpm <= 240 ? bpm : null;
}

const Map<String, LiveWorkoutState> _states = <String, LiveWorkoutState>{
  'idle': LiveWorkoutState.idle,
  'starting': LiveWorkoutState.starting,
  'running': LiveWorkoutState.running,
  'paused': LiveWorkoutState.paused,
  'ended': LiveWorkoutState.ended,
};

const Map<String, RemoteCommandKind> _commands = <String, RemoteCommandKind>{
  'pause': RemoteCommandKind.pause,
  'resume': RemoteCommandKind.resume,
  'done': RemoteCommandKind.done,
  'next': RemoteCommandKind.next,
  'end': RemoteCommandKind.end,
};

/// Reads one event from the channel. It never throws: a kind this build
/// does not know, or a malformed one, is null, and an unknown key is
/// ignored, since the Watch app may be a version ahead or behind.
LiveEvent? liveEventFrom(Object? raw) {
  if (raw is! Map) return null;
  final Object? kind = raw['t'];
  final Object? id = raw['id'];
  final String? sessionId = id is String && id.isNotEmpty && id.length <= 128
      ? id
      : null;
  final LiveWorkoutState? state = _states[raw['st']];
  final DateTime? startedAt = _time(raw['t0']);
  final bool? startedOnWatch = switch (raw['by']) {
    'watch' => true,
    'phone' => false,
    _ => null,
  };
  final DateTime? at = _time(raw['at']);
  final Object? linked = raw['linked'];
  LiveEvent event({
    VitalSample? sample,
    RemoteCommand? command,
    LiveSummary? summary,
    LiveWorkoutState? ended,
  }) => LiveEvent(
    state: ended ?? state,
    sessionId: sessionId,
    startedAt: startedAt,
    startedOnWatch: startedOnWatch,
    linked: linked is bool ? linked : null,
    sample: sample,
    command: command,
    summary: summary,
  );
  switch (kind) {
    case 's':
      return event();
    case 'v':
      final int? bpm = _bpm(raw['bpm']);
      if (bpm == null || at == null) return null;
      final Object? kcal = raw['kcal'];
      return event(
        sample: VitalSample(
          at: at,
          bpm: bpm,
          kcal: kcal is num && kcal.isFinite && kcal >= 0
              ? kcal.toDouble()
              : null,
        ),
      );
    case 'c':
      final RemoteCommandKind? command = _commands[raw['c']];
      if (command == null) return null;
      return event(command: RemoteCommand(command, at: at));
    case 'stop':
      final int? bpm = _bpm(raw['bpm']);
      if (bpm == null) return null;
      return event(command: RemoteCommand.stopCeiling(bpm, at: at));
    case 'e':
      final Object? seconds = raw['secs'];
      return event(
        ended: LiveWorkoutState.ended,
        summary: LiveSummary(
          sessionId: sessionId,
          saved: raw['save'] == true,
          length: Duration(
            seconds: seconds is num && seconds.isFinite && seconds > 0
                ? seconds.round()
                : 0,
          ),
          avgBpm: _bpm(raw['avg']),
          peakBpm: _bpm(raw['peak']),
          kcal: switch (raw['kcal']) {
            final num kcal when kcal.isFinite && kcal >= 0 => kcal.toDouble(),
            _ => null,
          },
        ),
      );
    case 'fail':
      return LiveEvent(
        failed: true,
        problem: LiveStartProblem.fromWire(raw['why']),
      );
    default:
      return null;
  }
}
