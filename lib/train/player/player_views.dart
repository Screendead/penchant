import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/loads.dart' show loadNumber, loadWords;
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_cues.dart';
import 'package:tracker/train/player/player_frame.dart';
import 'package:tracker/train/ghost/ghost_chip.dart';
import 'package:tracker/train/player/player_pulse.dart';
import 'package:tracker/train/player/player_words.dart';
import 'package:tracker/train/player/session_engine.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/progress/set_fix_sheet.dart' show setFixLoads;
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/train/widgets/train_words.dart' show durationWords;

/// What the person can do in the player; the page carries each out.
@immutable
class PlayerHands {
  const PlayerHands({
    required this.start,
    required this.done,
    required this.next,
    required this.previous,
    required this.pause,
    required this.resume,
    required this.addRest,
    required this.howTo,
    required this.leave,
    required this.fix,
    required this.allSets,
    required this.setLoad,
    required this.setReps,
    required this.retrySave,
    required this.leaveUnsaved,
  });

  final VoidCallback start;
  final VoidCallback done;
  final VoidCallback next;
  final VoidCallback previous;
  final VoidCallback pause;
  final VoidCallback resume;
  final VoidCallback addRest;
  final VoidCallback howTo;
  final VoidCallback leave;

  /// Opens the set-fix sheet for the set at a player step.
  final ValueChanged<int> fix;
  final VoidCallback allSets;

  /// The load of the set under way, in kilograms; null for none.
  final ValueChanged<double?> setLoad;
  final ValueChanged<int> setReps;
  final VoidCallback retrySave;
  final VoidCallback leaveUnsaved;
}

/// Where the session's log stands once the run is over.
enum PlayerSaving { none, saving, failed }

/// Each state of the player as a [PlayerView], drawn from the engine alone.
class PlayerViews {
  PlayerViews({
    required this.context,
    required this.engine,
    required this.hands,
    this.pulse,
    this.heartCard = false,
    this.ghost,
    this.filled,
    this.fills = 0,
    this.reached = 0,
    this.saving = PlayerSaving.none,
    this.saveError,
  });

  final BuildContext context;
  final SessionEngine engine;
  final PlayerHands hands;

  /// The heart rate, while the Watch runs the session.
  final PlayerPulse? pulse;

  /// The step under way shows the heart rate opened out.
  final bool heartCard;

  /// Last time's run of this session at this point, while its preview is on.
  final GhostRead? ghost;

  /// The player step of a set just confirmed, while its arc fills.
  final int? filled;

  /// Counts each set confirmed with Done.
  final int fills;

  /// Counts each time the heart rate came into a step's range.
  final int reached;
  final PlayerSaving saving;
  final String? saveError;

  static const double ringSize = 216;
  static const double figureSize = 138;

  static const String startLabel = 'Start';
  static const String doneLabel = 'Done';
  static const String pauseLabel = 'Pause';
  static const String resumeLabel = 'Resume';
  static const String stopLabel = 'Stop';
  static const String finishLabel = 'Finish';
  static const String overTimeWord = 'Over time';
  static const String skipRestLabel = 'Skip rest';
  static const String addRestLabel = '+15 s';
  static const String howToLabel = 'How to do it';
  static const String fixLabel = 'Fix';
  static const String allSetsLabel = 'Sets so far';
  static const String endLabel = 'End session';
  static const String restTitle = 'Rest';
  static const String upNext = 'Up next';
  static const String getReady = 'Get ready';
  static const String pausedLabel = 'Paused';
  static const String finishedTitle = 'Session done';
  static const String endedTitle = 'Ended early';
  static const String savingLine = 'Saving your session…';
  static const String retryLabel = 'Try again';
  static const String leaveUnsavedLabel = 'Leave without saving';
  static const String lighter = 'Lighter';
  static const String heavier = 'Heavier';
  static const String fewerReps = 'Fewer reps';
  static const String moreReps = 'More reps';

  SessionRun get _run => engine.run;
  ThemeData get _theme => Theme.of(context);
  DialColors get _dial => DialColors.of(context);
  TrainColors get _train => TrainColors.of(context);
  bool get _big => MediaQuery.textScalerOf(context).scale(1) > 1.3;
  TextStyle get _muted => DialTypeScale.body.copyWith(color: _dial.muted);

  PlayerView build() {
    if (!_run.started) return _ready();
    if (_run.finished) return _finished();
    final PlayerStep step = _run.step;
    final PlayerView view = switch (step.kind) {
      PlayerStepKind.set => _set(step),
      PlayerStepKind.rest => _rest(step),
      PlayerStepKind.timed => _timed(step),
    };
    final int? at = filled;
    if (at == null || at >= _run.steps.length) return view;
    final PlayerStep was = _run.steps[at];
    return PlayerView(
      id: view.id,
      ringId: _setsRingId(was),
      hue: _train.phase(phaseOf(was)),
      ring: _setsRing(was, _train.phase(phaseOf(was)), done: was.set ?? 1),
      body: view.body,
      actions: view.actions,
    );
  }

  // --- Shared pieces -----------------------------------------------------

  Widget _figure(String? id, TrainHue hue, {double size = figureSize}) =>
      ExerciseFigure(
        figure: id ?? 'generic',
        size: size,
        accent: hue.fill,
        animate: !_run.paused,
      );

  bool get _paused => _run.paused && _run.started && !_run.finished;

  // What a ring holds: [running], or while the session is paused the word,
  // over the stopped [time] where the ring's centre is a clock.
  Widget _centre(Widget running, {required TrainHue hue, String? time}) {
    if (!_paused) return running;
    return Semantics(
      liveRegion: true,
      label: time == null ? pausedLabel : '$pausedLabel, $time',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            StrokeIcon(
              DialGlyph.pause,
              size: time == null ? 44 : 26,
              color: hue.ink,
            ),
            const SizedBox(height: 4),
            Text(
              pausedLabel.toUpperCase(),
              style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
            ),
            if (time != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: TrainNumeral(
                  time,
                  size: TrainNumeralSize.l,
                  color: _dial.muted,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // The ring of a block of sets: an arc a set. A set confirmed fills its
  // arc and throws one halo.
  Widget _setsRing(PlayerStep step, TrainHue hue, {required int done}) =>
      TrainOnce(
        duration: TrainMotion.targetReached,
        trigger: fills,
        onMount: false,
        builder: (BuildContext context, double t, Widget? child) =>
            TrainRing.sets(
              done: done,
              total: step.sets ?? 1,
              hue: hue,
              size: ringSize,
              pulse: t < 1 ? t : 0,
              semanticsLabel: 'Set ${step.set ?? 1} of ${step.sets ?? 1}',
              child: child,
            ),
        child: _centre(_figure(step.block.figure, hue), hue: hue),
      );

  Object _setsRingId(PlayerStep step) =>
      ('sets', step.slot, step.part, step.round);

  Widget _mainButton({
    required String label,
    required TrainHue hue,
    required VoidCallback onPressed,
    Widget? icon,
  }) => _run.paused
      ? TrainButton(
          label: resumeLabel,
          large: true,
          hue: hue,
          icon: const TrainIcon(TrainGlyph.play),
          onPressed: hands.resume,
        )
      : TrainButton(
          label: label,
          large: true,
          hue: hue,
          icon: icon,
          onPressed: onPressed,
        );

  Widget _howTo() => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TrainButton(
      label: howToLabel,
      kind: TrainButtonKind.quiet,
      expand: false,
      flush: true,
      onPressed: hands.howTo,
    ),
  );

  // What only a paused session offers.
  List<Widget> _whilePaused() => <Widget>[
    if (_run.paused)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TrainButton(
          label: endLabel,
          kind: TrainButtonKind.quiet,
          expand: false,
          flush: true,
          onPressed: hands.leave,
        ),
      ),
  ];

  int get _strengthSetsDone => _run.doneSets
      .where((DoneSet s) => _run.steps[s.at].kind == PlayerStepKind.set)
      .length;

  Widget _allSets() => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TrainButton(
      label: allSetsLabel,
      kind: TrainButtonKind.quiet,
      expand: false,
      flush: true,
      onPressed: hands.allSets,
    ),
  );

  // --- Before Start ------------------------------------------------------

  PlayerView _ready() {
    final SessionPlan plan = engine.plan;
    final List<({TrainPhase phase, double seconds})> parts = partLengths(
      _run.steps,
    );
    final List<GlancePart> glance = sessionGlance(
      plan,
      inPounds: engine.inPounds,
    );
    return PlayerView(
      id: 'ready',
      ringId: 'ready',
      hue: _train.accent,
      ring: TrainRing(
        size: ringSize,
        arcs: <TrainRingArc>[
          for (final ({TrainPhase phase, double seconds}) p in parts)
            TrainRingArc(hue: _train.phase(p.phase), weight: p.seconds),
        ],
        semanticsLabel: 'About ${plan.minutes} minutes',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'ABOUT',
              style: TrainTypeScale.eyebrow.copyWith(color: _train.accent.ink),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: TrainNumeral(
                '${plan.minutes}',
                size: TrainNumeralSize.xl,
                unit: 'min',
                color: _theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
      body: <Widget>[
        if (plan.why?.trim() case final String why
            when why.isNotEmpty) ...<Widget>[
          Text(why, style: _muted),
          const SizedBox(height: 16),
        ],
        for (final (int i, GlancePart part) in glance.indexed) ...<Widget>[
          if (i > 0) const SizedBox(height: 14),
          TrainSectionLabel(part.label, color: _train.phase(part.phase).ink),
          for (final GlanceRow row in part.rows)
            _GlanceLine(row: row, hue: _train.phase(part.phase)),
        ],
      ],
      actions: PlayerActions(
        arrows: false,
        main: TrainButton(
          label: startLabel,
          large: true,
          hue: _train.accent,
          icon: const TrainIcon(TrainGlyph.play),
          onPressed: hands.start,
        ),
      ),
    );
  }

  // --- A strength set ----------------------------------------------------

  PlayerView _set(PlayerStep step) {
    final TrainHue hue = _train.phase(phaseOf(step));
    final int at = _run.index;
    final SetLog? draft = _run.draft(at);
    final bool weighted = _run.weighted(step.block);
    final String? last = lastTimeWords(
      step.block,
      _run.lastSets,
      inPounds: engine.inPounds,
    );
    final String? cue = step.block.cue;

    final Widget? load = draft == null || !weighted
        ? null
        : PlayerLoadStepper(
            loads: setFixLoads(
              _run.loadsOf(step.block),
              draft.kg,
              pounds: engine.inPounds,
            ),
            kg: draft.kg,
            inPounds: engine.inPounds,
            hue: hue,
            onChanged: _run.paused ? null : hands.setLoad,
          );
    final int reps = (draft?.reps ?? 0).clamp(0, _maxReps);
    final Widget? count = draft == null
        ? null
        : TrainSnapStepper(
            label: 'Reps',
            values: _repValues,
            index: reps,
            hue: hue,
            compact: true,
            lessTooltip: fewerReps,
            moreTooltip: moreReps,
            onChanged: _run.paused ? null : hands.setReps,
          );

    return PlayerView(
      id: ('step', at),
      ringId: _setsRingId(step),
      hue: hue,
      ring: _setsRing(step, hue, done: (step.set ?? 1) - 1),
      compact: true,
      body: <Widget>[
        PlayerStepHead(
          hue: hue,
          eyebrow: stepEyebrow(step),
          name: stepName(step.block),
          dose: stepDose(step, hrMax: engine.hrMax),
        ),
        if (load != null) ...<Widget>[const SizedBox(height: 14), load],
        if (count != null) ...<Widget>[const SizedBox(height: 12), count],
        if (last != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            'Last time: $last',
            style: DialTypeScale.label.copyWith(
              color: _theme.colorScheme.onSurface,
            ),
          ),
        ],
        if (cue != null && cue.isNotEmpty) ...<Widget>[
          SizedBox(height: last == null ? 12 : 4),
          Text(cue, style: _muted),
        ],
        if (howToOf(step.block).isNotEmpty) _howTo(),
        if (_strengthSetsDone > 0) _allSets(),
        ..._whilePaused(),
      ],
      actions: PlayerActions(
        onBack: hands.previous,
        onSkip: hands.next,
        main: _mainButton(
          label: doneLabel,
          hue: hue,
          icon: const StrokeIcon(DialGlyph.check),
          onPressed: hands.done,
        ),
      ),
    );
  }

  static const int _maxReps = 100;
  static final List<String> _repValues = <String>[
    for (int i = 0; i <= _maxReps; i++) '$i',
  ];

  // --- A rest ------------------------------------------------------------

  PlayerView _rest(PlayerStep step) {
    final TrainHue hue = _train.phase(TrainPhase.rest);
    final int at = _run.index;
    final Duration left = _run.remaining ?? Duration.zero;
    final Duration whole = step.duration ?? Duration.zero;
    final double share = whole == Duration.zero
        ? 0
        : (left.inMilliseconds / whole.inMilliseconds).clamp(0, 1).toDouble();
    final bool lastThree =
        !_run.paused && left > Duration.zero && secondsUp(left) <= 3;

    final int? setAt = _setBefore(at);

    Widget sweep(double pulse) => TrainRing.sweep(
      value: share,
      hue: hue,
      size: ringSize,
      pulse: pulse,
      semanticsLabel: 'Rest, ${spokenTime(left)} left',
      child: _centre(
        time: clockWords(Duration(seconds: secondsUp(left))),
        hue: hue,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              restTitle.toUpperCase(),
              style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TrainNumeral(
                clockWords(Duration(seconds: secondsUp(left))),
                size: TrainNumeralSize.xl,
                color: lastThree ? hue.ink : _theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
    final Widget ring = TrainBreath(
      hue: hue,
      size: ringSize,
      t: _run.paused ? 0.5 : null,
      child: lastThree
          ? TrainLoop(
              period: TrainMotion.lastThree,
              builder: (BuildContext context, double t, Widget? _) => sweep(t),
            )
          : sweep(0),
    );

    final PlayerStep? next = _run.nextStep;
    return PlayerView(
      id: ('step', at),
      ringId: ('rest', at),
      hue: hue,
      ring: ring,
      body: <Widget>[
        if (next != null) _upNext(next, at + 1),
        if (setAt != null && _run.isConfirmed(setAt)) ...<Widget>[
          const SizedBox(height: 16),
          _doneCard(setAt),
        ],
        if (_strengthSetsDone > 1) _allSets(),
        ..._whilePaused(),
      ],
      actions: PlayerActions(
        onBack: hands.previous,
        onSkip: hands.next,
        second: _run.paused
            ? null
            : TrainButton(
                label: addRestLabel,
                large: true,
                expand: false,
                kind: TrainButtonKind.outline,
                onPressed: hands.addRest,
              ),
        main: _mainButton(
          label: skipRestLabel,
          hue: hue,
          onPressed: hands.next,
        ),
      ),
    );
  }

  // The strength set a rest follows, when the step before it is one.
  int? _setBefore(int rest) {
    final int i = rest - 1;
    if (i < 0 || _run.steps[i].kind != PlayerStepKind.set) return null;
    return i;
  }

  Widget _upNext(PlayerStep next, int at) {
    final TrainHue hue = _train.phase(phaseOf(next));
    final SetLog? draft = _run.draft(at);
    final String dose = next.kind == PlayerStepKind.set
        ? <String>[
            if (draft?.kg case final double kg)
              loadWords(kg, pounds: engine.inPounds),
            repsWords(next.block.reps),
          ].where((String s) => s.isNotEmpty).join(' · ')
        : stepDose(next, hrMax: engine.hrMax) ?? '';
    final Widget head = PlayerStepHead(
      hue: hue,
      eyebrow: <String>[
        upNext,
        if (next.section.startsWith('Round')) next.section.toLowerCase(),
        if (next.set case final int set) 'set $set of ${next.sets}',
        if (next.side case final int side) 'side $side of 2',
      ].join(' · '),
      name: stepName(next.block),
      dose: dose.isEmpty ? null : dose,
    );
    final Widget tile = DecoratedBox(
      decoration: BoxDecoration(
        color: hue.wash,
        borderRadius: skinRadius(context, DialRadius.tile),
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: ExerciseFigure(
          figure:
              next.block.moves.firstOrNull?.figure ??
              next.block.figure ??
              'generic',
          size: 64,
          accent: hue.fill,
          animate: false,
        ),
      ),
    );
    return Row(
      children: <Widget>[
        Expanded(child: head),
        const SizedBox(width: 12),
        tile,
      ],
    );
  }

  Widget _doneCard(int at) {
    final PlayerStep step = _run.steps[at];
    final DoneSet? done = _run.doneSets
        .where((DoneSet s) => s.at == at)
        .firstOrNull;
    if (done == null) return const SizedBox.shrink();
    final String? last = lastTimeWords(
      step.block,
      _run.lastSets,
      inPounds: engine.inPounds,
    );
    return TrainCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: <Widget>[
          TrainSessionMark(
            done.struck ? TrainSessionState.skipped : TrainSessionState.done,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  doneSetWords(step, done, inPounds: engine.inPounds),
                  style: DialTypeScale.label.copyWith(
                    color: _theme.colorScheme.onSurface,
                  ),
                ),
                if (last != null)
                  Text(
                    'Last time: $last',
                    style: DialTypeScale.bodyS.copyWith(color: _dial.muted),
                  ),
              ],
            ),
          ),
          TrainButton(
            label: fixLabel,
            kind: TrainButtonKind.quiet,
            expand: false,
            icon: const StrokeIcon(DialGlyph.pencil),
            onPressed: () => hands.fix(at),
          ),
        ],
      ),
    );
  }

  // --- A timed step: one move, several, a hold, or a heart target ---------

  PlayerView _timed(PlayerStep step) {
    final TrainHue hue = _train.phase(phaseOf(step));
    final int at = _run.index;
    final bool lead = _run.phase == PlayerPhase.leadIn;
    final bool over = _run.over;
    final Duration overBy = _run.overBy ?? Duration.zero;
    final MoveNow? move = _run.move;
    final bool hold = step.set != null;
    final Duration whole = step.duration ?? Duration.zero;
    final Duration left = lead ? whole : _run.remaining ?? Duration.zero;
    final bool heart = heartCard && pulse != null && !hold;

    // What the big clock counts: a hold up, a move or a step down, and past
    // the last step's planned time, the time over it up.
    final Duration shown = over
        ? overBy
        : hold
        ? whole - left
        : move != null
        ? (lead ? move.length : move.left)
        : left;
    final String clock = over
        ? '+${clockWords(shown)}'
        : clockWords(hold ? shown : Duration(seconds: secondsUp(shown)));
    final String spoken = over
        ? '${spokenTime(shown)} over time'
        : hold
        ? '${spokenTime(shown)} held'
        : '${spokenTime(shown)} left';

    final String name = move?.move.name ?? stepName(step.block);
    final String? figure = move?.move.figure ?? step.block.figure;
    // While a rate is showing, its card holds the range, and what to go by
    // without one has nothing to say.
    final String? cue = heart && pulse?.bpm != null
        ? withHeartLive(step.block.cue)
        : move?.move.cue ?? step.block.cue;
    final String? dose = move != null
        ? null
        : heart
        ? durationWords(whole)
        : stepDose(step, hrMax: engine.hrMax);

    final Widget running = lead
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                getReady.toUpperCase(),
                style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
              ),
              TrainNumeral(
                '${secondsUp(_run.remaining ?? Duration.zero)}',
                size: TrainNumeralSize.xl,
                color: _theme.colorScheme.onSurface,
              ),
            ],
          )
        : heart
        ? FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _figure(figure, hue, size: 92),
                TrainNumeral(
                  clock,
                  size: TrainNumeralSize.l,
                  color: _theme.colorScheme.onSurface,
                ),
              ],
            ),
          )
        : _figure(figure, hue);
    final Widget inside = _centre(
      running,
      hue: hue,
      time: lead
          ? '${secondsUp(_run.remaining ?? Duration.zero)}'
          : heart
          ? clock
          : null,
    );

    const Duration tick = Duration(milliseconds: 200);
    final String ringWords = lead ? '$getReady, $name' : '$name, $spoken';
    final Widget ring;
    final Object ringId;
    if (hold) {
      ringId = _setsRingId(step);
      ring = TrainRing.sets(
        done: (step.set ?? 1) - 1,
        total: step.sets ?? 1,
        current: _run.stepDone,
        hue: hue,
        size: ringSize,
        duration: tick,
        curve: Curves.linear,
        semanticsLabel: ringWords,
        child: inside,
      );
    } else if (move != null) {
      ringId = ('timed', at);
      final double gone = move.length == Duration.zero || lead
          ? 0
          : 1 - move.left.inMilliseconds / move.length.inMilliseconds;
      ring = TrainRing(
        arcs: trainMoveArcs(
          <TrainMove>[
            for (final BlockMove m in step.block.moves)
              TrainMove(m.name, m.duration.inSeconds),
          ],
          current: move.index,
          progress: gone.clamp(0, 1).toDouble(),
          hue: hue,
        ),
        size: ringSize,
        duration: tick,
        curve: Curves.linear,
        semanticsLabel: ringWords,
        child: inside,
      );
    } else {
      ringId = ('timed', at);
      ring = TrainOnce(
        duration: TrainMotion.targetReached,
        trigger: reached,
        onMount: false,
        builder: (BuildContext context, double t, Widget? child) =>
            TrainRing.sweep(
              value: _run.stepDone,
              hue: hue,
              size: ringSize,
              pulse: t < 1 ? t : 0,
              semanticsLabel: ringWords,
              child: child,
            ),
        child: inside,
      );
    }

    final Widget head = PlayerStepHead(
      hue: hue,
      eyebrow: over
          ? '$overTimeWord · ${durationWords(whole)} planned'
          : stepEyebrow(step, move: move),
      name: name,
      dose: dose,
    );
    final Widget time = TrainNumeral(
      clock,
      size: TrainNumeralSize.l,
      color: hue.ink,
      semanticsLabel: spoken,
    );

    return PlayerView(
      id: ('step', at, move?.index),
      ringId: ringId,
      hue: hue,
      ring: ring,
      body: <Widget>[
        if (heart)
          head
        else if (_big) ...<Widget>[
          head,
          Align(alignment: AlignmentDirectional.centerStart, child: time),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(child: head),
              const SizedBox(width: 12),
              SizedBox(
                width: 120,
                child: Align(alignment: Alignment.bottomRight, child: time),
              ),
            ],
          ),
        if (cue != null && cue.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(cue, style: _muted),
        ],
        if (heart) ...<Widget>[
          const SizedBox(height: 16),
          PlayerHeartCard(pulse: pulse!),
        ],
        if (ghost case final GhostRead g when g.shows && !lead) ...<Widget>[
          const SizedBox(height: 10),
          GhostChip(read: g),
        ],
        if (move != null) ...<Widget>[
          const SizedBox(height: 14),
          TrainMoveSequence(
            moves: <TrainMove>[
              for (final BlockMove m in step.block.moves)
                TrainMove(m.name, m.duration.inSeconds),
            ],
            current: move.index,
            secondsLeft: secondsUp(lead ? move.length : move.left),
            hue: hue,
          ),
        ],
        if (howToOf(step.block, move: move?.move).isNotEmpty) _howTo(),
        ..._whilePaused(),
      ],
      actions: PlayerActions(
        onBack: hands.previous,
        onSkip: hands.next,
        main: over
            ? _mainButton(
                label: finishLabel,
                hue: hue,
                icon: const StrokeIcon(DialGlyph.check),
                onPressed: hands.next,
              )
            : hold && !lead
            ? _mainButton(
                label: stopLabel,
                hue: hue,
                icon: const TrainIcon(TrainGlyph.stop),
                onPressed: hands.next,
              )
            : _mainButton(
                label: pauseLabel,
                hue: hue,
                icon: const StrokeIcon(DialGlyph.pause),
                onPressed: hands.pause,
              ),
      ),
    );
  }

  // --- Finished ----------------------------------------------------------

  PlayerView _finished() {
    final TrainHue hue = _train.done;
    final bool early = _run.outcome != SessionOutcome.done;
    final int sets = _run.sets.length;
    return PlayerView(
      id: 'finished',
      ringId: 'finished',
      hue: hue,
      ring: TrainRing.sweep(
        value: 1,
        hue: hue,
        size: ringSize,
        duration: TrainMotion.setDone,
        curve: DialMotion.enter,
        semanticsLabel: early ? endedTitle : finishedTitle,
        child: StrokeIcon(DialGlyph.check, size: 96, color: hue.ink),
      ),
      body: <Widget>[
        PlayerStepHead(
          hue: hue,
          eyebrow: <String>[
            clockWords(_run.elapsed),
            if (sets > 0) '$sets ${sets == 1 ? 'set' : 'sets'}',
          ].join(' · '),
          name: early ? endedTitle : finishedTitle,
          dose: saving == PlayerSaving.saving ? savingLine : null,
        ),
        if (saving == PlayerSaving.failed) ...<Widget>[
          const SizedBox(height: 16),
          TrainNotice(
            title: saveError ?? 'Not saved.',
            icon: const StrokeIcon(DialGlyph.alert),
            danger: true,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TrainButton(
              label: leaveUnsavedLabel,
              kind: TrainButtonKind.quiet,
              expand: false,
              flush: true,
              onPressed: hands.leaveUnsaved,
            ),
          ),
        ],
      ],
      actions: PlayerActions(
        arrows: false,
        main: saving == PlayerSaving.failed
            ? TrainButton(
                label: retryLabel,
                large: true,
                hue: hue,
                onPressed: hands.retrySave,
              )
            : TrainButton(
                label: savingLine,
                large: true,
                hue: hue,
                onPressed: null,
              ),
      ),
    );
  }
}

/// "Set 2: 10 reps at 12.5 kg", "Set 2: not done".
String doneSetWords(PlayerStep step, DoneSet done, {bool inPounds = false}) =>
    'Set ${step.set ?? 1}: '
    '${done.struck ? 'not done' : setWords(done.log, inPounds: inPounds)}';

class _GlanceLine extends StatelessWidget {
  const _GlanceLine({required this.row, required this.hue});

  final GlanceRow row;
  final TrainHue hue;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              color: hue.wash,
              borderRadius: skinRadius(context, 12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: ExerciseFigureFrame(
                figure: row.figure ?? 'generic',
                size: 38,
                accent: hue.fill,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              row.name,
              style: DialTypeScale.body.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            row.dose,
            style: DialTypeScale.bodyS.copyWith(
              color: DialColors.of(context).muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// A set's load on the snapping stepper: only loads the kit can make
/// ([loads], kilograms, ascending), and none. It shows nine at a time, so
/// its ticks stay apart on a long rack, moving the nine on when the value
/// reaches their edge.
class PlayerLoadStepper extends StatefulWidget {
  const PlayerLoadStepper({
    super.key,
    required this.loads,
    required this.kg,
    required this.onChanged,
    required this.hue,
    this.inPounds = false,
  });

  final List<double> loads;

  /// The load now; null for none.
  final double? kg;
  final ValueChanged<double?>? onChanged;
  final TrainHue hue;
  final bool inPounds;

  static const int shown = 9;

  @override
  State<PlayerLoadStepper> createState() => _PlayerLoadStepperState();
}

class _PlayerLoadStepperState extends State<PlayerLoadStepper> {
  int _from = 0;
  bool _placed = false;

  String _words(double? kg) =>
      kg == null ? '0' : loadNumber(kg, pounds: widget.inPounds);

  @override
  Widget build(BuildContext context) {
    final List<double?> all = <double?>[null, ...widget.loads];
    final String now = _words(widget.kg);
    int at = widget.kg == null
        ? 0
        : all.indexWhere((double? l) => l != null && _words(l) == now);
    if (at < 0) at = 0;
    final int most = all.length - PlayerLoadStepper.shown;
    final int end = _from + PlayerLoadStepper.shown - 1;
    final bool atEdge =
        (at <= _from && _from > 0) || (at >= end && _from < most);
    if (!_placed || atEdge || at < _from || at > end) {
      _from = (at - PlayerLoadStepper.shown ~/ 2).clamp(0, most < 0 ? 0 : most);
      _placed = true;
    }
    final List<double?> window = all
        .skip(_from)
        .take(PlayerLoadStepper.shown)
        .toList();
    return TrainSnapStepper(
      label: 'Load',
      values: <String>[for (final double? l in window) _words(l)],
      index: at - _from,
      unit: widget.inPounds ? 'lb' : 'kg',
      hue: widget.hue,
      lessTooltip: PlayerViews.lighter,
      moreTooltip: PlayerViews.heavier,
      onChanged: widget.onChanged == null
          ? null
          : (int i) => widget.onChanged!(window[i]),
    );
  }
}
