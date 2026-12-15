import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/intake.dart' show IntakeState;
import 'package:tracker/train/coach/store.dart' show coachStateProvider;
import 'package:tracker/train/live/live_channel.dart';
import 'package:tracker/train/model.dart';

/// Where the workout on the Apple Watch is, as this device knows it.
enum LiveWorkoutState {
  /// This device cannot follow a Watch workout (before iOS 17, no Health).
  unavailable,

  /// No workout is running.
  idle,

  /// A start was asked for and the Watch has not yet answered; back to
  /// [idle] when it never does.
  starting,
  running,
  paused,

  /// The Watch finished the workout; [LiveWorkout.summary] says how.
  ended,
}

/// Whether a workout can be started on the Watch from here.
enum LiveAvailability {
  ready,

  /// No Apple Watch is paired.
  noWatch,

  /// The Watch has no Penchant app installed.
  noApp,

  /// Before iOS 17, or no Health on this device.
  unsupported,
}

/// Why the last [LiveWorkout.start] from this device did not reach a workout
/// on the Watch. The names cross the channel as they are
/// (ios/Runner/LiveWorkoutChannel.swift).
enum LiveStartProblem {
  /// The Watch did not answer in time: asleep, locked, out of reach or off,
  /// or its app opened and its workout never came back.
  noAnswer,

  /// HealthKit could not open Penchant on the Watch.
  notLaunched,

  /// Sharing workouts is not allowed on this iPhone.
  phoneHealth,

  /// The Watch said it is not allowed to record workouts.
  watchHealth,

  /// The Watch said its workout would not begin.
  watchFailed;

  static LiveStartProblem? fromWire(Object? name) {
    for (final LiveStartProblem p in values) {
      if (p.name == name) return p;
    }
    return null;
  }
}

/// One heart-rate reading from the Watch.
@immutable
class VitalSample {
  const VitalSample({required this.at, required this.bpm, this.kcal});

  /// When the Watch took the reading.
  final DateTime at;
  final int bpm;

  /// Active energy since the workout began, when the Watch has it.
  final double? kcal;

  @override
  bool operator ==(Object other) =>
      other is VitalSample &&
      other.at == at &&
      other.bpm == bpm &&
      other.kcal == kcal;

  @override
  int get hashCode => Object.hash(at, bpm, kcal);

  @override
  String toString() => 'VitalSample($at, $bpm bpm, $kcal kcal)';
}

/// What the Watch shows for the step the player is on.
@immutable
class LiveCue {
  const LiveCue({
    required this.title,
    this.label,
    this.endsAt,
    this.secondsLeft,
    this.totalSeconds,
    this.set,
    this.sets,
    this.bpmLow,
    this.bpmHigh,
    this.next,
    this.paused = false,
    this.step,
    this.sayNow,
    this.ahead = const <LiveStep>[],
    this.more = false,
    this.taps = true,
  });

  /// The step's name ("Goblet squat", "Rest").
  final String title;

  /// The line under it ("Round 2 of 4", "8 reps · 16 kg").
  final String? label;

  /// A running countdown's wall-clock end: the Watch ticks to it alone.
  final DateTime? endsAt;

  /// A held countdown's seconds left, instead of [endsAt], while paused.
  final int? secondsLeft;

  /// The step's whole length, for the Watch's progress bar.
  final int? totalSeconds;

  /// Set [set] of [sets], on a step that waits for Done. With neither a
  /// countdown nor a set the Watch shows the session's clock and Done.
  final int? set;
  final int? sets;

  /// The step's heart-rate range in beats per minute, either end alone.
  final int? bpmLow;
  final int? bpmHigh;

  /// What comes after, shown if the countdown runs out with this device
  /// asleep ("Easy jog").
  final String? next;
  final bool paused;

  /// The step's identity in the session ("12.0"; a move of a timed step
  /// "12.2"): the Watch taps the wrist when it changes, and each step's
  /// sound is made once whichever device brings it.
  final String? step;

  /// What the voice says as the step begins ("Brisk walk").
  final String? sayNow;

  /// The steps the clock alone will move through after this one, which the
  /// Watch follows by itself while this device sleeps; [more] when there
  /// were more than were sent.
  final List<LiveStep> ahead;
  final bool more;

  /// Whether the Watch taps the wrist at each step (Train's settings).
  final bool taps;
}

/// A step after the one a [LiveCue] is for (`TrainStep` on the Watch).
@immutable
class LiveStep {
  const LiveStep({
    required this.step,
    required this.title,
    this.label,
    this.seconds,
    this.lead = 0,
    this.set,
    this.sets,
    this.saySoon,
    this.sayNow,
  });

  final String step;
  final String title;
  final String? label;

  /// A timed step's or rest's length; null on a set, which waits for Done.
  final int? seconds;

  /// Seconds of 3-2-1 before a timed step, counted in the step.
  final int lead;
  final int? set;
  final int? sets;

  /// What the voice says a few seconds before the step ("Brisk walk next,
  /// 10 minutes") and as it begins ("Brisk walk").
  final String? saySoon;
  final String? sayNow;

  Map<String, Object?> toWire() => <String, Object?>{
    's': step,
    'title': title,
    'label': ?label,
    'secs': ?seconds,
    if (lead > 0) 'lead': lead,
    'set': ?set,
    'sets': ?sets,
    'soon': ?saySoon,
    'now': ?sayNow,
  };

  @override
  bool operator ==(Object other) =>
      other is LiveStep &&
      other.step == step &&
      other.title == title &&
      other.label == label &&
      other.seconds == seconds &&
      other.lead == lead &&
      other.set == set &&
      other.sets == sets &&
      other.saySoon == saySoon &&
      other.sayNow == sayNow;

  @override
  int get hashCode => Object.hash(
    step,
    title,
    label,
    seconds,
    lead,
    set,
    sets,
    saySoon,
    sayNow,
  );

  @override
  String toString() => 'LiveStep(${toWire()})';
}

/// What a [RemoteCommand] asks for.
enum RemoteCommandKind {
  /// A session was started on the wrist: open the player for
  /// [RemoteCommand.sessionId].
  start,
  pause,
  resume,

  /// The set or open step on the Watch's screen is done.
  done,

  /// Skip to the next step.
  next,

  /// The wearer ended the workout; the Watch saves it.
  end,

  /// The heart rate held over the session's stop ceiling: the Watch is
  /// showing its stop screen. [RemoteCommand.bpm] is the mean over the
  /// window that broke it.
  stopCeiling,
}

/// Something the wearer did on the Watch, or the Watch did for them.
@immutable
class RemoteCommand {
  const RemoteCommand(this.kind, {this.sessionId, this.bpm, this.at});
  const RemoteCommand.start(String this.sessionId)
    : kind = RemoteCommandKind.start,
      bpm = null,
      at = null;
  const RemoteCommand.stopCeiling(int this.bpm, {this.at})
    : kind = RemoteCommandKind.stopCeiling,
      sessionId = null;

  final RemoteCommandKind kind;

  /// [ScheduledSession.id] of the session, on [RemoteCommandKind.start].
  final String? sessionId;

  /// The heart rate that broke the ceiling, on
  /// [RemoteCommandKind.stopCeiling].
  final int? bpm;

  /// When the Watch did it, when it said.
  final DateTime? at;

  @override
  bool operator ==(Object other) =>
      other is RemoteCommand &&
      other.kind == kind &&
      other.sessionId == sessionId &&
      other.bpm == bpm &&
      other.at == at;

  @override
  int get hashCode => Object.hash(kind, sessionId, bpm, at);

  @override
  String toString() => 'RemoteCommand(${kind.name}, $sessionId, $bpm)';
}

/// How the Watch's workout ended.
@immutable
class LiveSummary {
  const LiveSummary({
    required this.saved,
    required this.length,
    this.sessionId,
    this.avgBpm,
    this.peakBpm,
    this.kcal,
  });

  /// [ScheduledSession.id] of the session it was, when the Watch knew.
  final String? sessionId;

  /// True when the workout is in Health; false when it was discarded.
  final bool saved;
  final Duration length;
  final int? avgBpm;
  final int? peakBpm;
  final double? kcal;
}

/// A Train session as a workout on the Apple Watch, followed from this
/// device. The Watch app runs the workout session, records it and saves it
/// to Health, and checks the stop ceiling itself; this side says which step
/// to show and hears the heart rate every few seconds and what the wearer
/// tapped. `docs/architecture/training.md`, "Live workout", says how it is
/// carried. [liveWorkoutProvider] gives the one for this device;
/// [FakeLiveWorkout] stands in for it in tests and renders.
abstract class LiveWorkout {
  /// Whether a workout can be started on the Watch from here.
  Future<LiveAvailability> availability();

  /// Asks Health for what a mirrored workout needs (sharing workouts,
  /// reading heart rate and active energy): the system's sheet, the first
  /// time. True when workouts may be saved. [start] asks too; call this
  /// where the person turns the Watch on in Train, never at launch.
  Future<bool> requestAccess();

  /// What the person last answered about sharing workouts, without asking:
  /// null while never asked.
  Future<bool?> accessAnswer();

  /// Makes the Watch app's list of today's sessions the ones in [sessions]
  /// that fall on [now]'s day (snacks left out, 6 at most). [stopBpm] gives
  /// a session's stop ceiling in bpm, [hrMax] what the Watch colours zones
  /// by. An empty list clears it. What is sent: each session's id, title,
  /// kind, minutes, start time, activity and stop ceiling, and [hrMax].
  Future<void> publishToday(
    List<ScheduledSession> sessions, {
    required DateTime now,
    required CardioActivity cardio,
    int? hrMax,
    int? Function(ScheduledSession session)? stopBpm,
  });

  /// Starts [session] as a workout on the Watch: its app opens and begins
  /// recording. Asks Health first ([requestAccess]), untimed, since the sheet
  /// is the person's to read. Then true once the Watch app opened, and false,
  /// with [startProblem] saying why, when Health refused, the Watch could not
  /// open it, or nothing answered within about 25 seconds (the Watch's
  /// completion is reported never to come with it off or out of reach). After
  /// true, [state] is [LiveWorkoutState.starting] until the workout comes
  /// back from the Watch, and back to idle, [startProblem] set, if the Watch
  /// says it failed or nothing comes within 30 seconds.
  Future<bool> start(
    ScheduledSession session, {
    required CardioActivity cardio,
    int? hrMax,
    int? stopBpm,
  });

  /// Shows [cue] on the Watch as the current step. Send one whenever the
  /// step, its countdown or its pause changes; the last one is sent again
  /// by itself when the link to the Watch returns.
  Future<void> cue(LiveCue cue);

  /// Pauses the workout on the Watch. While the Watch cannot be reached
  /// ([linked] false) it is not paused and [state] stays running: take the
  /// pause from [states], not from having asked.
  Future<void> pause();

  /// Resumes it.
  Future<void> resume();

  /// Ends the workout: the Watch saves it to Health with [save], and
  /// discards it without.
  Future<void> end({required bool save});

  /// Takes the Watch's stop screen down, once the breach it showed has been
  /// answered here (a rest, the cool-down). Ending needs no call to this.
  Future<void> clearStop();

  /// Where the workout is now.
  LiveWorkoutState get state;

  /// Each change of [state]. Ended comes with [summary] set; in the rare
  /// case the end is known before how it ended, ended comes again when
  /// [summary] arrives.
  Stream<LiveWorkoutState> get states;

  /// [ScheduledSession.id] of the session the Watch is running or last ran.
  /// An ended workout stays the [state] until the next one starts, so read
  /// this beside it.
  String? get sessionId;

  /// True when that session was started on the wrist, not by [start]: the
  /// app opens the player for [sessionId]. [commands] says so once with
  /// [RemoteCommandKind.start]; a listener that came later reads this.
  bool get startedOnWatch;

  /// When the Watch began recording, once it has said.
  DateTime? get startedAt;

  /// False while the Watch cannot be reached mid-workout: readings stop
  /// and what is sent waits. The workout itself goes on recording.
  bool get linked;

  /// Every reading of this workout so far, oldest first, those from before
  /// this listener came included.
  List<VitalSample> get samples;

  /// Each reading as it arrives, one every few seconds.
  Stream<VitalSample> get vitals;

  /// What the wearer taps on the Watch, and the Watch's own stop.
  /// [RemoteCommandKind.pause], [RemoteCommandKind.resume] and
  /// [RemoteCommandKind.end] come with the [state] change they made, with
  /// one exception: Carry on, on the Watch's stop screen, arrives as
  /// [RemoteCommandKind.resume] with the workout still running.
  Stream<RemoteCommand> get commands;

  /// How the last workout ended, once [state] is ended.
  LiveSummary? get summary;

  /// Why the last [start] from here did not reach a workout on the Watch;
  /// null while one is starting or running, and once it has.
  LiveStartProblem? get startProblem;
}

/// The workout on this device's Apple Watch; null off iOS.
final Provider<LiveWorkout?> liveWorkoutProvider = Provider<LiveWorkout?>((
  Ref ref,
) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return null;
  final ChannelLiveWorkout live = ChannelLiveWorkout();
  ref.onDispose(live.dispose);
  return live;
});

/// A session's stop ceiling in bpm for the Watch's list of today's
/// sessions, from its plan and the person's maximum heart rate; null sends
/// none, and the Watch then never stops that session by itself. The
/// coach's own, else the default their intake answers leave (`stopBpmOf`):
/// until those have loaded they read as unanswered.
final Provider<int? Function(ScheduledSession session, int hrMax)>
liveStopBpmProvider = Provider<int? Function(ScheduledSession, int)>((Ref ref) {
  final ({bool pregnant, bool hrMeds}) answers = boundsAnswers(
    ref.watch(coachStateProvider).value?.intake ?? const IntakeState(),
  );
  return (ScheduledSession session, int hrMax) => stopBpmOf(
    session.plan,
    hrMax,
    pregnant: answers.pregnant,
    hrMeds: answers.hrMeds,
  );
});

/// A [LiveWorkout] a test or a render drives by hand: it records what the
/// app asked for and plays the Watch's part.
class FakeLiveWorkout implements LiveWorkout {
  FakeLiveWorkout({
    this.available = LiveAvailability.ready,
    this.access = true,
    this.starts = true,
  });

  /// What [availability] answers.
  LiveAvailability available;

  /// What [requestAccess] answers.
  bool access;

  /// Whether [start] reaches the Watch; with false it answers false, with
  /// [startProblem] set to [failsWith].
  bool starts;

  /// Why a start fails while [starts] is false.
  LiveStartProblem failsWith = LiveStartProblem.noAnswer;

  /// The lists [publishToday] was given, in order.
  final List<List<ScheduledSession>> published = <List<ScheduledSession>>[];

  /// The sessions [start] was given.
  final List<ScheduledSession> started = <ScheduledSession>[];

  /// The stop ceiling each [start] carried.
  final List<int?> startedStopBpm = <int?>[];

  /// Every [cue], in order.
  final List<LiveCue> cues = <LiveCue>[];

  /// The `save` of each [end].
  final List<bool> ended = <bool>[];

  /// How many times [clearStop] was called.
  int stopsCleared = 0;

  final StreamController<LiveWorkoutState> _states =
      StreamController<LiveWorkoutState>.broadcast(sync: true);
  final StreamController<VitalSample> _vitals =
      StreamController<VitalSample>.broadcast(sync: true);
  final StreamController<RemoteCommand> _commands =
      StreamController<RemoteCommand>.broadcast(sync: true);
  final List<VitalSample> _samples = <VitalSample>[];

  @override
  LiveWorkoutState state = LiveWorkoutState.idle;

  @override
  String? sessionId;

  @override
  bool startedOnWatch = false;

  @override
  DateTime? startedAt;

  @override
  bool linked = true;

  @override
  LiveSummary? summary;

  @override
  LiveStartProblem? startProblem;

  @override
  List<VitalSample> get samples => List<VitalSample>.unmodifiable(_samples);

  @override
  Stream<LiveWorkoutState> get states => _states.stream;

  @override
  Stream<VitalSample> get vitals => _vitals.stream;

  @override
  Stream<RemoteCommand> get commands => _commands.stream;

  /// Moves to [next], telling [states].
  void setState(LiveWorkoutState next) {
    if (next == state) return;
    state = next;
    _states.add(next);
  }

  /// A reading from the Watch.
  void addVital(int bpm, {DateTime? at, double? kcal}) {
    final VitalSample sample = VitalSample(
      at: at ?? clock.now(),
      bpm: bpm,
      kcal: kcal,
    );
    _samples.add(sample);
    _vitals.add(sample);
  }

  /// The wearer tapped something, or the Watch stopped the session. Pause,
  /// resume and end move [state] as the Watch does.
  void send(RemoteCommand command) {
    switch (command.kind) {
      case RemoteCommandKind.pause:
        setState(LiveWorkoutState.paused);
      case RemoteCommandKind.resume:
        setState(LiveWorkoutState.running);
      case RemoteCommandKind.end:
        finish();
      case RemoteCommandKind.start ||
          RemoteCommandKind.done ||
          RemoteCommandKind.next ||
          RemoteCommandKind.stopCeiling:
        break;
    }
    _commands.add(command);
  }

  /// A session started on the wrist.
  void startFromWatch(String id, {DateTime? at}) {
    _samples.clear();
    summary = null;
    sessionId = id;
    startedOnWatch = true;
    startedAt = at ?? clock.now();
    setState(LiveWorkoutState.running);
    _commands.add(RemoteCommand.start(id));
  }

  /// A start the Watch took up and then gave up on, for [why]: the
  /// workout never came back, or the Watch said it failed.
  void failStart(LiveStartProblem why) {
    startProblem = why;
    sessionId = null;
    setState(LiveWorkoutState.idle);
  }

  /// The Watch finished the workout.
  void finish({bool saved = true, Duration length = Duration.zero}) {
    summary = LiveSummary(sessionId: sessionId, saved: saved, length: length);
    setState(LiveWorkoutState.ended);
  }

  @override
  Future<LiveAvailability> availability() async => available;

  @override
  Future<bool> requestAccess() async => access;

  @override
  Future<bool?> accessAnswer() async => null;

  @override
  Future<void> publishToday(
    List<ScheduledSession> sessions, {
    required DateTime now,
    required CardioActivity cardio,
    int? hrMax,
    int? Function(ScheduledSession session)? stopBpm,
  }) async {
    published.add(List<ScheduledSession>.of(sessions));
  }

  @override
  Future<bool> start(
    ScheduledSession session, {
    required CardioActivity cardio,
    int? hrMax,
    int? stopBpm,
  }) async {
    startProblem = null;
    if (!access) {
      startProblem = LiveStartProblem.phoneHealth;
      return false;
    }
    if (!starts || available != LiveAvailability.ready) {
      startProblem = available == LiveAvailability.ready ? failsWith : null;
      return false;
    }
    started.add(session);
    startedStopBpm.add(stopBpm);
    _samples.clear();
    summary = null;
    sessionId = session.id;
    startedOnWatch = false;
    startedAt = clock.now();
    setState(LiveWorkoutState.running);
    return true;
  }

  @override
  Future<void> cue(LiveCue cue) async => cues.add(cue);

  @override
  Future<void> pause() async => setState(LiveWorkoutState.paused);

  @override
  Future<void> resume() async => setState(LiveWorkoutState.running);

  @override
  Future<void> end({required bool save}) async {
    ended.add(save);
    finish(saved: save);
  }

  @override
  Future<void> clearStop() async => stopsCleared++;

  /// Closes the streams.
  Future<void> dispose() async {
    await _states.close();
    await _vitals.close();
    await _commands.close();
  }
}
