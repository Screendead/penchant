// One session in the player, with no screen: the run, the bounds it is
// held to, the heart rate so far and the breach under way, wired together
// so that a page only forwards taps, ticks and what the Watch says, and
// draws what it reads here (docs/fitness/coach-contract.md, "Train 2").

import 'dart:async';

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/bounds_watch.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/chat_words.dart' show decideSummary;
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/live/live_heart.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/breach_flow.dart';
import 'package:tracker/train/player/live_coach.dart';
import 'package:tracker/train/player/player_cues.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/train_actions.dart' show RunLog, servedInPlayer;

/// Sends one turn to the coach (`CoachTalk.run`).
typedef Talk = Future<TalkResult> Function(TurnAsk ask);

/// A session as the player runs it. Forward to it, in any order: the
/// person's taps ([start], [done], [next], [previous], [pause], [resume],
/// [addRest], [endEarly], and the set calls on [run]), a [tick] a few times
/// a second, and from the Watch each reading, command and change of state
/// ([attach] does those three, and sends the Watch its cues). Draw [run],
/// [heart], [watch]'s bounds and, while [breach] is not null, its panel.
/// It is also the [LiveTurn] a mid-session coach turn is asked with.
class SessionEngine implements LiveTurn, BreachDoer {
  /// [plan] is the session as opened and [hrMax] the maximum its heart-rate
  /// percentages are of (no heart-rate bounds without it). [kit],
  /// [lastSets] and [inPounds] are the run's. [pregnant] and [hrMeds] are
  /// the two intake answers that change the default bounds
  /// (`boundsAnswers`); [heartShared] whether Health is shared under the
  /// words that name the heart rate during a session, without which a
  /// heart-rate breach is answered here. [talk] reaches the coach; null
  /// where it cannot be called.
  SessionEngine({
    required SessionPlan plan,
    required DateTime Function() now,
    this.hrMax,
    KitLoads? kit,
    Map<String, LastDone> lastSets = const <String, LastDone>{},
    this.inPounds = false,
    this.pregnant = false,
    this.hrMeds = false,
    this.heartShared = false,
    this.talk,
    this.onChange,
  }) : _opened = plan,
       _served = plan,
       _now = now,
       run = SessionRun(
         playerSteps(plan),
         now: now,
         kit: kit,
         lastSets: lastSets,
         inPounds: inPounds,
         // A movement snack is a nudge, done when its time is.
         runsOn: plan.kind != SessionKind.snack,
       ),
       heart = HeartLog(hrMax: hrMax),
       stopBpm = hrMax == null
           ? null
           : stopBpmOf(plan, hrMax, pregnant: pregnant, hrMeds: hrMeds) {
    watch = BoundsWatch(now: now, stopBpm: stopBpm);
    servedInPlayer[plan] = null;
  }

  final SessionPlan _opened;
  SessionPlan _served;
  final DateTime Function() _now;

  final int? hrMax;
  final bool inPounds;
  final bool pregnant;
  final bool hrMeds;
  final bool heartShared;

  /// How the coach is reached; may be set after construction, since the
  /// turn it sends names this engine.
  Talk? talk;

  /// Called when something changed that no call of the caller's own made:
  /// the coach answered a breach.
  void Function()? onChange;

  final SessionRun run;
  late final BoundsWatch watch;
  final HeartLog heart;
  final BreachBook book = BreachBook();

  /// The session's stop ceiling in beats per minute; null for none. Give
  /// it to `LiveWorkout.start` so the Watch checks it with the phone
  /// asleep.
  final int? stopBpm;

  BreachFlow? _flow;
  int? _flowSet;

  /// The player step of the set to correct after "Wrong number? Fix it",
  /// until the session moves on from where it was; the set is then judged
  /// once more as corrected.
  int? get fixing => _fixing;
  int? _fixing;
  int? _fixedAt;

  // The breach turn in flight and what its reply has done so far.
  Breach? _turn;
  Decide? _taken;
  bool _edited = false;

  LiveWorkout? _live;
  String? _liveId;
  final List<StreamSubscription<Object?>> _subs =
      <StreamSubscription<Object?>>[];
  bool _pausedByWatch = false;
  LiveCue? _sentCue;

  /// Whether the Watch taps the wrist at each step (Train's settings, "During
  /// a session"); sent with each cue.
  bool watchTaps = true;

  // This side judges nothing while a panel holds the session, and the
  // Watch fires once for each time the heart rate goes over.
  RemoteCommand? _stopWaiting;

  int _syncedIndex = -1;
  Block? _syncedBlock;
  PlayerPhase? _syncedPhase;

  /// The breach under way, for the panel; null when there is none.
  BreachFlow? get breach => _flow == null || _flow!.over ? null : _flow;

  /// The session as served now: the plan, or the coach's change to it.
  @override
  SessionPlan get plan => _served;

  /// The heart rate as the coach would be sent it now; null without a
  /// fresh reading.
  LiveHeart? get liveHeart => heart.summary(_now());

  /// What the Watch should show now; null before Start. [attach] sends it
  /// whenever it changes.
  LiveCue? get cue {
    final BreachFlow? flow = breach;
    if (flow == null || run.finished || !run.started) {
      return liveCue(
        run,
        bounds: watch.bounds,
        inPounds: inPounds,
        taps: watchTaps,
      );
    }
    final BreachPanel panel = flow.panel;
    if (panel.stage == BreachStage.resting) {
      return LiveCue(
        title: 'Rest',
        label: panel.headline,
        endsAt: flow.until,
        totalSeconds: panel.of?.inSeconds,
        next: run.step.kind == PlayerStepKind.rest
            ? 'Rest'
            : stepName(run.step.block),
        step: 'breach',
        taps: watchTaps,
      );
    }
    return LiveCue(
      title: panel.headline,
      label: switch (panel.stage) {
        BreachStage.asking => BreachFlow.askingLine,
        BreachStage.verdict => panel.verdictWords,
        _ => 'Look at your iPhone',
      },
      paused: true,
      step: 'breach',
      taps: watchTaps,
    );
  }

  /// What the session leaves for its log, at any moment: give it to
  /// `loggedRun`.
  RunLog get log => (
    outcome: run.outcome,
    results: run.results,
    breaches: List<BreachRecord>.unmodifiable(book.records),
    startedAt: run.startedAt,
    timeline: run.timeline,
  );

  // --- What the person does ----------------------------------------------

  void start() {
    run.start();
    _after();
  }

  /// Moves the clock on: the run's timers, and a breach's waits.
  void tick() {
    run.tick();
    final bool moved = _flow?.tick() ?? false;
    _after();
    if (moved) onChange?.call();
  }

  /// Done on the set under way: kept as filled in, judged against its
  /// bounds, and on to its rest.
  void done() {
    run.tick();
    if (run.over) {
      next();
      return;
    }
    if (run.phase != PlayerPhase.waiting || run.paused) return;
    final int at = run.index;
    final SetLog? set = run.confirm();
    final Breach? broken = set == null
        ? null
        : watch.setDone(reps: set.reps, kg: set.kg);
    _after();
    if (broken != null) _open(broken, set: at);
  }

  void next() {
    if (breach != null) return;
    run.next();
    _after();
  }

  void previous() {
    if (breach != null) return;
    run.previous();
    _after();
  }

  void addRest() {
    run.addRest();
    _after();
  }

  /// Pause tapped on the phone; the Watch is told.
  void pause() {
    if (!run.started || run.finished || run.paused) return;
    _pausedByWatch = false;
    run.pause();
    _after();
    _tell((LiveWorkout live) => live.pause());
  }

  /// Resume tapped on the phone. Nothing while a breach holds the session.
  void resume() {
    if (breach != null || !run.paused) return;
    run.resume();
    _after();
    _tell((LiveWorkout live) => live.resume());
  }

  /// End early tapped: the session ends where it is.
  void endEarly() {
    final BreachFlow? flow = breach;
    if (flow != null) {
      flow.end();
    } else {
      run.endEarly();
    }
    _after();
  }

  // --- What the Watch says -----------------------------------------------

  /// A heart reading from the Watch.
  void reading(int bpm, DateTime at) {
    heart.add(bpm, at);
    if (!run.started || run.finished) return;
    _sync();
    final Breach? broken = watch.reading(bpm, at);
    if (broken != null) _open(broken);
  }

  /// What the wearer tapped, or the Watch's own stop. A pause, resume or
  /// end also arrives as a change of state ([watchState]); each is taken
  /// once. While a breach holds the session a Resume or Done on the wrist
  /// (Carry on, on the Watch's stop screen, is a resume) is the panel's
  /// one button once a verdict waits on it, and nothing before; a stop
  /// the Watch reports under another breach's panel is the next breach,
  /// once that panel has closed.
  void command(RemoteCommand command) {
    switch (command.kind) {
      case RemoteCommandKind.start:
        break;
      case RemoteCommandKind.pause:
        _watchPaused();
      case RemoteCommandKind.resume:
        _watchResumed(fromState: false);
      case RemoteCommandKind.done:
        final BreachFlow? flow = breach;
        if (flow != null) {
          if (flow.wristActs) flow.act();
          _after();
        } else {
          done();
        }
      case RemoteCommandKind.next:
        next();
      case RemoteCommandKind.end:
        endEarly();
      case RemoteCommandKind.stopCeiling:
        if (!run.started || run.finished) return;
        final BreachFlow? flow = breach;
        if (flow == null) {
          _watchStopped(command);
        } else if (flow.breach.kind != BreachKind.hrStop) {
          _stopWaiting ??= command;
        }
    }
  }

  void _watchStopped(RemoteCommand command) {
    _sync();
    final Breach? broken = watch.watchStop(
      command.bpm ?? stopBpm ?? 0,
      at: command.at,
    );
    if (broken != null) _open(broken);
  }

  /// The Watch's workout changed state.
  void watchState(LiveWorkoutState state) {
    switch (state) {
      case LiveWorkoutState.paused:
        _watchPaused();
      case LiveWorkoutState.running:
        _watchResumed(fromState: true);
      case LiveWorkoutState.ended:
        endEarly();
      case LiveWorkoutState.unavailable ||
          LiveWorkoutState.idle ||
          LiveWorkoutState.starting:
        break;
    }
  }

  void _watchPaused() {
    if (!run.started || run.finished || run.paused) return;
    _pausedByWatch = true;
    run.pause();
    _after();
  }

  // A running state only undoes a pause the Watch made: one tapped on the
  // phone while the Watch was out of reach stays.
  void _watchResumed({required bool fromState}) {
    final BreachFlow? flow = breach;
    if (flow != null) {
      if (!fromState && flow.wristActs) flow.act();
      _after();
      return;
    }
    if (!run.paused || (fromState && !_pausedByWatch)) return;
    _pausedByWatch = false;
    run.resume();
    _after();
  }

  /// Follows [live], the workout on the Watch, for the session whose
  /// `ScheduledSession.id` is [sessionId]: its readings, commands and
  /// states come here (those so far are taken into [heart]), and it is sent
  /// each cue, each pause and resume tapped on the phone, and the word to
  /// take its stop screen down once a stop was answered here. Starting the
  /// workout and ending it stay with the caller ([stopBpm] for
  /// `LiveWorkout.start`, [close] to end).
  void attach(LiveWorkout live, {required String sessionId}) {
    detach();
    _live = live;
    _liveId = sessionId;
    bool mine() => live.sessionId == sessionId;
    if (mine()) {
      for (final VitalSample s in live.samples) {
        heart.add(s.bpm, s.at);
      }
    }
    _subs
      ..add(
        live.vitals.listen((VitalSample s) {
          if (mine()) reading(s.bpm, s.at);
        }),
      )
      ..add(
        live.commands.listen((RemoteCommand c) {
          if (mine()) command(c);
        }),
      )
      ..add(
        live.states.listen((LiveWorkoutState s) {
          if (mine()) watchState(s);
        }),
      );
    _sentCue = null;
    _sendCue();
  }

  /// Stops following the Watch.
  void detach() {
    for (final StreamSubscription<Object?> s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    _live = null;
    _liveId = null;
  }

  /// The page is leaving: ends the Watch's workout, saved to Health with
  /// [save] and discarded without, and stops following it.
  void close({required bool save}) {
    final LiveWorkout? live = _live;
    final String? id = _liveId;
    if (live != null &&
        live.sessionId == id &&
        (live.state == LiveWorkoutState.running ||
            live.state == LiveWorkoutState.paused ||
            live.state == LiveWorkoutState.starting)) {
      _tell((LiveWorkout live) => live.end(save: save));
    }
    detach();
  }

  void _tell(Future<void> Function(LiveWorkout live) say) {
    final LiveWorkout? live = _live;
    if (live == null || live.sessionId != _liveId) return;
    unawaited(Future<void>.sync(() => say(live)).catchError((Object _) {}));
  }

  void _sendCue() {
    if (_live == null) return;
    final LiveCue? now = cue;
    if (now == null || sameLiveCue(now, _sentCue)) return;
    _sentCue = now;
    _tell((LiveWorkout live) => live.cue(now));
  }

  // --- Bounds ------------------------------------------------------------

  LiveBounds _boundsOf(PlayerStep step) => liveBounds(
    step.block,
    step.boundsKind,
    hrMax: hrMax,
    cardio: step.cardio,
    pregnant: pregnant,
    hrMeds: hrMeds,
  );

  // Tells the watch where the run is now.
  void _sync() {
    if (!run.started || run.finished) return;
    final PlayerStep step = run.step;
    if (run.index != _syncedIndex) {
      watch.enter(
        step.specStep,
        _boundsOf(step),
        round: step.part * 100 + step.round,
        leadIn: run.phase == PlayerPhase.leadIn,
      );
    } else if (!identical(step.block, _syncedBlock)) {
      watch.rangeMoved(_boundsOf(step));
    } else if (_syncedPhase == PlayerPhase.leadIn &&
        run.phase != PlayerPhase.leadIn) {
      watch.began();
    }
    _syncedIndex = run.index;
    _syncedBlock = step.block;
    _syncedPhase = run.phase;
    if (run.paused && !watch.paused) watch.pause();
    if (!run.paused && watch.paused) watch.resume();
  }

  void _after() {
    _judgeFixed();
    _sync();
    if (_stopWaiting case final RemoteCommand stop when breach == null) {
      _stopWaiting = null;
      if (run.started && !run.finished) _watchStopped(stop);
    }
    _sendCue();
  }

  // A set corrected after "Wrong number? Fix it" is judged once more, as
  // corrected, when the session moves on from where it was.
  void _judgeFixed() {
    final int? i = _fixing;
    if (i == null || (run.index == _fixedAt && !run.finished)) return;
    _fixing = null;
    final DoneSet? set = run.doneSets
        .where((DoneSet s) => s.at == i && !s.struck)
        .firstOrNull;
    if (set == null || i >= run.steps.length) return;
    final PlayerStep step = run.steps[i];
    final Breach? broken = watch.setDoneAt(
      step.specStep,
      _boundsOf(step),
      reps: set.log.reps,
      kg: set.log.kg,
    );
    if (broken != null) _open(broken, set: i, fixable: false);
  }

  void _open(Breach broken, {int? set, bool fixable = true}) {
    // One at a time, and none once the session is over: a breach that gets
    // no panel was not one.
    if (breach != null || run.finished) {
      watch.retract(broken);
      return;
    }
    run.hold();
    _sync();
    _flowSet = set;
    final BreachFlow flow = BreachFlow(
      breach: broken,
      book: book,
      doer: this,
      now: _now,
      // A reply still on its way for an earlier breach could not be told
      // from this one's.
      ask: talk == null || _turn != null ? null : _ask,
      heartShared: heartShared,
      inPounds: inPounds,
      stopBpm: stopBpm,
      hrMax: hrMax,
      fixable: fixable && set != null,
      onChange: () {
        _after();
        onChange?.call();
      },
    );
    // In place before it starts: a coach that answers at once finds it.
    _flow = flow;
    flow.start();
    _after();
  }

  // One breach turn: the reply's `decide` and changes reach [apply] while
  // it runs, and what they came to is its answer.
  Future<CoachAnswer?> _ask(Breach broken) async {
    final Talk? talk = this.talk;
    if (talk == null || _turn != null) return null;
    _turn = broken;
    _taken = null;
    _edited = false;
    try {
      final TalkResult result = await talk(
        TurnAsk(
          triggers: const <CoachTrigger>[CoachTrigger.breach],
          live: this,
        ),
      );
      final Decide? decide = _taken;
      if (!result.ok || decide == null) return null;
      return (decide: decide, message: result.message, edited: _edited);
    } finally {
      _turn = null;
      _taken = null;
    }
  }

  @override
  CoolNext get coolNext => run.inCooldown
      ? CoolNext.carryOn
      : run.cooldownAhead
      ? CoolNext.cooldown
      : CoolNext.end;

  @override
  void fix(Breach breach) {
    watch.retract(breach);
    _fixing = _flowSet;
    _fixedAt = run.index;
    run.release();
    _dealt(breach);
  }

  @override
  void carryOn(Breach breach, {required bool loosen}) {
    if (loosen) watch.loosen(breach);
    run.release();
    _dealt(breach);
  }

  @override
  void skip(Breach breach) {
    run.skipExercise();
    _dealt(breach);
  }

  @override
  void cooldown(Breach breach) {
    run.toCooldown();
    _dealt(breach);
  }

  @override
  void end(Breach breach) {
    run.endEarly();
    _dealt(breach);
  }

  void _dealt(Breach breach) {
    // The Watch keeps its stop screen up until told; an end takes it down
    // by itself.
    if (breach.kind == BreachKind.hrStop && !run.finished) {
      _tell((LiveWorkout live) => live.clearStop());
    }
    _after();
  }

  // --- The coach, mid-session --------------------------------------------

  /// The request's `live`: the session as served, where the person is, the
  /// sets confirmed, the heart rate while [heartShared], and on a breach
  /// turn the breach. `coachTurnRequest` drops the heart rate, and a
  /// heart-rate breach, by the same rule again.
  @override
  Map<String, Object?>? toJson(String ref) => liveJson(
    ref: ref,
    plan: _served,
    run: run,
    sets: run.sets,
    heart: heartShared ? liveHeart : null,
    breach: _turn,
  );

  /// One action of a coach's reply, for the session under way. A `decide`
  /// is taken once, on the breach turn, while its panel still waits; once
  /// the device has answered a breach itself nothing more of that turn's
  /// reply is taken (`late`). A swap or a dose change is made to the steps
  /// ahead, with the person's loads.
  @override
  ActionOutcome apply(CoachAction action, CoachMenu menu) {
    ActionOutcome refused(String reason) =>
        ActionOutcome(type: action.type, applied: false, reason: reason);
    if (run.finished) return refused('ended');
    final bool breachTurn = _turn != null;
    if (breachTurn && !(breach?.asking ?? false)) return refused('late');
    if (action is Decide) {
      if (!breachTurn) return refused('no_breach');
      if (_taken != null) return refused('one_decide');
      // `CoachTalk` checks both before it hands a decision over; a caller
      // that does not must not get a stop carried on.
      if (action.verdict == BreachVerdict.rest && action.restSec == null) {
        return refused('rest_sec');
      }
      if (_turn!.kind == BreachKind.hrStop &&
          (action.verdict == BreachVerdict.carryOn ||
              action.verdict == BreachVerdict.push)) {
        return refused('stop_verdict');
      }
      _taken = action;
      return ActionOutcome(
        type: action.type,
        applied: true,
        summary: decideSummary(
          action.verdict,
          action.why,
          restSec: action.restSec,
        ),
      );
    }
    final String? stateless = checkAction(
      action,
      menu,
      _now(),
      loads: coachLoads(run.kit),
    );
    if (stateless != null) return refused(stateless);
    if (action is EndSession) {
      if (!run.started) return refused('not_started');
      endEarly();
      return ActionOutcome(
        type: action.type,
        applied: true,
        summary: 'Ended the session early',
      );
    }
    final LiveEdit edit = editLive(
      plan: _served,
      action: action,
      menu: menu,
      ahead: <int>{
        for (final PlayerStep s in run.steps.skip(run.index))
          if (s.kind != PlayerStepKind.rest) s.slot,
      },
      loads: coachLoads(run.kit),
    );
    final SessionPlan? next = edit.plan;
    if (next == null) return refused(edit.reason ?? 'shape');
    _served = next;
    servedInPlayer[_opened] = next;
    run.revise(playerSteps(next));
    if (breachTurn) _edited = true;
    _after();
    return ActionOutcome(
      type: action.type,
      applied: true,
      summary: edit.summary,
    );
  }
}
