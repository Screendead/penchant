import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/train/live/live_wire.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';

/// [LiveWorkout] over ios/Runner/LiveWorkoutChannel.swift, which holds the
/// workout session the Watch mirrors to the iPhone. The native side keeps
/// what the Watch said while no Dart was listening and replays it when
/// [ChannelLiveWorkout] is made, so a workout started on the wrist with the
/// app closed is found running, readings and all.
class ChannelLiveWorkout implements LiveWorkout {
  ChannelLiveWorkout({
    MethodChannel methods = const MethodChannel(
      'com.screendead.penchant/live_workout',
    ),
    EventChannel events = const EventChannel(
      'com.screendead.penchant/live_workout/events',
    ),
    this.startTimeout = liveStartTimeout,
  }) : _methods = methods,
       _events = events {
    unawaited(_attach());
  }

  /// How long [start] waits for the native side, which gives up by itself
  /// after 25 s; this only covers a native side that never answers.
  static const Duration liveStartTimeout = Duration(seconds: 30);

  final Duration startTimeout;

  /// The most readings kept: four hours at one every 3 seconds.
  static const int maxSamples = 4800;

  final MethodChannel _methods;
  final EventChannel _events;
  StreamSubscription<Object?>? _heard;
  final StreamController<LiveWorkoutState> _states =
      StreamController<LiveWorkoutState>.broadcast();
  final StreamController<VitalSample> _vitals =
      StreamController<VitalSample>.broadcast();
  final StreamController<RemoteCommand> _commands =
      StreamController<RemoteCommand>.broadcast();
  final List<VitalSample> _samples = <VitalSample>[];

  LiveWorkoutState _state = LiveWorkoutState.idle;
  String? _sessionId;
  bool _startedOnWatch = false;
  DateTime? _startedAt;
  bool _linked = false;
  LiveSummary? _summary;
  LiveStartProblem? _startProblem;
  // The wrist-started session [commands] has already announced.
  String? _announced;

  @override
  LiveWorkoutState get state => _state;

  @override
  Stream<LiveWorkoutState> get states => _states.stream;

  @override
  String? get sessionId => _sessionId;

  @override
  bool get startedOnWatch => _startedOnWatch;

  @override
  DateTime? get startedAt => _startedAt;

  @override
  bool get linked => _linked;

  @override
  List<VitalSample> get samples => List<VitalSample>.unmodifiable(_samples);

  @override
  Stream<VitalSample> get vitals => _vitals.stream;

  @override
  Stream<RemoteCommand> get commands => _commands.stream;

  @override
  LiveSummary? get summary => _summary;

  @override
  LiveStartProblem? get startProblem => _startProblem;

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e, stack) {
      diag.event(DiagCode.watchChannelError, <String, Object>{
        'method': DiagReason(method),
        'code': DiagReason(e.code),
      });
      reportError(e, stack, context: 'while talking to the Watch workout');
      return null;
    }
  }

  // Listens only once the native side has answered: a build without it
  // (a test, a device before iOS 17) has no stream to open. What the Watch
  // said before this is replayed by the native side on listening, and
  // `status` says where the workout is now.
  Future<void> _attach() async {
    if (await availability() == LiveAvailability.unsupported) {
      _set(LiveWorkoutState.unavailable);
      return;
    }
    if (_states.isClosed) return;
    _heard = _events.receiveBroadcastStream().listen(
      (Object? raw) => take(liveEventFrom(raw)),
      onError: (Object e, StackTrace stack) {
        reportError(e, stack, context: 'while following a Watch workout');
      },
    );
    take(liveEventFrom(await _call<Object?>('status')));
  }

  void _set(LiveWorkoutState next) {
    if (next == _state) return;
    diag.event(DiagCode.watchState, <String, Object>{
      'from': _state,
      'to': next,
      'linked': _linked,
    });
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  /// Applies one event from the Watch; the channel's listener calls it.
  void take(LiveEvent? event) {
    if (event == null || _states.isClosed) return;
    if (event.failed) {
      diag.event(DiagCode.watchFailed, <String, Object>{
        'problem': event.problem ?? DiagReason('none'),
        'state': _state,
      });
      if (_state == LiveWorkoutState.starting) {
        _startProblem = event.problem ?? LiveStartProblem.noAnswer;
        _sessionId = null;
        _set(LiveWorkoutState.idle);
      }
      return;
    }
    final bool live = switch (event.state) {
      LiveWorkoutState.starting ||
      LiveWorkoutState.running ||
      LiveWorkoutState.paused => true,
      _ => false,
    };
    // Another session than the one known here, or the next run of it.
    final bool another =
        (event.sessionId != null && event.sessionId != _sessionId) ||
        (live && _state == LiveWorkoutState.ended);
    if (another) {
      _samples.clear();
      _summary = null;
      _startedAt = null;
      _startedOnWatch = false;
      _announced = null;
      _sessionId = event.sessionId;
    }
    if (event.startedAt != null) _startedAt = event.startedAt;
    if (event.startedOnWatch != null) _startedOnWatch = event.startedOnWatch!;
    if (event.linked != null) _linked = event.linked!;
    final bool summaryCameLate =
        event.summary != null &&
        _summary == null &&
        _state == LiveWorkoutState.ended;
    if (event.summary != null) _summary = event.summary;
    if (event.state != null && _state != LiveWorkoutState.unavailable) {
      if (event.state == LiveWorkoutState.running) _startProblem = null;
      _set(event.state!);
    }
    // The end was known before how it ended: say ended again, now that
    // [summary] is there to read.
    if (summaryCameLate) _states.add(LiveWorkoutState.ended);
    if (live &&
        _startedOnWatch &&
        _sessionId != null &&
        _announced != _sessionId) {
      _announced = _sessionId;
      _commands.add(RemoteCommand.start(_sessionId!));
    }
    if (event.sample case final VitalSample sample) {
      _linked = true;
      _samples.add(sample);
      if (_samples.length > maxSamples) _samples.removeAt(0);
      _vitals.add(sample);
    }
    if (event.command case final RemoteCommand command) {
      _commands.add(command);
    }
  }

  @override
  Future<LiveAvailability> availability() async =>
      switch (await _call<String>('availability')) {
        'ready' => LiveAvailability.ready,
        'noWatch' => LiveAvailability.noWatch,
        'noApp' => LiveAvailability.noApp,
        _ => LiveAvailability.unsupported,
      };

  @override
  Future<bool> requestAccess() async =>
      await _call<bool>('requestAccess') ?? false;

  @override
  Future<bool?> accessAnswer() async =>
      switch (await _call<String>('accessAnswer')) {
        'allowed' => true,
        'refused' => false,
        _ => null,
      };

  @override
  Future<void> publishToday(
    List<ScheduledSession> sessions, {
    required DateTime now,
    required CardioActivity cardio,
    int? hrMax,
    int? Function(ScheduledSession session)? stopBpm,
  }) => _call<void>('publishToday', <String, Object?>{
    'json': jsonEncode(
      liveTodayWire(
        sessions,
        now: now,
        cardio: cardio,
        hrMax: hrMax,
        stopBpm: stopBpm,
      ),
    ),
  });

  @override
  Future<bool> start(
    ScheduledSession session, {
    required CardioActivity cardio,
    int? hrMax,
    int? stopBpm,
  }) async {
    if (session.plan.kind == SessionKind.snack ||
        _state == LiveWorkoutState.unavailable) {
      return false;
    }
    _startProblem = null;
    final Stopwatch watch = Stopwatch()..start();
    diag.event(DiagCode.watchStartAsked, <String, Object>{
      'session': DiagId(session.id),
      'kind': session.plan.kind,
      'cardio': cardio,
      'linked': _linked,
    });
    // The Health sheet, the first time, before any clock runs.
    if (!await requestAccess()) {
      _startProblem = LiveStartProblem.phoneHealth;
      diag.event(DiagCode.watchStartRefused, <String, Object>{
        'problem': LiveStartProblem.phoneHealth,
        'ms': watch.elapsed,
      });
      return false;
    }
    final ({String name, bool indoor}) activity = liveActivity(
      session.plan.kind,
      cardio,
    );
    final Object? answer = await _call<Object?>('start', <String, Object?>{
      'activity': activity.name,
      'indoor': activity.indoor,
      'begin': jsonEncode(
        liveBeginWire(session, hrMax: hrMax, stopBpm: stopBpm),
      ),
    }).timeout(startTimeout, onTimeout: () => _timedOut);
    if (answer == true) {
      diag.event(DiagCode.watchStarted, <String, Object>{'ms': watch.elapsed});
      return true;
    }
    if (identical(answer, _timedOut)) {
      diag.event(DiagCode.watchStartTimeout, <String, Object>{
        'ms': watch.elapsed,
      });
      _startProblem = LiveStartProblem.noAnswer;
      // The native side never answered: have it stop waiting too.
      unawaited(end(save: false));
      if (_state == LiveWorkoutState.starting) {
        _sessionId = null;
        _set(LiveWorkoutState.idle);
      }
      return false;
    }
    _startProblem = LiveStartProblem.fromWire(answer);
    diag.event(DiagCode.watchStartRefused, <String, Object>{
      'problem': _startProblem ?? DiagReason(answer == null ? 'none' : 'other'),
      'ms': watch.elapsed,
    });
    return false;
  }

  static const Object _timedOut = Object();

  @override
  Future<void> cue(LiveCue cue) => _call<void>('cue', <String, Object?>{
    'json': jsonEncode(liveCueWire(cue, n: clock.now().millisecondsSinceEpoch)),
  });

  @override
  Future<void> pause() => _call<void>('pause');

  @override
  Future<void> resume() => _call<void>('resume');

  @override
  Future<void> end({required bool save}) {
    diag.event(DiagCode.watchEnd, <String, Object>{
      'save': save,
      'state': _state,
    });
    return _call<void>('end', <String, Object?>{'save': save});
  }

  @override
  Future<void> clearStop() => _call<void>('clear');

  /// Stops listening; the provider calls it.
  void dispose() {
    unawaited(_heard?.cancel());
    unawaited(_states.close());
    unawaited(_vitals.close());
    unawaited(_commands.close());
  }
}
