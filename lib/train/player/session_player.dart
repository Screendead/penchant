import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/ghost/ghost_chip.dart';
import 'package:tracker/train/ghost/ghost_player.dart';
import 'package:tracker/train/debrief/debrief_page.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/home/home_sheets.dart' show showTrainSheet;
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/breach_flow.dart';
import 'package:tracker/train/player/breach_overlay.dart';
import 'package:tracker/train/player/player_coach_sheet.dart';
import 'package:tracker/train/player/player_cues.dart';
import 'package:tracker/train/player/player_effects.dart';
import 'package:tracker/train/player/player_frame.dart';
import 'package:tracker/train/player/player_pulse.dart';
import 'package:tracker/train/player/player_views.dart';
import 'package:tracker/train/player/player_words.dart';
import 'package:tracker/train/player/session_engine.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/progress/set_fix_sheet.dart'
    show SetFixAnswer, SetFixSheet, SetFixed, SetNotDone;
import 'package:tracker/train/settings/session_cues.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// One session, step by step, drawn from a [SessionEngine]: the page builds
/// the engine as it opens, ticks it, forwards each tap, starts and follows
/// the workout on the Watch, and at the end saves the session's log itself
/// and hands over to the debrief.
class SessionPlayerPage extends ConsumerStatefulWidget {
  const SessionPlayerPage({
    super.key,
    required this.session,
    this.makesUp,
    this.watchStart,
    this.now,
    this.effects = const PlayerEffects(),
    this.cues = const PlayerCues(),
    this.askToNotify = false,
  });

  /// The session to run. Its plan is the object the log's snapshot is
  /// taken from, with whatever the coach changes on the way.
  final ScheduledSession session;

  /// The owed session this one stands in for (its ref), for a make-up.
  final String? makesUp;

  /// When the workout was started on the wrist: the player opens already
  /// running from then, following the Watch.
  final DateTime? watchStart;

  /// The clock; the app's when null.
  final DateTime Function()? now;
  final PlayerEffects effects;
  final PlayerCues cues;

  /// Start asks once for leave to notify, for the step alerts.
  final bool askToNotify;

  static const String routeName = '/train/player';

  static const String leaveTitle = 'Leave this session?';
  static const String leaveBody =
      'You can save what you have done so far, or discard the session.';
  static const String leaveBodyNothing =
      'Nothing is done yet, so there is nothing to save.';
  static const String leaveStay = 'Keep going';
  static const String leaveSave = 'End and save';
  static const String leaveDiscard = 'Discard';
  static const String unsavedTitle = 'Leave without saving?';
  static const String unsavedBody =
      'This session has not been saved. Leaving now discards it.';
  static const String startsOnWatch = 'Starts the workout on your Watch too';
  static const String allSetsTitle = 'Sets so far';
  static const String notSaved = 'Not saved: a training session';

  /// How long the finished screen waits for the server before it hands
  /// over; the write is on the device by then and syncs as any other.
  static const Duration savePatience = Duration(seconds: 2);

  /// Ended early with less than this done and no set kept, a session
  /// leaves no log.
  static const Duration worthSaving = Duration(minutes: 1);

  static final Set<String> _open = <String>{};

  /// Whether a player is on screen for the session with this id.
  static bool isOpenFor(String sessionId) => _open.contains(sessionId);

  /// Whether any player is on screen.
  static bool get anyOpen => _open.isNotEmpty;

  /// The player's route for [session]; [makesUp] names the owed session it
  /// stands in for, and [watchStart] when its workout began on the wrist.
  static Route<void> route(
    ScheduledSession session, {
    String? makesUp,
    DateTime? watchStart,
  }) => MaterialPageRoute<void>(
    fullscreenDialog: true,
    settings: const RouteSettings(name: routeName),
    builder: (BuildContext context) => SessionPlayerPage(
      session: session,
      makesUp: makesUp,
      watchStart: watchStart,
      askToNotify: true,
    ),
  );

  /// Opens the player for [session]; [makesUp] names the owed session it
  /// stands in for. The player saves the log and opens the debrief itself;
  /// the future completes when the player has gone.
  static Future<void> open(
    BuildContext context,
    ScheduledSession session, {
    String? makesUp,
  }) => Navigator.of(context).push<void>(route(session, makesUp: makesUp));

  @override
  ConsumerState<SessionPlayerPage> createState() => _SessionPlayerPageState();
}

typedef _Seen = ({
  int index,
  PlayerPhase phase,
  bool paused,
  int? seconds,
  int? move,
  bool breach,
  int? bpm,
  int? fixing,
  WatchLink link,
  int steps,
  int elapsed,
});

class _SessionPlayerPageState extends ConsumerState<SessionPlayerPage>
    with WidgetsBindingObserver {
  late final SessionEngine _engine;
  late final DateTime _openedAt;
  late final CardioActivity _cardio;
  late final GhostLoader _ghost;
  LiveWorkout? _live;
  LiveAvailability? _available;
  WatchLink _link = WatchLink.none;
  ModalRoute<Object?>? _route;

  // Holds the clock at a moment: a workout begun on the wrist is started
  // here as of then.
  DateTime? _pin;

  Timer? _timer;
  Timer? _fillTimer;
  late _Seen _seen;
  SessionCue? _cue;
  DateTime? _stillGoing;

  // The step whose sound and words were last asked for, and the one last
  // warned of.
  String? _sounded;
  String? _warnedOf;

  // The set whose arc is filling, and how many were confirmed with Done.
  int? _filled;
  int _fills = 0;

  // Reaching a step's range is marked once for the step, and only after
  // the heart rate was outside it.
  int _reached = 0;
  int? _outsideAt;
  int? _reachedAt;

  int? _fixShown;

  // The page is leaving: nothing more is drawn, saved or sent.
  bool _left = false;
  bool _ending = false;
  PlayerSaving _saving = PlayerSaving.none;
  String? _saveError;
  String? _logId;

  SessionRun get _run => _engine.run;
  String get _id => widget.session.id;

  DateTime _now() => _pin ?? (widget.now ?? clock.now)();

  @override
  void initState() {
    super.initState();
    _openedAt = _now();
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    final List<SessionLog> logs =
        ref.read(sessionLogsProvider).value ?? const <SessionLog>[];
    final CoachState? coach = ref.read(coachStateProvider).value;
    final ({bool pregnant, bool hrMeds}) answers = boundsAnswers(
      coach?.intake ?? const IntakeState(),
    );
    _cardio = profile?.cardio ?? CardioActivity.walking;
    _engine = SessionEngine(
      plan: widget.session.plan,
      now: _now,
      hrMax: profile == null ? null : hrMax(profile.birthYear, _openedAt),
      kit: profile?.kit,
      lastSets: lastSetsOf(logs),
      inPounds: profile?.liftsInPounds ?? false,
      pregnant: answers.pregnant,
      hrMeds: answers.hrMeds,
      heartShared:
          profile != null &&
          profile.coachSeesHealth &&
          profile.coachHealthSeen >= coachHealthLiveWords,
      onChange: _changed,
    );
    if (ref.read(coachCallProvider) != null) {
      _engine.talk = (TurnAsk ask) => ref.read(coachTalkProvider).turn(ask);
    }
    _seen = _snapshot();
    _ghost = GhostLoader(
      ref: ref,
      session: widget.session,
      onChange: () {
        if (mounted && !_left) setState(() {});
      },
    );
    WidgetsBinding.instance.addObserver(this);
    widget.effects.keepAwake(true);
    SessionPlayerPage._open.add(_id);

    final LiveWorkout? live = _live = ref.read(liveWorkoutProvider);
    if (live == null) return;
    final bool running =
        live.sessionId == _id &&
        (live.state == LiveWorkoutState.running ||
            live.state == LiveWorkoutState.paused);
    final DateTime? from =
        widget.watchStart ?? (running ? live.startedAt ?? _now() : null);
    if (from != null) {
      _beginFrom(from, live);
    } else {
      unawaited(_lookForWatch(live));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _left = true;
    _timer?.cancel();
    _fillTimer?.cancel();
    _ghost.close();
    WidgetsBinding.instance.removeObserver(this);
    widget.effects.keepAwake(false);
    if (_cue != null) widget.cues.end();
    SessionPlayerPage._open.remove(_id);
    // A page taken off the stack from outside leaves no workout running.
    _engine.close(save: false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_left) return;
    if (state == AppLifecycleState.resumed) {
      if (_cue != null) widget.cues.alerts(const <StepAlert>[]);
      if (_run.started) {
        _engine.tick();
        _catchUpQuietly();
        _tick();
      }
    } else if (state == AppLifecycleState.paused && _cue != null) {
      _engine.tick();
      // A Watch following the session taps each step itself and keeps
      // time while this app sleeps; its marks wake the app for the sound and
      // words. The alerts would only reach the Watch and be held there.
      final LiveWorkoutState? watch = _live?.state;
      final bool watchCues =
          _linkNow == WatchLink.live &&
          (watch == LiveWorkoutState.running ||
              watch == LiveWorkoutState.paused) &&
          ref.read(sessionCuesProvider).taps;
      widget.cues.alerts(
        watchCues ? const <StepAlert>[] : stepAlerts(_run, _engine.plan.title),
      );
    }
  }

  // --- The Watch ----------------------------------------------------------

  Future<void> _lookForWatch(LiveWorkout live) async {
    try {
      final LiveAvailability found = await live.availability();
      if (!mounted || _left) return;
      setState(() => _available = found);
    } catch (e, stack) {
      reportError(e, stack, context: 'while looking for a Watch');
    }
  }

  // The workout is already running on the Watch: the session runs here
  // from when it began there.
  void _beginFrom(DateTime from, LiveWorkout live) {
    final DateTime now = _now();
    _pin = from.isAfter(now) ? now : from;
    _engine.start();
    _pin = null;
    _engine.attach(live, sessionId: _id);
    _link = WatchLink.live;
    _engine.tick();
    if (live.state == LiveWorkoutState.paused) {
      _engine.watchState(LiveWorkoutState.paused);
    }
    _seen = _snapshot();
    _showCue();
    _startTicker();
  }

  WatchLink _linkOf(LiveAvailability found) => switch (found) {
    LiveAvailability.ready => WatchLink.starting,
    LiveAvailability.noWatch => WatchLink.noWatch,
    LiveAvailability.noApp => WatchLink.noApp,
    LiveAvailability.unsupported => WatchLink.unsupported,
  };

  // Start does not wait for the Watch: the session runs here at once and
  // is attached when the Watch answers.
  Future<void> _startWatch() async {
    final LiveWorkout? live = _live;
    if (live == null) return;
    bool started = false;
    try {
      final LiveAvailability found = _available ?? await live.availability();
      if (_left) return;
      _available = found;
      if (mounted) setState(() => _link = _linkOf(found));
      if (found != LiveAvailability.ready) return;
      started = await live.start(
        widget.session,
        cardio: _cardio,
        hrMax: _engine.hrMax,
        stopBpm: _engine.stopBpm,
      );
    } catch (e, stack) {
      reportError(e, stack, context: 'while starting the Watch workout');
    }
    if (_left || !mounted || _run.finished) {
      // The session was left, or ended, while the Watch was starting.
      if (started) {
        unawaited(
          live
              .end(save: _saving != PlayerSaving.none)
              .catchError((Object _) {}),
        );
      }
      return;
    }
    if (started) _engine.attach(live, sessionId: _id);
    setState(() => _link = started ? WatchLink.live : WatchLink.failed);
  }

  // After a start the Watch app opened for, its workout may still not come
  // back: then the start failed, and [LiveWorkout.startProblem] says why.
  // A start that failed here may still come up on the Watch: late, or begun
  // again on the wrist as the failure's words suggest. Followed from then.
  void _followLate() {
    final LiveWorkout? live = _live;
    if (_link != WatchLink.failed || live == null || _run.finished) return;
    final bool running =
        live.sessionId == _id &&
        (live.state == LiveWorkoutState.running ||
            live.state == LiveWorkoutState.paused);
    if (!running) return;
    _engine.attach(live, sessionId: _id);
    _link = WatchLink.live;
  }

  WatchLink get _linkNow {
    final LiveWorkout? live = _live;
    if (_link != WatchLink.live || live == null) return _link;
    final bool mine =
        live.sessionId == _id &&
        live.state != LiveWorkoutState.idle &&
        live.state != LiveWorkoutState.unavailable;
    if (!mine) {
      return live.startProblem == null ? WatchLink.lost : WatchLink.failed;
    }
    return live.state == LiveWorkoutState.starting
        ? WatchLink.starting
        : WatchLink.live;
  }

  PlayerPulse? _pulse([GhostRead? ghost]) {
    final LiveWorkout? live = _live;
    if (live == null || _linkNow != WatchLink.live) return null;
    if (!_run.started || _run.finished) return null;
    final DateTime now = _now();
    final int? bpm = _engine.heart.at(now);
    return PlayerPulse(
      now: now,
      readings: _engine.heart.readings,
      bpm: bpm,
      zone: bpm == null ? null : _engine.heart.zoneOf(bpm),
      range: _engine.watch.bounds?.hr,
      reached: live.linked,
      startedAt: _run.startedAt,
      timeline: _run.timeline,
      phases: <int, TrainPhase>{
        for (final PlayerStep s in _run.steps)
          if (s.kind != PlayerStepKind.rest) s.specStep: phaseOf(s),
      },
      hrMax: _engine.hrMax,
      stopBpm: _engine.stopBpm,
      ghost: GhostLoader.line(ghost),
    );
  }

  // --- The clock ----------------------------------------------------------

  _Seen _snapshot() {
    final Duration? left = _run.remaining;
    return (
      index: _run.index,
      phase: _run.phase,
      paused: _run.paused,
      seconds: left == null ? null : secondsUp(left),
      move: _run.move?.index,
      breach: _engine.breach != null,
      bpm: _engine.heart.at(_now()),
      fixing: _engine.fixing,
      link: _linkNow,
      steps: _run.steps.length,
      elapsed: _run.elapsed.inSeconds,
    );
  }

  void _startTicker() {
    _timer ??= Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _tick(),
    );
  }

  void _tick() {
    if (_left) return;
    _followLate();
    _engine.tick();
    _changed(tick: true);
  }

  void _showCue() {
    final SessionCue? cue = sessionCue(_run, _engine.plan.title);
    if (cue != null && cue != _cue) widget.cues.show(cue);
    _cue = cue ?? _cue;
    final DateTime? at = stillGoingAt(_run);
    if (at != _stillGoing) widget.cues.stillGoing(at);
    _stillGoing = at;
  }

  // Something may have changed in the engine: by a tap, the clock, the
  // Watch or the coach. Marks what the eye is not on, opens what the engine
  // asks for, ends the session when it is over, and repaints. A [tick] that
  // changed nothing drawn repaints nothing.
  void _changed({bool tick = false}) {
    if (_left) return;
    _engine.watchTaps = ref.read(sessionCuesProvider).taps;
    _showCue();
    final _Seen before = _seen;
    final _Seen now = _seen = _snapshot();

    if (now.breach && !before.breach) {
      widget.effects.breach();
      _popAbove();
    } else if (now.index != before.index || now.phase != before.phase) {
      // A new step is sounded by its step sound; the end of a lead-in by
      // the chime.
      widget.effects.transition(chime: now.index == before.index);
    } else if (now.move != before.move && now.move != null) {
      widget.effects.move(chime: false);
    } else if (!now.paused &&
        now.seconds != before.seconds &&
        (now.seconds ?? 0) >= 1 &&
        (now.seconds ?? 0) <= 3 &&
        (now.phase == PlayerPhase.running || now.phase == PlayerPhase.leadIn)) {
      widget.effects.countdown();
    }
    _markReached();
    _stepSounds();

    final int? fixing = _engine.fixing;
    if (fixing == null) {
      _fixShown = null;
    } else if (fixing != _fixShown && !now.breach) {
      _fixShown = fixing;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_left) unawaited(_fix(fixing));
      });
    }

    if (_run.finished && !now.breach && !_ending) {
      _finish();
      return;
    }
    // A running step's ring and strip, and the live heart chart, move between
    // the whole seconds [_Seen] holds; anything else drawn changes with it.
    final bool moving =
        now.breach ||
        (!now.paused && (now.phase == PlayerPhase.running || _pulse() != null));
    if (mounted && (!tick || moving || now != before)) setState(() {});
  }

  // Each step's sound and words as it begins, and what comes next a few
  // seconds before a timed one ends. The Watch asks for the same by its
  // marks, and each is made once.
  // Back from the background: the step under way was sounded by whoever was
  // awake (or by the alerts), so it is not announced again on unlocking.
  void _catchUpQuietly() {
    final LiveCue? cue = liveCue(_run, inPounds: _engine.inPounds);
    final String? step = cue?.step;
    if (cue == null || step == null) return;
    _sounded = step;
    final DateTime? end = cue.endsAt;
    if (end != null && end.difference(_now()) <= stepWarnBefore) {
      _warnedOf = step;
    }
  }

  void _stepSounds() {
    if (!_run.started || _engine.breach != null) return;
    final LiveCue? cue = liveCue(_run, inPounds: _engine.inPounds);
    final String? step = cue?.step;
    if (cue == null || step == null) return;
    if (step != _sounded) {
      _sounded = step;
      widget.effects.stepSound(step, 'now', cue.sayNow);
      return;
    }
    final DateTime? end = cue.endsAt;
    if (_run.paused ||
        end == null ||
        (cue.totalSeconds ?? 0) < stepWarnMinimum ||
        _warnedOf == step) {
      return;
    }
    final Duration left = end.difference(_now());
    if (left > Duration.zero && left <= stepWarnBefore) {
      _warnedOf = step;
      widget.effects.stepSound(step, 'soon', spokenSoonAfter(cue));
    }
  }

  void _markReached() {
    final PlayerPulse? pulse = _pulse();
    if (pulse == null || pulse.bpm == null || pulse.range == null) return;
    if (_run.phase != PlayerPhase.running) return;
    final int at = _run.index;
    if (pulse.side != 0) {
      _outsideAt = at;
    } else if (_outsideAt == at && _reachedAt != at) {
      _reachedAt = at;
      _reached++;
      widget.effects.reached();
    }
  }

  // --- What the person does -------------------------------------------------

  void _act(void Function() action) {
    if (_left) return;
    action();
    _changed();
    if (mounted && !_left) setState(() {});
  }

  void _start() {
    if (_run.started || _left) return;
    _engine.start();
    _startTicker();
    if (widget.askToNotify) unawaited(_askToNotify());
    unawaited(_startWatch());
    _changed();
    if (mounted) setState(() {});
  }

  Future<void> _askToNotify() async {
    try {
      await ref.read(nudgeSchedulerProvider).requestPermission();
    } catch (e, stack) {
      reportError(e, stack, context: 'while asking to notify for the player');
    }
  }

  void _done() {
    final int at = _run.index;
    final bool set =
        _run.phase == PlayerPhase.waiting &&
        !_run.paused &&
        _run.step.kind == PlayerStepKind.set;
    final bool still = MediaQuery.disableAnimationsOf(context);
    _act(_engine.done);
    if (!set || _left || !mounted || _run.finished || still) return;
    if (!_run.isConfirmed(at) || _engine.breach != null) return;
    _fillTimer?.cancel();
    setState(() {
      _filled = at;
      _fills++;
    });
    _fillTimer = Timer(TrainMotion.targetReached, () {
      if (mounted) setState(() => _filled = null);
    });
  }

  // An arrow moves on from a paused step too; the Watch is told the
  // session runs again.
  void _step(void Function() move) => _act(() {
    if (_run.paused) _engine.resume();
    _fillTimer?.cancel();
    _filled = null;
    move();
  });

  void _setLoad(double? kg) =>
      _act(() => _run.fill(_run.index, kg: kg, noLoad: kg == null));

  void _setReps(int reps) => _act(() => _run.fill(_run.index, reps: reps));

  Future<void> _coach() async {
    await PlayerCoachSheet.show(context, live: _engine, since: _openedAt);
    _changed();
  }

  Future<void> _howTo() async {
    if (!_run.started || _run.finished) return;
    final PlayerStep step = _run.step;
    final BlockMove? move = _run.move?.move;
    final List<String> lines = howToOf(step.block, move: move);
    if (lines.isEmpty) return;
    final TrainHue hue = TrainColors.of(context).phase(phaseOf(step));
    await showTrainSheet<void>(
      context,
      _HowToSheet(
        title: move?.name ?? stepName(step.block),
        figure: move?.figure ?? step.block.figure,
        hue: hue,
        lines: lines,
      ),
    );
  }

  Future<void> _allSets() async {
    final int? at = await showTrainSheet<int>(
      context,
      _SetsSheet(run: _run, inPounds: _engine.inPounds),
    );
    if (at != null && mounted && !_left) await _fix(at);
  }

  Future<void> _fix(int at) async {
    if (at < 0 || at >= _run.steps.length) return;
    final PlayerStep step = _run.steps[at];
    final DoneSet? done = _run.doneSets
        .where((DoneSet s) => s.at == at)
        .firstOrNull;
    if (done == null || step.kind != PlayerStepKind.set) return;
    final SetFixAnswer? answer = await SetFixSheet.show(
      context,
      exercise: stepName(step.block),
      set: step.set ?? 1,
      loads: _run.loadsOf(step.block),
      loaded: _run.weighted(step.block),
      kg: done.log.kg,
      reps: done.log.reps,
      pounds: _engine.inPounds,
      phase: phaseOf(step),
      canSkip: !done.struck,
    );
    if (answer == null || !mounted || _left) return;
    _act(() {
      switch (answer) {
        case SetFixed(:final double? kg, :final int? reps):
          _run
            ..restore(at)
            ..fill(at, reps: reps, kg: kg, noLoad: kg == null);
        case SetNotDone():
          _run.strike(at);
      }
    });
  }

  // --- Leaving ------------------------------------------------------------

  bool get _somethingDone =>
      _run.sets.isNotEmpty || _run.elapsed >= SessionPlayerPage.worthSaving;

  // Takes off whatever is open over the player: a sheet or a dialog.
  void _popAbove() {
    final ModalRoute<Object?>? route = _route;
    if (route == null || !route.isActive || route.isCurrent) return;
    Navigator.of(context).popUntil((Route<Object?> r) => r == route);
  }

  Future<void> _close() async {
    if (_left) return;
    if (!_run.started) {
      _discard();
      return;
    }
    if (_run.finished) {
      if (_saving == PlayerSaving.failed) await _leaveUnsaved();
      return;
    }
    final bool worth = _somethingDone;
    final _Leave? choice = await showDialog<_Leave>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(SessionPlayerPage.leaveTitle),
        content: Text(
          worth
              ? SessionPlayerPage.leaveBody
              : SessionPlayerPage.leaveBodyNothing,
        ),
        actions: <Widget>[
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(_Leave.discard),
            child: const Text(SessionPlayerPage.leaveDiscard),
          ),
          if (worth)
            TextButton(
              onPressed: () => Navigator.of(context).pop(_Leave.save),
              child: const Text(SessionPlayerPage.leaveSave),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(SessionPlayerPage.leaveStay),
          ),
        ],
      ),
    );
    if (!mounted || _left || choice == null || _run.finished) return;
    switch (choice) {
      case _Leave.save:
        _act(_engine.endEarly);
      case _Leave.discard:
        _discard();
    }
  }

  Future<void> _leaveUnsaved() async {
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(SessionPlayerPage.unsavedTitle),
        content: const Text(SessionPlayerPage.unsavedBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(SessionPlayerPage.leaveDiscard),
          ),
        ],
      ),
    );
    if ((sure ?? false) && mounted && !_left) _discard();
  }

  // Nothing is saved, and the Watch's workout is discarded. Left before
  // the engine closes: a workout that ends there ends the run here.
  void _discard() {
    if (_left) return;
    _left = true;
    _timer?.cancel();
    _engine.close(save: false);
    final NavigatorState navigator = Navigator.of(context);
    _popAbove();
    final ModalRoute<Object?>? route = _route;
    if (route != null && route.isActive) {
      navigator.removeRoute(route);
    } else {
      unawaited(navigator.maybePop());
    }
  }

  void _finish() {
    _ending = true;
    _timer?.cancel();
    _fillTimer?.cancel();
    _filled = null;
    _popAbove();
    if (_run.endedEarly && !_somethingDone) {
      _discard();
      return;
    }
    unawaited(_save());
  }

  // The log is one document however often saving is tried.
  Future<void> _save() async {
    if (_left || !mounted) return;
    setState(() {
      _saving = PlayerSaving.saving;
      _saveError = null;
    });
    final TrackerWrites writes = ref.read(trackerWritesProvider);
    if (!writes.canCreate) {
      setState(() {
        _saving = PlayerSaving.failed;
        _saveError = noJournalKeyMessage;
      });
      return;
    }
    final String id = _logId ??= writes.newSessionLogID();
    final SessionLog log = loggedRun(
      id: id,
      session: widget.session,
      run: _engine.log,
      now: _now(),
      makesUp: widget.makesUp,
    );
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    void say(String words) {
      if (!messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(words)));
    }

    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    try {
      final SentWrite sent = await writes.recordSessionLog(log);
      final Future<bool> settled = rejected.settle(
        sent,
        SessionPlayerPage.notSaved,
      );
      final bool? taken = await settled
          .then<bool?>((bool ok) => ok)
          .timeout(SessionPlayerPage.savePatience, onTimeout: () => null);
      if (taken == false) {
        say(queuedMessage);
      } else if (taken == null) {
        unawaited(
          settled.then<void>(
            (bool ok) {
              if (!ok) say(queuedMessage);
            },
            onError: (Object e, StackTrace stack) {
              reportError(e, stack, context: 'while saving a session');
              say('Not saved. ${firestoreErrorMessage(e)}');
            },
          ),
        );
      }
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while saving a training session');
      if (!mounted || _left) return;
      setState(() {
        _saving = PlayerSaving.failed;
        _saveError = 'Not saved. ${firestoreErrorMessage(e)}';
      });
      return;
    }
    if (!mounted || _left) return;
    _left = true;
    _engine.close(save: true);
    final NavigatorState navigator = Navigator.of(context);
    _popAbove();
    // A movement snack has no debrief: nothing asks how it went.
    if (log.isSnack) {
      say('${widget.session.plan.title} done');
      final ModalRoute<Object?>? route = _route;
      if (route != null && route.isActive) {
        navigator.removeRoute(route);
      } else {
        unawaited(navigator.maybePop());
      }
      return;
    }
    final MaterialPageRoute<void> debrief = MaterialPageRoute<void>(
      settings: RouteSettings(name: '/train/debrief/$id'),
      builder: (BuildContext context) =>
          DebriefPage(logId: id, celebrate: true),
    );
    final ModalRoute<Object?>? route = _route;
    if (route != null && route.isActive) {
      unawaited(navigator.pushReplacement<void, void>(debrief));
    } else {
      unawaited(navigator.push<void>(debrief));
    }
  }

  // --- The page -----------------------------------------------------------

  String? get _quiet {
    if (_run.finished) return null;
    if (!_run.started) {
      return _available == LiveAvailability.ready
          ? SessionPlayerPage.startsOnWatch
          : null;
    }
    final WatchLink link = _linkNow;
    if (link == WatchLink.failed) {
      return _live?.startProblem?.words ?? link.words;
    }
    return link.words;
  }

  Widget _strip() {
    final List<TrainStepSegment> segments = stripSegments(_run.steps);
    if (!_run.started) {
      return TrainStepStrip(
        segments: segments,
        semanticsLabel: '${segments.length} steps',
      );
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) => TrainStepStrip(
        segments: segments,
        progress: _run.finished
            ? 1
            : stripProgress(
                segments,
                index: _run.index,
                within: _run.stepDone,
                width: box.maxWidth,
              ),
        semanticsLabel: _run.finished
            ? 'All ${segments.length} steps done'
            : 'Step ${_run.index + 1} of ${segments.length}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final BreachFlow? breach = _engine.breach;
    final bool running = _run.started && !_run.finished;
    final GhostRead? ghost = _ghost.read(
      _run,
      _now(),
      title: _engine.plan.title,
      bpm: _linkNow == WatchLink.live ? _engine.heart.at(_now()) : null,
    );
    final PlayerPulse? pulse = _pulse(ghost);
    final bool heartCard =
        pulse != null &&
        pulse.range != null &&
        _run.step.kind == PlayerStepKind.timed &&
        _run.step.set == null &&
        _run.move == null &&
        _run.step.block.target.type == TargetType.hrPctMax;
    final PlayerView view = PlayerViews(
      context: context,
      engine: _engine,
      pulse: pulse,
      heartCard: heartCard,
      ghost: ghost,
      filled: _filled,
      fills: _fills,
      reached: _reached,
      saving: _saving,
      saveError: _saveError,
      hands: PlayerHands(
        start: _start,
        done: _done,
        next: () => _step(_engine.next),
        previous: () => _step(_engine.previous),
        pause: () => _act(_engine.pause),
        resume: () => _act(_engine.resume),
        addRest: () => _act(_engine.addRest),
        howTo: _howTo,
        leave: _close,
        fix: _fix,
        allSets: _allSets,
        setLoad: _setLoad,
        setReps: _setReps,
        retrySave: _save,
        leaveUnsaved: _leaveUnsaved,
      ),
    ).build();

    final Widget page = PlayerFrame(
      view: view,
      title: _engine.plan.title,
      clock: _run.started
          ? clockWords(_run.elapsed)
          : '${_engine.plan.minutes} min',
      strip: _strip(),
      pulse: pulse != null && !heartCard ? PlayerPulseBar(pulse: pulse) : null,
      quiet: _quiet,
      onClose: _saving == PlayerSaving.saving ? null : _close,
      onCoach: !_run.finished && ref.watch(coachCallProvider) != null
          ? _coach
          : null,
      onPause: running
          ? () => _act(_run.paused ? _engine.resume : _engine.pause)
          : null,
      paused: _run.paused,
    );

    return PopScope<void>(
      canPop: !_run.started || _left,
      onPopInvokedWithResult: (bool didPop, void _) {
        if (!didPop) unawaited(_close());
      },
      child: Stack(
        children: <Widget>[
          IgnorePointer(
            ignoring: breach != null,
            child: ExcludeSemantics(excluding: breach != null, child: page),
          ),
          if (breach != null)
            Positioned.fill(
              child: BreachOverlay(
                flow: breach,
                onEnd: () => unawaited(_close()),
                title: _engine.plan.title,
                elapsed: _run.elapsed,
              ),
            ),
        ],
      ),
    );
  }
}

enum _Leave { save, discard }

class _HowToSheet extends StatelessWidget {
  const _HowToSheet({
    required this.title,
    required this.figure,
    required this.hue,
    required this.lines,
  });

  final String title;
  final String? figure;
  final TrainHue hue;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return TrainSheet(
      title: title,
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: hue.wash,
                    borderRadius: skinRadius(context, DialRadius.card),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Center(
                      child: ExerciseFigure(
                        figure: figure ?? 'generic',
                        size: 150,
                        accent: hue.fill,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                for (final (int i, String line) in lines.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${i + 1}',
                            style: DialTypeScale.label.copyWith(color: hue.ink),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            line,
                            style: DialTypeScale.body.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// Every strength set confirmed so far, by exercise, each one tap from the
// set-fix sheet; it answers with the set's player step.
class _SetsSheet extends StatelessWidget {
  const _SetsSheet({required this.run, required this.inPounds});

  final SessionRun run;
  final bool inPounds;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    String? heading;
    final List<Widget> rows = <Widget>[];
    for (final DoneSet s in run.doneSets) {
      final PlayerStep step = run.steps[s.at];
      if (step.kind != PlayerStepKind.set) continue;
      final String name = <String>[
        stepName(step.block),
        if (step.section.startsWith('Round')) step.section.toLowerCase(),
      ].join(' · ');
      if (name != heading) {
        heading = name;
        rows.add(
          Padding(
            padding: EdgeInsets.only(top: rows.isEmpty ? 0 : 12),
            child: TrainSectionLabel(name),
          ),
        );
      }
      rows.add(
        Row(
          children: <Widget>[
            TrainSessionMark(
              s.struck ? TrainSessionState.skipped : TrainSessionState.done,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                doneSetWords(step, s, inPounds: inPounds),
                style: DialTypeScale.body.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            TrainButton(
              label: PlayerViews.fixLabel,
              kind: TrainButtonKind.quiet,
              expand: false,
              onPressed: () => Navigator.of(context).pop(s.at),
            ),
          ],
        ),
      );
    }
    return TrainSheet(
      title: SessionPlayerPage.allSetsTitle,
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
        ),
      ],
    );
  }
}
